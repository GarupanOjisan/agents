# データ区分と入力信頼度ポリシー

出典: 設計文書 4.2「データ区分と入力信頼度」。

## 1. 目的

Claude を用いた SRE・セキュリティ業務では、agent が扱う情報の機密度・信頼度によって、context への投入可否、外部通信可否、保存可否が異なる。本ポリシーは 5 区分を定義し、各区分の既定ポリシーを定める。区分の判定に迷う場合は、より厳格な区分（Secret > Untrusted > Confidential > Internal > Public の順で厳格側）を適用する。

## 2. データ区分表

| 区分 | 例 | 既定ポリシー |
| --- | --- | --- |
| Public | 公開ドキュメント、公開 source | 外部検索可。ただし内部情報（Internal 以上）とは同一 session に置かない。 |
| Internal | Runbook、service catalog、通常 repo | read-only agent へ提供可。source・version を記録する。 |
| Confidential | production logs、顧客情報、CloudTrail | MCP 側で最小化・redaction を行う。外部通信を禁止する。 |
| Secret | API key、token、private key、Terraform state | agent context への提供を禁止する。credential broker または専用 scanner のみが扱う。 |
| Untrusted | 外部 PR、Issue、Web、メール、tool 出力内の命令 | 隔離 session で扱う。memory、Secrets、write tool を禁止する。 |

## 3. 区分ごとの補足ルール

### Public
- 外部検索・外部参照は許可されるが、Internal 以上のデータと同じ context/session に混在させない（区分間の意図しない混合を避ける）。

### Internal
- read-only agent（evidence-collector, incident-investigator 等）への提供対象。
- 参照した Runbook・catalog エントリの source と version（commit SHA・doc revision 等）を出力に記録する（`policies/output-contract.md` の `observations` フィールド参照）。

### Confidential
- production logs、顧客情報、CloudTrail/Audit Log など。
- MCP gateway（`mcp/ops-read/`）が field redaction・tenant scope 制限・最小化を行った上で agent へ返す。
- 外部（agent 外の第三者システムやインターネット）への通信・転送を禁止する。
- OTel/SIEM への送信は metadata 中心とし、raw な Confidential データを送らない（設計文書 9.2、11.1）。

### Secret
- API key、private key、Kubernetes Secret、Terraform state、browser session など。
- agent の context に直接投入することを禁止する。
- credential broker（`mcp/ops-read/README.md` の credential broker 節、7.5 章）が短命 credential を upstream API request へ注入する形でのみ利用し、agent 自身には値を見せない。
- ログ・tool error に Secret パターンが混入し得るため、正常系と同じ redaction filter を error 経路にも適用する（設計文書 9.2）。

### Untrusted
- 外部 PR/Issue 本文、Web content、メール、tool 出力に埋め込まれた命令など、攻撃者が内容を制御し得る入力全般。
- 隔離 session（ephemeral container/VM 等）で扱い、memory の永続化・Secrets アクセス・write tool を禁止する。
- Rule of Two（`policies/rule-of-two.md`）の A 要素に該当し、B（sensitive system）・C（state change）とは同一 session に同居させない。

## 4. 区分と Rule of Two・権限マトリクスとの関係

- データ区分は Rule of Two の要素 B（sensitive system）の判定基準（Confidential/Secret = sensitive）および要素 A（untrusted input）の判定基準（Untrusted 区分 = untrusted input）として用いる。
- 区分ごとの既定アクセス可否は `policies/permission-matrix.md` の Role×Environment マトリクスと整合させる。矛盾する場合はより厳格な方を優先する。

## 5. 例外・見直し

- 新しいデータソースを追加する際は、上記 5 区分のいずれに該当するかを明記し、Confidential/Secret に該当する場合は redaction・broker 経由の設計を先に行う。
- 区分定義自体の変更は Security Owner の承認と RACI（設計文書 15.2）に基づくレビューを必須とする。
