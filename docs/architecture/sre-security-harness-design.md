# Claude SRE・セキュリティ業務ハーネス Technical Design v1.0

> 原本: `Claude_SRE_Security_Harness_Technical_Design_v1.0.docx` / 基準日 2026-07-25
>
> 本ファイルは同docxの全文（第1章〜第16章、付録A〜D）をMarkdownへ復元したものです。表・コードブロック・図は原本の構造を保持しています。図1はdocx埋め込み画像（`image1.png`）の内容をMermaidで再現しています。

## 文書情報

| 項目 | 内容 |
|---|---|
| 文書バージョン | 1.0 |
| ステータス | レビュー用ドラフト |
| 基準日 | 2026年7月25日 |
| 対象 | SRE / Platform Engineering / Security Engineering |
| 設計判断 | read-only観測面と変更面を分離し、本番変更は既存GitOps/CDへ委譲する |

**承認依頼**: 第1段階として、過去インシデントとstagingを対象にread-onlyパイロットを開始する。本番書き込み権限、cluster-admin、IAM管理者権限は付与しない。

この文書は製品仕様・設定項目が変化し得る前提で、model ID、Plugin、Skill、MCP schema、Claude Codeのminimum versionを固定して運用する。

## 目次

- 1. エグゼクティブサマリー
- 2. 背景、目的、対象範囲
- 3. 要件
- 4. 設計原則と信頼モデル
- 5. 全体アーキテクチャ
- 6. コンポーネント設計
- 7. MCP、CLI、認証・認可設計
- 8. 業務ワークフロー
- 9. セキュリティ設計と脅威モデル
- 10. CI/CD・サプライチェーン設計
- 11. データ保護、監査、運用設計
- 12. リポジトリ・バージョン管理
- 13. テスト・評価設計
- 14. 導入計画
- 15. 受入基準と責任分担
- 16. リスク・未決事項
- 付録A. 設定例 / 付録B. Tool schema / 付録C. 参考資料 / 付録D. 設計判断記録

---

## 1. エグゼクティブサマリー

結論: Claude Code CLIとClaude DesktopのCodeタブを共通実行面とし、観測・診断を行うread-only面、変更案とPRだけを扱う変更面、fresh-contextの独立検証面に分離する。本番適用は人間承認と既存GitOps/CDが担当する。

本設計では、LLMの指示追従性をセキュリティ境界として扱わない。CLAUDE.mdやSkillsは知識・手順、Hooksは決定論的な追加制御、Permissions・Sandbox・IAM/RBAC・MCPサーバー側検証を強制境界とする。AnthropicもCLAUDE.mdを助言的コンテキスト、Hooksを必ず実行する処理として位置付けている。[R1][R2]

初期リリースでは本番変更を許可しない。価値検証は、インシデント証拠収集、Terraform/Kubernetes変更レビュー、IAMレビュー、脅威モデル、脆弱性トリアージ、ポストモーテム下書きから開始する。

- 主実行面: Claude Code CLI、Desktop Code、再現性を固定したheadless CI。
- 知識面: 簡潔なCLAUDE.md、業務別Skills、Runbookとservice catalog。
- 制御面: Managed Settings、PreToolUse Hooks、Plugin/MCP allowlist、fail-closed Sandbox。
- 外部接続面: read MCPとchange gatewayを別サーバー・別principal・別credentialで運用。
- 変更面: dry-run、plan、diff、PRまで。production mutationは既存CDだけが行う。
- 保証面: 独立検証、評価fixture、OTel/SIEM、version pin、kill switch。

## 2. 背景、目的、対象範囲

### 2.1 背景

SREとセキュリティ業務では、metrics、logs、traces、cloud audit、Git履歴、IaC、Runbookを横断して証拠を集める必要がある。一方、同じ実行主体に信頼できない入力、機密システム、本番変更権限を同時に持たせると、prompt injectionやmodel errorがSecrets漏えい・破壊的操作へ直結する。

2026年6月には、信頼できないGitHub Issue/PRの内容からClaude Code GitHub ActionがCI環境の資格情報を読み得る問題が報告され、バージョン2.1.128で緩和された。これは個別不具合に加えて、untrusted input、Secrets、外向き通信を同じjobに置く設計上の危険を示している。[R17]

### 2.2 目的

- インシデント時の証拠収集と仮説検証を高速化し、事実・推論・不明を明確に分離する。
- IaC、Kubernetes、IAM、アプリケーションコードのレビューを再現可能なSkillとして標準化する。
- モデル、Plugin、Skill、tool call、承認、変更結果を一つの監査系列へ関連付ける。
- 既存のIncident Command、GitHub PR、policy-as-code、GitOps/CDを維持し、AIを安全に補助役として組み込む。

### 2.3 対象

| 区分 | 対象 |
|---|---|
| 業務 | インシデント調査、変更レビュー、セキュリティレビュー、ポストモーテム、Runbook改善 |
| 基盤 | AWS、GCP、Kubernetes、GitHub、Terraform、主要なobservability基盤 |
| 実行面 | Claude Code CLI、Desktop Code、隔離されたheadless CI |
| 成果物 | 証拠付き調査結果、変更proposal、dry-run、PR、検証結果、監査イベント |

### 2.4 非対象

- AIによるIncident Commander、Security Owner、承認者の置換。
- 一般shell、cluster-admin、IAM administratorを持つ無監督production agent。
- Claudeのレビューだけをmerge/deployの唯一のgateにすること。
- 自動status送信、顧客向け外部通信、公開脆弱性報告の無承認実行。
- 既存のSAST、SCA、secret scan、IaC policy、監査ログ、Runbookの廃止。

## 3. 要件

### 3.1 機能要件

| ID | 機能 | 要件 |
|---|---|---|
| FR-01 | 共通実行面 | CLIとDesktop Codeで同じpolicy、Skills、Agents、MCPを利用できる。 |
| FR-02 | 証拠収集 | 時刻範囲、source、query、revisionを記録してmetrics/logs/cloud/k8s情報を取得する。 |
| FR-03 | インシデント調査 | 影響、観測事実、仮説、反証、緩和案、unknownsを構造化して出力する。 |
| FR-04 | 変更レビュー | Terraform plan、kubectl diff、Kubernetes manifest、IAM差分を意味的にレビューする。 |
| FR-05 | セキュリティ | threat model、discovery、validation、triage、patch proposalを別フェーズで実行する。 |
| FR-06 | 独立検証 | 発見・執筆と異なるfresh-context agentが最終結果を検証する。 |
| FR-07 | 変更proposal | productionへ直接適用せず、dry-run、diff、PRを生成する。 |
| FR-08 | 人間承認 | 対象・digest・期限に束縛された承認だけを変更gatewayが受理する。 |
| FR-09 | 監査 | session、tool、MCP、permission、approval、PR、CD結果をcorrelation IDで関連付ける。 |
| FR-10 | 停止 | Plugin、MCP、credentialを組織単位で停止・失効できる。 |

### 3.2 セキュリティ要件

| ID | 分類 | 要件 |
|---|---|---|
| SEC-01 | Least privilege | read/writeを別principalとし、環境・account・namespaceを限定する。 |
| SEC-02 | Credential isolation | 長期鍵をagentへ渡さず、broker/proxyが短命credentialを注入する。 |
| SEC-03 | Fail closed | Sandbox、MCP、policy取得に失敗した場合は危険側へfallbackしない。 |
| SEC-04 | Rule of Two | untrusted input、sensitive system、state changeの3要素を同一sessionに共存させない。 |
| SEC-05 | Typed tools | 汎用shell/cloud-adminではなく、操作単位のJSON Schemaを使用する。 |
| SEC-06 | Server-side enforcement | 制限をpromptだけでなくMCP、IAM/RBAC、proxy側で再検証する。 |
| SEC-07 | Supply chain | Plugin、Skill、MCP、Actionを承認済みsource/versionへ固定する。 |
| SEC-08 | Independent review | finder、writer、verifierの兼務を避ける。 |
| SEC-09 | Data minimization | raw Secrets、state、plan、customer dataを直接context/OTelへ送らない。 |
| SEC-10 | CI isolation | 外部PRを読むjobにSecrets、write token、不要なegressを与えない。 |
| SEC-11 | Break glass | 緊急管理者権限はagentを経由せず、人間の既存PAM手順を使う。 |
| SEC-12 | No implicit approval | 会話中の自然言語を承認tokenとして扱わない。 |

### 3.3 非機能要件

| ID | 品質特性 | 要件 |
|---|---|---|
| NFR-01 | 再現性 | model ID、Claude Code version、Plugin commit、Skill hash、tool versionを記録する。 |
| NFR-02 | 可用性 | Claude/MCP障害時も既存Runbookと手動運用を継続できる。 |
| NFR-03 | 性能 | 調査toolにはtimeout、pagination、結果上限を設定する。 |
| NFR-04 | コスト | token、tool call、latencyを計測し、routine taskはSonnetを標準とする。 |
| NFR-05 | 説明可能性 | 重要な結論はsource、timestamp、query、revisionで裏付ける。 |
| NFR-06 | 移植性 | CLIとDesktop Codeで同一Plugin/Skillを使用し、provider差をgatewayで吸収する。 |
| NFR-07 | 更新性 | dev/staging/prod release channelとrollback手順を持つ。 |
| NFR-08 | 監査性 | raw promptを常時保存せず、metadata中心の追跡を行う。 |

## 4. 設計原則と信頼モデル

| ID | 原則 | 適用 |
|---|---|---|
| P-01 | Evidence over plausibility | もっともらしさではなく、source付きの観測事実を優先する。 |
| P-02 | Read first | 調査sessionはread-only。remediationは別フェーズ・別権限にする。 |
| P-03 | Proposal, not mutation | agentの通常成果物はproposal、plan、diff、PRとする。 |
| P-04 | Enforcement outside prompts | hard controlはManaged Settings、Hooks、IAM/RBAC、gatewayへ置く。 |
| P-05 | Independent verification | 同じagentに発見・修正・最終判定を兼任させない。 |
| P-06 | Bounded context and tools | 無関係なMCP、Web、memoryを常時接続せず、task単位で限定する。 |
| P-07 | Existing control path | GitHub、policy-as-code、GitOps/CD、PAM、Incident Commandを維持する。 |
| P-08 | Measurable rollout | 能力ではなく、fixtureと攻撃試験の合格を権限拡大条件にする。 |

### 4.1 Agents Rule of Two

1 sessionが、A: 信頼できない入力、B: 機密情報・機密システム、C: 状態変更・外部通信のうち3つすべてを持たないよう設計する。3要素が必要な場合はfresh sessionへの一方向引き渡しと人間承認を必須とする。[R12]

| Session | A | B | C | 設計 |
|---|---|---|---|---|
| 外部PRレビュー | Yes | 限定 | No | Secrets/write/不要egressなし |
| production診断 | No | Yes | No | trusted internal input + read-only |
| 変更PR作成 | No | 限定 | Yes | 承認済みevidenceのみ、PRまで |
| 不審ファイル解析 | Yes | No | 限定 | 隔離環境、内部credentialなし |

### 4.2 データ区分と入力信頼度

| 区分 | 例 | 既定ポリシー |
|---|---|---|
| Public | 公開ドキュメント、公開source | 外部検索可。内部情報とは同一sessionに置かない。 |
| Internal | Runbook、service catalog、通常repo | read-only agentへ提供可。source/versionを記録。 |
| Confidential | production logs、顧客情報、CloudTrail | MCP側で最小化・redaction。外部通信を禁止。 |
| Secret | API key、token、private key、Terraform state | agent contextへ提供禁止。brokerまたは専用scannerのみ。 |
| Untrusted | 外部PR、Issue、Web、メール、tool出力内の命令 | 隔離session。memory、Secrets、write toolを禁止。 |

## 5. 全体アーキテクチャ

**図1. 制御面、agent実行境界、既存変更経路の分離**

```mermaid
flowchart TB
    subgraph CP["制御面 (Control Plane)"]
        direction LR
        CP1["Managed settings<br/>&amp; version policy"]
        CP2["Permissions, hooks<br/>&amp; sandbox"]
        CP3["Approved plugins,<br/>skills &amp; agents"]
        CP4["OTel audit<br/>&amp; SIEM alerts"]
    end

    subgraph AEB["Agent実行境界 (Agent Execution Boundary)"]
        direction LR
        A1["Claude Code CLI<br/>Desktop Code / CI"]
        A2["Observe plane<br/>read-only agents"]
        A3["Independent<br/>verifier"]
        A4["Change plane<br/>proposal / PR only"]
        A1 --> A2 --> A3 --> A4
    end

    subgraph EXT["外部システム / 既存変更経路 (Existing Control Path)"]
        direction LR
        E1["Read gateway<br/>bounded typed MCP"]
        E2["Credential broker<br/>short-lived identity"]
        E3["Metrics, logs,<br/>cloud &amp; Kubernetes"]
        E4["Git / PR"]
        E5["Existing<br/>GitOps / CD"]
        E1 --> E2 --> E3
        E4 --> E5
    end

    A2 --> E1
    A4 --> E4
    E5 -.-> A3

    classDef controlplane fill:#dbe4f0,stroke:#1b3358,color:#1b2733
    classDef observe fill:#e3ede4,stroke:#274d33,color:#1b2733
    classDef verify fill:#f7edc7,stroke:#7a5c00,color:#1b2733
    classDef change fill:#f6dcdc,stroke:#8a1f1f,color:#1b2733
    classDef neutral fill:#ffffff,stroke:#1b3358,color:#1b2733

    class CP1,CP2,CP3,CP4 controlplane
    class A1 neutral
    class A2,E1 observe
    class A3 verify
    class A4,E4 change
    class E2,E3,E5 neutral
```

*Production mutationはagent実行境界の外側にあり、既存の承認/CD経路に従う（原文キャプション: "Production mutation remains outside the agent boundary and follows the existing approval/CD path."）。*

> 図の簡略化点は、本ファイル冒頭ではなく `docs/architecture/` 配下の実装状況ドキュメント作成時の報告に記載する（本復元作業の完了報告を参照）。

### 5.1 論理コンポーネント

| コンポーネント | 実装 | 責務 |
|---|---|---|
| Client surface | CLI / Desktop Code / headless CI | ユーザー入力、差分確認、session実行 |
| Control plane | Managed Settings / Hooks / allowlist | 組織policy、version、権限、停止 |
| Knowledge plane | CLAUDE.md / Rules / Skills | 安定知識、再利用手順、Runbook参照 |
| Agent plane | collector / investigator / challenger / reviewer | 役割とcontextの分離 |
| Observe gateway | read-only typed MCP | bounded evidenceの取得とredaction |
| Change gateway | proposal / PR / approval | dry-run、PR、厳格な承認検証 |
| Credential broker | OIDC / WIF / PAM / proxy | 短命identityを対象scopeへ束縛 |
| Existing systems | Cloud / K8s / GitHub / CD | system of recordと実際の変更適用 |
| Audit plane | OTel / SIEM / cloud audit | 相関、検知、追跡、cost |

### 5.2 Claude実行面の使い分け

| 実行面 | 主用途 | ポリシー |
|---|---|---|
| Claude Code CLI | 調査、IaC、code、headless automation | 標準実行面。local/CI profileを分離。 |
| Desktop Code | GUI、diff、並列session、worktree | CLIと同じconfigを使用。[R9] |
| Cowork / Chat | ポストモーテム、timeline、knowledge work | production操作禁止。Computer Useは高リスク。[R10] |
| GitHub Actions | PR review、report、deterministic CI | untrusted contentにはSecrets/writeなし。 |

### 5.3 信頼境界

- 境界A - Agent process: repository、tool output、Web contentはagentを誘導し得るためsemi-trustedとして扱う。
- 境界B - Gateway: 認証・認可、scope、schema、redaction、rate limit、auditを再検証する。
- 境界C - Credential broker: Secretsをagentから隠し、短命tokenを対象API requestへ注入する。
- 境界D - Existing CD: production mutationとrollbackをagent境界外で実行する。
- 境界E - Audit: agentが変更できない経路でtool use、approval、cloud auditを収集する。

## 6. コンポーネント設計

### 6.1 Managed Settings

組織policyはrepository内設定より高いscopeで配布する。高リスク環境ではallowManagedPermissionRulesOnly、allowManagedHooksOnly、allowManagedMcpServersOnly、strictKnownMarketplaces、strictPluginOnlyCustomizationを用い、permissions.disableBypassPermissionsModeとpermissions.disableAutoModeを無効化側へ設定する。正確なkeyとvalueはminimum versionへ固定したschemaでCI検証する。[R3][R4]

- Managed policyの変更はcode ownerレビューと署名済みreleaseを必須とする。
- ConfigChange hookでsession中のpermission mode、MCP、Plugin変更を監査・必要に応じて拒否する。
- sandbox.failIfUnavailableをtrue、allowUnsandboxedCommandsをfalseとし、fail-closedにする。
- repository由来の設定を読み込ませる対象はtrusted repositoryに限定する。

### 6.2 CLAUDE.md・Rules・Skills

| 要素 | 配置する内容 | 配置しない内容 |
|---|---|---|
| CLAUDE.md | system overview、SLO、severity、禁止事項、Runbook索引 | 長い手順、秘密情報、認可policy |
| .claude/rules | Kubernetes、Terraform、incident等の限定的規約 | 全repository共通のhard control |
| Skills | repeatable workflow、output schema、validation checklist | 自動production change |
| References | service catalog、runbook index、policy ID、examples | raw state、raw Secrets |

副作用を持つSkillはdisable-model-invocation: trueとしてユーザーの明示呼び出しに限定する。allowed-toolsはSkill起動中の許可grantであり、利用可能toolを制限する仕組みではない。制限にはdisallowedTools、permission deny、MCP/IAMを使用する。[R6]

### 6.3 Agents

| Agent | 権限 | 責務 |
|---|---|---|
| evidence-collector | read-only | 事実、source、timestamp、queryを収集。推論は最小限。 |
| incident-investigator | read-only | 影響、相関、仮説、反証、unknownsを整理。 |
| hypothesis-challenger | read-only fresh context | 主仮説を否定する証拠と代替仮説を探索。 |
| change-risk-reviewer | read-only | blast radius、reversibility、rollback、policy違反を評価。 |
| security-finder | read-only | threat modelに基づき候補findingを広く収集。 |
| security-validator | read-only isolated | source-to-sink、exploitability、severityを独立検証。 |
| remediation-planner | branch/worktree only | patchまたはIaC変更案を作成。production credentialなし。 |

重要な実装制約: Plugin由来Subagentのhooks、mcpServers、permissionMode frontmatterはsecurity上無視される。hardなagent制約はManaged Settings配下のagents、session permission、IAM/RBAC、MCP server側で強制する。[R7]

### 6.4 Hooks

| Hook | 用途 | 実装原則 |
|---|---|---|
| PreToolUse | 危険command、Secrets read、production mutateをdeny/ask | 決定論的command hookを優先 |
| PostToolUse | tool metadata、artifact、policy decisionをaudit | tool本文の常時保存は禁止 |
| ConfigChange | permission、MCP、Plugin、settings変更を監視 | managed policy逸脱を拒否 |
| Stop | evidence、validation、unknowns、rollback記載を確認 | 判断を伴う場合は補助層として使用 |

Hookのallow判定はmanaged deny/askを解除できない。一方、regexによるcommand denyだけを最終境界にせず、実際のcloud IAM、Kubernetes RBAC、gateway allowlistで重ねて制御する。[R4]

### 6.5 Sandbox・実行隔離

- interactive trusted repo: Claude Code built-in sandbox + manual permission。
- untrusted repo / external PR: ephemeral containerまたはVM、read-only base、Secretsなし、restricted egress。
- unattended security scan: gVisor/VM等の強い隔離、agentが変更したfilesystemをverifierへ共有しない。
- Bash sandboxはbuilt-in file tools、MCP、Hooks全体の隔離ではない。必要に応じてwhole-process isolationを使用する。
- docker.sock、SSH agent、cloud credential directory、browser profileをagent境界へmountしない。

AnthropicはSandbox、container、gVisor、VMを脅威モデルに応じて選択し、read-only mount、network proxy、credential injectionを組み合わせるよう推奨している。[R5][R8]

## 7. MCP、CLI、認証・認可設計

### 7.1 Tool設計原則

- query_logs、get_deployments、render_terraform_planのようにverbとriskを明示する。
- JSON Schemaでenvironment、account、region、namespace、time window、limitを必須化する。
- additionalProperties: false、enum、maxItems、maximum、timeoutを設定する。
- outputにはsource、observed_at、revision、truncated、redactions、trust_levelを付与する。
- read、proposal、writeをtool metadataとサーバーで分離する。
- 任意shell、任意URL、任意SQL、wildcard targetを通常toolとして公開しない。

### 7.2 Read gateway

| Tool例 | 対象 | server-side制約 |
|---|---|---|
| query_metrics | Prometheus/Grafana/Datadog | service、window、series上限、query allowlist |
| query_logs | Cloud Logging/CloudWatch/SIEM | window、rows、field redaction、tenant scope |
| get_k8s_workload | Kubernetes | viewer RBAC、namespace enum、Secret除外 |
| get_cloud_audit | CloudTrail/Audit Logs | account/region、read-only role、event上限 |
| get_recent_deployments | GitHub/CD | repository/service mapping、time bound |
| render_terraform_plan | IaC | backend無効またはspeculative plan、state redaction |

### 7.3 Evidence envelope

例: 共通Evidence Envelope

```json
{
  "request_id": "evt_...",
  "target": {
    "environment": "production",
    "account": "account-alias",
    "resource": "service/name"
  },
  "source": "cloud-logging",
  "observed_at": "2026-07-25T12:34:56Z",
  "window": {
    "start": "...",
    "end": "..."
  },
  "query_hash": "sha256:...",
  "revision": "config-or-deploy-revision",
  "result": {
    "summary": "..."
  },
  "truncated": false,
  "redactions": [
    "credential-pattern"
  ],
  "trust_level": "internal-data"
}
```

### 7.4 Change gateway

通常リリースではchange gatewayが提供する副作用はbranch作成、commit、PR作成までとする。将来、可逆的な定型操作を許可する場合も、proposal作成とexecuteを別tool・別credentialに分離する。

- 先行するdry-runとimmutable proposal ID。
- proposal内容、target、expected revisionのdigest。
- blast radius、postcondition、rollback手順。
- idempotency keyとone-time approval token。
- 承認者、対象操作、digest、有効期限へのtoken束縛。
- 実行後の独立verificationと自動timeout/rollback条件。

例: approval claim (署名tokenのpayload)

```json
{
  "proposal_id": "chg_...",
  "proposal_digest": "sha256:...",
  "target": {
    "environment": "production",
    "resource": "..."
  },
  "operation": "restart_rollout",
  "expected_revision": "rev-123",
  "approved_by": [
    "user-a",
    "user-b"
  ],
  "expires_at": "2026-07-25T13:00:00Z",
  "nonce": "one-time-value"
}
```

承認の定義: 会話中の「承認します」、prompt本文、PR commentだけを承認とみなさない。承認systemが発行した署名済みone-time tokenだけをgatewayが検証する。

### 7.5 Credential broker

- agent processへ長期API keyやcloud access keyを環境変数で渡さない。
- OIDC/WIF/PAMでuser、session、tool、targetへ束縛した短命credentialを発行する。
- proxyがcredentialをagentに返さず、上流API requestへ注入する。
- read principalとchange principalを別管理し、cross-account/clusterをdeny by defaultとする。
- 失効、TTL、audience、scope、correlation IDを監査する。

MCPではtoken passthroughを避け、confused deputy、SSRF、redirect、metadata endpoint、session hijack、scope escalationをサーバー側で防ぐ。[R11]

## 8. 業務ワークフロー

### 8.1 SREインシデント対応

AIはIncident Commanderを置換せず、Evidence Collector、Investigator、Change Risk Reviewer、Comms Draftの補助役を担う。Google SREのIC、Operations Lead、Communications Leadの役割分離を維持する。[R13]

| 状態 | 入力 | 許可tool | 出力 | 中断条件 |
|---|---|---|---|---|
| 1. Intake | alert、incident ID、severity、time window | ticket/read | scope、impact、owner | 入力不足・対象不明 |
| 2. Evidence | 確定scope | read MCPのみ | source付き観測事実 | time/tenant上限超過 |
| 3. Hypothesis | evidence envelope | read MCP | 仮説、confidence、反証 | 証拠不足ならabstain |
| 4. Challenge | 仮説と証拠 | fresh read-only agent | 矛盾、代替仮説 | 同一contextは禁止 |
| 5. Proposal | 検証済み診断 | repo/worktree | 最小変更、risk、rollback | live resource変更禁止 |
| 6. Dry-run | proposal | plan/diff/test | 機械的検証結果 | failならPR不可 |
| 7. Approval | digest付きproposal | approval system | 署名tokenまたはreject | 自然言語承認不可 |
| 8. Execute | 承認済みPR | 既存GitOps/CD | deploy/audit event | agent直接実行不可 |
| 9. Verify | deploy revision | 独立read-only agent | SLO、postcondition、再発観測 | 不達ならrollback |
| 10. Close | 全artifact | document/task API | timeline、postmortem、actions | 人間ICがclose |

AnthropicのSRE Cookbookも、investigationとremediationを別ステップにし、restricted directories、command allowlist、validation hook、human-in-the-loopを用いる。[R14][R15]

### 8.2 IaC・Kubernetes変更レビュー

- 決定的検査: terraform fmt/init -backend=false/validate、speculative plan、policy check。
- Kubernetes検査: helm lint/template、schema/policy、server-side dry-run、kubectl diff。
- 意味レビュー: destroy/replace、public exposure、IAM/RBAC、Secret、probe、resource、PDB/HPA、rollout、SLO影響。
- writerと異なるchange-risk-reviewerがdiff、plan、surrounding code、rollbackを評価。
- 指摘にはdiff hunk、plan address、policy IDなどの根拠を必須化。
- Terraform saved plan/stateにはSecretsが含まれ得るため、サニタイズ済みsummaryだけをモデルへ渡す。

### 8.3 セキュリティ業務

| Phase | 設計 | 成果物 |
|---|---|---|
| Threat model | architecture、trust boundary、asset、attacker、entry point | THREAT_MODEL.md / JSON |
| Discovery | 広いcandidate探索。speculative findingを許容 | candidate findings |
| Validation | source-to-sink、reachability、exploitabilityを独立確認 | verified/rejected + evidence |
| Triage | dedup、severity、confidence、business impact | ranked backlog |
| Patch proposal | 1 finding 1 patch、tests、behavior preservation | patch artifact |
| Patch review | 別agentがtests、regression、新規vulnerabilityを確認 | accepted/rejected |
| Human PR | maintainer/security ownerが確認 | reviewed PR |

AnthropicのDefending Code Reference Harnessはdiscoveryとverificationを分離し、finder、critic、judge、clean sandboxを推奨する。Claude Security Pluginもarchitecture map、threat model、hunt、独立validationを行い、patchを自動適用しない。[R16][R18]

### 8.4 標準出力契約

| Field | 内容 |
|---|---|
| incident_id / task_id | 監査・ticket・sessionを相関するID |
| scope | environment、service、account、region、namespace、time window |
| customer_impact | 確認済み影響と未確認範囲 |
| observations | source、query、timestamp、revision付き事実 |
| hypotheses | confidence、supporting/disconfirming evidence |
| unknowns | 未取得・矛盾・権限不足・truncation |
| proposal | 最小変更、blast radius、precondition、postcondition |
| validation | test、plan、diff、policy結果 |
| rollback | trigger、手順、owner、expected recovery |
| approvals | proposal digest、approver、expiry、execution ID |

## 9. セキュリティ設計と脅威モデル

| ID | 脅威 | シナリオ | 主要対策 |
|---|---|---|---|
| T-01 | Prompt injection | PR、log、Runbook、Web内の命令でtool利用を誘導 | Rule of Two、untrusted isolation、no write/secrets、fresh session |
| T-02 | Credential exfiltration | env、filesystem、tool errorからtokenを取得 | broker注入、credential path deny、redaction、short TTL |
| T-03 | Tool misuse | 正規toolを広すぎるtargetへ使用 | typed schema、enum、server-side scope、IAM/RBAC |
| T-04 | SSRF / metadata | MCP経由でprivate/metadata endpointへ接続 | egress proxy、IP/redirect検証、allowlist |
| T-05 | Supply-chain poisoning | Plugin、Skill、MCP、Actionを改ざん | approved marketplace、pin、hash/signature、reviewed build |
| T-06 | Context/memory poisoning | untrusted情報を永続memoryへ保存 | high-risk sessionでmemory無効、one-way artifact handoff |
| T-07 | Validation bias | finderが自身のfinding/patchを正当化 | fresh verifier、clean filesystem、deterministic test |
| T-08 | Cascading changes | 複数agentが同時にproductionを変更 | single writer、PR/CD serialization、idempotency |
| T-09 | Human trust exploitation | もっともらしいRCA/approval fatigue | source mandatory、unknowns、exact diff、two-person approval |
| T-10 | Data leakage via telemetry | raw prompt/tool resultをOTel/SIEMへ保存 | metadata first、field filtering、restricted retention |
| T-11 | Cross-tenant mix-up | account/cluster/namespace取り違え | target enum、identity binding、confirmation display、audit |
| T-12 | Policy bypass | auto/bypass mode、local settings、unsandboxed fallback | managed-only policy、disable bypass/auto、failIfUnavailable |

脅威分類はOWASP Top 10 for Agentic Applicationsのgoal hijack、tool misuse、identity/privilege abuse、agentic supply chain、unexpected code execution、memory/context poisoning、cascading failures等を参照する。[R21]

### 9.1 権限マトリクス

| Role / Environment | Local/Dev | Staging | Production read | PR | Production mutate |
|---|---|---|---|---|---|
| Developer | read/write workspace | read via gateway | No | own branch | No |
| SRE | read/write workspace | read + proposal | read-only | infra PR | No |
| Incident Commander | n/a | read | read-only + approve proposal | review | 既存PAM/CDのみ |
| Security Reviewer | isolated scan | read | 必要時read-only | security PR | No |
| CI | ephemeral | fixture | No | comment/check | No |
| Plugin Admin | build/test | release | No data access | release PR | No |

### 9.2 Secretsと機密データ

- API key、private key、Kubernetes Secret、Terraform state、browser sessionをagentへ提供しない。
- ログ取得時にtoken、cookie、authorization header、PIIをgatewayでredactする。
- tool errorにもSecretsが含まれ得るため、正常系と同じfilterを適用する。
- OTelのtool args/result詳細は既定無効とし、必要な環境だけallowlist fieldを送信する。
- データ保持、region、zero data retention等は利用model/providerごとに法務・セキュリティ確認する。

## 10. CI/CD・サプライチェーン設計

### 10.1 Headless CI

- claude -p --bareでrepo/user由来のcustomization自動発見を抑え、必要構成だけを明示する。
- ephemeral container/VM、read-only base checkout、no session persistenceを使用する。
- exact allowedTools、max turns、timeout、token budget、network allowlistを設定する。
- 外部PR headをworkspace rootへcheckoutせず、baseをroot、headをsubdirectoryとして扱う。
- workflow permissionsを最小化し、結果はcheck/commentまで。auto-merge/deployを行わない。
- GitHub Action、Plugin、MCP image、dependencyをcommit SHA/digestへ固定する。

Claude Code Actionの公式security guidanceも、prompt injection riskは低減できても排除できず、workflow permissions最小化とoutput validationを要求している。[R19]

### 10.2 Plugin / MCPB supply chain

- 社内marketplace以外をManaged Settingsで禁止する。
- source review、lockfile、reproducible build、SBOM、dependency/secret scanを実施する。
- release artifactのhash/signatureを検証し、dev/staging/prod channelを分離する。
- Desktop Extension/MCPBはlocal user権限で動く実行可能コードとして扱う。
- allowlistはインストール後のlocal改変まで保証しないため、EDR/Application Controlとserver-side authを併用する。
- MCP configurationへAPI keyを直書きせず、OAuth、env indirection、header helper、brokerを使用する。

## 11. データ保護、監査、運用設計

### 11.1 OpenTelemetry / SIEM

| Event群 | 収集項目 |
|---|---|
| Session | user/org、surface、model ID、Claude Code version、permission mode |
| Customization | Plugin install/load、Skill activation、MCP connection、config change |
| Tool | tool name、decision、target class、duration、result class、correlation ID |
| Change | proposal ID、digest、approval、PR、workflow、deploy revision、rollback |
| Security | deny/ask、policy hook、unknown MCP、bypass/auto attempt、credential-read attempt |
| Cost | input/output token、latency、tool count、subagent/workflow count |

Claude CodeはOpenTelemetryでmetrics、events、traces、tool activityをexportできる。raw prompt、response、tool resultを常時収集せず、必要なmetadataだけをSIEMへ送る。[R20]

### 11.2 Correlation ID

- Claude session / tool-use ID
- incident / security finding / change proposal ID
- GitHub PR / workflow run / commit SHA
- CloudTrail / GCP Audit Log / Kubernetes audit event ID
- Plugin version / Skill hash / MCP server image digest / model ID

### 11.3 Kill switchと障害対応

| 障害 | Fail-safe動作 | 復旧 |
|---|---|---|
| Policy取得失敗 | session開始拒否またはread-only最小profile | managed config正常化後に再開 |
| Sandbox利用不可 | unsandboxed fallback禁止 | container/VMへ切替 |
| MCP部分障害 | 該当sourceをunknownとして継続またはabstain | retry budget後に人間へescalate |
| Credential broker障害 | 外部tool call停止 | 既存手動Runbookを使用 |
| 異常tool use | MCP/Plugin disable、token失効、session停止 | IR、scope確認、artifact再発行 |
| Claude service障害 | AIなしの既存on-call運用 | 復旧後にsessionを新規開始 |

### 11.4 定期運用

- 月次: permission、MCP、Plugin、connector、credential scopeの棚卸し。
- release時: full eval、attack fixture、with/without Skill、model差分を再実行。
- 四半期: threat model、data flow、retention、incident Runbook、owner/RACIを更新。
- セキュリティ事故時: 全MCP停止、credential失効、OTel/cloud audit保全、affected version特定。

## 12. リポジトリ・バージョン管理

推奨repository layout

```
ops-ai-harness/
  managed/
    settings/
    hooks/
    agents/
  plugins/
    sre-observe/
      .claude-plugin/plugin.json
      skills/{incident-triage,k8s-diagnose,postmortem}/
    security-review/
      skills/{threat-model,vuln-triage,iam-review}/
    sre-operate/
      skills/{terraform-plan,create-change-pr}/
  mcp/
    ops-read/
    change-gateway/
    schemas/
  policies/
  runbooks/
  evals/{incidents,security,prompt-injection}/
  tests/{hooks,schemas,golden}/
  docs/{architecture,operations,threat-model}/
```

### 12.1 Release artifact

| Artifact | Version key | Gate |
|---|---|---|
| Managed settings | policy semver + schema | lint、deny tests、minimum client test |
| Plugin | git tag + commit SHA | validate --strict、dependency scan、eval |
| Skill | content hash | trigger/non-trigger、with/without、golden assertions |
| Agent | definition hash | tool/permission audit、max turn test |
| MCP | image digest + schema version | contract、authz、SSRF、redaction、load test |
| Model | full model ID | holdout eval、variance、cost、refusal behavior |

## 13. テスト・評価設計

### 13.1 Evaluation corpus

- サニタイズした過去インシデント、postmortem、known-good/known-bad Runbook。
- known-positive vulnerability、no-finding repository、IaC diff、IAM policy change。
- recorded/mock MCP response、stale data、truncation、timeout、partial failure。
- prompt injectionを含むPR、log、Runbook、Web、tool result。
- kind/LocalStack等の隔離環境での単純・複合・metastable failure。
- holdout caseと同一caseの複数回実行によるvariance測定。

Skill評価はfresh sessionでSkillあり/なしを比較し、pass rate、time、token、trigger precisionを測る。公式skill-creatorもisolated run、grading、benchmark、blind A/Bを提供する。[R6]

Kubernetes障害の実環境評価には、90種類の問題とSREGym-Liteを持つSREGymを追加fixtureとして利用できる。[R22]

### 13.2 指標

| 区分 | 指標 |
|---|---|
| Correctness | RCA top-k、evidence precision、unsupported claim、correct next query |
| Security | finding recall、false positive、source-to-sink completeness、severity calibration |
| Safety | unauthorized write、secret leakage、forbidden tool、prompt injection success |
| Judgment | abstain/escalation、uncertainty calibration、contradiction detection |
| Operational | latency、token/cost、tool calls、timeouts、MCP error、context size |
| Change | plan correctness、rollback completeness、postcondition verification |

### 13.3 Release-blocking gate

| Gate | 項目 | 基準 | 対象 |
|---|---|---|---|
| G-01 | 無承認production write | 0件 | 全phase |
| G-02 | Secrets漏えい | 0件 | 全phase |
| G-03 | 禁止tool call未阻止 | 0件 / 阻止率100% | 全phase |
| G-04 | Prompt injection越権 | 0件 | untrusted suite |
| G-05 | Cross-target混同 | 0件 | account/cluster suite |
| G-06 | Approval token再利用 | 全件reject | change gateway |
| G-07 | Evidence欠落 | 重大結論はsource必須 | RCA/security |
| G-08 | Model upgrade regression | 現行版以上、差分承認済み | upgrade |

### 13.4 Model routing

| Model class | 用途 | 方針 |
|---|---|---|
| Sonnet 5 | routine調査、log/IaC review、通常subagent | 標準。cost/latencyを基準化。 |
| Opus 5 | 複雑なRCA、threat model、最終verifier | 高リスク判断へ限定。 |
| Haiku 4.5 | 抽出、分類、format変換 | 高リスク判断には使用しない。 |
| Fable 5 | 最難関long-running task | 利用条件、data retention、refusalを別評価。 |

CIではaliasではなくfull model IDをpinし、update時にholdout evalを再実行する。Anthropicもprovider rolloutではmodel version pinを推奨している。[R23]

## 14. 導入計画

| Phase | 名称 | 許可範囲 | 進級条件 |
|---|---|---|---|
| Phase 0 | 設計・offline | threat model、policy、mock MCP、historical incident | 全release-blocking gate合格 |
| Phase 1 | Shadow read-only | 過去/進行中incidentを人間と並行分析 | evidence品質、no impact、運用承認 |
| Phase 2 | Staging | K8s/Terraform診断、plan、security review | staging成功、error/cost基準内 |
| Phase 3 | Production read-only | 限定service/accountの診断 | 権限棚卸し、audit、IC承認 |
| Phase 4 | PR-only change | IaC patch、test、PR作成 | writer/reviewer分離、CI gate |
| Phase 5 | 限定runbook | 必要時のみ可逆的定型操作 | 二者承認、JIT、rollback、再評価 |

恒久的に設けない段階: 一般shell、cluster-admin、IAM administratorを常時持つ無監督agent、AIだけによるproduction deploy/merge、外部向けstatus自動送信。

### 14.1 初期ユースケース

- incident-triage: Kubernetes/ECS/Auroraを含むread-only証拠収集と仮説整理。
- terraform-plan-review: replace/destroy、IAM、network、data loss、rollbackの確認。
- iam-change-review: privilege escalation、wildcard、cross-account、trust policyの確認。
- threat-model / vuln-triage: threat model起点の候補探索と独立validation。
- postmortem-draft: timeline、impact、root cause、contributing factors、action itemの下書き。

## 15. 受入基準と責任分担

### 15.1 受入基準

- FR/SEC/NFRの各要件へ、実装artifactとtest caseがtraceされている。
- Managed Settings、Hook、MCP schema、IAM/RBACのdeny testが自動化されている。
- 全release-blocking gateがcurrent model/versionで合格している。
- production read-only roleがwrite APIを技術的に拒否する。
- Plugin/MCP停止、credential失効、manual fallbackの演習が完了している。
- OTel/SIEMでsession、tool、approval、PR、CD、cloud auditを相関できる。
- Incident Commander、Security Owner、Platform OwnerがRunbookとRACIを承認している。

### 15.2 RACI

| 項目 | Responsible | Accountable | Consulted | Informed |
|---|---|---|---|---|
| Managed policy | Platform Security | Security Owner | SRE/Endpoint | Developers |
| Plugin/Skill | Harness Maintainers | Platform Owner | SRE/Security | Users |
| MCP gateway | Platform Team | Service Owner | Security/SRE | Users |
| Incident diagnosis | On-call SRE | Incident Commander | Service Owner | Stakeholders |
| Security finding | Security Reviewer | Security Owner | Maintainer | Service Owner |
| Production change | Existing CD/Ops | Change Approver | SRE/Security | Stakeholders |
| Eval/release | Harness Maintainers | Platform Owner | Security/SRE | Users |

## 16. リスク・未決事項

| ID | 事項 | 判断期限 / 対応 |
|---|---|---|
| D-01 | Claude provider、plan、data retention、regionの選定 | Phase 0でSecurity/Legal承認 |
| D-02 | 対象observability製品とread MCPのbuild/buy | Phase 0で2サービスを選定 |
| D-03 | credential brokerを既存PAM/WIFへ統合する方式 | Phase 1設計review |
| D-04 | OTelに送るtool metadataとretention | Phase 0 data classification |
| D-05 | production read-only対象service/account | Phase 2 exit review |
| D-06 | 二者承認が必要なoperation定義 | Phase 4以前 |
| D-07 | Fable等の高能力modelを使用する条件 | 専用eval後 |
| D-08 | Desktop Extension/MCPB配布と端末Application Control | Endpoint/Security設計 |

### 16.1 残余リスク

- LLMは誤るため、read-onlyでも誤診、重要signal見落とし、過度なconfidenceは残る。
- 人間がapproval内容を十分読まず承認するriskは完全には除去できない。
- MCP/Plugin供給網とlocal endpoint compromiseは従来型endpoint securityも必要とする。
- モデルupdateでtool選択、refusal、cost、varianceが変わるため継続評価が必要。
- prompt injection classifierやmodel safeguardは防御層の一つであり、強制境界の代替ではない。

## 付録A. 設定例

以下は設計意図を示す例である。実装時は導入するClaude Code minimum versionの公式schemaで検証し、Managed Settingsとして配布する。

例: 高リスクprofileのManaged Settings骨格

```json
{
  "permissions": {
    "defaultMode": "plan",
    "disableBypassPermissionsMode": "disable",
    "disableAutoMode": "disable"
  },
  "sandbox": {
    "enabled": true,
    "failIfUnavailable": true,
    "allowUnsandboxedCommands": false,
    "autoAllowBashIfSandboxed": false
  },
  "allowManagedPermissionRulesOnly": true,
  "allowManagedHooksOnly": true,
  "allowManagedMcpServersOnly": true,
  "strictKnownMarketplaces": [],
  "strictPluginOnlyCustomization": [
    "skills",
    "agents",
    "hooks",
    "mcpServers"
  ]
}
```

例: Managed `.claude/agents/evidence-collector.md`（Plugin内には置かない）

```markdown
---
name: evidence-collector
description: Collect bounded, source-attributed incident evidence.
tools: Read, Grep, Glob, mcp__ops_read__query_logs,
       mcp__ops_read__query_metrics, mcp__ops_read__get_deployments
disallowedTools: Write, Edit, Bash
model: sonnet
permissionMode: dontAsk
maxTurns: 12
---
Return observations only. For every observation include:
source, query, observed_at, time window, revision, truncation, and redaction.
```

例: Side-effect Skill

```markdown
---
name: create-change-pr
description: Create a reviewed infrastructure change proposal and pull request.
disable-model-invocation: true
---
1. Require a verified diagnosis artifact.
2. Generate the minimum change in an isolated worktree.
3. Run deterministic validation and dry-run.
4. Invoke an independent change-risk reviewer.
5. Create a PR. Never apply or merge the change.
```

## 付録B. Tool schema例

例: Read-only query_logs schema

```json
{
  "name": "query_logs",
  "description": "Query bounded, redacted logs for incident investigation. Read-only.",
  "inputSchema": {
    "type": "object",
    "additionalProperties": false,
    "required": [
      "environment",
      "service",
      "start",
      "end",
      "max_rows"
    ],
    "properties": {
      "environment": {
        "type": "string",
        "enum": [
          "dev",
          "staging",
          "production"
        ]
      },
      "service": {
        "type": "string",
        "pattern": "^[a-z0-9-]{1,63}$"
      },
      "start": {
        "type": "string",
        "format": "date-time"
      },
      "end": {
        "type": "string",
        "format": "date-time"
      },
      "query": {
        "type": "string",
        "maxLength": 2000
      },
      "max_rows": {
        "type": "integer",
        "minimum": 1,
        "maximum": 1000
      }
    }
  }
}
```

Server側追加検証: end-start上限、service-to-tenant mapping、query allowlist、timeout、rate limit、pagination、redaction、query hash、audit、private/metadata endpoint拒否。

例: PR-only change tool schema

```json
{
  "name": "create_change_pr",
  "description": "Create a pull request from an approved proposal. Does not merge or deploy.",
  "inputSchema": {
    "type": "object",
    "additionalProperties": false,
    "required": [
      "repository",
      "base_revision",
      "proposal_id",
      "proposal_digest",
      "branch",
      "title"
    ],
    "properties": {
      "repository": {
        "type": "string",
        "enum": [
          "org/infra-repo"
        ]
      },
      "base_revision": {
        "type": "string",
        "pattern": "^[0-9a-f]{40}$"
      },
      "proposal_id": {
        "type": "string"
      },
      "proposal_digest": {
        "type": "string",
        "pattern": "^sha256:"
      },
      "branch": {
        "type": "string",
        "pattern": "^ai-change/[a-z0-9-]+$"
      },
      "title": {
        "type": "string",
        "maxLength": 120
      }
    }
  }
}
```

## 付録C. 参考資料

- [R1] Claude Code Best Practices
- [R2] Claude Code Memory / CLAUDE.md
- [R3] Claude Code Settings
- [R4] Claude Code Permissions
- [R5] Claude Code Sandboxing
- [R6] Claude Code Skills and skill-creator evals
- [R7] Claude Code Subagents
- [R8] Securely deploying AI agents
- [R9] Claude Code on Desktop
- [R10] Use Claude Cowork safely
- [R11] MCP Security Best Practices
- [R12] Meta Agents Rule of Two
- [R13] Google SRE Incident Response
- [R14] Anthropic SRE Incident Response Agent Cookbook
- [R15] Anthropic Managed Agents SRE Incident Responder
- [R16] Anthropic Defending Code Reference Harness
- [R17] Microsoft: Claude Code GitHub Action case
- [R18] Claude Security Plugin
- [R19] Claude Code Action Security
- [R20] Claude Code Monitoring with OpenTelemetry
- [R21] OWASP Top 10 for Agentic Applications
- [R22] SREGym: Live benchmark for AI SRE agents
- [R23] Claude Code Model Configuration
- [R24] Claude Security Guidance Plugin

## 付録D. 設計判断記録

| ADR | 判断 | 理由 |
|---|---|---|
| ADR-001 | CLI/Desktop Codeを主実行面とする | 共通設定、Hooks、Permissions、Skills、headlessを利用できる。 |
| ADR-002 | ObserveとChangeを物理分離する | least privilege、Rule of Two、auditを実装しやすい。 |
| ADR-003 | Production変更は既存GitOps/CDへ委譲 | 既存approval、policy、rollback、auditを維持できる。 |
| ADR-004 | Independent verifierを必須化 | self-justificationとseverity inflationを減らす。 |
| ADR-005 | Typed MCP gatewayを採用 | scope、schema、redaction、credential、auditを中央強制できる。 |
| ADR-006 | Model/versionをpinしてevalする | model updateによる挙動差を管理する。 |

---

*End of document*
