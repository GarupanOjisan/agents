# MCP 設計方針

出典: 設計文書 7章「MCP、CLI、認証・認可設計」。

## 1. Tool 設計原則（7.1 章）

MCP tool は、汎用 shell や任意 cloud-admin 権限の代替として設計しない。以下を原則とする。

- **verb と risk を明示する**: `query_logs`、`get_deployments`、`render_terraform_plan` のように、tool 名から操作の種類（read/get/render 等）とリスクの性質が読み取れるようにする。
- **JSON Schema で必須項目を強制する**: `environment`、`account`、`region`、`namespace`、`time window`、`limit` を必須化し、対象・範囲を曖昧にしない。
- **`additionalProperties: false`、`enum`、`maxItems`、`maximum`、`timeout` を設定する**: 未定義 field の混入や無制限な範囲指定を schema レベルで拒否する。
- **出力に `source`、`observed_at`、`revision`、`truncated`、`redactions`、`trust_level` を付与する**: すべての出力を Evidence Envelope（`policies/output-contract.md` 3章、`schemas/evidence-envelope.schema.json`）に準拠させ、追跡可能性を確保する。
- **read / proposal / write を tool metadata とサーバー側の双方で分離する**: 1つの tool が read と write の両方を兼ねることを避け、権限境界を tool 単位で明確にする。
- **任意 shell、任意 URL、任意 SQL、wildcard target を通常 tool として公開しない**: これらは SSRF・confused deputy・cross-tenant 混同などのリスクを持つため、typed かつ範囲限定の tool に置き換える。

## 2. 本ディレクトリの構成

| パス | 内容 |
| --- | --- |
| `ops-read/` | 7.2 章の read gateway（観測用 read-only MCP）の tool 一覧・server-side 制約・credential broker 方針。 |
| `change-gateway/` | 7.4 章の change gateway（proposal・PR・approval）の設計。 |
| `schemas/` | 7.3 章 Evidence envelope、7.4 章 approval claim、付録B の tool schema 例を JSON Schema (draft 2020-12) として実装したもの。 |

## 3. 重要な注意: ops-read・change-gateway の実装は本 repository 外

`ops-read/` と `change-gateway/` の各 README は、tool 一覧・server-side 制約・設計方針（何を・どう制約するか）を記述するものであり、**実際に稼働する MCP server の実装（コード）はこの repository のスコープに含まない**。

設計文書 16章「リスク・未決事項」の D-02「対象 observability 製品と read MCP の build/buy」は Phase 0 の時点で未決事項として明記されている。すなわち、どの observability/cloud 製品を対象とするか、read gateway を自前実装（build）するか商用/OSS ソリューション（buy）を採用するかは、本文書の対象範囲では確定していない。

- 本 repository が提供するのは、tool schema（`schemas/*.json`）、設計方針（本 README、`ops-read/README.md`、`change-gateway/README.md`）、および運用ポリシー（`policies/`）である。
- 実際の MCP server 実装、認可・redaction ロジック、credential broker の具体的な統合（D-03「credential broker を既存 PAM/WIF へ統合する方式」も Phase 1 設計 review で未決）は、D-02・D-03 の判断後に別途実装される。
- 本ディレクトリの内容を「実装済みの MCP server がある」ことの根拠として扱わないこと。

## 4. 関連ポリシー

- `policies/data-classification.md` — 各 tool が扱うデータの機密度区分。
- `policies/rule-of-two.md` — read gateway と change gateway を別 principal・別 session に分離する根拠。
- `policies/permission-matrix.md` — Role×Environment ごとの read/write 可否。
