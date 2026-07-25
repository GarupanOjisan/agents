# 実装状況: 本リポジトリの実装範囲と外部インフラへの委譲範囲

> 関連文書: `docs/architecture/sre-security-harness-design.md`（Technical Design v1.0 全文復元）
> 基準日: 2026-07-25

本ドキュメントは、Technical Design v1.0 で定義された論理コンポーネント・要件（3章）・導入計画（14章）を、「本リポジトリ（`ops-ai-harness` 相当のcode/configリポジトリ）が実装する範囲」と「設計のみ行い実装は組織の外部インフラ（クラウド、PAM、SIEM等）に委ねる範囲」に区分した対応表である。内容の新規追加は行わず、設計文書に記載された責務分担を実装可否の観点で再整理している。

## (a) 本リポジトリで実装する範囲

このリポジトリはClient surface / Knowledge plane / Control planeの一部（configとしての表現）を保持し、実際の実行基盤（gateway実体、broker実体等）は保持しない。

| ディレクトリ | 対応する設計コンポーネント | 内容 |
|---|---|---|
| `plugins/`（Skills） | 6.2 CLAUDE.md・Rules・Skills、6.3 Agents | repeatable workflow、output schema、validation checklistとしてのSkill定義。`disable-model-invocation`等のfrontmatterを含むが、hard controlの強制はここでは行わない（6.3の実装制約: Plugin由来frontmatterのhooks/mcpServers/permissionModeはsecurity上無視される）。 |
| `managed/` テンプレート | 6.1 Managed Settings、付録A | Managed Settingsの骨格（`permissions`、`sandbox`、`allowManaged*Only`等）をテンプレートとして保持する。実際の組織全体への配布・強制は外部のMDM/Managed Settings配布経路が担う（(b)参照）。 |
| `mcp/schemas/` | 7.1 Tool設計原則、7.2 Read gateway、付録B | `query_logs`、`create_change_pr`等のJSON Schema定義。additionalProperties: false、enum、maxItems、maximum、timeoutなどの入力契約をここで固定する。MCPサーバー実体・server-side検証ロジックは(b)。 |
| `policies/` | 6.1、6.4 Hooks、9.1 権限マトリクス | PreToolUse/ConfigChange hookのpolicy定義、権限マトリクス・deny/ask規則のpolicy-as-code表現。 |
| `runbooks/` | 8.1 SREインシデント対応、8.3 セキュリティ業務、14.1 初期ユースケース | incident-triage、terraform-plan-review、iam-change-review、threat-model/vuln-triage、postmortem-draftのRunbook本文と索引。 |
| `evals/` | 13.1 Evaluation corpus、13.3 Release-blocking gate | サニタイズ済み過去インシデント、known-positive/negative fixture、prompt injection suite、G-01〜G-08のgate定義とテストケース。 |
| `tests/` | 12.1 Release artifact、13.3 Release-blocking gate | hooks/schemas/goldenディレクトリでのdeny test、schema contract test、goldenアサーション。 |

## (b) 設計のみ・実装は外部インフラに委ねる範囲

以下は本リポジトリのコード・設定では実体を持たず、Technical Design上は必須コンポーネントとして設計されているが、組織の既存インフラ（クラウド、IAM/PAM、SIEM、MDM等）側で構築・運用される。

| コンポーネント | 対応する設計章 | 委譲理由 |
|---|---|---|
| read MCP gatewayの実体（サーバープロセス、redaction実装、rate limit） | 5.1 Observe gateway、7.2 Read gateway | 実データソース（Prometheus/Grafana/Datadog、CloudLogging/CloudWatch、Kubernetes、CloudTrail等）への実接続とserver-side enforcement（SEC-06）が必要なため、実行基盤側でホストする。 |
| change gateway実体（proposal/PR/approval検証サーバー） | 5.1 Change gateway、7.4 Change gateway | 承認token検証、idempotency、dry-run実行を伴う稼働システムであり、Phase 4以降の対象（(c)参照）。 |
| credential broker（OIDC/WIF/PAM/proxy） | 5.1、7.5 Credential broker | 短命credential発行・注入は既存PAM/IAM基盤と統合する必要があり、リポジトリ内では表現できない。 |
| approval token発行系（署名済みone-time approval token） | 7.4 Change gateway、SEC-12 | 署名鍵管理・二者承認ワークフローは組織の承認基盤（既存ITSM/PAM等）が担う。 |
| OTel/SIEMパイプライン（収集・相関・保持） | 11.1 OpenTelemetry / SIEM、11.2 Correlation ID | 実際のexporter、SIEM取り込み、retention制御は監査基盤(Audit plane)側の責務。 |
| CI隔離基盤（ephemeral container/VM、network allowlist実装） | 10.1 Headless CI、SEC-10 | 実行環境の隔離はCIプラットフォーム（GitHub Actions runner環境等）側の構成に依存する。 |
| Managed Settingsの配布経路（MDM） | 6.1 Managed Settings | 組織全体・端末単位でのpolicy強制配布はMDM/Endpoint管理基盤が担う。本リポジトリはpolicyの内容（テンプレート）のみを保持する。 |

## (c) Phase 4以降へ延期する範囲

導入計画（14章）に基づき、以下は現フェーズでは実装せず、Phase 4（PR-only change）以降に着手する。

| 対象 | 延期理由 |
|---|---|
| `create-change-pr` Skill | 副作用（branch作成、commit、PR作成）を伴うSkillであり、writer/reviewer分離とCI gateの確立（Phase 4進級条件）を前提とする。付録Aのスケルトン（`disable-model-invocation: true`）は設計例として本文書に保持するが、実行可能な実装はPhase 4以降。 |
| change gateway実装 | Phase 0〜3はread-only診断・staging診断・production read-onlyまでを対象とし、変更提案の実行系（change gateway）はPhase 4のPR-only changeで初めて必要になる。恒久的に設けない段階（14章）である「AIだけによるproduction deploy/merge」とは区別し、あくまでPR作成までを段階的に許可する。 |

## (d) 未決事項 D-01〜D-08 と判断期限

Technical Design 16章の未決事項一覧。実装着手前に判断が必要な事項であり、各期限までに関係者の承認を得る。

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
