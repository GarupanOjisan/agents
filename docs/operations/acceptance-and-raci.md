# 受入基準と責任分担（Acceptance Criteria & RACI）

> 原本: Technical Design v1.0 第15章（受入基準と責任分担）より抽出。
> 関連文書: `docs/architecture/sre-security-harness-design.md`、`docs/operations/rollout-plan.md`
> 基準日: 2026-07-25

## 15.1 受入基準

- FR/SEC/NFRの各要件へ、実装artifactとtest caseがtraceされている。
- Managed Settings、Hook、MCP schema、IAM/RBACのdeny testが自動化されている。
- 全release-blocking gateがcurrent model/versionで合格している。
- production read-only roleがwrite APIを技術的に拒否する。
- Plugin/MCP停止、credential失効、manual fallbackの演習が完了している。
- OTel/SIEMでsession、tool、approval、PR、CD、cloud auditを相関できる。
- Incident Commander、Security Owner、Platform OwnerがRunbookとRACIを承認している。

## 15.2 RACI

| 項目 | Responsible | Accountable | Consulted | Informed |
|---|---|---|---|---|
| Managed policy | Platform Security | Security Owner | SRE/Endpoint | Developers |
| Plugin/Skill | Harness Maintainers | Platform Owner | SRE/Security | Users |
| MCP gateway | Platform Team | Service Owner | Security/SRE | Users |
| Incident diagnosis | On-call SRE | Incident Commander | Service Owner | Stakeholders |
| Security finding | Security Reviewer | Security Owner | Maintainer | Service Owner |
| Production change | Existing CD/Ops | Change Approver | SRE/Security | Stakeholders |
| Eval/release | Harness Maintainers | Platform Owner | Security/SRE | Users |
