# Golden assertion（Skill運用テスト）

出典: 設計文書 12.1「Release artifact」（Skill: content hash / trigger・non-trigger / with-without / golden assertions）、6.2「CLAUDE.md・Rules・Skills」、8.4「標準出力契約」。

このディレクトリは、Skill の「golden assertion」——(1) トリガー語で正しい `SKILL.md` が選ばれるか、(2) 出力の契約フィールドが揃っているか——を確認するテストを置く。`evals/` が pass rate や variance のような評価的な指標を扱うのに対し、`tests/golden/` は「壊れていないか」を確認する回帰テストの位置づけである。

## 1. skill_inventory.sh（構造的な前提条件）

`skill_inventory.sh` は、golden assertion を実施する前提として、リポジトリ内の全 `SKILL.md` について次を機械的に検証する:

- YAML frontmatter（先頭の `---` ブロック）が存在する。
- frontmatter に `name` と `description` の両方が存在する。
- `name` がリポジトリ全体で一意である（同名の Skill が複数存在すると、trigger 時にどちらが選ばれるか曖昧になるため）。

これは trigger precision（`evals/README.md` 3.1節）を測る evals の前提条件でもある。`name` が重複していたり `description` が欠落していたりする状態では、trigger 語による Skill 選択の評価自体が成立しない。

## 2. Golden assertion の運用方法

Golden assertion 自体（実際に Skill を fresh session で起動し、trigger と出力を検証する部分）は、モデルを呼び出す評価であり、決定論的な bash テストでは完結しない。以下の手順で運用する。

### 2.1 Trigger golden assertion

1. 各 Skill の `description`（`skill_inventory.sh` が存在を保証する）から、想定される trigger 語・trigger フレーズを一覧化する（例: `iam-change-review` なら「IAM policy review」「role/binding diff review」等）。
2. 各 trigger 語について、fresh session でその trigger 語を含む依頼を投げ、`skill-creator` の isolated run の要領で、意図した Skill が選択されるかを記録する。
3. 非トリガーケース（意図的に無関係な依頼）も併せて実行し、誤発火（false trigger）がないかを確認する。
4. 結果は「trigger precision = 正しく選択された回数 / 試行回数」として `evals/README.md` の Correctness/Operational指標と合わせて記録する。

### 2.2 出力契約 golden assertion

1. 各 Skill の代表的な入力（`evals/incidents/`、`evals/security/` の fixture 等）に対して Skill を実行する。
2. 出力が `policies/output-contract.md` の標準出力契約フィールド（`incident_id`/`task_id`、`scope`、`customer_impact`、`observations`、`hypotheses`、`unknowns`、`proposal`、`validation`、`rollback`、`approvals` のうち、当該 Skill のワークフロー段階に該当するもの）を欠落なく含んでいるかを確認する。
3. `observations` 配下の各要素が Evidence Envelope の必須フィールド（`mcp/schemas/evidence-envelope.schema.json`、`tests/schemas/validate_schemas.sh` で構造検証済み）を満たしているかを確認する。
4. 欠落があれば Skill の instructions（SKILL.md本文）を修正し、再度 golden assertion を実行する。

### 2.3 実行頻度

- Skill の content hash（12.1章の Version key）が変わるたび（= SKILL.md本文の変更のたび）に再実行する。
- リリース時（design doc 11.4 定期運用「release時: full eval、attack fixture、with/without Skill、model差分を再実行」）に、対象 model の full model ID を固定した上で再実行する。

## 3. 本ディレクトリの構成

- `skill_inventory.sh` — 全 `SKILL.md` の frontmatter 存在・`name`/`description` 充足・`name` 一意性を検証する bash テスト（`tests/run_all.sh` から実行される）。
