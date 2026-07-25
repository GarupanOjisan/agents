# 標準出力契約と Evidence Envelope

出典: 設計文書 8.4「標準出力契約」、7.3「Evidence envelope」。

## 1. 目的

インシデント調査・変更レビュー・セキュリティレビューなど、業務ワークフロー（8章）の成果物は、agent や実行タイミングによらず同一の構造で出力する。これにより、事実・推論・不明の分離（P-01 Evidence over plausibility）、監査相関（FR-09）、承認判断の一貫性を確保する。

## 2. 標準出力契約（全 field）

| Field | 内容 |
| --- | --- |
| `incident_id` / `task_id` | 監査・ticket・session を相関する ID。 |
| `scope` | environment、service、account、region、namespace、time window。 |
| `customer_impact` | 確認済み影響と未確認範囲。 |
| `observations` | source、query、timestamp、revision 付きの事実。 |
| `hypotheses` | confidence、supporting/disconfirming evidence。 |
| `unknowns` | 未取得・矛盾・権限不足・truncation。 |
| `proposal` | 最小変更、blast radius、precondition、postcondition。 |
| `validation` | test、plan、diff、policy 結果。 |
| `rollback` | trigger、手順、owner、expected recovery。 |
| `approvals` | proposal digest、approver、expiry、execution ID。 |

### 各 field の運用ルール

- **incident_id / task_id**: すべての artifact（evidence、proposal、approval、PR、deploy event）を横断して同一 ID で紐づける。correlation ID の一部として OTel/SIEM（11.1、11.2 章）にも記録する。
- **scope**: 調査・変更の対象を明示し、cross-tenant/cross-account の取り違え（T-11）を防ぐための確認表示にも用いる。
- **customer_impact**: 「確認済み」と「未確認」を明確に分離する。未確認範囲を確認済みであるかのように記載しない。
- **observations**: 各観測事実は必ず source（データ源）、query（発行したクエリ）、timestamp（取得時刻）、revision（対象の config/deploy revision）を伴う。source のない重大な結論は許容しない（Gate G-07 Evidence 欠落、13.3 章）。
- **hypotheses**: 各仮説に confidence（確信度）と、それを裏付ける evidence・反証する evidence の両方を記載する。証拠が不十分な場合は abstain（結論を出さない）を選択する（8.1 章 状態3「Hypothesis」）。
- **unknowns**: データが取得できなかった箇所、証拠同士の矛盾、権限不足で確認できなかった範囲、tool 出力の truncation を明示する。これらを省略・黙殺しない。
- **proposal**: 変更を提案する場合は最小の変更範囲、blast radius（影響範囲）、precondition（適用前提）、postcondition（適用後に満たすべき状態）を記載する。proposal はあくまで提案であり、適用（mutation）ではない（P-03 Proposal, not mutation）。
- **validation**: dry-run・terraform plan・kubectl diff・policy check など、決定論的検証の結果を記載する。validation が fail した場合は PR を作成しない（8.1 章 状態6「Dry-run」）。
- **rollback**: rollback の trigger 条件、具体的な手順、rollback の実施責任者（owner）、想定される復旧時間（expected recovery）を記載する。
- **approvals**: proposal digest（ハッシュ）、承認者、有効期限（expiry）、実行 ID を記録する。会話中の自然言語（「承認します」等）は承認として扱わない（SEC-12、7.4 章）。承認は署名済み one-time token としてのみ成立する（詳細は `mcp/schemas/approval-claim.schema.json` および `mcp/change-gateway/README.md`）。

## 3. Evidence Envelope（7.3 章）

Evidence Envelope は、read gateway（`mcp/ops-read/`）が返す個々の観測データの標準フォーマットである。標準出力契約の `observations` field は、複数の Evidence Envelope から構成される。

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

JSON Schema 定義は `mcp/schemas/evidence-envelope.schema.json` を参照。

### Envelope field の意味

| Field | 内容 |
| --- | --- |
| `request_id` | 個々の evidence 取得要求の一意 ID。 |
| `target` | 取得対象の environment、account、resource。cross-tenant 混同防止のための必須情報。 |
| `source` | データ取得元（例: cloud-logging、prometheus、cloudtrail）。 |
| `observed_at` | データを取得した時刻。 |
| `window` | 対象の時間範囲（start/end）。NFR-03 に基づき、gateway 側で上限を強制する。 |
| `query_hash` | 発行したクエリのハッシュ。再現性・監査のために記録する。 |
| `revision` | 対象の config・deploy revision。 |
| `result` | 取得結果の要約（redaction 済み）。raw な Secret・大量データを含めない。 |
| `truncated` | 上限超過等により結果が切り詰められたか。 |
| `redactions` | 適用された redaction の種別一覧（例: credential-pattern、PII）。 |
| `trust_level` | 当該データの信頼度・機密度区分（`policies/data-classification.md` の区分に対応）。 |

## 4. 出力契約と Evidence Envelope の関係

- 標準出力契約は「業務ワークフロー全体の最終成果物」の形であり、Evidence Envelope は「個々の証拠取得 tool call の結果」の形である。
- `observations` field の各要素は、対応する Evidence Envelope の `source` / `observed_at` / `query_hash`（query の代替）/ `revision` / `truncated` / `redactions` を引き継ぐ。
- `approvals` field は `mcp/schemas/approval-claim.schema.json` で定義する approval claim の構造（`proposal_id`, `proposal_digest`, `approved_by`, `expires_at` 等）と対応する。

## 5. 実装ガイドライン

- Skill・Agent の出力フォーマットは本契約に準拠させる（`managed/agents/*.md` 各定義を参照）。
- Stop hook（`managed/hooks/README.md`）で、evidence・validation・unknowns・rollback 記載の有無を確認する運用を行う。
- OTel/SIEM へは本契約の raw 内容ではなく、metadata（ID、decision、duration 等）を中心に送信する（NFR-08、11.1 章）。
