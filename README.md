# skills

[![skills.sh](https://img.shields.io/badge/skills.sh-uwenayoallain%2Fskills-black)](https://skills.sh/uwenayoallain/skills)
[![test](https://github.com/uwenayoallain/skills/actions/workflows/test.yml/badge.svg)](https://github.com/uwenayoallain/skills/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Agent skills that turn engineering habits into rules. Works with Claude Code,
Codex, Cursor, Gemini CLI, Antigravity, OpenCode, GitHub Copilot, Windsurf,
Cline, and any [Agent Skills](https://agentskills.io) client.

| Skill | Summary |
| --- | --- |
| [slowness-check](#slowness-check) | Flags slow commands, endpoints, queries, builds, and tests with measured time, likely cause, and a concrete fix |

## Install

**Skill only** (any agent):

```bash
npx skills add uwenayoallain/skills -g
```

**Skill + always-on global rule** (opt-in, attaches to installed agents):

```bash
curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash
```

**Claude Code plugin** (skill + session rule + command timing hooks):

```text
/plugin marketplace add uwenayoallain/skills
/plugin install slowness-check@uwenayoallain
```

| Method | Skill | Always-on rule | Measured timing |
| --- | :-: | :-: | :-: |
| `npx skills add` | yes | optional | - |
| `install.sh` | yes | yes | - |
| Claude Code plugin | yes | yes | yes |

## slowness-check

Stops agents from silently waiting through slow runs. Reports slow paths in three lines:

> **Slow path:** `pnpm test` took 94s for 212 tests.
> **Likely cause:** each test file boots the app and seeds a fresh database (~1.4s/file).
> **Fix:** boot once per worker in global setup and wrap tests in a transaction (<20s).

Covers thresholds, when to stay quiet, real measurements, common fixes, and subagents. See [SKILL.md](skills/slowness-check/SKILL.md).

### Always-on rule

The skill is guidance-only and never edits agent config. To apply the rule in every session, run the opt-in script in [always-on/slowness-check](always-on/slowness-check) (plain bash, marker-managed, symlink-safe, offline):

```bash
# Attach without reinstalling skills (passes --dry-run, --check, --remove, --list, --agent, --file)
curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash -s -- --no-skills

# Or run attach.sh directly from a clone
bash always-on/slowness-check/attach.sh                    # attach or update all detected agents
bash always-on/slowness-check/attach.sh --check            # verify status (exits 1 if missing/stale)
bash always-on/slowness-check/attach.sh --dry-run          # preview without writing
bash always-on/slowness-check/attach.sh --agent claude,codex
bash always-on/slowness-check/attach.sh --file ~/RULES.md  # any markdown instruction file
bash always-on/slowness-check/attach.sh --remove           # remove cleanly
```

<details>
<summary>Supported agents (17) and instruction files</summary>

| Agent | `--agent` | Global instruction file |
| --- | --- | --- |
| Claude Code | `claude` | `~/.claude/CLAUDE.md` |
| Codex | `codex` | `~/.codex/AGENTS.md` |
| Gemini CLI | `gemini` | `~/.gemini/GEMINI.md` |
| Antigravity | `antigravity` | `~/.gemini/GEMINI.md` |
| OpenCode | `opencode` | `~/.config/opencode/AGENTS.md` |
| GitHub Copilot CLI | `copilot` | `~/.copilot/copilot-instructions.md` |
| Amp | `amp` | `~/.config/amp/AGENTS.md` |
| Windsurf | `windsurf` | `~/.codeium/windsurf/memories/global_rules.md` |
| Cline | `cline` | `~/Documents/Cline/Rules/slowness-check.md` (or `~/.cline/rules/slowness-check.md`) |
| Roo Code | `roo` | `~/.roo/rules/slowness-check.md` |
| Kilo Code | `kilo` | `~/.config/kilo/AGENTS.md` |
| Kiro | `kiro` | `~/.kiro/steering/slowness-check.md` |
| Factory Droid | `droid` | `~/.factory/AGENTS.md` |
| Goose | `goose` | `~/.config/goose/.goosehints` |
| Pi | `pi` | `~/.pi/agent/AGENTS.md` |
| OpenClaw | `openclaw` | `~/.openclaw/workspace/AGENTS.md` |
| Qwen Code | `qwen` | `~/.qwen/QWEN.md` |

Respects `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_CLI_HOME`, `OPENCODE_CONFIG_DIR`, `COPILOT_HOME`, `PI_CODING_AGENT_DIR`, `KIRO_HOME`, and `XDG_CONFIG_HOME`.

**Cursor:** paste [rule.md](always-on/slowness-check/rule.md) into **Settings > Rules** (User Rules).

</details>

### Claude Code hooks

- **SessionStart:** loads the rule unless already in `~/.claude/CLAUDE.md`.
- **PostToolUse / PostToolUseFailure:** passes measured duration for shell commands `>= 10s` (`SLOWNESS_CHECK_THRESHOLD_MS` overrides; fast calls exit in ~6ms).

### Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash -s -- --remove
npx skills remove slowness-check -g
# Claude Code: /plugin uninstall slowness-check@uwenayoallain
```

## Development

```bash
bash tests/run.sh           # run all tests (bash only)
claude plugin validate .    # validate marketplace manifest
npx skills add . --list     # verify skills CLI discovery
```

See [AGENTS.md](AGENTS.md) for repo layout and conventions.

## License

[MIT](LICENSE)
