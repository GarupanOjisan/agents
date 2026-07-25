# 脅威モデル: Claude SRE・セキュリティ業務ハーネス

> 原本: Technical Design v1.0 第4章（設計原則と信頼モデル）・第9章（セキュリティ設計と脅威モデル）より抽出・再整理。
> 関連文書: `docs/architecture/sre-security-harness-design.md`
> 基準日: 2026-07-25

本文書は、Technical Design v1.0のうちセキュリティ設計・脅威モデルに関わる部分（4.1 Agents Rule of Two、4.2 データ区分と入力信頼度、9章 脅威一覧、9.1 権限マトリクス、9.2 Secrets方針）を一つの脅威モデル文書として集約したものである。内容は原本からの再整理であり、新規の脅威・対策の創作は行っていない。

## 1. 信頼モデルの前提

LLMの指示追従性はセキュリティ境界として扱わない。CLAUDE.mdやSkillsは知識・手順、Hooksは決定論的な追加制御であり、Permissions・Sandbox・IAM/RBAC・MCPサーバー側検証が強制境界（hard boundary）となる。この前提は本脅威モデル全体の基礎である。

## 2. Agents Rule of Two（4.1）

1 sessionが、以下3要素すべてを同時に持たないよう設計する。3要素が必要な場合はfresh sessionへの一方向引き渡しと人間承認を必須とする。[Meta Agents Rule of Two]

- **A**: 信頼できない入力（untrusted input）
- **B**: 機密情報・機密システム（sensitive data / system）
- **C**: 状態変更・外部通信（state change / external communication）

### 4.1 セッション分類表

| Session | A | B | C | 設計 |
|---|---|---|---|---|
| 外部PRレビュー | Yes | 限定 | No | Secrets/write/不要egressなし |
| production診断 | No | Yes | No | trusted internal input + read-only |
| 変更PR作成 | No | 限定 | Yes | 承認済みevidenceのみ、PRまで |
| 不審ファイル解析 | Yes | No | 限定 | 隔離環境、内部credentialなし |

## 3. データ区分と入力信頼度（4.2）

| 区分 | 例 | 既定ポリシー |
|---|---|---|
| Public | 公開ドキュメント、公開source | 外部検索可。内部情報とは同一sessionに置かない。 |
| Internal | Runbook、service catalog、通常repo | read-only agentへ提供可。source/versionを記録。 |
| Confidential | production logs、顧客情報、CloudTrail | MCP側で最小化・redaction。外部通信を禁止。 |
| Secret | API key、token、private key、Terraform state | agent contextへ提供禁止。brokerまたは専用scannerのみ。 |
| Untrusted | 外部PR、Issue、Web、メール、tool出力内の命令 | 隔離session。memory、Secrets、write toolを禁止。 |

## 4. 脅威一覧 T-01〜T-12（9章）

脅威分類はOWASP Top 10 for Agentic Applicationsのgoal hijack、tool misuse、identity/privilege abuse、agentic supply chain、unexpected code execution、memory/context poisoning、cascading failures等を参照する。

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

## 5. 権限マトリクス（9.1）

| Role / Environment | Local/Dev | Staging | Production read | PR | Production mutate |
|---|---|---|---|---|---|
| Developer | read/write workspace | read via gateway | No | own branch | No |
| SRE | read/write workspace | read + proposal | read-only | infra PR | No |
| Incident Commander | n/a | read | read-only + approve proposal | review | 既存PAM/CDのみ |
| Security Reviewer | isolated scan | read | 必要時read-only | security PR | No |
| CI | ephemeral | fixture | No | comment/check | No |
| Plugin Admin | build/test | release | No data access | release PR | No |

## 6. Secretsと機密データの方針（9.2）

- API key、private key、Kubernetes Secret、Terraform state、browser sessionをagentへ提供しない。
- ログ取得時にtoken、cookie、authorization header、PIIをgatewayでredactする。
- tool errorにもSecretsが含まれ得るため、正常系と同じfilterを適用する。
- OTelのtool args/result詳細は既定無効とし、必要な環境だけallowlist fieldを送信する。
- データ保持、region、zero data retention等は利用model/providerごとに法務・セキュリティ確認する。

## 7. 関連する残余リスク

Technical Design 16.1で述べられている残余リスクは、本脅威モデルの対策後も完全には解消されない。

- LLMは誤るため、read-onlyでも誤診、重要signal見落とし、過度なconfidenceは残る。
- 人間がapproval内容を十分読まず承認するriskは完全には除去できない。
- MCP/Plugin供給網とlocal endpoint compromiseは従来型endpoint securityも必要とする。
- モデルupdateでtool選択、refusal、cost、varianceが変わるため継続評価が必要。
- prompt injection classifierやmodel safeguardは防御層の一つであり、強制境界の代替ではない。
