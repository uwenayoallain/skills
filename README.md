# skills

[![skills.sh](https://img.shields.io/badge/skills.sh-uwenayoallain%2Fskills-black)](https://skills.sh/uwenayoallain/skills)
[![test](https://github.com/uwenayoallain/skills/actions/workflows/test.yml/badge.svg)](https://github.com/uwenayoallain/skills/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Agent skills that turn working habits into rules every session follows. They
work in Claude Code, Codex, Cursor, Gemini CLI, Antigravity, OpenCode, GitHub
Copilot, Windsurf, Cline, and any other agent that reads the
[Agent Skills](https://agentskills.io) format.

| Skill | What it does |
| --- | --- |
| [slowness-check](#slowness-check) | Flags slow commands, endpoints, queries, builds, and tests with the measured time, the likely cause, and a concrete fix |

## Install

Pick one. Each takes a single command.

**Any agent**, with the [skills CLI](https://skills.sh):

```bash
npx skills add uwenayoallain/skills -g
```

**Any agent, always-on.** This installs the skills and also attaches the rule
to each agent's global instruction file, so it applies in every session. It is
opt-in: nothing edits your agent config unless you run this yourself.

```bash
curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash
```

**Claude Code**, as a plugin. Run these inside a session:

```text
/plugin marketplace add uwenayoallain/skills
/plugin install slowness-check@uwenayoallain
```

| | Skill | Rule in every session | Measured timing |
| --- | :-: | :-: | :-: |
| `npx skills add` | yes | after `install.sh --no-skills` | - |
| `install.sh` | yes | yes | - |
| Claude Code plugin | yes | yes | yes |

## slowness-check

Agents sit through a 90 second test run or a 6 second API call and move on
without a word. This skill makes them say so, in three lines:

> **Slow path:** `pnpm test` took 94s for 212 tests.
> **Likely cause:** every test file boots the full app and seeds a fresh
> database, about 1.4s of setup per file.
> **Fix:** boot the app once per worker in a global setup file and wrap each
> test in a transaction. That should bring the run under 20s.

It tells the agent what counts as slow for each kind of operation, when to
stay quiet (heavy work, a first run filling a cache, a deliberate wait), how
to get a real number instead of a guess, and how to pass the rule on to
subagents. See [SKILL.md](skills/slowness-check/SKILL.md).

### Always-on rule

A skill loads only when the agent decides it applies. The rule is short, so it
is better kept in the global instruction file, where every session reads it.

This part is separate from the skill on purpose. The skill itself is guidance
only: it ships no scripts and never asks the agent to change its own
configuration. The rule and the script that attaches it live in
[always-on/slowness-check](always-on/slowness-check), and they run only when
you run them:

```console
$ curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash -s -- --no-skills

==> Always-on rules
Attaching the slowness-check rule:
  Claude Code          attached               ~/.claude/CLAUDE.md
  Codex                attached               ~/.codex/AGENTS.md
  Gemini CLI           attached               ~/.gemini/GEMINI.md
  Antigravity          same file              ~/.gemini/GEMINI.md (shared with Gemini CLI)
```

`install.sh` passes `--dry-run`, `--check`, `--remove`, `--list`, `--agent`,
and `--file` through to `attach.sh`. From a clone of this repository, run
`bash always-on/slowness-check/attach.sh` directly:

| Command | Result |
| --- | --- |
| `attach.sh` | Attach to every agent found on the machine, or update the rule in place |
| `attach.sh --check` | Show where the rule is attached. Exits 1 if it is missing or out of date |
| `attach.sh --dry-run` | Show what would change, write nothing |
| `attach.sh --remove` | Take the rule out again |
| `attach.sh --agent claude,codex` | Limit the run to these agents |
| `attach.sh --file ~/path/RULES.md` | Attach to any other instruction file |
| `attach.sh --list` | Show the supported agents and their files |

The rule sits between `<!-- slowness-check:start -->` and
`<!-- slowness-check:end -->` markers, and the script only ever changes what
is between them. It writes through symlinks, so it is safe when your config
lives in a dotfiles repository, and it attaches once when two agents share a
file. Read [attach.sh](always-on/slowness-check/attach.sh) before you run it:
it is plain bash with no network access.

Supported agents and global instruction files:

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

`attach.sh` respects `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `GEMINI_CLI_HOME`,
`OPENCODE_CONFIG_DIR`, `COPILOT_HOME`, `PI_CODING_AGENT_DIR`, `KIRO_HOME`, and
`XDG_CONFIG_HOME` when set.

Cursor keeps its global User Rules in the app. Paste
[rule.md](always-on/slowness-check/rule.md) into Settings > Rules. For any
other agent that reads a markdown instruction file, pass `--file <path>`.

### Measured timing in Claude Code

The plugin adds two hooks, and neither edits a file:

- **At session start** it adds the rule to the session, unless `attach.sh`
  already put it in `~/.claude/CLAUDE.md`.
- **After each shell command** that ran for 10 seconds or more, it gives
  Claude the measured duration, so the report carries a real number. Faster
  commands cost nothing: the hook reads one field and exits in about 6ms.

Set `SLOWNESS_CHECK_THRESHOLD_MS` to change the 10 second threshold.

### Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/uwenayoallain/skills/main/install.sh | bash -s -- --remove
npx skills remove slowness-check -g
```

In Claude Code: `/plugin uninstall slowness-check@uwenayoallain`.

## Development

```bash
bash tests/run.sh           # no dependencies beyond bash
claude plugin validate .    # check the plugin marketplace file
npx skills add . --list     # check what the skills CLI finds
```

To add a skill, create `skills/<name>/SKILL.md`, add a row to the table at the
top, and add an entry to `.claude-plugin/marketplace.json` if it should also
be a Claude Code plugin. Scripts and hooks go in `always-on/<name>/`, never in
the skill directory. [AGENTS.md](AGENTS.md) has the conventions.

## License

[MIT](LICENSE)
