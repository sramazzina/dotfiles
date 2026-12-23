source "$(dirname "${BASH_SOURCE[0]}")/lib_env.sh"

# Update check of the curl|sh tools, serena (uv tool) and nvm + Node LTS. Installed tools are shims that
# print a version; the "latest" sources (GitHub tag, vendor JSON, PyPI JSON) are fixtures served by the
# curl shim through SHIM_CURL_MAP. A real installer is never fetched: each installer URL serves "exit 0".

# home_bin <path> <body>: an executable script at <path> (under $HOME).
home_bin() { mkdir -p "$(dirname "$1")"; printf '#!/bin/sh\n%s\n' "$2" > "$1"; chmod +x "$1"; }

# map <url-regex> <fixture text>: serve <text> for URLs matching <url-regex>.
map_text() {
  local f; f="$(mktemp "$FX/fx.XXXXXX")"
  printf '%s\n' "$2" > "$f"
  printf '%s\t%s\n' "$1" "$f" >> "$SHIM_CURL_MAP"
}

# tools_world <current|behind>: every tool of this file installed at the version its source calls latest
# (current), or one patch behind (behind). Latest: uv 0.13.14, bun 1.4.5, opencode 2.5.1, herdr 0.9.5,
# hc 0.1.23, serena 2.2.0rc1 (a prerelease: PyPI info.version says 2.1.0), nvm 0.41.0, Node LTS v22.23.2.
tools_world() {
  local uv=0.13.14 bun=1.4.5 oc=2.5.1 hd=0.9.5 hc=0.1.23 se=2.2.0rc1 nvm=0.41.0 node=v22.23.2
  if [ "$1" = behind ]; then uv=0.13.13 bun=1.4.4 oc=2.5.0 hd=0.9.4 hc=0.1.22 se=2.1.0 nvm=0.40.9 node=v22.23.1; fi
  se="${SERENA_INSTALLED:-$se}"   # optional override of the installed serena
  # real outputs, checked 2026-12-11: "uv 0.10.5", "1.4.5", "opencode v2.3.2", "herdr 0.9.5", "hc 0.1.23"
  home_bin "$HOME/.local/bin/uv" "echo \"uv \$*\" >> \"$TEST_HOME/calls.log\"
case \"\$1\" in --version) echo 'uv $uv (abc 2026-12-01)' ;; tool) [ \"\$2\" != list ] || printf 'serena-agent v$se\n- serena\n- serena-hooks\n' ;; esac"
  home_bin "$HOME/.bun/bin/bun" "echo $bun"
  home_bin "$HOME/.opencode/bin/opencode" "echo 'opencode v$oc'"
  home_bin "$HOME/.local/bin/herdr" "echo 'herdr $hd'"
  home_bin "$HOME/.local/bin/herdr-core" "echo 'hc $hc'"
  # nvm stub: records every call; versions come from the environment of the run
  cat > "$HOME/.nvm/nvm.sh" <<NVM
nvm() {
  echo "nvm \$*" >> "$TEST_HOME/calls.log"
  case "\$1" in
    --version) echo "\$STUB_NVM_VERSION" ;;
    version) echo "\$STUB_NODE_LOCAL"; [ "\$STUB_NODE_LOCAL" != N/A ] || return 3 ;;
    version-remote) echo "\$STUB_NODE_REMOTE" ;;
    which) echo "\$HOME/.nvm/node/bin/node" ;;
  esac
}
NVM
  export STUB_NVM_VERSION="$nvm" STUB_NODE_LOCAL="$node" STUB_NODE_REMOTE=v22.23.2
  # latest sources
  map_text 'api\.github\.com/repos/astral-sh/uv/releases/latest$' '{"tag_name":"0.13.14","assets":[]}'
  map_text 'api\.github\.com/repos/oven-sh/bun/releases/latest$' '{"tag_name":"bun-v1.4.5","assets":[]}'
  map_text 'api\.github\.com/repos/nvm-sh/nvm/releases/latest$' '{"tag_name":"v0.41.0","assets":[]}'
  map_text 'opencode\.ai/update/api/latest/cli/npm' '{"channel":"latest","name":"cli","version":"2.5.1"}'
  map_text '^https://herdr\.dev/latest\.json' '{ "version": "0.9.5", "protocol": 22 }'
  map_text 'releases\.herdr\.dev/core/latest\.json' '{ "version": "0.1.23", "generation": 1 }'
  # PyPI: releases in upload order; the newest one is $PYPI_NEWEST (default the prerelease 2.2.0rc1, while
  # info.version says 2.1.0). 2.3.0 is yanked and uploaded last: it must never be offered.
  local rel="" k t=1
  for k in 2.0.0 2.1.0 2.2.0rc1 2.2.0rc2 2.2.0; do
    rel="$rel\"$k\":[{\"yanked\":false,\"upload_time_iso_8601\":\"2026-0$t-01T00:00:00Z\"}],"
    t=$((t + 1))
    [ "$k" != "${PYPI_NEWEST:-2.2.0rc1}" ] || break
  done
  # $PYPI_BACKPORT (optional): a non-yanked release uploaded after all the others, e.g. a 2.1.1 backport.
  [ -z "${PYPI_BACKPORT:-}" ] || rel="$rel\"$PYPI_BACKPORT\":[{\"yanked\":false,\"upload_time_iso_8601\":\"2026-08-01T00:00:00Z\"}],"
  map_text 'pypi\.org/pypi/serena-agent/json' "{\"info\":{\"version\":\"2.1.0\"},\"releases\":{$rel\"2.3.0\":[{\"yanked\":true,\"upload_time_iso_8601\":\"2026-09-01T00:00:00Z\"}]}}"
  # installers (only reached by --upgrade)
  map_text 'astral\.sh/uv/install\.sh' 'exit 0'
  map_text 'bun\.sh/install' 'exit 0'
  map_text 'opencode\.ai/v2/install' 'exit 0'
  map_text 'herdr\.dev/install\.sh' 'exit 0'
  map_text 'releases\.herdr\.dev/core/install\.sh' 'exit 0'
  map_text 'nvm-sh/nvm/v0\.41\.0/install\.sh' 'exit 0'
}

test_outdated_equal_versions_silent() {
  upd_ready
  tools_world current
  run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_not_contains "$OUT" "unknown" "every source answered (a missing fixture would hide a false pass)"
  assert_not_contains "$OUT" "outdated:" "summary"
  assert_not_contains "$(cat "$CACHE/updates")" "item" "cache"
}

test_outdated_each_tool_listed() {
  upd_ready
  tools_world behind
  run_upd --check-updates
  assert_eq 0 "$RC" "rc"
  assert_not_contains "$OUT" "unknown" "every source answered"
  local cache; cache="$(cat "$CACHE/updates")"
  assert_contains "$cache" "item tool_uv 0.13.13 → 0.13.14" "uv"
  assert_contains "$cache" "item tool_bun 1.4.4 → 1.4.5" "bun (tag bun-v1.4.5)"
  assert_contains "$cache" "item tool_opencode 2.5.0 → 2.5.1" "opencode"
  assert_contains "$cache" "item tool_herdr 0.9.4 → 0.9.5" "herdr"
  assert_contains "$cache" "item tool_herdr_core 0.1.22 → 0.1.23" "herdr-core"
  assert_contains "$cache" "item tool_serena 2.1.0 → 2.2.0rc1" "serena sees the prerelease and not the yanked 2.3.0"
  assert_contains "$cache" "item tool_nvm 0.40.9 → 0.41.0" "nvm"
  assert_contains "$cache" "item tool_node_lts 22.23.1 → 22.23.2" "node lts"
}

test_node_lts_is_checked_right_after_nvm() {
  upd_ready
  tools_world behind
  run_upd --check-updates
  local ids; ids="$(grep -o '^item [a-z_]*' "$CACHE/updates" | tr '\n' ' ')"
  case "$ids" in *"item tool_nvm item tool_node_lts "*) ;; *) fail "tool_node_lts must follow tool_nvm: $ids" ;; esac
}

test_current_curl_tools_not_reapplied() {
  # Every curl|sh tool has a real latest-version source, so none is an _always_upgrade tool: with
  # nothing outdated, --upgrade must not fetch any installer.
  upd_ready
  upd_tools_present
  tools_world current
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  local u
  for u in astral.sh/uv bun.sh/install opencode.ai/v2/install herdr.dev/install.sh releases.herdr.dev/core/install.sh nvm-sh/nvm/v0.41.0; do
    assert_not_contains "$(calls)" "$u" "installer of $u re-fetched"
  done
  assert_not_contains "$OUT" "(always)" "no always-upgrade tool"
  assert_not_contains "$(calls)" "uv tool upgrade" "serena is current"
  assert_not_contains "$(calls)" "nvm install" "node is current"
}

test_upgrade_reapplies_outdated_curl_tools() {
  upd_ready
  upd_tools_present
  tools_world behind
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  local u
  for u in astral.sh/uv/install.sh bun.sh/install opencode.ai/v2/install herdr.dev/install.sh releases.herdr.dev/core/install.sh nvm-sh/nvm/v0.41.0/install.sh; do
    assert_contains "$(calls)" "$u" "installer of $u"
  done
  assert_contains "$OUT" "upgraded: tool_uv (0.13.13 → 0.13.14)" "log"
  assert_contains "$OUT" "upgraded: tool_herdr_core (0.1.22 → 0.1.23)" "log"
}

test_node_lts_upgrade_sets_default() {
  upd_ready
  upd_tools_present
  tools_world current
  export STUB_NODE_LOCAL=v22.23.1   # only Node is behind
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  assert_eq "nvm install --lts --reinstall-packages-from=current
nvm alias default lts/*" "$(calls | grep -E '^nvm (install|alias)')" "nvm calls, in order"
  assert_contains "$OUT" "upgraded: tool_node_lts (22.23.1 → 22.23.2)" "log"
}

test_nvm_and_node_behind_moves_packages_and_default() {
  upd_ready
  upd_tools_present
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
  ( PATH="$TEST_HOME/bin:$PATH"
    . "$REPO_ROOT/lib/common.sh"; . "$REPO_ROOT/lib/github_release.sh"; . "$REPO_ROOT/tools/nvm.sh"
    tool_nvm_apply ) >/dev/null 2>&1
  assert_contains "$(calls)" "nvm install --lts" "fresh machine gets an LTS"
}

test_node_lts_without_nvm_is_silent() {
  upd_ready
  tools_world current
  rm -f "$HOME/.nvm/nvm.sh"
  run_upd --check-updates
  assert_not_contains "$OUT" "tool_node_lts" "no nvm, no node lts line"
}

test_serena_upgrade_allows_prerelease() {
  upd_ready
  upd_tools_present
  tools_world current
  home_bin "$HOME/.local/bin/uv" "echo \"uv \$*\" >> \"$TEST_HOME/calls.log\"
case \"\$1\" in --version) echo 'uv 0.13.14' ;; tool) [ \"\$2\" != list ] || printf 'serena-agent v2.1.0\n- serena\n' ;; esac"
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  assert_contains "$(calls)" "uv tool upgrade --prerelease allow serena-agent" "serena upgrade"
  assert_not_contains "$(calls)" "uv tool install" "no reinstall"
  assert_contains "$OUT" "upgraded: tool_serena (2.1.0 → 2.2.0rc1)" "log"
}

# serena sits on a prerelease: a newer prerelease or the final release of the same number is an update.
test_serena_rc_to_next_rc_is_outdated() {
  upd_ready
  PYPI_NEWEST=2.2.0rc2 tools_world current   # installed 2.2.0rc1
  run_upd --check-updates
  assert_not_contains "$OUT" "unknown" "sources answered"
  assert_contains "$(cat "$CACHE/updates")" "item tool_serena 2.2.0rc1 → 2.2.0rc2" "rc1 -> rc2"
}

test_serena_rc_to_final_is_outdated() {
  upd_ready
  PYPI_NEWEST=2.2.0 tools_world current   # installed 2.2.0rc1
  run_upd --check-updates
  assert_not_contains "$OUT" "unknown" "sources answered"
  assert_contains "$(cat "$CACHE/updates")" "item tool_serena 2.2.0rc1 → 2.2.0" "rc1 -> final"
}

test_serena_same_prerelease_silent() {
  upd_ready
  tools_world current   # installed 2.2.0rc1, newest upload 2.2.0rc1
  run_upd --check-updates
  assert_not_contains "$OUT" "unknown" "sources answered"
  assert_not_contains "$(cat "$CACHE/updates")" "tool_serena" "equal prerelease"
}

test_serena_older_backport_upload_not_outdated() {
  upd_ready
  SERENA_INSTALLED=2.2.0 PYPI_NEWEST=2.2.0 PYPI_BACKPORT=2.1.1 tools_world current   # 2.1.1 uploaded last
  run_upd --check-updates
  assert_not_contains "$OUT" "unknown" "sources answered"
  assert_not_contains "$OUT" "outdated: tool_serena" "older backport is no update"
  assert_not_contains "$(cat "$CACHE/updates")" "item tool_serena" "cache"
}

# The _always_upgrade path (no tool uses it today): a synthetic id, driven in-process.
test_always_upgrade_id_reapplied_and_never_checked() {
  upd_ready
  source "$REPO_ROOT/lib/common.sh"; source "$REPO_ROOT/lib/env.sh"
  source "$REPO_ROOT/lib/github_release.sh"; source "$REPO_ROOT/lib/updates.sh"
  export APT_CMD="$TEST_HOME/bin/apt"   # the shim: never the host's apt
  CHECK=0 DRY_RUN=0 FAILED=0 LOG_STATUS=""
  env_load_tools() { :; }
  updates_build_ids() { UPDATE_IDS=(tool_x); }
  tool_x_always_upgrade() { :; }
  tool_x_apply() { echo "tool_x installer fetched" >> "$TEST_HOME/calls.log"; }
  local out
  out="$(updates_collect)"
  assert_eq "" "$out" "--check-updates never lists an always-upgrade id"
  out="$(updates_upgrade_main 2>&1)"
  assert_contains "$out" "upgraded: tool_x (always)" "log"
  assert_contains "$(calls)" "tool_x installer fetched" "installer re-run with nothing outdated"
}

# "Cannot tell" for the vendor-JSON endpoints: an answer we cannot read is "unknown", never an item.
# Each row: tool id, URL regex of its version endpoint, its installed-binary shim.
VENDOR_JSON_TOOLS="tool_herdr|^https://herdr\\.dev/latest\\.json|\$HOME/.local/bin/herdr
tool_herdr_core|releases\\.herdr\\.dev/core/latest\\.json|\$HOME/.local/bin/herdr-core
tool_opencode|opencode\\.ai/update/api/latest/cli/npm|\$HOME/.opencode/bin/opencode"

# map_text_first <url-regex> <text>: like map_text, but wins over the entries already in the map
# (the curl shim serves the first match).
map_text_first() {
  local old; old="$(cat "$SHIM_CURL_MAP")"
  : > "$SHIM_CURL_MAP"
  map_text "$1" "$2"
  printf '%s\n' "$old" >> "$SHIM_CURL_MAP"
}

# assert_unknown_not_item <id>: the run succeeded, reported "unknown: <id>" and cached no item for it.
assert_unknown_not_item() {
  assert_eq 0 "$RC" "$1 rc: $OUT"
  assert_contains "$OUT" "unknown: $1" "$1 reported as unknown"
  assert_not_contains "$(cat "$CACHE/updates")" "item $1 " "$1 no cache item"
}

# vendor_row_cleanup: remove this row's home before the next row sets up a new one (TMPDIR pointed into it).
vendor_row_cleanup() { teardown_home; unset TMPDIR; }

test_vendor_json_curl_failure_unknown() {
  local id re bin
  while IFS='|' read -r id re bin; do
    upd_ready
    tools_world current
    SHIM_FAIL=curl run_upd --check-updates
    assert_unknown_not_item "$id"
    vendor_row_cleanup
  done <<< "$VENDOR_JSON_TOOLS"
}

test_vendor_json_null_version_unknown() {
  local id re bin
  while IFS='|' read -r id re bin; do
    upd_ready
    tools_world current
    map_text_first "$re" '{"version":null}'
    run_upd --check-updates
    assert_unknown_not_item "$id"
    vendor_row_cleanup
  done <<< "$VENDOR_JSON_TOOLS"
}

test_vendor_json_missing_version_unknown() {
  local id re bin
  while IFS='|' read -r id re bin; do
    upd_ready
    tools_world current
    map_text_first "$re" '{}'
    run_upd --check-updates
    assert_unknown_not_item "$id"
    vendor_row_cleanup
  done <<< "$VENDOR_JSON_TOOLS"
}

test_vendor_unparsable_installed_version_unknown() {
  local id re bin
  while IFS='|' read -r id re bin; do
    upd_ready
    tools_world current
    home_bin "$(eval echo "$bin")" "echo '${id#tool_} dev-build'"
    run_upd --check-updates
    assert_unknown_not_item "$id"
    vendor_row_cleanup
  done <<< "$VENDOR_JSON_TOOLS"
}
