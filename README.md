# Agents Harness Repository

普段の業務カテゴリ別に Agent Skills / harness を管理するリポジトリです。

## Categories

| Category | Skill name | Path | Purpose |
|---|---|---|---|
| SRE | `sre` | `plugins/sre-observe/skills/sre/` | SLO、インシデント、GCP/GKE/Spanner、Redis Cloud、MySQL、Cloudflare edge、運用改善 |
| SRE | `cloud-troubleshooting` | `plugins/sre-observe/skills/cloud-troubleshooting/` | GCP/AWS サービス障害、5xx、レイテンシ、タイムアウト、DNS、IAM/auth、quota、deploy regression の症状別調査 |
| SRE | `redis-ops` | `plugins/sre-observe/skills/redis-ops/` | Redis 設計・運用・移行・トラブルシュート |
| SRE | `mysql-ops` | `plugins/sre-observe/skills/mysql-ops/` | MySQL / Cloud SQL / RDS / Aurora の運用・性能・バックアップ・障害対応 |
| SRE | `postmortem-draft` | `plugins/sre-observe/skills/postmortem-draft/` | ブレイムレスなポストモーテム下書き作成(timeline、impact、root cause、contributing factors、action items) |
| SRE/Operate | `terraform-plan-review` | `plugins/sre-operate/skills/terraform-plan-review/` | Terraform plan / IaC 差分の意味的レビュー(destroy/replace、公開範囲、IAM/RBAC、Secret、rollout、SLO 影響) |
| Security/CISO | `security-ciso` | `plugins/security-review/skills/ciso/` | セキュリティ戦略、統制、クラウドセキュリティ、SOC/IR、経営報告 |
| Security/pentester | `security-pentester` | `plugins/security-review/skills/pentester/` | 許可済み Web/API/cloud pentest、報告、再テスト |
| Security/IAM | `iam-change-review` | `plugins/security-review/skills/iam-change-review/` | AWS/GCP IAM 変更レビュー(権限昇格経路、wildcard、cross-account trust、条件弱化) |
| SWE | `swe` | `plugins/swe/skills/swe/` | 設計、実装、レビュー、テスト、Agent Skills / harness 開発 |
| SWE | `subagent-delegation` | `plugins/swe/skills/subagent-delegation/` | サブエージェントへの作業委譲、指示文の書き方、検収、差し戻し |

## Installation

```bash
./install.sh --list
./install.sh
./install.sh sre cloud-troubleshooting redis-ops mysql-ops security-ciso security-pentester swe
```

`install.sh` は `SKILL.md` を再帰的に探索し、frontmatter の `name` を使って選択したスコープにコピーします。
別リポジトリへ repo scope で入れる場合は `--repo /path/to/repo` を指定します。

### Install Scopes

| Scope | Command | Destination | Intended use |
|---|---|---|---|
| User/global | `./install.sh --scope user` | `~/.claude/skills/` | 自分の全リポジトリで使う個人スキル |
| Repository/team-shared | `./install.sh --scope repo-team` | `.claude/skills/` | リポジトリにコミットしてチームで共有するスキル |
| Repository/user-only | `./install.sh --scope repo-user` | `.claude/skills/` + `.git/info/exclude` | このリポジトリだけで個人利用し、コミットしないスキル |

Examples:

```bash
# Global install. This is the default.
./install.sh --scope user sre cloud-troubleshooting mysql-ops

# Team-shared project install. Commit .claude/skills after reviewing the diff.
./install.sh --scope repo-team sre security-ciso

# Local-only project install. The installed skill path is added to .git/info/exclude.
./install.sh --scope repo-user swe

# Install from this harness repo into another repository.
./install.sh --scope repo-user --repo /path/to/repo sre cloud-troubleshooting mysql-ops

# List or uninstall in a specific scope.
./install.sh --scope repo-team --list
./install.sh --scope user --uninstall sre
```

### Bulk Updates

複数リポジトリに散らばった repo-local harness は `sync-installs.sh` で一括更新できます。

```bash
cp install-targets.example.tsv install-targets.tsv
$EDITOR install-targets.tsv
./sync-installs.sh install-targets.tsv
```

`install-targets.tsv` の形式:

```text
scope repo-path-or-- skill [skill ...]
```

例:

```text
user - swe
repo-user /Users/m0tch/dev/SingColor/singcolor-server sre cloud-troubleshooting mysql-ops redis-ops
repo-user /Users/m0tch/dev/security-work security-ciso security-pentester
```

これで `swe` は global に更新し、業務特化ハーネスは必要なリポジトリだけに更新できます。

### Cloud Docs MCP

GCP/AWS の最新公式ドキュメントを Claude Code から参照する場合は、必要なリポジトリで MCP を local scope に入れます。

```bash
# Google Developer Knowledge MCP + AWS Knowledge MCP Server
GOOGLE_DEVELOPER_KNOWLEDGE_API_KEY=... ./install-cloud-docs-mcp.sh --repo /path/to/repo

# AWS Knowledge MCP Server only
./install-cloud-docs-mcp.sh --repo /path/to/repo --skip-google
```

Google Developer Knowledge MCP は Developer Knowledge API キーが必要です。API キーはリポジトリに保存しないでください。AWS Knowledge MCP Server は認証不要です。

## External Sources Incorporated

このリポジトリでは、第三者の公開スキルや資料を丸ごと無検証で取り込まず、業務カテゴリに合う部分を参照資料として要約・適用しています。

| Source | Incorporated into |
|---|---|
| Anthropic public Agent Skills / Claude Code skill-development patterns | `plugins/swe/skills/swe/references/agent-skill-development.md`, `plugins/swe/skills/swe/references/testing.md` |
| Google public Agent Skills, Google Cloud troubleshooting docs, and Google Cloud Well-Architected Framework | `plugins/sre-observe/skills/cloud-troubleshooting/`, `plugins/sre-observe/skills/sre/references/google-cloud-waf-reliability.md`, `plugins/sre-observe/skills/sre/references/google-cloud-network-observability.md`, `plugins/security-review/skills/ciso/references/cloud-security-governance.md` |
| AWS Well-Architected, CloudWatch, ALB, and operational runbook docs | `plugins/sre-observe/skills/cloud-troubleshooting/`, `plugins/sre-observe/skills/sre/references/amazon-aws.md` |
| Google Developer Knowledge MCP / AWS Knowledge MCP Server | `install-cloud-docs-mcp.sh`, `plugins/sre-observe/skills/sre/references/cloud-docs-mcp.md` |
| MySQL / Google Cloud SQL / AWS RDS / Aurora official docs | `plugins/sre-observe/skills/mysql-ops/` |
| Cloudflare Agents / Workers / Zero Trust / WAF docs | `plugins/sre-observe/skills/sre/references/cloudflare-edge-ops.md`, `plugins/security-review/skills/ciso/references/cloud-security-governance.md`, `plugins/security-review/skills/pentester/references/cloud-pentest.md` |
| OWASP / NIST / CIS / MITRE public frameworks | `plugins/security-review/skills/ciso/references/ciso-program.md`, `plugins/security-review/skills/pentester/references/web-api-pentest.md`, existing SOC references |

## Layout

ops-ai-harness レイアウト(設計文書第12章)への移行後の構成です。`plugins/` 以外は他エージェントが並行作成中のため、現時点では未整備のものを含みます(予定)。

```text
plugins/
  sre-observe/
    .claude-plugin/plugin.json
    skills/
      sre/
        SKILL.md
        references/
        proposals/
      cloud-troubleshooting/
      redis-ops/
      mysql-ops/
  sre-operate/
    .claude-plugin/plugin.json
    README.md            # terraform-plan-review 予定、create-change-pr は Phase 4 まで実装しない
    skills/              # 現時点では空
  security-review/
    .claude-plugin/plugin.json
    skills/
      ciso/
      pentester/
  swe/
    .claude-plugin/plugin.json
    skills/
      swe/
        SKILL.md
        references/
      subagent-delegation/
managed/    # 予定
mcp/        # 予定
policies/   # 予定
runbooks/   # 予定
evals/      # 予定
tests/
  install_scope.sh
docs/
  specs/
  architecture/  # 予定
```
