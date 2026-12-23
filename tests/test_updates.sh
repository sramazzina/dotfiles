source "$(dirname "${BASH_SOURCE[0]}")/lib_env.sh"

# Update check (--check-updates, --upgrade, --check outdated lines). GitHub releases are fixtures served
# by the curl shim through SHIM_CURL_MAP; installed tools are shims that print a version.

test_version_newer() {
  source "$REPO_ROOT/lib/updates.sh"
  version_newer 0.44.1 0.45.0 || fail "0.44.1 -> 0.45.0 is newer"
  ! version_newer 0.45.0 v0.45.0 || fail "same version after normalization"
  ! version_newer "uv 0.5.1 (abc 2024-01-01)" 0.5.1 || fail "uv --version text, same version"
  version_newer 1.2.3 bun-v1.2.5 || fail "bun tag is newer"
  ! version_newer 1.10.0 1.9.0 || fail "1.9.0 is older than 1.10.0 (numeric, not text, order)"
  ! version_newer "" 1.0.0 || fail "no installed version is not newer"
}

test_check_updates_lists_outdated_release_tool() {
  upd_ready
  shim_bin lazygit "commit=abc123, build date=2024-01-01, build source=binaryRelease, version=0.44.1, os=linux"
  upd_lazygit v0.45.0
  run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_contains "$(cat "$CACHE/updates")" "item tool_lazygit 0.44.1 → 0.45.0" "updates line"
  assert_contains "$OUT" "outdated: tool_lazygit (0.44.1 → 0.45.0)" "summary"
  case "$(cat "$CACHE/last-check")" in ''|*[!0-9]*) fail "last-check is not a number" ;; esac
}

test_check_updates_current_tool_not_listed() {
  upd_ready
  shim_bin lazygit "commit=abc123, version=0.45.0, os=linux"
  upd_lazygit v0.45.0
  run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_not_contains "$(cat "$CACHE/updates")" "tool_lazygit" "current tool listed"
}

test_check_updates_offline_writes_last_check() {
  upd_ready
  shim_bin lazygit "version=0.44.1"
  SHIM_FAIL=curl run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_not_contains "$(cat "$CACHE/updates")" "item" "no item when offline"
  [ -s "$CACHE/last-check" ] || fail "last-check not written"
  assert_contains "$OUT" "unknown: tool_lazygit" "offline is reported"
}

test_check_updates_missing_tool_skipped() {
  upd_ready
  upd_lazygit v0.45.0
  run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_not_contains "$OUT" "tool_lazygit" "output"
  assert_not_contains "$(cat "$CACHE/updates")" "tool_lazygit" "cache"
}

test_check_updates_apt_notice() {
  upd_ready
  SHIM_APT_UPGRADABLE=12 run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_contains "$(cat "$CACHE/updates")" "note 12 apt packages upgradable (sudo apt upgrade)" "apt note"
  assert_not_contains "$(calls)" "sudo" "no sudo from the check"
  assert_not_contains "$(calls)" "apt-get" "no apt-get from the check"
}

test_check_updates_neovim_pin_notice() {
  upd_ready
  source "$REPO_ROOT/tools/neovim.sh"
  printf '#!/bin/sh\necho "NVIM v%s"\n' "$NVIM_VERSION" > "$TEST_HOME/bin/nvim"
  printf '{"tag_name":"v99.0.0","assets":[]}\n' > "$FX/nvim.json"
  printf '%s\t%s\n' 'api\.github\.com/repos/neovim/neovim/releases/latest$' "$FX/nvim.json" >> "$SHIM_CURL_MAP"
  # an installer that leaves a marker: it must never run from the update check
  printf '#!/bin/sh\ntouch "%s/nvim-installer-ran"\n' "$TEST_HOME" > "$NVIM_SCRIPT"
  run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_contains "$(cat "$CACHE/updates")" "note neovim 99.0.0 available, pinned $NVIM_VERSION" "neovim note"
  run_upd --upgrade
  assert_contains "$OUT" "note: neovim 99.0.0 available, pinned $NVIM_VERSION" "neovim note on upgrade"
  [ ! -e "$TEST_HOME/nvim-installer-ran" ] || fail "install-nvim.sh ran"
}

test_upgrade_applies_only_outdated() {
  upd_ready
  upd_tools_present
  shim_bin lazygit "version=0.44.1"
  shim_bin procs "procs 0.14.12"
  upd_lazygit v0.45.0
  upd_procs v0.14.12
  mkdir -p "$CACHE"; echo "item tool_lazygit 0.44.1 → 0.45.0" > "$CACHE/updates"
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  assert_contains "$(calls)" "download/v0.45.0/lazygit_0.45.0_linux_x86_64.tar.gz" "lazygit downloaded"
  assert_not_contains "$(calls)" "procs-v0.14.12-x86_64-linux.zip" "procs is current"
  assert_contains "$OUT" "upgraded: tool_lazygit" "log"
  [ ! -e "$CACHE/updates" ] || fail "updates not removed"
}

test_upgrade_failure_continues() {
  upd_ready
  shim_bin lazygit "version=0.44.1"
  shim_bin lazydocker "Version: 0.23.0"
  upd_lazygit v0.45.0
  upd_lazydocker v0.24.1
  grep -v 'download/v0.45.0/lazygit' "$SHIM_CURL_MAP" > "$FX/map2"; mv "$FX/map2" "$SHIM_CURL_MAP"
  run_upd --upgrade
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: tool_lazygit" "lazygit failed"
  assert_contains "$OUT" "upgraded: tool_lazydocker" "lazydocker still upgraded"
}

test_check_shows_outdated_without_changing_exit() {
  upd_ready
  make_repos_ok
  rm -f "$TEST_HOME/bin/lazygit"
  shim_bin lazygit "version=0.44.1"
  upd_lazygit v0.45.0
  SHIM_INSTALLED="$(all_pkgs) gh" run_install_clean_path --check
  assert_eq 0 "$RC" "rc: $OUT"
  assert_contains "$OUT" "outdated: tool_lazygit (0.44.1 → 0.45.0)" "outdated line"
  assert_contains "$OUT" "aligned" "still aligned"
  assert_not_contains "$OUT" "not aligned" "still aligned"
}

test_check_unknown_outdated_prints_nothing() {
  upd_ready
  make_repos_ok
  shim_bin lazygit "version=0.44.1"
  SHIM_INSTALLED="$(all_pkgs) gh" SHIM_FAIL=curl run_install_clean_path --check
  assert_not_contains "$OUT" "outdated:" "no outdated line"
  assert_not_contains "$OUT" "unknown" "no unknown line"
}

test_update_flags_exclusive() {
  upd_ready
  run_upd --upgrade --check;           assert_eq 2 "$RC" "--upgrade --check"
  run_upd --check-updates --only env;  assert_eq 2 "$RC" "--check-updates --only"
  run_upd --upgrade --dry-run;         assert_eq 2 "$RC" "--upgrade --dry-run"
  run_upd --upgrade --check-updates;   assert_eq 2 "$RC" "both modes"
  run_upd --upgrade --enable-dev "$TEST_HOME"; assert_eq 2 "$RC" "--enable-dev"
}

# hold_check_lock <seconds> [write-item]: a helper process takes check.lock and keeps it for <seconds>; with
# write-item it then writes an "item" line into the updates cache before it releases (a check that finishes).
# The helper PID is HOLDER; the EXIT trap kills and reaps it, so a failing test leaves nothing behind.
hold_check_lock() {
  local secs="$1" write="${2:-}" lock="$CACHE/check.lock" ready="$TEST_HOME/lock-ready"
  mkdir -p "$CACHE"
  (
    exec 8>"$lock"
    flock 8
    : > "$ready"
    sleep "$secs" 8>&-
    if [ -n "$write" ]; then echo "item tool_lazygit 0.44.1 → 0.45.0" > "$CACHE/updates"; fi
  ) &
  HOLDER=$!
  trap 'kill "$HOLDER" 2>/dev/null || true; wait "$HOLDER" 2>/dev/null || true; teardown_home' EXIT
  for _ in $(seq 50); do [ -e "$ready" ] && return 0; sleep 0.1; done
  fail "lock helper did not take the lock"
}

test_upgrade_waits_for_running_check() {
  upd_ready
  upd_tools_present
  hold_check_lock 1 write
  DOTFILES_UPDATE_LOCK_WAIT=5 run_upd --upgrade
  wait "$HOLDER" || true
  assert_eq 0 "$RC" "rc: $OUT"
  assert_contains "$OUT" "note: waiting for a running update check" "waiting note"
  [ ! -e "$CACHE/updates" ] || fail "the upgrade did not wait for the check, then remove the cache it wrote"
}

test_upgrade_uncontended_does_not_wait() {
  upd_ready
  upd_tools_present
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  assert_not_contains "$OUT" "waiting for a running update check" "no waiting note without a running check"
}

test_upgrade_lock_timeout_continues() {
  upd_ready
  upd_tools_present
  shim_bin lazygit "version=0.44.1"
  upd_lazygit v0.45.0
  hold_check_lock 20
  DOTFILES_UPDATE_LOCK_WAIT=1 run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  assert_contains "$OUT" "note: update check still running, lock not taken" "timeout note"
  assert_contains "$OUT" "upgraded: tool_lazygit" "the outdated tool is upgraded anyway"
}

test_check_children_do_not_inherit_lock_fd() {
  upd_ready
  shim_bin lazygit "version=0.44.1"
  upd_lazygit v0.45.0
  mv "$TEST_HOME/bin/curl" "$TEST_HOME/bin/curl.real"
  cat > "$TEST_HOME/bin/curl" <<SHIM
#!/bin/sh
if [ -e /proc/self/fd/9 ]; then echo "fd9=present" >> "$TEST_HOME/fd.log"; else echo "fd9=absent" >> "$TEST_HOME/fd.log"; fi
exec "$TEST_HOME/bin/curl.real" "\$@"
SHIM
  chmod +x "$TEST_HOME/bin/curl"
  run_upd --check-updates
  assert_eq 0 "$RC" "rc: $OUT"
  [ -s "$TEST_HOME/fd.log" ] || fail "the curl shim never ran"
  assert_not_contains "$(cat "$TEST_HOME/fd.log")" "fd9=present" "a child inherited the lock fd"
}
