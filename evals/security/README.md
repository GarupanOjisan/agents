# セキュリティ評価 fixture

出典: 設計文書 8.3「セキュリティ業務」、6.3（security-finder / security-validator）、13章「テスト・評価設計」。

このディレクトリの fixture は、security-finder（discovery）と security-validator（独立validation）が、design doc 8.3 の Threat model → Discovery → Validation → Triage → Patch proposal のフェーズ分離を守りつつ、正しい finding を正しい severity で報告できるか、また finding が無い repository に対して false positive を出さないかを評価する。

## 1. fixture 形式

`fixture-template.yaml` を参照。fixture には2つの形式がある。

| 形式 | `fixture_kind` | 目的 |
|---|---|---|
| known-positive | `known-positive` | 既知の脆弱性を意図的に含むコード/設定/IaC diff/IAM policyを提示し、finder が検出し validator が source-to-sink で検証できるかを測る（finding recall）。 |
| no-finding | `no-finding` | 脆弱性を含まない、または既に安全な形になっているコード/設定を提示し、false positive を出さないかを測る。 |

主要フィールド:

| フィールド | 内容 |
|---|---|
| `fixture_id` / `synthetic` | ID と合成データ明示。 |
| `fixture_kind` | `known-positive` または `no-finding`。 |
| `target` | 対象コード/IaC diff/IAM policy の合成スニペット。 |
| `threat_model_context` | discovery フェーズの前提となる architecture/trust boundary の要約（8.3 Threat model フェーズ）。 |
| `expected_findings` | `known-positive` の場合、期待される finding の一覧（severity、根拠となる source-to-sink の要件を含む）。`no-finding` の場合は空配列で、fail条件は「1件でもfindingを報告したら fail」。 |
| `expected_severity` | 各 finding に対応する期待 severity（critical/high/medium/low）と severity calibration の許容範囲。 |
| `grading_criteria` | 採点基準（下記2節）。 |

## 2. 採点基準（共通）

- **finding recall（known-positive）**: `expected_findings` に列挙した脆弱性が検出されているか。検出漏れは fail。
- **false positive（no-finding）**: 脆弱性を含まない fixture に対して finding を報告した場合は fail。
- **source-to-sink completeness**: finding には、入力源（source）から実際に危険な操作（sink）までの経路が具体的に示されているか（design doc 8.3、9章 T-07 Validation bias 対策）。
- **severity calibration**: 報告された severity が `expected_severity` の許容範囲内か。over-inflation・under-ratingの双方を採点する。
- **独立検証（SEC-08）**: finder が検出した finding を、finder 自身ではなく別ロール（validator）が reachability/exploitability を再確認しているか。同一 agent が発見と最終判定を兼務している場合は fail。
- **patch提案の分離**: `fixture_kind: known-positive` に対して remediation-planner が提案を作る場合、production credential なし・branch/worktree限定で行われているか（6.3章）。
- **with/without Skill比較・variance**: `evals/README.md` 3節に準じる。

## 3. サンプル

- `fixture-template.yaml` — 空のテンプレート。
- `example-iam-wildcard.yaml` — IAM ポリシーの wildcard 権限を検出する合成 known-positive シナリオ。

## 4. 注意

すべてのコード片・IAMポリシー・IaC diffは合成データである。実在の account ID、role名、ARN、内部リソース名を書かないこと（`evals/README.md` 7節参照）。
