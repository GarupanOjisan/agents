# 定期運用 Runbook

出典: 設計文書 11.4「定期運用」。

## 1. 目的

Managed Settings、Plugin/MCP、credential、evaluation、threat model、Runbook は一度整備して終わりではなく、継続的に棚卸し・再評価・更新することで、権限の陳腐化・drift・想定外の露出を防ぐ。

## 2. 月次運用

**内容**: permission、MCP、Plugin、connector、credential scope の棚卸し。

- `policies/permission-matrix.md`（Role×Environment 権限マトリクス）に照らし、実際に付与されている permission・IAM/RBAC ロールが表を超えていないかを確認する。
- 有効な MCP server 一覧（`mcp/ops-read/`, `mcp/change-gateway/`）と Managed Settings の `allowManagedMcpServersOnly` 配下の許可リストが一致しているかを確認する。
- インストール済み Plugin と `strictKnownMarketplaces` の許可リストを突き合わせ、未承認の Plugin が混入していないかを確認する。
- Connector・credential broker が発行した scope・TTL・audience を棚卸しし、不要になった scope・長期化した credential がないかを確認する。
- 棚卸し結果は Platform Team・Security Reviewer（RACI: 設計文書 15.2「MCP gateway」）へ報告する。

## 3. Release 時運用

**内容**: full eval、attack fixture、with/without Skill、model 差分の再実行。

- Release-blocking gate（設計文書 13.3 章、G-01〜G-08）を現行 model/version で再実行し、全件合格を確認する。
- Evaluation corpus（設計文書 13.1 章）に基づく full eval を実行する: サニタイズ済み過去インシデント、known-positive/no-finding ケース、prompt injection を含む攻撃 fixture。
- Skill の有無で pass rate・time・token・trigger precision を比較する（with/without Skill 評価、[R6]）。
- Model を更新する場合は、full model ID を pin した上で holdout eval を再実行し、現行版以上の成績であることと差分が承認済みであることを確認する（Gate G-08、NFR-01、[R23]）。
- Release artifact（設計文書 12.1 章: Managed settings / Plugin / Skill / Agent / MCP / Model それぞれの version key と gate）の記録を更新する。

## 4. 四半期運用

**内容**: threat model、data flow、retention、incident Runbook、owner/RACI の更新。

- Threat model（9章、`mcp/README.md` 等で参照する脅威分類 T-01〜T-12、OWASP Top 10 for Agentic Applications, [R21]）を最新のアーキテクチャ・攻撃事例に照らして見直す。
- データフロー（`policies/data-classification.md`、7章の gateway 構成）と保持期間（OTel/SIEM の retention、11.1 章）を再確認する。
- インシデント対応 Runbook（`runbooks/kill-switch.md`, `runbooks/manual-fallback.md`）の内容が現行の組織体制・ツールと整合しているかを見直す。
- owner・RACI（設計文書 15.2 章）の担当者・体制変更を反映する。
- 未決事項（設計文書 16章、D-01〜D-08）の進捗を確認し、判断期限が過ぎているものがあれば エスカレーションする。

## 5. セキュリティ事故時運用

**内容**: 全 MCP 停止、credential 失効、OTel/cloud audit 保全、affected version 特定。

1. `runbooks/kill-switch.md` の停止手順に従い、全 MCP server を停止する（該当スコープを局所化できない場合は組織単位で全停止する）。
2. 発行済み credential（read principal・change principal 双方）を broker/PAM/WIF 発行元で失効させる。
3. OTel/SIEM のイベントおよび cloud audit ログ（CloudTrail/GCP Audit Log/Kubernetes audit event）を保全し、correlation ID（11.2 章）に基づき影響範囲を特定する。
4. 影響を受けた Plugin/Skill/MCP/Model の version（Plugin commit、Skill hash、MCP image digest、model ID）を特定し、Release artifact の記録（12.1 章）と突き合わせる。
5. 復旧は `runbooks/kill-switch.md` の「復旧」列に従い、managed config・credential・sandbox が正常化したことを確認してから行う。
6. 事後、四半期運用の内容（threat model・Runbook 更新）を前倒しで実施し、再発防止策を反映する。

## 6. 記録・監査

- 各運用の実施結果（棚卸し結果、eval 結果、threat model 更新差分、事故対応記録）は、監査可能な形で記録し、correlation ID・version 情報と紐づける（NFR-01 再現性、NFR-08 監査性）。
- 記録は Platform Owner・Security Owner・関係する RACI 上の Accountable 者がレビューする。
