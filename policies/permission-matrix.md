# Role × Environment 権限マトリクス

出典: 設計文書 9.1「権限マトリクス」。

## 1. 目的

Role（利用者・システムの種別）と Environment（実行対象環境）の組み合わせごとに、許可される操作の上限を定める。本マトリクスは prompt 上の制約ではなく、Managed Settings、IAM/RBAC、MCP gateway、CI 権限設定によって技術的に強制する（P-04 Enforcement outside prompts、SEC-06 Server-side enforcement）。

## 2. マトリクス本体

| Role / Environment | Local/Dev | Staging | Production read | PR | Production mutate |
| --- | --- | --- | --- | --- | --- |
| Developer | read/write workspace | read via gateway | No | own branch | No |
| SRE | read/write workspace | read + proposal | read-only | infra PR | No |
| Incident Commander | n/a | read | read-only + approve proposal | review | 既存 PAM/CD のみ |
| Security Reviewer | isolated scan | read | 必要時 read-only | security PR | No |
| CI | ephemeral | fixture | No | comment/check | No |
| Plugin Admin | build/test | release | No data access | release PR | No |

## 3. 列の定義

| 列 | 意味 |
| --- | --- |
| Local/Dev | ローカル workspace・開発環境での操作範囲。 |
| Staging | staging 環境への read/write proposal の可否。 |
| Production read | production system への read アクセス可否（read-only gateway 経由）。 |
| PR | pull request の作成・レビュー・承認における役割。 |
| Production mutate | production への実際の変更適用可否。原則としてすべての Role で「No」または「既存 PAM/CD のみ」であり、agent が直接 production を変更することはない（4.2、ADR-003 参照）。 |

## 4. 運用上の要点

- **Production mutate は例外なく agent 外**: 表の通り、Production mutate 列はすべて `No` または `既存 PAM/CD のみ` である。Incident Commander の「既存 PAM/CD のみ」は、agent を経由せず人間が既存の Privileged Access Management / CD パイプラインを直接操作することを意味し、agent に production 書き込み権限を付与することではない（SEC-11 Break glass）。
- **CI は ephemeral かつ no data access 相当**: CI principal は fixture データのみを扱い、production read も production mutate も持たない。PR に対しては comment/check のみを行い、auto-merge/auto-deploy は行わない（10.1 章）。
- **Plugin Admin はデータアクセスを持たない**: release 作業のための build/test/release 権限のみを持ち、production はもとより staging 以上のデータそのものへはアクセスしない。
- **Security Reviewer の isolated scan**: 不審ファイル・candidate finding の解析は隔離環境で行い、内部 credential を渡さない（4.1 の「不審ファイル解析」session 分類と対応）。
- Role 間で権限を昇格させる変更（表のセルを緩める変更）は、Phase 進行条件（設計文書 14章）および該当 Gate（G-01〜G-08、13.3 章）の合格を前提とする。

## 5. 実装への対応

- Managed Settings: `managed/settings/managed-settings.example.json` の `permissions`, `allowManaged*Only` 系設定で、role ごとの profile を分離する。
- IAM/RBAC: cloud provider・Kubernetes 側で、read principal と change principal を分離し（credential broker、7.5 章）、本マトリクスの列を実際の RBAC ロール・IAM ポリシーへマッピングする。
- MCP gateway: `mcp/ops-read/README.md` の各 tool の server-side 制約が Production read 列を、`mcp/change-gateway/README.md` が PR 列を具体化する。
- 監査: 実際に発行された credential・実行された tool call が本マトリクスを超えていないことを OTel/SIEM（11.1 章）で継続監視する。
