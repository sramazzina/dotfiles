# Issue 92 Implementation Plan: install.sh --check: clear message for an unregistered MCP server

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** In `install.sh --check` mode, log an absent MCP server whose env vars are all set as `missing: mcp <name> (not registered: run install.sh)` instead of `mcp-added: <name>`, counted as missing. Leave real run and `--dry-run` output unchanged.

**Architecture:** Modify `lib/agents.sh` in the `register_mcp` function so that when `$CHECK = 1` and the server is absent with all required env vars set, it logs `missing: mcp $name (not registered: run install.sh)` and continues, instead of running `claude mcp add` (or simulating it as `mcp-added:`) and logging `mcp-added: $name`. Update `docs/user-manual.md` if needed and add/update tests in `tests/test_install_mcp.sh`.

**Tech Stack:** Bash, jq, bats.

**Spec:** Issue #92 description and existing test structure in `tests/test_install_mcp.sh`.

## Global Constraints

- Bash scripts start with `set -euo pipefail` where applicable (library files are sourced).
- Conformance with existing codebase conventions and test suite.
- All tests and `shellcheck` must pass.

## Review Focus

- Ensure `--check` correctly identifies absent MCP servers with all env vars set as missing with the exact message `missing: mcp <name> (not registered: run install.sh)`.
- Ensure normal/real runs and dry-run behavior for absent MCP servers remain completely unchanged (`mcp-added: <name>` and actual registration).

---

### Task 1: Update `register_mcp` in `lib/agents.sh` and add test coverage

**Files:**
- Modify: `lib/agents.sh:200-218`
- Modify: `tests/test_install_mcp.sh`
- Modify: `docs/user-manual.md` (if necessary)

**Interfaces:**
- Consumes: `register_mcp` logic in `lib/agents.sh`.
- Produces: Correct log output for `--check` vs real/dry-run when an MCP server is absent.

- [ ] **Step 1: Add a failing test in `tests/test_install_mcp.sh`**

```bash
test_mcp_absent_in_check_is_missing_not_added() {
  setup_home
  run_install --check
  assert_contains "$OUT" "missing: mcp context7 (not registered: run install.sh)" "context7 missing not registered"
  assert_contains "$OUT" "missing: mcp serena (not registered: run install.sh)" "serena missing not registered"
  assert_not_contains "$OUT" "mcp-added:" "no mcp-added in check"
  # Real run still adds them
  run_install
  assert_contains "$OUT" "mcp-added: context7" "real run adds context7"
  assert_contains "$OUT" "mcp-added: serena" "real run adds serena"
}
```

- [ ] **Step 2: Run tests to verify failure**

Run: `bash tests/run.sh`
Expected: FAIL on `test_mcp_absent_in_check_is_missing_not_added` because `--check` currently logs `mcp-added:`.

- [ ] **Step 3: Modify `lib/agents.sh` to log `missing: mcp $name (not registered: run install.sh)` when `$CHECK = 1`**

In `lib/agents.sh`, right after checking that `$missing` is empty (around line 199-208):
```bash
    if [ "$CHECK" = 1 ]; then
      log "missing: mcp $name (not registered: run install.sh)"
      continue
    fi
```

- [ ] **Step 4: Run test suite and verify success**

Run: `bash tests/run.sh`
Expected: PASS

- [ ] **Step 5: Check documentation (`docs/user-manual.md`)**

Verify if `mcp-added:` or check messages are documented in `docs/user-manual.md` and update if appropriate.

- [ ] **Step 6: Run shellcheck on modified files**

Run: `shellcheck lib/agents.sh tests/test_install_mcp.sh`
Expected: No errors/warnings.

- [ ] **Step 7: Commit**

```bash
git add lib/agents.sh tests/test_install_mcp.sh docs/user-manual.md
git commit -m "feat(agents): log absent MCP server as missing in --check mode (#92)"
```
