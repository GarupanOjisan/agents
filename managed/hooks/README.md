# Hooks 方針

出典: 設計文書 6.4「Hooks」、9章「セキュリティ設計と脅威モデル」。

## 1. Hook 種別と用途

| Hook | 用途 | 実装原則 |
| --- | --- | --- |
| PreToolUse | 危険 command、Secrets read、production mutate を deny/ask | 決定論的 command hook を優先する。 |
| PostToolUse | tool metadata、artifact、policy decision を audit | tool 本文の常時保存は禁止する。 |
| ConfigChange | permission、MCP、Plugin、settings 変更を監視 | managed policy 逸脱を拒否する。 |
| Stop | evidence、validation、unknowns、rollback 記載を確認 | 判断を伴う場合は補助層として使用する（最終境界にしない）。 |

## 2. 重要な原則（必読）

### Hook の allow は managed deny/ask を解除できない

Hooks は **追加の**制御層である。Hook が「allow」を返しても、Managed Settings（`managed/settings/`）で設定された deny/ask ルールを上書き・解除することはできない。Hook を使って managed policy より緩い判断を行おうとする設計は成立しない。Hook は「managed policy が許可した範囲の中で、さらに絞り込む」ためにのみ使う。

### regex による command deny だけを最終境界にしない

`pretooluse-guard.sh` のような決定論的 pattern match は、明白な危険操作を早期に落とすための**有用な第一層**だが、以下の理由から単独では不十分である。

- コマンド文字列は難読化・別名・wrapper script・環境変数展開などで regex を回避され得る。
- Hook はローカルの Claude Code プロセス内で動作するため、Bash sandbox 外の経路（MCP tool 呼び出し、Plugin 内部処理等）まではカバーしない。
- そもそも Hooks 自体が Managed Settings 配下で `allowManagedHooksOnly` 等により保護されていない環境では、Hook 設定自体が改変され得る。

したがって、実際の **cloud IAM、Kubernetes RBAC、MCP gateway 側の server-side allowlist**（`mcp/ops-read/`, `mcp/change-gateway/`）で同じ制約を独立に重ねて強制する。Hook はあくまで defense-in-depth の一層であり、単一の最終境界として設計・運用してはならない（SEC-06 Server-side enforcement、T-03 Tool misuse、T-12 Policy bypass）。

### PreToolUse は deny/ask、PostToolUse は audit、Stop は補助層

- **PreToolUse**: 危険 command（`kubectl delete`、`terraform apply` 等）、Secrets/credential path の読み取り（`~/.aws`, `~/.ssh`, `.env` 等）、production mutate 相当の操作を deny または ask とする。決定論的な command hook（本ディレクトリの `pretooluse-guard.sh` 等）を優先し、LLM 自身の判断に依存する ask よりも先に評価する。
- **PostToolUse**: 実行された tool の metadata（tool 名、判定結果、target class、duration、correlation ID 等）を監査ログへ記録する。tool 呼び出しの本文（raw な command 全文や raw な結果）を常時保存することは禁止する（NFR-08、11.1 章の Data minimization、SEC-09）。
- **ConfigChange**: session 中に permission mode、MCP server 一覧、Plugin 構成、settings が変更された場合に検知し、managed policy から逸脱する変更（例: `allowManagedMcpServersOnly` が有効な環境で未承認の MCP server を追加しようとする操作）を拒否する。
- **Stop**: session 終了時に、evidence・validation・unknowns・rollback が出力契約（`policies/output-contract.md`）に沿って記載されているかを確認する。ただし、この確認は「判断を伴う補助層」であり、これのみを承認や安全性の最終保証として扱わない。

## 3. 本ディレクトリの構成

- `pretooluse-guard.sh` — 決定論的 PreToolUse hook のサンプル実装（bash + jq、shellcheck 済み）。
- `hooks.example.json` — 上記スクリプトを PreToolUse に登録する settings 断片例。

## 4. 実装・配布上の注意

- 本ディレクトリのスクリプト・設定断片は Managed Settings 経由で配布することを想定する。ローカルの `.claude/settings.json` に置くだけでは、`allowManagedHooksOnly` が有効な環境以外では容易に迂回され得る。
- Hook のキー名・payload の JSON 構造（`tool_name`, `tool_input.*` 等）は Claude Code の製品更新で変わり得るため、対象 minimum version の公式ドキュメントと突き合わせて検証すること（`managed/settings/README.md` の注意 (b) と同様の理由）。
- Hook script は fail-closed を原則とする。依存コマンド（`jq` 等）が存在しない、または入力が不正な JSON である場合は allow ではなく deny すること（SEC-03、`pretooluse-guard.sh` の実装を参照）。
- 変更は code owner レビューを必須とする（`managed/settings/README.md` (c) と同様）。
