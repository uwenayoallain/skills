# Repository guidelines

Public agent skills, installed with `npx skills add uwenayoallain/skills` and
as Claude Code plugins from the marketplace file in this repository.

## Layout

```
skills/<name>/SKILL.md     The skill. The directory name is the skill name.
                           Guidance only: no scripts ship in this directory
always-on/<name>/          Opt-in parts the user runs: rule.md, the attach.sh
                           that writes it into agent config, and the Claude
                           Code hook scripts
.claude-plugin/marketplace.json
                           One plugin entry per skill, all with source "./"
install.sh                 Installs the skills, then runs each attach script
tests/run.sh               All tests. Bash only, no dependencies
```

There is no `plugin.json`. Each marketplace entry is the plugin manifest: it
lists its own `skills` directory and declares its hooks inline, so one
repository holds many plugins without copying files.

## Adding a skill

1. Create `skills/<name>/SKILL.md` with `name` and `description` frontmatter.
   The name is lowercase with hyphens and matches the directory.
2. Write the description in the third person. Say what the skill does and
   when to use it, in under 1024 characters. Agents choose skills from the
   description alone.
3. Keep `SKILL.md` under 500 lines. Move long reference material to files next
   to it and link them.
4. Add the skill to the table in `README.md`.
5. If Claude Code should get it as a plugin, add a marketplace entry.
6. Add tests to `tests/run.sh` for any script.

## Keep skills clean for security audits

skills.sh audits every skill directory (Snyk, Socket, Gen). A skill that
tells the agent to edit global instruction files, or ships a script that does,
is reported as a critical prompt injection, because it makes a standing change
to the agent beyond the task at hand. So:

- A skill directory holds `SKILL.md` and reference files. No scripts.
- `SKILL.md` never tells the agent to install, attach, or persist anything in
  agent config, and does not mention the always-on setup at all.
- Anything persistent lives in `always-on/<name>/` and is documented in
  `README.md` as a command the user runs by choice.
- `tests/run.sh` enforces the first two points for every skill.

## Style

- Bash: `#!/usr/bin/env bash`, `set -eo pipefail`, 4-space indent,
  `lower_snake_case` functions. Keep it working on bash 3.2 for macOS: no
  associative arrays, no `mapfile`.
- Hook scripts are POSIX `sh` and must stay fast. They run after every
  matching tool call.
- Scripts that edit a user's config write between markers, are safe to run
  twice, write through symlinks, and have `--dry-run` and `--remove`.
- No em dashes in any file. Use commas, colons, or separate sentences.
- Nothing personal: no private paths, project names, or machine details.

## Before committing

```bash
bash tests/run.sh
claude plugin validate .
npx skills add . --list
```

## Commits

Short and direct, with conventional prefixes (`feat:`, `fix:`, `docs:`). No
co-author trailers. Bump `metadata.version` in a skill's frontmatter when its
behaviour changes.
