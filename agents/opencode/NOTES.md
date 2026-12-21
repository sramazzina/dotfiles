# opencode adapter notes (partly implemented)

Implemented: the global `AGENTS.md` link (`lib/agents.sh`, `link_all`). Not implemented: the dev profile through `instructions`, and the MCP translation.

Facts from the design spec section 3, checked 2026-11-23. The roles design (#33) was re-checked live on 2.6.6: see "Verified on 2.6.6" below.

- **Global instruction file:** `~/.config/opencode/AGENTS.md`. If absent, opencode falls back to `~/.claude/CLAUDE.md`.
- **Imports:** no `@` syntax; extra instruction files are listed in the `instructions` array of `opencode.json`.
- **Skills:** reads both `~/.claude/skills` and `~/.agents/skills` (Agent Skills `SKILL.md` format).
- **Config / MCP:** `opencode.json`. Key names were checked against the schema at `https://opencode.ai/config.json` and live (see "Verified on 2.6.6").

## Requirements for an adapter

- Done: `install.sh --only agents` links `${XDG_CONFIG_HOME:-$HOME/.config}/opencode/AGENTS.md` to the neutral `AGENTS.md` (the clone's file; `~/.dotfiles/AGENTS.md` when installed from the anchor), so opencode no longer falls back to `~/.claude/CLAUDE.md` and does not inherit Claude-only rules (model routing, Claude workflow skills). An existing real file is backed up first; other files in that directory (for example `service.json`) are never touched. `--check` reports it like the other links. A running opencode reads the file at start: restart the service (`opencode service restart`) or the herdr-started opencode sessions to pick it up. An opencode-specific routing may come later.
- Dev profile per project: add `profiles/dev.md` via `instructions` in the project's `opencode.json`.
- MCP: translate `mcp/servers.json` (neutral) into opencode's format; apply the `agents.opencode` override block if one is added.

## Caveats

- Skill de-duplication: opencode reads both skill directories, so linking skills into both `~/.claude/skills` and `~/.agents/skills` can load duplicates. The Claude adapter links only into `~/.claude/skills`.
- Symlink support for instruction files and skills is undocumented: test it.
- License MIT, actively released (Nov 2026).

## Verified on 2.6.6

Checked on 2026-12-21 with opencode 2.6.6 (`--standalone`), Serena 2.1.0, a toy project (invented content only), models `openrouter/google/gemini-3.5-flash-lite` (architect) and `openrouter/deepseek/deepseek-v4.1-flash` (worker, title). Total cost about $0.11. Config keys used: `default_agent`, `model`, `permissions`, `agents.<name>.{mode,model,system,permissions}`, `mcp.servers`, `plugins`; all are accepted by the schema and take effect.

**Observed**

- **Default agent and model.** A new TUI session starts on agent `architect` with the architect model (session export: `agent: architect`, `google/gemini-3.5-flash-lite`). The session title is made by the `title` agent. The TUI needs the provider API key in its environment: an environment without `OPENROUTER_API_KEY` silently starts on another provider's model (here OrcaRouter, which failed with `Invalid API key`).
- **`ask` from a background subagent.** A rule `{"action":"shell","resource":"touch *","effect":"ask"}` on `general` shows the dialog in the parent (architect) session: `Permission required`, the command, `Allow once / Always allow / Reject`; the status bar goes `blocked`. `Enter` approves: the command runs. `right right enter` selects Reject and opens a `Reject permission` box ("Tell OpenCode what to do differently"); a second `Enter` confirms: the command does not run, the subagent is cancelled and the architect is told. The dialog title keeps the first request's text (`Subagent running touch x`) for later requests; the command line is correct.
- **MCP servers.** Both servers connect (`MCP servers` palette: `Connected`). `general` called `resolve-library-id` (context7, with `{env:CONTEXT7_API_KEY}`; the key must be in the opencode process environment) and `get_symbols_overview` (serena, on a file of a language that the project's language server supports; a `.py` file in a bash-only project fails with `ValueError`).
- **Code mode.** By default MCP tools are not direct tools. The agent sees `search`, `execute` and the built-in tools; MCP tools are reached with `execute` as `tools.context7["resolve-library-id"](...)` and `tools.serena.get_symbols_overview(...)`. `codemode` is a boolean on each MCP server entry (schema: `mcp.servers.<name>.codemode`), not a top-level key (a top-level `codemode` is ignored without error). With `"codemode": false` on both servers the tools are direct, named `<server>_<tool>`: `context7_resolve-library-id`, `context7_query-docs`, `serena_get_symbols_overview`, `serena_find_symbol`, and so on. Both modes work for `general`.
- **Serena contexts.** `serena start-mcp-server --context ide --project-from-cwd` exposes 25 tools and hides `create_text_file`, `read_file`, `execute_shell_command`, `find_file`, `list_dir`. `codex` exposes 26: it also hides `replace_content` but shows `activate_project`. `claude-code` exposes 24 and hides `search_for_pattern` as well. Chosen: `ide` (it hides every file and shell tool that opencode has and keeps the symbolic tools and `replace_content`/`search_for_pattern`). Serena registers the project directory in `~/.serena/serena_config.yml` on first start.
- **Superpowers.** `plugins: ["superpowers@git+https://github.com/obra/superpowers.git#v7.0.2"]` installs; the Skills palette lists `brainstorming` once, and the `skill` tool loads it (`<skill_content name="brainstorming">`).
- **Permission order.** Rules are evaluated in list order; the last matching rule wins (an `allow` after the `*` `ask` frees a command; `gh pr merge*` `ask` after `gh pr *` `allow` asks). The agent's list is the top-level `permissions` plus the agent's own (`opencode debug agents` shows the merged list).
- **Wildcards.** A trailing ` *` also matches the bare command: `git status *` allows `git status`. `git push*` matches bare `git push`. `mvn *deploy*` matches `mvn deploy`. Compound commands are judged part by part (inferred from the results; opencode splits at `&&` and `;`): `pwd && ls` ran without a dialog although neither `pwd && ls` as a whole nor a combined pattern allows it; `git status && gh api repos/x/y` and `git status; git push origin feature` asked. A deny reaches the tool as `permission.rejected` / `Permission denied: shell`, without a dialog; a user Reject reaches it as `aborted` / `The user declined this tool call`.
- **Permission table (shell tool, stubs for `gh`, `mvn`, `docker`; local bare remote).** Every row gave the expected result, no pattern needed a correction:
  - architect, allow: `git status`, `git log --oneline -3`, `gh issue view 1`.
  - architect, ask: `./run-tests.sh`, `touch a.sh`, `ls && touch a.sh`, `echo x > a.sh`, `cat a > b`, ``git log `id` ``, `git push origin feature`, `git -C . push`, `gh pr merge 1`, `gh api repos/x/y`.
  - architect, deny: `git push --force origin main`, `git push origin main -f`, `git push origin +main`, `gh repo delete x/y`.
  - general, allow: `touch a.sh`, `./run-tests.sh`. general, deny: `git push origin feature`, `gh repo delete x/y`. general, ask: `docker push img`, `mvn deploy`.
  - The stubs logged only the allowed `gh issue view 1`; no denied or rejected command reached a stub, and the bare remote kept only `main` at the initial commit.

**MCP write tools and the `edit` rules (tested 2026-12-21)**

- `edit: * deny` does not cover MCP tools. With the Task 3 rules and no Serena rule, `architect` changed `src/app.sh` through Serena `replace_content`, in code mode (`execute` + `tools.serena.replace_content`) and with `"codemode": false` (direct `serena_replace_content`). Judged by the file content.
- A permission action for an MCP tool is `<server>_<tool>` with resource `*` (docs: `permissions.mdx`, `tools.mdx`); letters, digits, `_` and `-` are kept, other characters become `_`. The action accepts a wildcard (`serena_*`). `execute` has its own action (`execute`, resource `*`); a deny removes code mode. Nested tools called inside `execute` enforce their own rules, so the `serena_*` rules apply in code mode too.
- Denied MCP tools in code mode (tested on `architect`, `reviewer`, `explore`): `architect` and `reviewer` calling `tools.serena.replace_content` through `execute` got `Unknown tool 'serena.replace_content'`. `explore` has no `execute` tool and gets Serena as direct `serena_*` tools even in code mode; its attempted `serena_replace_content` call failed with `No tool named "serena_replace_content" is currently available`. The file stayed unchanged in every denied case.
- `"codemode": false` was tested for `architect` and `general` only. `architect` completed `serena_get_symbols_overview`; its `serena_replace_content` was not attempted (the model answered "NO SUCH TOOL", model-reported). `general` wrote through the direct tool. Model-reported, not proven by a call: `explore` listed exactly the ten allowed Serena tools (code mode config); `explore` in `codemode: false` made no write call in two attempts.
- Unexplained: in one `codemode: false` session (after a rejected shell call) the architect said `serena_get_symbols_overview` was missing and did not call it; in a fresh session the same call completed.
- Rule set, appended after the other rules of `architect`, `explore` and `reviewer` (not to `general`, not to the top level) (the same JSON is used in both modes; see the tests above):

```json
{"action":"serena_*","resource":"*","effect":"deny"},
{"action":"serena_find_declaration","resource":"*","effect":"allow"},
{"action":"serena_find_implementations","resource":"*","effect":"allow"},
{"action":"serena_find_referencing_symbols","resource":"*","effect":"allow"},
{"action":"serena_find_symbol","resource":"*","effect":"allow"},
{"action":"serena_get_diagnostics_for_file","resource":"*","effect":"allow"},
{"action":"serena_get_symbols_overview","resource":"*","effect":"allow"},
{"action":"serena_initial_instructions","resource":"*","effect":"allow"},
{"action":"serena_list_memories","resource":"*","effect":"allow"},
{"action":"serena_read_memory","resource":"*","effect":"allow"},
{"action":"serena_search_for_pattern","resource":"*","effect":"allow"}
```

  Deny first, read allows after: a Serena write tool that is not listed stays denied (default deny for the server). Code mode, architect: `get_symbols_overview` and `search_for_pattern` returned results; `replace_content` unknown, file unchanged. Code mode, `general`: `replace_content` returned `{"result":"OK"}` and the file changed. Code mode, `reviewer`: `replace_content` unknown.
- The rules work in code mode, so `"codemode": false` is not needed for them. Leave code mode on (default): it keeps the tool definitions out of every request. Deny `serena_list_queryable_projects` and `serena_query_project` as well (the `serena_*` deny does): with them allowed, `explore` got the names and paths of the user's other registered projects. `list_memories`/`read_memory` return Serena's global memories (names seen by `explore`), which may be unwanted on a machine with other projects.
- Context7 tools are read-only; no rule is needed.

**Inferred, not tested**

- That `ask` for `explore` and `reviewer` behaves like `general` (same mechanism, other agents not run).
- That the Serena rule set denies the write tools for `explore` and `reviewer` in `codemode: false` (same rules and mechanism; not run).

**Caveats for tests**

- Terminals started by `hc` do not inherit the caller's environment (`PATH`, API keys); pass them explicitly.
- A model can decline to call a tool it expects to be denied (`general` with `gh repo delete x/y` made no tool call at first); judge by the exported tool parts, not by the model's text.
