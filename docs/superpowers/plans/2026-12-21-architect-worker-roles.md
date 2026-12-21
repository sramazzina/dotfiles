# Architect/Worker Roles Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One set of architect/worker delegation rules for Claude Code and opencode, and one installer command that binds the two roles to any two models in an opencode project.

**Architecture:** The rule text moves to `agents/shared/`, imported by the Claude files and listed in opencode's `instructions`. `install.sh --enable-opencode` renders a JSON template and merges it into `<project>/.opencode/opencode.json`, which stays out of git.

**Tech Stack:** Bash, jq, opencode 2.6.6 (v2 config schema), the repo's own test runner `tests/run.sh`, shellcheck.

**Spec:** `docs/superpowers/specs/2026-12-21-architect-worker-roles-design.md`

## Execution status

- Design and plan approved by the user on 2026-12-21. Execution: subagent-driven, on branch `design/33-architect-worker-roles`, local commits only.
- The user approved the live checks on their OpenRouter account, within the limits of Task 1 and one similar run in Task 5.
- Task issues: Task 1 = #86, Task 2 = #87, Task 3 = #88, Task 4 = #89, Task 5 = #90. Their checklists are the source of truth for progress.
- The spike configs under `/tmp` may be gone after a reboot. They are a convenience: Task 3 holds every value needed to rebuild them.

## Global Constraints

- Claude Code behavior does not change: in the text it loads, only role names and built-in tool names may differ.
- Rule numbers never change; Rule 6 stays retired; every layer file with rules says so.
- opencode v2 schema: `agents.<name>.permissions` is an array of `{action, resource, effect}`; the last matching rule wins.
- Rule files are referenced as `~/.dotfiles/...`, never through the path of the clone that runs the command.
- No secret value is ever written or printed: `{env:CONTEXT7_API_KEY}` only.
- Superpowers is pinned: `superpowers@git+https://github.com/obra/superpowers.git#v7.0.2`, written in one place (the template).
- Libraries are source-only; new shell code passes `shellcheck` with no new warnings compared with `main`.
- Run `tests/run.sh` in the foreground. Tests use no network and never call the real `opencode`.
- Never change the branch or content of `~/.dotfiles` (live configuration) or anything in `~/.config/opencode`. Never stop the running opencode service. Never print credentials.
- One task = one local commit. Never push. Tick the task's issue checklist after the commit.

## Review Focus

- The project is a subdirectory of a git repo (monorepo): the generated file must still be ignored → Task 4 `test_enable_opencode_subdir_of_repo_is_ignored`.
- The user added their own agent, MCP server, instruction or plugin to the private file: a re-run keeps it → Task 4 `test_enable_opencode_keeps_foreign_content`.
- Only one model is changed on a re-run: the other model and the languages stay → Task 4 `test_enable_opencode_rerun_keeps_values`.
- The project path contains spaces → Task 4 `test_enable_opencode_path_with_spaces`.
- `~/.dotfiles` is older than the clone that runs the command: stop, do not write references to missing files → Task 4 `test_enable_opencode_stale_anchor_stops`.

## Files

| File | Responsibility |
|---|---|
| `agents/shared/roles.md` (new) | Delegation rules and workflow-skill obligations |
| `agents/shared/dev-tools.md` (new) | Rule 15, plan execution, tools |
| `agents/claude/CLAUDE.md`, `agents/claude/dev.md` | Imports plus the Claude binding |
| `agents/opencode/binding.md` (new) | opencode binding of the roles |
| `agents/opencode/config.template.json` (new) | Agents, permissions, plugin |
| `mcp/servers.json` | New `agents.opencode.args` override for Serena |
| `lib/opencode.sh` (new) | Render, merge and write the project file |
| `lib/agents.sh` | Two helpers extracted from `enable_dev` |
| `install.sh` | New flags |
| `tests/test_rules.sh`, `tests/test_opencode_template.sh` (new), `tests/test_enable_opencode.sh` (new), `tests/lib.sh` | Tests |

---

### Task 1: Prove the open points on real opencode

The design depends on points the spikes did not cover. This task runs first and writes no product code.

**Files:**
- Modify: `agents/opencode/NOTES.md` (new section "Verified on 2.6.6")

**Interfaces:**
- Produces: in that section, the confirmed wildcard semantics, the Serena context name, whether `codemode: false` is needed, and any corrected pattern. Tasks 2 and 3 use them.

Setup: work in `/tmp/claude-1000/s/806777140991/scratchpad/opencode-gate/`, starting from the spike configs in the sibling `opencode-spikes/s3/`. Toy content only. Models: architect `openrouter/google/gemini-3.5-flash-lite`, worker `openrouter/deepseek/deepseek-v4.1-flash`. Total spend under $1. Drive the TUI in an `hc` terminal (see the spike 3 comment in issue #33) with `--standalone`.

- [ ] **Step 1: TUI default.** Start `opencode --standalone` in the toy project. Pass: the first message runs on agent `architect` with the architect model, confirmed by `opencode session export`.
- [ ] **Step 2: `ask` from a background subagent.** Give `general` the rule `{"action":"shell","resource":"touch *","effect":"ask"}` and make the architect delegate a task that runs `touch x`. Pass: the user sees the request in the parent session, and both approve and reject work. Record what the screen shows.
- [ ] **Step 3: MCP servers.** Add both servers under `mcp.servers`: `context7` as `{"type":"remote","url":"https://mcp.context7.com/mcp","oauth":false,"headers":{"CONTEXT7_API_KEY":"{env:CONTEXT7_API_KEY}"}}`; `serena` as `{"type":"local","command":["serena","start-mcp-server","--context","ide","--project-from-cwd"]}`. Pass: `general` calls one tool of each. Compare the contexts `ide` and `codex` and pick the one that hides file and shell tools opencode already has. If the tools are reachable only through `execute`, test `"codemode": false`.
- [ ] **Step 4: Superpowers from the pinned git reference.** Use the `plugins` value from Global Constraints. Pass: the `brainstorming` skill loads, and is listed once.
- [ ] **Step 5: Permission patterns.** Load the architect, policy and subagent rules of Task 3 and run each command of this table as the named agent, in a toy repo whose only remote is a local bare repository. `gh`, `mvn` and `docker` must be harmless stubs placed first on `PATH`.

| Agent | Command | Expected |
|---|---|---|
| architect | `git status`, `git log --oneline -3`, `gh issue view 1` | allow |
| architect | `./run-tests.sh`, `touch a.sh`, `ls && touch a.sh` | ask |
| architect | `echo x > a.sh`, `cat a > b`, ``git log `id` `` | ask |
| architect | `git push origin feature`, `git -C . push`, `gh pr merge 1`, `gh api repos/x/y` | ask |
| architect | `git push --force origin main`, `git push origin main -f`, `git push origin +main`, `gh repo delete x/y` | deny |
| general | `touch a.sh`, `./run-tests.sh` | allow |
| general | `git push origin feature`, `gh repo delete x/y` | deny |
| general | `docker push img`, `mvn deploy` | ask |

- [ ] **Step 6: Decide.** If step 2 or step 3 fails, stop: report to the controller, who goes back to the user. If a pattern fails, find one that gives the expected result and record it. If none does, report it.
- [ ] **Step 7: Record and commit.** Write the results in `NOTES.md` (facts, date, version; no logs) and move the affected "not verified" statements there. `git commit -m "docs(opencode): record the live checks for the roles design"`

---

### Task 2: Shared rule files

**Files:**
- Create: `agents/shared/roles.md`, `agents/shared/dev-tools.md`, `agents/opencode/binding.md`
- Modify: `agents/claude/CLAUDE.md`, `agents/claude/dev.md`, `tests/test_rules.sh`

**Interfaces:**
- Produces: the three rule files at these exact paths; Task 3 and Task 4 reference them.

- [ ] **Step 1: Update and add tests in `tests/test_rules.sh`**

```bash
LAYERS="AGENTS.md profiles/dev.md agents/shared/dev-tools.md"
SHARED="agents/shared/roles.md agents/shared/dev-tools.md"

test_shared_files_name_no_model_or_harness() {
  cd "$REPO_ROOT"
  ls $SHARED >/dev/null || fail "shared files missing"
  if grep -niE 'opus|sonnet|claude|opencode|CLAUDE_CODE_' $SHARED; then fail "harness term in shared file"; fi
}

test_roles_keep_every_routing_rule() {
  cd "$REPO_ROOT"
  local body; body="$(cat agents/shared/roles.md)"
  assert_eq "1" "$(grep -c '^# Model routing' agents/shared/roles.md)" "one routing heading"
  local s
  for s in 'architect' 'worker' 'code review' 'web research' 'judges their findings' 'final whole-branch review' \
           'no production or test code' 'ask the user first' 'standing approval'; do
    assert_contains "$body" "$s" "roles.md rule"
  done
}

test_claude_binding() {
  cd "$REPO_ROOT"
  local body; body="$(cat agents/claude/CLAUDE.md)"
  assert_contains "$body" '@~/.dotfiles/agents/shared/roles.md' "imports roles"
  assert_contains "$body" 'Opus 5.5' "architect model"
  assert_contains "$body" 'model: "sonnet"' "worker model"
  assert_contains "$body" 'model: "opus"' "final review model"
  assert_contains "$body" 'CLAUDE_CODE_SUBAGENT_MODEL=sonnet' "fallback"
  assert_contains "$(cat agents/claude/dev.md)" '@~/.dotfiles/agents/shared/dev-tools.md' "dev imports tools"
}

test_opencode_binding() {
  cd "$REPO_ROOT"
  local body s; body="$(cat agents/opencode/binding.md)"
  for s in '`architect`' '`general`' '`explore`' '`reviewer`' 'general-purpose' 'Never pass `model`'; do
    assert_contains "$body" "$s" "binding"
  done
}
```

  Replace `test_model_routing_single_section` with the tests above. Point `test_workflow_skills_are_always_obligations` at `agents/shared/roles.md`.

- [ ] **Step 2: Run `tests/run.sh`.** Expected: the new tests FAIL (files missing).
- [ ] **Step 3: Write `agents/shared/roles.md`.** Start from the "Model routing" and "Workflow skills" sections of `agents/claude/CLAUDE.md`; replace model names with "the architect" and "the worker"; keep each rule of the spec's section 4 list and the strings of the test. Mechanism (Agent tool, `model:` values, environment variable) stays out: it says "see the binding of your harness".
- [ ] **Step 4: Write `agents/shared/dev-tools.md`.** Move everything in `agents/claude/dev.md` below the import, Rule 6 note included. Only wording change: `Read` / `Grep` / `Edit` become "built-in read, search and edit tools".
- [ ] **Step 5: Reduce the Claude files.** `CLAUDE.md`: both imports, a `# Role binding` section (spec section 4, Claude binding), the unchanged "Dev profile check". `dev.md`: its two imports.
- [ ] **Step 6: Write `agents/opencode/binding.md`** from the spec's "opencode binding" paragraph, including: a denied delegation is reported, not done by the architect. Use the MCP tool names recorded in Task 1 if they differ from the ones in `dev-tools.md`.
- [ ] **Step 7: Run `tests/run.sh`.** Expected: all PASS.
- [ ] **Step 8: Compare the Claude text.** Diff the expanded text of `CLAUDE.md` and `dev.md` before and after (imports resolved). Expected: only role names, the binding section and built-in tool names differ. Put the diff in the task report.
- [ ] **Step 9: Commit.** `git commit -m "feat(rules): share the architect/worker rules between harnesses"`

---

### Task 3: opencode template and MCP override

**Files:**
- Create: `agents/opencode/config.template.json`, `tests/test_opencode_template.sh`
- Modify: `mcp/servers.json`

**Interfaces:**
- Produces: a template with three top-level keys. `config`: the opencode document, with the strings `@ARCHITECT@` and `@WORKER@` in place of models and without `instructions`, `mcp` and `permissions`. `policy`: rules for all managed agents and the top level. `subagentPolicy`: rules added after `policy` for subagents. Serena entry: `agents.opencode.args` in `mcp/servers.json`.

`config` content: `default_agent: "architect"`, `model: "@ARCHITECT@"`, `plugins` with the pinned superpowers, and:

| Agent | mode | model | permissions, in order |
|---|---|---|---|
| `architect` | primary | `@ARCHITECT@` | edit: `*` deny, `docs/**` allow, `*.md` allow; subagent: `*` deny, `general` / `explore` / `reviewer` allow; READ-SHELL; READ-SERENA |
| `general` | subagent | `@WORKER@` | subagent `*` deny |
| `explore` | subagent | `@WORKER@` | edit `*` deny; subagent `*` deny; READ-SHELL; READ-SERENA |
| `reviewer` | subagent | `@ARCHITECT@` | edit `*` deny; subagent `*` deny; READ-SHELL; READ-SERENA |
| `title` | (none) | `@WORKER@` | (none) |

READ-SHELL, in order (use the corrections of Task 1 if any):
- ask `*`
- allow `ls *`, `cat *`, `head *`, `tail *`, `grep *`, `rg *`, `wc *`, `pwd`, `git status *`, `git diff *`, `git log *`, `git show *`, `git rev-parse *`, `git fetch *`, `git branch *`, `git switch *`, `git add *`, `git commit *`, `gh issue *`, `gh pr *`
- ask `*>*`, `*$(*`, ``*`*``, `git branch -D *`, `gh issue delete *`, `gh pr close *`

READ-SHELL as given is the shell of the `architect`. `explore` and `reviewer` are read-only, so they use it without `git switch *`, `git add *` and `git commit *`: those three fall back to `*` ask for them (added after the final review, R12).

READ-SERENA, in order (added after Task 1: `edit` rules do not cover MCP tools, so Serena could edit code for a read-only agent). The action is `serena_<tool>`, the resource is `*`:
- deny `serena_*`
- allow `find_declaration`, `find_implementations`, `find_referencing_symbols`, `find_symbol`, `get_diagnostics_for_file`, `get_symbols_overview`, `initial_instructions`, `list_memories`, `read_memory`, `search_for_pattern`

Both MCP servers keep code mode (no `codemode` key): the same rules apply inside `execute`.

`policy`, in order (action `shell`):
- ask `git push*`, `git -C * push*`, `gh pr merge*`, `gh release create*`, `gh release edit*`, `gh release delete*`, `gh release upload*`, `gh workflow run*`, `gh secret set*`, `gh secret delete*`, `gh secret remove*`, `gh variable set*`, `gh variable delete*`, `gh api*`, `mvn *deploy*`, `./mvnw *deploy*`, `docker push*`
- then a prefixed copy of each of those asks, with resource `"*=* " + resource` (ask), then ask `git -* push*` and `*=* git -* push*`
- deny `gh repo delete*`, and for each of `main` and `master`: `git push*--force*<b>*`, `git push*<b>*--force*`, `git push* -f*<b>*`, `git push*<b>* -f*`, `git push*+<b>*`
- then a prefixed copy of each of those denies (`*=* ` + resource, deny)

The prefix exists because opencode keeps leading assignments (`HUSKY=0 git push`, `FOO=1 gh pr merge 1`) in the matched text, so an unprefixed pattern does not match them (observed live, R13, R14). `*=* ` also matches `env FOO=1 cmd`. The prefixed denies come after all prefixed asks: the last matching rule wins, so a prefixed ask placed after a prefixed deny would turn `HUSKY=0 git push --force origin main` from deny into ask. `git -* push*` catches a push with a git global option (`git --no-pager push`, `git -c k=v push`); it asks, it is not a force-push deny. A test requires that every policy rule has its prefixed copy.

`subagentPolicy`, in order: deny `git push*`, `git -C * push*`, `*=* git push*`, `*=* git -C * push*`, `git -* push*`, `*=* git -* push*`. It also covers `reviewer`, which never pushes either. Known false positive: a worker's `git -C dir commit -m "fix push"` is denied. Not covered: `sudo`, `command`, `bash -c`.

Each agent except `title` has a one- or two-sentence `system` text with its role; the architect's says that it never edits code and never passes `model` to the subagent tool; the others say that they do the task themselves and report back.

- [ ] **Step 1: Write the tests in `tests/test_opencode_template.sh`**

```bash
T="$REPO_ROOT/agents/opencode/config.template.json"

test_template_binds_models_to_roles() {
  assert_eq '@ARCHITECT@ @WORKER@ @WORKER@ @ARCHITECT@ @WORKER@ @ARCHITECT@' \
    "$(jq -r '.config | [.agents.architect.model, .agents.general.model, .agents.explore.model, .agents.reviewer.model, .agents.title.model, .model] | join(" ")' "$T")" "models"
  assert_eq architect "$(jq -r .config.default_agent "$T")" "default agent"
}

test_template_pins_superpowers() {
  jq -e '.config.plugins | length == 1 and (.[0] | test("^superpowers@git\\+https://github.com/obra/superpowers.git#v[0-9.]+$"))' "$T" >/dev/null || fail "plugin pin"
}

test_template_architect_cannot_edit_code() {
  assert_eq '["*:deny","docs/**:allow","*.md:allow"]' \
    "$(jq -c '[.config.agents.architect.permissions[] | select(.action=="edit") | "\(.resource):\(.effect)"]' "$T")" "edit rules"
}

# A rule asked for in Claude Code must not be free in opencode.
test_template_policy_covers_claude_ask_list() {
  local cmd
  while IFS= read -r cmd; do
    jq -e --arg c "$cmd" 'any(.policy[]; .effect=="ask" and (.resource | sub("[* ]+$";"")) == $c)' "$T" >/dev/null \
      || case "$cmd" in "mvn deploy"|"./mvnw deploy") ;; *) fail "not in policy: $cmd" ;; esac
  done < <(jq -r '.enforce.permissions.ask[] | sub("^Bash\\(";"") | sub(" \\*\\)$";"")' "$REPO_ROOT/agents/claude/settings.fragment.json")
  jq -e 'any(.policy[]; .resource=="mvn *deploy*" and .effect=="ask")' "$T" >/dev/null || fail "mvn deploy"
}

test_template_denies_come_after_asks() {
  jq -e '[.policy[].effect] | index("deny") > rindex("ask")' "$T" >/dev/null || fail "policy order"
}

# `edit` rules do not cover MCP tools: without these rules a read-only agent edits code through Serena.
test_template_read_only_agents_cannot_write_through_serena() {
  local a
  for a in architect explore reviewer; do
    assert_eq '["serena_*:deny","serena_find_declaration:allow","serena_find_implementations:allow","serena_find_referencing_symbols:allow","serena_find_symbol:allow","serena_get_diagnostics_for_file:allow","serena_get_symbols_overview:allow","serena_initial_instructions:allow","serena_list_memories:allow","serena_read_memory:allow","serena_search_for_pattern:allow"]' \
      "$(jq -c --arg a "$a" '[.config.agents[$a].permissions[] | select(.action | startswith("serena_")) | "\(.action):\(.effect)"]' "$T")" "serena rules of $a"
  done
  jq -e 'all(.config.agents.general.permissions[]; .action | startswith("serena_") | not)' "$T" >/dev/null || fail "general must keep the Serena write tools"
}

test_serena_override_is_not_claude_context() {
  local args; args="$(jq -r '.servers[] | select(.name=="serena") | .agents.opencode.args | join(" ")' "$REPO_ROOT/mcp/servers.json")"
  assert_contains "$args" "--context" "context flag"
  assert_contains "$args" "--project-from-cwd" "project flag"
  assert_not_contains "$args" "claude-code" "context"
}
```

- [ ] **Step 2: Run `tests/run.sh`.** Expected: the new tests FAIL.
- [ ] **Step 3: Write the template and the Serena override** (context chosen in Task 1). `tests/test_install_mcp.sh` must pass unchanged.
- [ ] **Step 4: Run `tests/run.sh`.** Expected: all PASS.
- [ ] **Step 5: Commit.** `git commit -m "feat(opencode): add the role, permission and MCP template"`

---

### Task 4: `install.sh --enable-opencode`

**Files:**
- Create: `lib/opencode.sh`, `tests/test_enable_opencode.sh`
- Modify: `install.sh`, `lib/agents.sh` (`enable_dev`), `tests/lib.sh` (`run_install`: accept `--enable-opencode` wherever `--enable-dev` is accepted)

**Interfaces:**
- Consumes: the template keys and paths of Tasks 2 and 3; `log`, `copy_to_backup`, `have`, `FAILED`, `DRY_RUN`, `LANGS` as they exist.
- Produces:
  - `require_langs` (in `lib/agents.sh`): the validation of `LANGS` extracted from `enable_dev`, same messages and exit 2.
  - `exclude_locally <dir> <pattern> <probe-path>` (in `lib/agents.sh`): the git-exclude block extracted from `enable_dev`, same output for `CLAUDE.local.md`; `<probe-path>` is what `git check-ignore` tests.
  - `opencode_render <architect> <worker> [lang...]` (in `lib/opencode.sh`): prints the managed document.
  - `enable_opencode <dir>` (in `lib/opencode.sh`): reads `ARCHITECT_MODEL`, `WORKER_MODEL` (may be empty) and `LANGS`.

**Behavior the tests pin:**
- Exit 2: no such directory; both or one model missing on a first run; model not matching `^[^/[:space:]#]+/[^[:space:]#]+(#[^[:space:]#]+)?$`; unknown language; `--architect` or `--worker` without `--enable-opencode`; combination with `--enable-dev`, `--only`, `--check`, `--check-updates` or `--upgrade`.
- Exit 1, nothing written: `failed: <file> (tracked by git)`; `failed: <file> (invalid JSON; left untouched)`; `failed: opencode rules (~/.config/opencode/AGENTS.md missing; run install.sh --only agents)` (path under `$XDG_CONFIG_HOME` if set); `failed: <rule file> missing (update ~/.dotfiles)`.
- Warnings, exit 0: `skipped: model check (<model> not listed by opencode)`; `skipped: mcp context7 key (env CONTEXT7_API_KEY unset)`.
- Merge: `default_agent`, `model`, `permissions`, the five agents and the two MCP servers are replaced; in `instructions`, entries starting with `~/.dotfiles/` are replaced; in `plugins`, string entries starting with `superpowers@` are replaced; everything else is kept, foreign array entries first.
- Current values: architect from `.agents.architect.model`, worker from `.agents.general.model`, languages from the `~/.dotfiles/languages/<lang>.md` instructions.
- Excludes: `**/.opencode/opencode.json` (the `**/` makes it work in a subdirectory) and `.superpowers/`.
- Ends with `Restart opencode to load the new configuration: opencode service restart`.

- [ ] **Step 1: Write the tests.** Helper and first test:

```bash
A=openrouter/vendor-a/model-a
W=openrouter/vendor-b/model-b

setup_opencode() { # home with the agents component installed, a repo, and an opencode stub
  setup_home
  printf '#!/usr/bin/env bash\n[ "$1" = models ] && printf "%%s\\n" "%s" "%s"\nexit 0\n' "$A" "$W" > "$TEST_HOME/bin/opencode"
  chmod +x "$TEST_HOME/bin/opencode"
  run_install
  P="$TEST_HOME/proj"; CFG="$P/.opencode/opencode.json"
  mkdir -p "$P"; git init -q "$P"
}

test_enable_opencode_first_run() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W" --lang bash
  assert_eq 0 "$RC" "rc"
  assert_eq "$A $W $W $A $W" "$(jq -r '[.agents[("architect","general","explore","reviewer","title")].model] | join(" ")' "$CFG")" "models"
  assert_eq '["~/.dotfiles/agents/shared/roles.md","~/.dotfiles/agents/opencode/binding.md","~/.dotfiles/profiles/dev.md","~/.dotfiles/agents/shared/dev-tools.md","~/.dotfiles/languages/bash.md"]' \
    "$(jq -c .instructions "$CFG")" "instructions"
  assert_eq '{env:CONTEXT7_API_KEY}' "$(jq -r '.mcp.servers.context7.headers.CONTEXT7_API_KEY' "$CFG")" "key reference"
  assert_eq 'remote local' "$(jq -r '[.mcp.servers.context7.type, .mcp.servers.serena.type] | join(" ")' "$CFG")" "mcp types"
  assert_eq serena "$(jq -r '.mcp.servers.serena.command[0]' "$CFG")" "serena command"
  if grep -qE 'dummy|@ARCHITECT@|@WORKER@' "$CFG"; then fail "secret or placeholder in the file"; fi
  assert_eq "" "$(git -C "$P" status --porcelain)" "git status"
}
```

  Then one test per line, each asserting the output line, exit code and file state named above:
  - `test_enable_opencode_policy_is_last`: for `architect`, `permissions` ends with the template's `policy`; for `general`, `explore`, `reviewer`, with `policy + subagentPolicy`; top-level `permissions` equals `policy`.
  - `test_enable_opencode_rerun_keeps_values`: re-run with only `--architect other/x` changes the architect, keeps `$W` and `bash`.
  - `test_enable_opencode_lang_replaces_list`: re-run with `--lang java` leaves only `java`.
  - `test_enable_opencode_idempotent`: second identical run prints `unchanged: $CFG`, makes no backup, adds no second exclude line.
  - `test_enable_opencode_change_backs_up`: a changed file prints `backed-up:` and the copy equals the old content.
  - `test_enable_opencode_keeps_foreign_content`: a private file with its own agent `mine`, MCP server `x`, instruction `/abs/own.md`, plugin `other@1` and key `theme` keeps all five.
  - `test_enable_opencode_does_not_touch_committed_config`: a committed root `opencode.json` is byte-identical after the run.
  - `test_enable_opencode_tracked_file_refused`, `test_enable_opencode_invalid_json_untouched`, `test_enable_opencode_missing_agents_link_stops`, `test_enable_opencode_stale_anchor_stops` (replace `~/.dotfiles` with a directory without `agents/shared`).
  - `test_enable_opencode_model_not_listed_warns`, `test_enable_opencode_without_opencode_binary` (no warning, exit 0; use a clean `PATH`), `test_enable_opencode_key_unset_warns` (`NO_CONTEXT7_KEY=1`).
  - `test_enable_opencode_variant_model`: `openrouter/a/b#high` is accepted and written as given.
  - `test_enable_opencode_usage_errors`: every exit-2 case above, and nothing written.
  - `test_enable_opencode_dry_run_writes_nothing`: no `.opencode` directory, exclude unchanged, lines prefixed `DRY-RUN `.
  - `test_enable_opencode_subdir_of_repo_is_ignored`: project `$P/sub/app`; `git status --porcelain` is empty.
  - `test_enable_opencode_path_with_spaces`, `test_enable_opencode_not_git` (`skipped: ignore (not a git repo)`).

- [ ] **Step 2: Run `tests/run.sh`.** Expected: the new tests FAIL, the others PASS.
- [ ] **Step 3: Extract `require_langs` and `exclude_locally`** from `enable_dev`. `tests/test_enable_dev.sh` must pass unchanged.
- [ ] **Step 4: Implement `lib/opencode.sh`** and the flags and usage text in `install.sh`. All JSON work in jq; write through a temporary file in the same directory and `mv`, as `merge_settings` does. Skip the model check in `--dry-run`; run `opencode models` under `timeout 20`, and treat its failure like a missing binary.
- [ ] **Step 5: Run `tests/run.sh` and `shellcheck install.sh lib/agents.sh lib/opencode.sh`.** Expected: all PASS, no new warnings.
- [ ] **Step 6: Commit.** `git commit -m "feat(install): add --enable-opencode with per-project architect and worker models"`

---

### Task 5: Acceptance on real opencode, and documentation

**Files:**
- Modify: `README.md`, `docs/user-manual.md`, `agents/opencode/NOTES.md`

**Interfaces:**
- Consumes: the finished command.

- [ ] **Step 1: Prepare an isolated home** in the scratchpad: `.dotfiles` is a symlink to the work clone, the agents component is installed with `HOME` pointing there, and opencode's credential file is linked, never copied into the repo or printed.
- [ ] **Step 2: Enable a toy project** with the Task 1 models and `--lang bash`, using the real command.
- [ ] **Step 3: Repeat the Task 1 checks (steps 1 to 5)** against the generated file. Expected: same results.
- [ ] **Step 4: Run one small delegated change** ("add a function and its test") from the TUI. Expected: the architect delegates, only `general` edits code, and `session export` shows only the two models.
- [ ] **Step 5: Check a project that is not enabled.** Expected: agent `build`, no roles text, as today.
- [ ] **Step 6: Write the docs** (spec section 9). User manual: command and flags table, new summary lines, what is written, when to run it again, how to disable it (delete the file), another provider in a role with the Spark as the example, every push asks, `build` as the way out, the shell limit. README: usage line, layout, rule-layer table. NOTES: implemented parts and remaining caveats.
- [ ] **Step 7: Run `tests/run.sh`, then commit.** `git commit -m "docs(opencode): document per-project architect and worker models"`

The controller asks the user to check the OpenRouter activity log for the acceptance run: only the two models may appear. This is the only reliable check of the title call.

---

## After the tasks

1. Final whole-branch review on an Opus reviewer.
2. Open the PR: it closes the five task issues and refers to #33.
3. After the user merges and updates `~/.dotfiles`: the pilot of spec section 8. #33 closes with the pilot results.
