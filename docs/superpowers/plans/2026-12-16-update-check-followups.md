# Update Check Follow-ups (#63) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Close the ten follow-ups of issue #63 left by the final review of the update-check feature.

**Architecture:** Small, independent fixes in the existing update-check code (`lib/updates.sh`, `lib/env.sh`, `tools/nvm.sh`, `tools/serena.sh`, `shell/zsh/update-check.zsh`), each with a hermetic test in the existing test files, plus one docs pass at the end.

**Tech Stack:** Bash, zsh (hook), bats-style suite `tests/run.sh` (plain `test_*` functions, PATH shims, `SHIM_CURL_MAP` fixtures), shellcheck.

**Spec:** `docs/superpowers/specs/2026-12-11-update-check-design.md` (the feature) and issue #63 (the follow-ups). User decisions taken on 2026-12-16 are in Global Constraints.

## Global Constraints

- Item 3 (serena): numeric guard — report outdated only when the PyPI pick differs from the installed version AND is not numerically older (`version_newer`). Releases uv cannot resolve stay a documented limit.
- Item 5 (lock): `--upgrade` waits for `check.lock` at most 60 s (`flock -w`). Wait time overridable by `DOTFILES_UPDATE_LOCK_WAIT` (seconds; tests only need it short).
- Item 8 (ssh): background check base command = `$GIT_SSH_COMMAND`, else global `git config --get core.sshCommand`, else `ssh`; then the existing `-o BatchMode=yes ...` options are appended.
- Item 9 (plugins): diverged plugins are appended to the single detail line: `<name> <N> commits, ... (diverged: <name>, ...)`. The all-diverged case keeps `skip diverged (<names>)`.
- Bash rules: `set -euo pipefail` only in entry points; libraries stay side-effect free; external commands substitutable for tests.
- Run the suite in the foreground: `tests/run.sh` (never a `pgrep -f` polling loop). shellcheck on every changed script: no new warnings beyond those already on `main`.
- One task = one commit, local only. Never push. Tick the task's issue checklist after the commit.

## Review Focus

- A fresh machine (no Node installed) must still get an LTS from `tool_nvm_apply` (Task 1 test `test_nvm_apply_fresh_installs_lts`).
- The `--upgrade` re-exec path (`DOTFILES_UPGRADE_REEXEC`) must not deadlock on its own `check.lock` (Task 5 test `test_upgrade_reexec_keeps_lock_no_deadlock`).
- A busy lock that never frees must not block `--upgrade` forever (Task 5 test `test_upgrade_lock_timeout_continues`).
- A user `GIT_SSH_COMMAND` still wins over `core.sshCommand` (Task 6 test `test_hook_user_git_ssh_command_wins_over_core_sshcommand`).
- serena prerelease tracking (rc1 → rc2, rc1 → final) keeps working with the new guard (existing tests `test_serena_rc_to_next_rc_is_outdated`, `test_serena_rc_to_final_is_outdated` must still pass).

---

### Task 1: nvm upgrade leaves Node LTS to `tool_node_lts_upgrade` (item 1)

**Files:**
- Modify: `tools/nvm.sh` (`tool_nvm_apply`, last line)
- Test: `tests/test_updates_tools.sh`

**Interfaces:** Consumes `tool_nvm_run`, `tool_node_lts_upgrade` (unchanged). Produces nothing new.

- [ ] **Step 1: Write the failing tests** in `tests/test_updates_tools.sh`, after `test_node_lts_upgrade_sets_default`:

```bash
test_nvm_and_node_behind_moves_packages_and_default() {
  upd_ready
  tools_world behind          # nvm 0.40.9 and Node v22.23.1, both behind
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  assert_eq "nvm install --lts --reinstall-packages-from=current
nvm alias default lts/*" "$(calls | grep -E '^nvm (install|alias)')" "LTS installed once, packages moved, default moved"
}

test_nvm_apply_fresh_installs_lts() {
  upd_ready
  tools_world current
  export STUB_NODE_LOCAL=N/A  # no LTS installed yet
  # in a subshell: source lib/common.sh, lib/github_release.sh, tools/nvm.sh, then run tool_nvm_apply
  # (tools_world already serves the nvm tag and an "exit 0" installer)
  assert_contains "$(calls)" "nvm install --lts" "fresh machine gets an LTS"
}
```

The stub `nvm version` echoes `$STUB_NODE_LOCAL`; make it return 3 when the value is `N/A` (real nvm behaviour, see the comment above `tool_nvm_status`). If sourcing the libraries directly needs more setup than listed, follow whatever `tests/lib_env.sh` does to load them and say so in the report.

- [ ] **Step 2: Run** `tests/run.sh 2>&1 | grep -E 'nvm_and_node|nvm_apply_fresh|^FAIL|passed'` — expected: the first test FAILS (two `nvm install` lines), the second passes.
- [ ] **Step 3: Implement** — in `tool_nvm_apply`, replace the final `nvm install --lts` with: install an LTS only when `nvm version "lts/*"` does not print a full version (same regex as `tool_nvm_status`). Otherwise do nothing: `tool_node_lts` (next in `UPDATE_IDS`) upgrades Node with `--reinstall-packages-from=current` and moves the default alias.
- [ ] **Step 4: Run** `tests/run.sh` — expected: all pass.
- [ ] **Step 5: Commit** `fix(updates): leave the Node LTS upgrade to tool_node_lts when nvm is upgraded`

### Task 2: serena ignores a numerically older PyPI pick (item 3)

**Files:**
- Modify: `tools/serena.sh` (`tool_serena_outdated`, the comparison after the `latest=` jq pick; update the comment block above it)
- Test: `tests/test_updates_tools.sh`

**Interfaces:** Consumes `version_newer <a> <b>` from `lib/updates.sh` (true when `b` is numerically newer than `a`).

- [ ] **Step 1: Write the failing test** next to `test_serena_same_prerelease_silent`: `test_serena_older_backport_upload_not_outdated` — world `current` with serena installed at `2.2.0`, PyPI fixture where the release uploaded last is `2.1.1` (a backport, not yanked). Assert `--check-updates` output does not contain `outdated: tool_serena` and the cache has no `item tool_serena` line. Extend `tools_world`'s PyPI fixture builder only as far as the test needs (e.g. an optional `PYPI_BACKPORT` version uploaded after the others).
- [ ] **Step 2: Run** the suite — expected: FAIL (`outdated: tool_serena (2.2.0 → 2.1.1)`-like line).
- [ ] **Step 3: Implement** — after the existing equality test, also treat the tool as current when `version_newer "$latest" "$installed"` (installed is newer than the pick). Same-number pairs (`2.2.0rc1`/`2.2.0`) stay "different → outdated". Add one comment line: releases uv cannot resolve are a known limit.
- [ ] **Step 4: Run** the suite — expected: all pass, including the existing rc tests.
- [ ] **Step 5: Commit** `fix(updates): do not report an older serena backport as an update`

### Task 3: "cannot tell" tests for vendor endpoints (item 2)

**Files:**
- Test: `tests/test_updates_tools.sh` (herdr, herdr-core, opencode); `tests/test_tree_sitter.sh` (tree-sitter, using its own world)

Test-only task: no production change expected. If a test exposes a real bug, stop and report it instead of fixing it.

- [ ] **Step 1: Write the tests** — one table-driven test per case, looping over `tool_herdr tool_herdr_core tool_opencode` (override the matching `map_text` URL with a later entry, or rebuild the map, whichever the shim honours):
  - `test_vendor_json_curl_failure_unknown` — `SHIM_FAIL=curl` (pattern of `test_check_updates_offline_writes_last_check`).
  - `test_vendor_json_null_version_unknown` — fixture `{"version":null}`.
  - `test_vendor_json_missing_version_unknown` — fixture `{}`.
  - `test_vendor_unparsable_installed_version_unknown` — the tool shim prints `herdr dev-build` (no number).
  - In `tests/test_tree_sitter.sh`: `test_tree_sitter_unparsable_version_unknown` — shim prints `tree-sitter dev`.
  Each asserts: exit 0, output contains `unknown: <id>`, cache has no `item <id>` line.
- [ ] **Step 2: Run** the suite — expected: all pass (behaviour already exists). A failure here is a bug to report, not to fix in this task.
- [ ] **Step 3: Commit** `test(updates): cover "cannot tell" for vendor version endpoints`

### Task 4: report diverged zsh plugins alongside behind ones (item 9)

**Files:**
- Modify: `lib/env.sh` (`zsh_plugins_outdated` and its comment)
- Test: `tests/test_updates_git.sh`

- [ ] **Step 1: Write the failing test** next to `test_plugin_diverged_skipped_not_pulled`: `test_plugin_behind_and_other_diverged_both_reported` — one plugin behind by 2 commits, another diverged (reuse the helpers `git_pair`, `push_commits` as the neighbouring tests do). Assert the `zsh_plugins` cache line is exactly `item zsh_plugins <behind-name> 2 commits (diverged: <diverged-name>)`, and `--upgrade` pulls only the behind clone (the diverged clone's HEAD is unchanged).
- [ ] **Step 2: Run** — expected: FAIL (no `(diverged: …)` suffix).
- [ ] **Step 3: Implement** — when `out` is non-empty and `skipped` is non-empty, print `"$out (diverged: $skipped)"`. Other branches unchanged.
- [ ] **Step 4: Run** the suite — expected: all pass.
- [ ] **Step 5: Commit** `fix(updates): name diverged zsh plugins when another plugin is behind`

### Task 5: `--upgrade` takes `check.lock`; children do not inherit fd 9 (items 5, 6)

**Files:**
- Modify: `lib/updates.sh` (`updates_check_main`, `updates_upgrade_main`)
- Test: `tests/test_updates.sh`

**Interfaces:** Produces env var `DOTFILES_UPDATE_LOCK_WAIT` (seconds, default 60).

- [ ] **Step 1: Write the failing tests** in `tests/test_updates.sh`:
  - `test_upgrade_waits_for_running_check` — a background process holds `"$UPDATE_CACHE_DIR/check.lock"` (`flock` on the file) for ~1 s, then writes an `item` line into the `updates` cache and releases (simulates a check finishing). Run `--upgrade` with `DOTFILES_UPDATE_LOCK_WAIT=5`. Assert the `updates` cache does not exist after the run (the upgrade removed it after the check wrote it).
  - `test_upgrade_lock_timeout_continues` — lock held for the whole run, `DOTFILES_UPDATE_LOCK_WAIT=1`. Assert exit 0, the outdated tool is upgraded, output contains `note: update check still running` (exact wording: `note: update check still running, lock not taken`).
  - `test_upgrade_reexec_keeps_lock_no_deadlock` — dotfiles behind (pattern of `test_upgrade_reexecs_once_after_pull` in `tests/test_updates_git.sh`; put the test there if its helpers are needed), `DOTFILES_UPDATE_LOCK_WAIT=2`. Assert exit 0, exactly one re-exec, and no `still running` note in the output (the re-exec reused the inherited lock instead of waiting on it).
  - `test_check_children_do_not_inherit_lock_fd` — a curl shim variant that records whether `/proc/self/fd/9` exists (pattern of the stdin probe in `tests/test_update_hook.sh`'s stub). Run `--check-updates`; assert the recorded value says fd 9 is absent.
- [ ] **Step 2: Run** — expected: the four tests FAIL.
- [ ] **Step 3: Implement**
  - `updates_upgrade_main`: unless `DOTFILES_UPGRADE_REEXEC` is set (then fd 9 is inherited from the pre-exec process and already holds the lock — do not reopen it), `mkdir -p` the cache dir, `exec 9>"$UPDATE_CACHE_DIR/check.lock"`, `flock -w "${DOTFILES_UPDATE_LOCK_WAIT:-60}" 9`; on timeout `log "note: update check still running, lock not taken"` and continue. The `exec` re-exec in `updates_dotfiles_pull_reexec` must keep fd 9 open.
  - Both mains: run the children with fd 9 closed — `updates_collect 9>&-`, and the same for the per-id `_outdated`/upgrade calls in `updates_upgrade_main` (e.g. `"${id}_outdated" 9>&-`, `updates_run_upgrade ... 9>&-`). `env_load_tools` only sources files: no redirect needed unless it spawns processes.
- [ ] **Step 4: Run** the suite — expected: all pass.
- [ ] **Step 5: Commit** `fix(updates): serialize --upgrade with the background check; do not leak the lock fd`

### Task 6: hook honours `core.sshCommand`; test the default installer path (items 8, 4)

**Files:**
- Modify: `shell/zsh/update-check.zsh` (the `GIT_SSH_COMMAND=` line and the comment above it)
- Test: `tests/test_update_hook.sh`

- [ ] **Step 1: Write the failing tests**
  - `test_hook_background_check_uses_core_sshcommand` — `HOME` has a `.gitconfig` with `core.sshCommand = ssh -i /k/custom`; no `GIT_SSH_COMMAND` in the env; stale `last-check`. Assert `env.log` has `ssh=ssh -i /k/custom -o BatchMode=yes` (prefix).
  - `test_hook_user_git_ssh_command_wins_over_core_sshcommand` — same `.gitconfig`, `HOOK_ENV=(GIT_SSH_COMMAND='ssh -p 2222')`. Assert `ssh=ssh -p 2222 -o BatchMode=yes`.
  - `test_hook_default_install_resolved_through_symlink` — build `X/shell/zsh/update-check.zsh` (copy) and `X/install.sh` (the stub) in the test home; symlink `Y/hook.zsh` → `X/shell/zsh/update-check.zsh`; run with `DOTFILES_UPDATE_TTY=1`, no `DOTFILES_INSTALL`, item cache, answer `y` (source `Y/hook.zsh`). Assert `calls.log` contains `--upgrade` (the `:A` resolution found `X/install.sh`).
- [ ] **Step 2: Run** — expected: the first test FAILS, the other two pass (behaviour exists; they lock it in).
- [ ] **Step 3: Implement** — base = `${GIT_SSH_COMMAND:-$(git config --global --get core.sshCommand 2>/dev/null)}`, falling back to `ssh` when empty; then the existing options. Keep the "never hang" comment, add one line on the precedence.
- [ ] **Step 4: Run** the suite — expected: all pass.
- [ ] **Step 5: Commit** `fix(update-hook): keep the user's core.sshCommand in the background check`

### Task 7: hook tests wait for the prompt instead of sleeping (item 10)

**Files:**
- Test: `tests/test_update_hook.sh` (`run_hook`, `test_hook_prompt_discards_typed_ahead_input`, `test_hook_lock_released_after_prompt_while_shell_lives`)

- [ ] **Step 1: Replace the fixed sleeps** (`sleep 0.3` in `run_hook`, `sleep 0.4` and `sleep 0.3` in the two tests) with a helper `hook_answer_when_prompted <outfile> <answer>`: poll `<outfile>` every 0.05 s, up to 5 s, until it contains `Update now? [Y/n]`, then print `<answer>`. The hook's stdout/stderr go to `<outfile>` instead of a command substitution; `HOUT` is read from the file afterwards. The typed-ahead test keeps its early `\n` before the wait.
- [ ] **Step 2: Run** `tests/run.sh` three times in a row — expected: all pass every time. Also run once with the CPU loaded (`( yes >/dev/null & yes >/dev/null & sleep 60; kill %1 %2 ) &` started just before, then stopped by job id) — expected: all hook tests pass.
- [ ] **Step 3: Commit** `test(update-hook): wait for the prompt instead of fixed sleeps`

### Task 8: README and user manual pass (item 7)

**Files:**
- Modify: `README.md`, `docs/user-manual.md`

- [ ] **Step 1: Restore in the manual** the details dropped from the README, each checked against the code before writing: the eza remark; `software-properties-common` needed to enable universe; `unzip` needed by bun; sudo unavailable fails loudly; how `--check` counts the settings merge; the nvm apt drift line.
- [ ] **Step 2: Deduplicate** — the agents table and the exit-code table live only in `docs/user-manual.md`; the README links to them.
- [ ] **Step 3: Document this branch's behaviour** in the manual's update-check sections: `--upgrade` waits up to 60 s for a running check (`DOTFILES_UPDATE_LOCK_WAIT`); the background check keeps `core.sshCommand`; diverged plugins are named in the detail; serena's older-backport rule and the uv-unresolvable limit.
- [ ] **Step 4: Verify** every relative link in both files resolves (`grep -o '](\([^)#]*\)' ...` and test each path exists).
- [ ] **Step 5: Commit** `docs: restore install details in the manual and drop duplicated tables`
