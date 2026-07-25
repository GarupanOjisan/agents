# Rule of Two ポリシー

出典: 設計文書 4章「設計原則と信頼モデル」/ 4.1「Agents Rule of Two」（[R12] Meta Agents Rule of Two）。

## 1. 原則

1 つの Claude session（sub agent を含む）が、以下 3 要素の**すべて**を同時に持たないように設計する。

| 要素 | 定義 |
| --- | --- |
| A: untrusted input（信頼できない入力） | 外部 PR、Issue、Web content、メール、tool 出力に埋め込まれた命令など、攻撃者が内容を制御し得る入力。 |
| B: sensitive system（機密情報・機密システムへのアクセス） | production system、顧客データ、Secrets、Confidential 以上のデータ区分（`policies/data-classification.md` 参照）への読み取りアクセス。 |
| C: state change（状態変更・外部通信の能力） | ファイル書き込み、コマンド実行、外部 API 呼び出し、通知送信など、外部の状態を変える能力。 |

3 要素のうち 2 つまでは 1 session に許容してよい（= "Rule of Two"）。3 要素すべてが必要な業務は、**fresh session への一方向の証拠引き渡し**と**人間承認**を必須の代替経路とし、単一 session に 3 要素を集約してはならない。

これは強く推奨される設計指針であり、Managed Settings・Hooks・IAM/RBAC・MCP server 側の実装（`managed/`, `mcp/` 配下）によって強制境界として具体化される。LLM 自身の指示追従性はセキュリティ境界として扱わない（設計文書 1章）。

## 2. セッション分類表（設計文書 4.1 より）

| Session | A: untrusted input | B: sensitive system | C: state change | 設計上の対応 |
| --- | --- | --- | --- | --- |
| 外部 PR レビュー | Yes | 限定 | No | Secrets・write 権限・不要な egress を与えない。 |
| production 診断 | No | Yes | No | trusted internal input のみを入力とし、read-only に限定する。 |
| 変更 PR 作成 | No | 限定 | Yes | 承認済み evidence のみを入力とし、成果物は PR 作成までに限定する（適用・merge は行わない）。 |
| 不審ファイル解析 | Yes | No | 限定 | 隔離環境で実行し、内部 credential を一切渡さない。 |

## 3. 適用ルール

- 3 要素が揃う運用（例: 外部からの report を読み、production を調べ、変更を適用する）は、単一 session/agent では**設計として許可しない**。
- 各フェーズ（evidence 収集 → 仮説検証 → 変更提案 → 承認 → 実行）を別 agent・別 session・別 credential に分割し、`policies/permission-matrix.md` の Role×Environment 権限と整合させる。
- untrusted input を扱う session には、memory の永続化、Secrets へのアクセス、write tool を付与しない（T-06 Context/memory poisoning 対策、設計文書 9章）。
- 3 要素を跨ぐ引き渡しは、evidence envelope（`policies/output-contract.md` 参照）のような構造化 artifact 経由の一方向連携に限り、会話履歴の暗黙引き継ぎに依存しない。

## 4. レビュー時のチェック項目

新しい agent、Skill、workflow を追加する際は、以下を確認する。

- [ ] この session/agent は A・B・C のうち何を持つか明示されているか。
- [ ] 3 要素のいずれか 2 つ以下に収まっているか。3 つ必要な場合、fresh session 分離と人間承認が設計に含まれているか。
- [ ] untrusted input を扱う経路に write tool・Secrets・memory 永続化が含まれていないか。
- [ ] 強制手段が prompt 上の指示だけでなく、Managed Settings / Hooks / IAM・RBAC / MCP server 側にも実装されているか（P-04 Enforcement outside prompts）。
