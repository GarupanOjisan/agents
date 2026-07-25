# Kill Switch Runbook

出典: 設計文書 11.3「Kill switchと障害対応」、FR-10「停止」。

## 1. 目的

Plugin、MCP、credential を組織単位で速やかに停止・失効させ、異常な tool 利用や障害発生時に被害範囲を限定する（FR-10）。本 Runbook は、障害種別ごとの fail-safe 動作と、正常化後の復旧手順を定める。

## 2. 障害別 Fail-safe 動作表

| 障害 | Fail-safe 動作 | 復旧 |
| --- | --- | --- |
| Policy 取得失敗 | session 開始拒否、または read-only 最小 profile | managed config 正常化後に再開する。 |
| Sandbox 利用不可 | unsandboxed fallback を禁止する | container/VM へ切替える。 |
| MCP 部分障害 | 該当 source を unknown として継続、または abstain する | retry budget 消化後に人間へ escalate する。 |
| Credential broker 障害 | 外部 tool call を停止する | 既存の手動 Runbook を使用する（`runbooks/manual-fallback.md`）。 |
| 異常 tool use | MCP/Plugin を disable し、token を失効させ、session を停止する | IR（Incident Response）を開始し、scope 確認と artifact 再発行を行う。 |
| Claude service 障害 | AI なしの既存 on-call 運用に切り替える | 復旧後に session を新規開始する（既存 session の再開・引き継ぎは行わない）。 |

## 3. 原則

- **Fail closed が既定**: いずれの障害においても、危険側（unsandboxed 実行、無制限 tool 利用、write 権限の暗黙付与など）へフォールバックしない（SEC-03 Fail closed）。
- **停止は組織単位で即時実行可能であること**: Plugin、MCP server、credential のいずれも、個別 session の終了を待たずに組織全体で無効化できる経路を用意する（FR-10）。
- **手動運用への切替を前提とする**: Claude/MCP が使えない状態でも、既存 Runbook・既存 on-call 体制で業務を継続できることを常に維持する（NFR-02、`runbooks/manual-fallback.md`）。

## 4. 停止手順（組織単位）

### 4.1 Plugin の停止

1. Managed Settings の `strictKnownMarketplaces` / `strictPluginOnlyCustomization` から対象 Plugin を除外、または marketplace 全体を空リスト化する。
2. 該当 Plugin を利用する全 session への配布を止めるため、Managed Settings の再配布（署名済み release）を行う。
3. 停止が反映されたことを、対象 session の ConfigChange 監査ログ（11.1 章）で確認する。

### 4.2 MCP server の停止

1. Credential broker（`mcp/ops-read/README.md` 参照）側で、対象 MCP server principal に対する短命 credential の新規発行を停止する。
2. Managed Settings の `allowManagedMcpServersOnly` 配下から対象 MCP server を除外する。
3. gateway 側（server-side）でも、対象 server/principal からのリクエストを deny by default に切り替える（server-side enforcement を hook 頼みにしない、`managed/hooks/README.md` 参照）。

### 4.3 Credential の失効

1. OIDC/WIF/PAM 発行元で、対象 principal・session・tool・target に紐づく短命 credential および長期鍵をただちに失効させる（SEC-02、7.5 章）。
2. 失効後、新規 credential 発行要求が正しく拒否されることを確認する。
3. 失効イベントを correlation ID（11.2 章）とともに監査ログへ記録する。

### 4.4 Session の停止

1. 異常挙動が検知された session を強制終了する。
2. 当該 session が生成した artifact（proposal、evidence、PR 下書き等）を隔離し、再利用前に人間によるレビューを必須とする。
3. 影響範囲（scope）を確認し、必要な artifact のみ再発行する。

## 5. 判断責任

- 停止の実行判断は、Security Owner または Incident Commander が行う（RACI: 設計文書 15.2「Managed policy」「Incident diagnosis」を参照）。
- 停止実行後は、`runbooks/periodic-operations.md` の「セキュリティ事故時」節に定める事後対応（全 MCP 停止、credential 失効、OTel/cloud audit 保全、affected version 特定）に移行する。

## 6. 演習

- 受入基準（設計文書 15.1）は「Plugin/MCP 停止、credential 失効、manual fallback の演習が完了していること」を求めている。四半期ごと、または `runbooks/periodic-operations.md` に定める頻度で、本 Runbook の停止手順を実際に発火させる演習を行い、復旧までの所要時間と手順の有効性を検証する。
