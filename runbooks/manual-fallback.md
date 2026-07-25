# 手動フォールバック Runbook

出典: 設計文書 NFR-02「可用性: Claude/MCP 障害時も既存 Runbook と手動運用を継続できる」、11.3「Kill switch と障害対応」。

## 1. 目的

Claude（Claude Code CLI / Desktop Code / headless CI）または MCP gateway に障害が発生した場合でも、SRE・セキュリティ業務が既存の手動運用・既存 Runbook によって継続できることを保証する。本設計は AI を「補助役」として位置づけており（設計文書 2.4 非対象「AIによる Incident Commander、Security Owner、承認者の置換」）、AI が使えないことが業務停止の理由になってはならない。

## 2. 前提

- Claude/MCP が関与するすべての業務フロー（インシデント対応、変更レビュー、セキュリティレビュー等）には、Claude を使わない場合の代替手順（既存 Runbook、既存 dashboard、既存 CLI/kubectl/terraform 操作、既存 IAM コンソール等）が事前に存在し、維持されていること。
- 本設計は既存の Incident Command、GitHub PR フロー、policy-as-code、GitOps/CD を置き換えるものではなく、これらに「上乗せ」する補助層である（P-07 Existing control path）。既存の SAST、SCA、secret scan、IaC policy、監査ログ、Runbook の廃止は対象外である（設計文書 2.4）。

## 3. 障害検知時の切替判断

`runbooks/kill-switch.md` の障害別 Fail-safe 動作表に従い、以下のいずれかが発生した場合は手動運用への切替を検討する。

- Policy 取得失敗により session 開始が拒否される、または read-only 最小 profile に制限されている。
- MCP 部分障害により証拠取得が abstain 状態になっている。
- Credential broker 障害により外部 tool call が停止している。
- Claude service 障害そのもの（API 障害、Claude Code の重大な不具合等）。

## 4. 手動フォールバック手順

### 4.1 インシデント対応（8.1 章の代替）

1. Google SRE 型の Incident Command 体制（Incident Commander、Operations Lead、Communications Lead）を通常運用としてそのまま起動する（[R13]）。設計文書は AI をこの体制の補助役と位置づけているに過ぎず、AI 不在でも体制自体は完結する。
2. 証拠収集は、既存の dashboard（Grafana/Datadog 等）、既存 CLI（`kubectl`, `aws`, `gcloud` 等）、既存 log 基盤への直接アクセスに切り替える。
3. 仮説検証・意思決定は、on-call エンジニア・Incident Commander が既存の Runbook（`sre/` 配下、対象外だが既存の SRE Runbook を指す）に従って行う。
4. ポストモーテムの下書きも、Claude 不在の場合は既存テンプレートを用いて人間が作成する。

### 4.2 変更レビュー（8.2 章の代替）

1. Terraform plan・kubectl diff は、既存 CI/CD パイプライン上の決定論的チェック（`terraform validate`、policy check、`helm lint` 等）が Claude なしでも独立して機能する状態を維持する。
2. 意味的レビュー（blast radius、IAM 影響等）は、人間レビュアーが既存のレビュー観点チェックリストに基づき実施する。
3. 承認・マージは常に既存 GitOps/CD の human approval フローで完結しており、Claude の可用性に依存しない（ADR-003）。

### 4.3 セキュリティレビュー（8.3 章の代替）

1. Threat model・脆弱性トリアージは、既存の SAST/SCA/secret scan ツールと人間の Security Reviewer によって継続する。
2. Claude による discovery/validation が利用できない期間は、既存ツールの検出結果を優先度付けし、通常のセキュリティレビュープロセスへ回す。

## 5. 復旧後の対応

1. `runbooks/kill-switch.md` の「復旧」列に従い、障害要因（policy、sandbox、MCP、credential broker、Claude service）が正常化したことを確認する。
2. 手動運用期間中に発生したインシデント・変更・finding の記録を、正常化後に監査系列（OTel/SIEM、correlation ID）へ統合する。
3. 手動運用と AI 支援運用の間で見落とし・矛盾がなかったかをレビューし、必要であれば Runbook・policy を更新する（`runbooks/periodic-operations.md` 参照）。

## 6. 演習

- 受入基準（設計文書 15.1）の一部として、manual fallback の演習を定期的に実施し、Claude/MCP 不在でも SRE・セキュリティ業務が既存手順のみで回ることを確認する。
- 演習結果は RACI（設計文書 15.2）に基づき Platform Owner・Security Owner へ報告する。
