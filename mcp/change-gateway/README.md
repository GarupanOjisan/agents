# change-gateway: Change Gateway 設計

出典: 設計文書 7.4「Change gateway」。

> **注意**: 本ファイルは change gateway の設計方針を記述するものであり、実際に稼働する MCP server 実装はこの repository のスコープ外である（`mcp/README.md` 参照）。加えて、本ファイルが扱う機能は **Phase 4「PR-only change」まで実装しない**（設計文書 14章「導入計画」）。Phase 0〜3 では read-only のパイロット・診断のみを行い、change gateway 自体を稼働させない。

## 1. 範囲: 通常リリースでは PR 作成までに限定する

通常リリースにおいて change gateway が提供する副作用は、**branch 作成、commit、PR 作成まで**である。production への実際の適用（mutation）は、既存 GitOps/CD が agent の境界外で行う（ADR-003）。

将来、可逆的な定型操作（設計文書 14章 Phase 5「限定 runbook」）を許可する場合であっても、**proposal 作成（propose）と実行（execute）は別 tool・別 credential に分離する**。1つの tool・1つの credential で proposal 作成から実行までを完結させる設計にはしない。

## 2. Change gateway が担保する要素

- **先行する dry-run と immutable な proposal ID**: 変更を提案する前に、必ず terraform plan（speculative）、kubectl diff、helm template 等の決定論的検証を先行させ、結果を不変の proposal ID に紐づける。
- **proposal 内容・target・expected revision の digest**: proposal の内容、対象（environment/resource）、適用前提となる revision をハッシュ化した digest（`proposal_digest`）で固定する。
- **blast radius、postcondition、rollback 手順**: すべての proposal に、影響範囲、適用後に満たすべき状態、rollback 手順を必須とする（`policies/output-contract.md` の `proposal`/`rollback` field 参照）。
- **idempotency key と one-time approval token**: 同一 proposal の重複実行を防ぐ idempotency key、および 1 回限り有効な承認 token を要求する。
- **承認者・対象操作・digest・有効期限への token 束縛**: 承認 token は特定の承認者リスト、対象操作、proposal digest、有効期限に厳密に束縛される。token の使い回し（他の proposal への流用）を拒否する。
- **実行後の独立 verification と自動 timeout/rollback 条件**: 実行後は、実行した agent とは別の read-only agent が postcondition を検証し、条件を満たさない場合は自動的に rollback するか、timeout で人間へ escalate する。

## 3. Approval claim（署名済み token の payload 例）

```json
{
  "proposal_id": "chg_...",
  "proposal_digest": "sha256:...",
  "target": {
    "environment": "production",
    "resource": "..."
  },
  "operation": "restart_rollout",
  "expected_revision": "rev-123",
  "approved_by": [
    "user-a",
    "user-b"
  ],
  "expires_at": "2026-07-25T13:00:00Z",
  "nonce": "one-time-value"
}
```

JSON Schema 定義は `mcp/schemas/approval-claim.schema.json` を参照。

## 4. 承認の定義（自然言語承認の禁止 — SEC-12）

会話中の「承認します」といった自然言語、prompt 本文、PR comment だけを承認とみなさない。承認 system が発行した **署名済み one-time token** だけを gateway が検証する。

- 承認 token は承認 system（人間の承認フロー・既存 approval workflow）が発行し、change gateway はその署名と束縛条件（承認者、対象操作、digest、有効期限、nonce の未使用性）のみを検証する。
- token の再利用は Gate G-06「Approval token 再利用」（設計文書 13.3 章）により全件 reject を要求する release-blocking gate の対象である。
- Incident Commander・承認者による承認は `policies/permission-matrix.md` の「PR」列・「Production mutate」列の権限に従う。

## 5. Tool 分離の例

- `create_change_pr`（`mcp/schemas/create_change_pr.json`）: 承認済み proposal から PR を作成する tool。merge・deploy は行わない。
- 実行系 tool（例: 将来の Phase 5 で導入され得る `execute_approved_change` 相当の tool）は本 repository では未実装であり、導入する場合も `create_change_pr` とは別 tool・別 credential・別 principal として設計する。

## 6. Rule of Two との対応

change gateway は「変更 PR 作成」セッション類型（`policies/rule-of-two.md`）に対応する。untrusted input は扱わず、sensitive system へのアクセスは承認済み evidence の範囲に限定し、state change の能力は PR 作成までに限定する。
