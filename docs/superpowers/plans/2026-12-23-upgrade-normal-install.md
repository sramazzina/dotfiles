# `--upgrade` Always Runs the Normal Install — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `install.sh --upgrade` runs the normal install (`env_main` + `agents_main`) exactly once on every run, not only in the run restarted after its own pull.

**Architecture:** In `updates_upgrade_main` (`lib/updates.sh`), handle the `dotfiles` id before the other ids (a successful pull `exec`s the restarted run, as today); then always run `env_main 9>&- || return "$?"` and `agents_main 9>&-`; then the remaining ids, the `_always_upgrade` loop and the notices, unchanged.

**Tech Stack:** Bash, the repo's own test runner (`bash tests/run.sh`, hermetic PATH shims, real git on throwaway repos in `tests/test_updates_git.sh`), shellcheck.

**Spec:** `docs/superpowers/specs/2026-12-23-upgrade-normal-install-design.md`

**Issue:** #98 (single task; the plan's one task is the issue).

## Global Constraints

- The normal install runs once per `--upgrade`: with a pull, only in the restarted run (`DOTFILES_UPGRADE_REEXEC` set), from the new code.
- Order unchanged: normal install, then upgrades, then `note:` lines, then the cache removal.
- `env_main` failure keeps today's handling: `--upgrade` returns its status (gate failure → 2). `agents_main` failure keeps today's handling (no early return).
- Every child keeps `9>&-` (the lock fd is not inherited).
- No change to `--check`, `--check-updates`, the background check, the shell prompt, or any component's upgrade method.
- Entry-point and library rules of the repo: library files have no side effects when sourced.

## Review Focus

1. **Existing `--upgrade` tests in `tests/test_updates.sh` and `tests/test_updates_tools.sh` that assert the exit code or exact output.** `upd_ready` removes lazygit, lazydocker, procs, glow and tree-sitter, so the normal install now tries to install them with no fixture: new `failed:` lines and exit 1 can appear. Expected: each affected test still checks the behaviour it was written for; adapt the fixture (make the tool present or give it a fixture) rather than dropping the assertion. List every test changed and why in the report.
2. **A tool that is not installed.** Before: `--upgrade` left it out silently (unless a pull happened). After: the normal install installs it, as it already did after a pull. Expected and documented; the user manual sentence "Components that are not installed are left out silently" must be corrected.
3. **Pull skipped** (checkout not on `main`, dirty, diverged) **and pull failed** (`failed: dotfiles`): the normal install still runs, from the current code.
4. **Double run with a pull:** the old process must not run the normal install before the `exec` (it would run twice, once with old code).
5. **Gate failure** (unsupported OS) on a run without a pull: `--upgrade` returns 2 before any upgrade, as the restarted run does today.

---

### Task 1: Always run the normal install in `--upgrade` (#98)

**Files:**
- Modify: `lib/updates.sh` (`updates_upgrade_main`, about lines 215–262)
- Test: `tests/test_updates_git.sh` (new tests next to `test_upgrade_reexec_runs_normal_install_first`), plus adaptations in `tests/test_updates.sh` / `tests/test_updates_tools.sh` if Review Focus 1 bites
- Docs: `docs/user-manual.md` ("What `--upgrade` does" and "What `--upgrade` does with the other components", the `Update now?` table row, troubleshooting rows that assume the install runs only after a pull), `README.md` only if it describes this behaviour

**Interfaces:**
- Consumes: `env_main`, `agents_main`, `updates_dotfiles_skip_reason`, `updates_dotfiles_pull_reexec`, `dotfiles_outdated`, `updates_id_active`, `updates_run_upgrade` (unchanged signatures).
- Produces: no new public function. A private helper (e.g. `updates_upgrade_dotfiles`) is allowed if it keeps `updates_upgrade_main` readable; name it in the report.

- [ ] **Step 1: Write the failing tests** in `tests/test_updates_git.sh` (use `git_ready`, `run_upd`, `shim_bin`; a "normal install ran" marker is the `platform:` line that `env_main` logs once, or an `unchanged:` line — pick one and use it consistently):

  - `test_upgrade_current_checkout_runs_normal_install`: `git_ready`, no upstream commits; give one env tool an applicable drift (e.g. a `nvim` shim reporting `NVIM v0.10.4`, with the `NVIM_SCRIPT` stub of `tests/lib_env.sh`); `run_upd --upgrade`. Assert: the normal-install marker appears exactly once; the `nvim-script -v <pin> --remove-apt` call is in `calls.log`; `changed: tool_neovim` is in the output.
  - `test_upgrade_with_pull_runs_normal_install_once`: `git_ready`, `mark_install`; `run_upd --upgrade`. Assert: `REEXEC-MARK` once and the normal-install marker exactly once, after `REEXEC-MARK`.
  - `test_upgrade_skipped_pull_still_runs_normal_install`: checkout on a non-`main` branch (or dirty) so `skipped: dotfiles (...)` is logged; assert the marker appears exactly once.
  - `test_upgrade_gate_failure_stops_before_upgrades`: no pull; unsupported OS (`write_os_release` with an unsupported id); assert exit code 2 and no `upgraded:` line.

- [ ] **Step 2: Run them and see them fail**

  Run: `bash tests/run.sh` in the foreground (no background polling). Expected: the first, third and fourth new tests FAIL (no normal install without a pull); the second may already pass (it guards against a double run).

- [ ] **Step 3: Change `updates_upgrade_main`** as in Architecture: process `dotfiles` first (same skip / outdated / pull-and-exec logic and messages as today; in the restarted run it is still skipped), then `env_main 9>&- || return "$?"` and `agents_main 9>&-` unconditionally, then the loop over the other ids (excluding `dotfiles`), the `_always_upgrade` loop and the notices unchanged. Update the comments that say the normal install runs only after the re-exec.

- [ ] **Step 4: Run the suite**

  Run: `bash tests/run.sh > <scratchpad>/suite98.log 2>&1; echo exit $?`, then count `^PASS` / `^FAIL`. Expected: exit 0, 0 FAIL, PASS = 377 + the new tests. Fix any existing test hit by Review Focus 1 by adapting its fixture, not by deleting assertions.

- [ ] **Step 5: shellcheck** on `lib/updates.sh` and every changed test file; no finding new versus `main` (`git show main:<file> | shellcheck -`).

- [ ] **Step 6: Docs.** User manual: `--upgrade` first runs the normal install (installs what is missing, fixes applicable drift, links, settings, MCP), then upgrades what is outdated; with a pull it does this after the restart, once; correct "Components that are not installed are left out silently" (the normal install installs them); `Update now?` row if it describes the steps; troubleshooting rows that say the install runs only after a pull. README only if it describes this.

- [ ] **Step 7: Commit** (one commit, no co-author, no footer):

  ```bash
  git add lib/updates.sh tests/ docs/user-manual.md   # README.md if changed
  git commit -m "fix(upgrade): always run the normal install (#98)"
  ```
