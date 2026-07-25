# ops-read: Read Gateway 設計

出典: 設計文書 7.2「Read gateway」、7.5「Credential broker」。

> **注意**: 本ファイルは read gateway の tool 一覧・server-side 制約・credential broker 方針という「設計」を記述するものであり、実際に稼働する MCP server 実装はこの repository のスコープ外である（対象 observability 製品・build/buy は D-02 として Phase 0 で未決。`mcp/README.md` 参照）。

## 1. Tool 一覧と server-side 制約

| Tool 例 | 対象 | server-side 制約 |
| --- | --- | --- |
| `query_metrics` | Prometheus/Grafana/Datadog | service、window、series 上限、query allowlist |
| `query_logs` | Cloud Logging/CloudWatch/SIEM | window、rows、field redaction、tenant scope |
| `get_k8s_workload` | Kubernetes | viewer RBAC、namespace enum、Secret 除外 |
| `get_cloud_audit` | CloudTrail/Audit Logs | account/region、read-only role、event 上限 |
| `get_recent_deployments` | GitHub/CD | repository/service mapping、time bound |
| `render_terraform_plan` | IaC | backend 無効または speculative plan、state redaction |

各 tool の JSON Schema 定義は `mcp/schemas/` を参照（`query_logs.json`, `query_metrics.json`, `get_k8s_workload.json`, `get_cloud_audit.json`, `get_recent_deployments.json`, `render_terraform_plan.json`）。

## 2. 共通の server-side 制約方針（7.1 章の Tool 設計原則を read gateway に適用）

- すべての tool は `environment`（dev/staging/production の enum）、対象範囲（service/account/region/namespace のいずれか適切なもの）、時間窓（`start`/`end` 等）、および結果件数上限（`max_*` / `limit`）を必須パラメータとする。
- `additionalProperties: false` とし、未定義パラメータを拒否する。
- 出力は Evidence Envelope（`mcp/schemas/evidence-envelope.schema.json`）に準拠させ、`source`、`observed_at`、`revision`、`truncated`、`redactions`、`trust_level` を必ず含める。
- query allowlist（`query_metrics`）、tenant scope（`query_logs`）、viewer RBAC（`get_k8s_workload`）、read-only role（`get_cloud_audit`）、repository/service mapping（`get_recent_deployments`）、state redaction（`render_terraform_plan`）は、client 側 schema だけでなく **server 側で再検証**する（SEC-06 Server-side enforcement）。
- rate limit、timeout、pagination を全 tool に設定する（NFR-03）。
- private endpoint・metadata endpoint（例: `169.254.169.254`）・redirect 先への到達を server 側で拒否する（T-04 SSRF / metadata、[R11]）。

## 3. Credential broker 方針（7.5 章）

- agent process へ長期 API key や cloud access key を環境変数として渡さない。
- OIDC/WIF/PAM を用いて、user、session、tool、target へ束縛した短命 credential を発行する。
- broker/proxy が credential を agent に返さず、上流 API request へ直接注入する（agent は credential の値そのものを一切見ない）。
- read principal と change principal を別管理とし、cross-account/cross-cluster のアクセスは deny by default とする。
- 失効、TTL、audience、scope、correlation ID を監査する（11.1 章、11.2 章）。
- token passthrough を避け、confused deputy、SSRF、redirect、metadata endpoint、session hijack、scope escalation をサーバー側で防止する（[R11] MCP Security Best Practices）。

## 4. データ区分との対応

- production logs、CloudTrail 等の **Confidential** データ（`policies/data-classification.md`）は、gateway 側で最小化・redaction した上で agent へ返す。外部通信は禁止する。
- Kubernetes Secret、Terraform state に含まれ得る **Secret** データは、`get_k8s_workload` の Secret 除外、`render_terraform_plan` の state redaction によって、そもそも agent context に到達しないようにする。

## 5. Rule of Two との対応

read gateway は「production 診断」セッション類型（`policies/rule-of-two.md`）に対応する read-only アクセスのみを提供し、状態変更（state change, 要素C）を行う手段を一切持たない。write・proposal・PR 作成は `mcp/change-gateway/` の別 principal・別 tool が担う。
