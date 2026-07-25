# 導入計画（Rollout Plan）

> 原本: Technical Design v1.0 第14章（導入計画）より抽出。
> 関連文書: `docs/architecture/sre-security-harness-design.md`、`docs/architecture/implementation-status.md`
> 基準日: 2026-07-25

## Phase 0〜5

| Phase | 名称 | 許可範囲 | 進級条件 |
|---|---|---|---|
| Phase 0 | 設計・offline | threat model、policy、mock MCP、historical incident | 全release-blocking gate合格 |
| Phase 1 | Shadow read-only | 過去/進行中incidentを人間と並行分析 | evidence品質、no impact、運用承認 |
| Phase 2 | Staging | K8s/Terraform診断、plan、security review | staging成功、error/cost基準内 |
| Phase 3 | Production read-only | 限定service/accountの診断 | 権限棚卸し、audit、IC承認 |
| Phase 4 | PR-only change | IaC patch、test、PR作成 | writer/reviewer分離、CI gate |
| Phase 5 | 限定runbook | 必要時のみ可逆的定型操作 | 二者承認、JIT、rollback、再評価 |

## 恒久的に設けない段階

以下は導入計画のいかなるPhaseにおいても設けない。

- 一般shell、cluster-admin、IAM administratorを常時持つ無監督agent。
- AIだけによるproduction deploy/merge。
- 外部向けstatus自動送信。

## 14.1 初期ユースケース

Phase 1〜2で価値検証の起点とする初期ユースケースは以下の5つである。

- **incident-triage**: Kubernetes/ECS/Auroraを含むread-only証拠収集と仮説整理。
- **terraform-plan-review**: replace/destroy、IAM、network、data loss、rollbackの確認。
- **iam-change-review**: privilege escalation、wildcard、cross-account、trust policyの確認。
- **threat-model / vuln-triage**: threat model起点の候補探索と独立validation。
- **postmortem-draft**: timeline、impact、root cause、contributing factors、action itemの下書き。
