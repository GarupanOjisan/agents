# Managed Settings

出典: 設計文書 6.1「Managed Settings」、付録A「設定例」。

## 1. これは何か

`managed-settings.example.json` は、設計文書 付録A に記載された「高リスク profile の Managed Settings 骨格」をそのまま採用した設定例である。組織 policy を repository 内設定より高い scope で強制するための、高リスク環境（production 相当）向けの骨格を示す。

- `permissions.defaultMode: "plan"` — 既定で計画提示モード（自動実行しない）。
- `permissions.disableBypassPermissionsMode` / `disableAutoMode: "disable"` — bypass permission モード・auto モードを無効化側に固定する。
- `sandbox.failIfUnavailable: true`, `allowUnsandboxedCommands: false` — sandbox が利用できない場合は fail closed とし、危険側へフォールバックしない（SEC-03）。
- `allowManagedPermissionRulesOnly` / `allowManagedHooksOnly` / `allowManagedMcpServersOnly: true` — permission rule、hooks、MCP server を managed 配布のものだけに限定する。
- `strictPluginOnlyCustomization` — skills / agents / hooks / mcpServers のカスタマイズを Plugin 経由の管理された手段のみに限定する。

## 2. 重要な注意（必読）

### (a) Managed Settings は本 repository の install.sh では強制されない

Managed Settings は、MDM（モバイルデバイス管理）等の **OS 管理パス**（例: macOS の管理対象 profile、Windows のレジストリ/policy 配布、Linux の管理対象設定ファイルパス）を通じて配布して初めて、ユーザー側で上書きできない強制力を持つ。本 repository の `install.sh` はローカルの `.claude/settings.json` や user-level 設定を書き込むものであり、**Managed Settings としての強制力を持たない**。

高リスク環境（production 診断を含む Phase 3 以降、設計文書 14章）でこの設定を実効化するには、組織の MDM/端末管理基盤・OS 管理者権限を通じた配布が別途必要である。本 repository は設定内容の「意図を示す例」を提供するに留まり、配布の実装は対象外である。

### (b) キー名・schema は対象 minimum version で必ず検証すること

設計文書冒頭の記載の通り、「製品仕様・設定項目が変化し得る前提で、model ID、Plugin、Skill、MCP schema、Claude Code の minimum version を固定して運用する」ことが前提となっている。上記 JSON のキー名（`allowManagedPermissionRulesOnly` 等）は Claude Code の製品更新によって変更・追加・削除される可能性がある。

**本ファイルを実運用に投入する前に、必ず以下を行うこと。**

1. 導入対象の Claude Code minimum version を確定する。
2. その version の公式 Managed Settings schema（Claude Code Settings ドキュメント、[R3][R4]）と本ファイルの内容を突き合わせ、キー名・型・許容値を検証する。
3. CI 上で schema validation を自動化する（設計文書 12.1 章「Release artifact」の Managed settings 行: 「policy semver + schema」「lint、deny tests、minimum client test」）。
4. version 更新時は差分を re-check し、deny test（意図した拒否が機能するか）を再実行する。

このファイルはあくまで**設計意図を示す例**（設計文書 付録A 冒頭の断り書き）であり、それ自体を無検証で本番配布してはならない。

### (c) 変更は code owner レビュー必須

Managed policy（本ディレクトリの設定内容）の変更は、以下を必須とする（6.1 章）。

- code owner レビュー（`CODEOWNERS` 等による強制を推奨）。
- 署名済み release としての配布（12.1 章「Release artifact」の gate: lint、deny tests、minimum client test）。
- 変更履歴・承認記録を監査可能な形で残す（RACI: 設計文書 15.2 「Managed policy」— Responsible: Platform Security, Accountable: Security Owner）。

ConfigChange hook（`managed/hooks/README.md` 参照）と組み合わせ、session 中に managed policy から逸脱する permission mode・MCP・Plugin 変更が発生していないかを監査・拒否する運用とする。

## 3. 関連ファイル

- `managed/agents/` — agent 定義（本設定と併せて配布する `.claude/agents/*.md`）。
- `managed/hooks/` — Hooks 方針とサンプル実装。
- `policies/permission-matrix.md` — Role×Environment 権限マトリクス。
