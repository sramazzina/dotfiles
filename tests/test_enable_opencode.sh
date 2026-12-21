# Tests for install.sh --enable-opencode (issue #89).

A=openrouter/vendor-a/model-a
W=openrouter/vendor-b/model-b
T="$REPO_ROOT/agents/opencode/config.template.json"
RESTART='Restart opencode to load the new configuration: opencode service restart'

setup_opencode() { # home with the agents component installed, a repo, and an opencode stub
  setup_home
  printf '#!/usr/bin/env bash\n[ "$1" = models ] && printf "%%s\\n" "%s" "%s"\nexit 0\n' "$A" "$W" > "$TEST_HOME/bin/opencode"
  chmod +x "$TEST_HOME/bin/opencode"
  run_install
  P="$TEST_HOME/proj"; CFG="$P/.opencode/opencode.json"
  mkdir -p "$P"; git init -q "$P"
}

# Run --enable-opencode on a PATH that has no opencode binary (the host may have one).
run_opencode_no_binary() {
  local sb="$TEST_HOME/cleanbin"
  mkdir -p "$sb"
  ln -s /usr/bin/* "$sb"/ 2>/dev/null || true
  if [ ! -L /bin ]; then ln -s /bin/* "$sb"/ 2>/dev/null || true; fi
  rm -f "$sb/opencode" "$TEST_HOME/bin/opencode"
  set +e
  # shellcheck disable=SC2034 # read by the calling test
  OUT="$(env PATH="$TEST_HOME/bin:$sb" CONTEXT7_API_KEY=dummy "$REPO_ROOT/install.sh" "$@" 2>&1)"
  # shellcheck disable=SC2034 # read by the calling test
  RC=$?
  set -e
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

test_enable_opencode_managed_keys_come_from_the_template() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq "architect $A" "$(jq -r '[.default_agent, .model] | join(" ")' "$CFG")" "default agent and model"
  assert_eq "$(jq -c '.config.plugins' "$T")" "$(jq -c .plugins "$CFG")" "plugin pin comes from the template"
  assert_eq '["--context","ide"]' "$(jq -c '.mcp.servers.serena.command[2:4]' "$CFG")" "serena uses the opencode args"
  assert_eq '["serena","start-mcp-server"]' "$(jq -c '.mcp.servers.serena.command[0:2]' "$CFG")" "serena command and first arg"
  assert_eq 'https://mcp.context7.com/mcp false' "$(jq -r '.mcp.servers.context7 | [.url, .oauth] | join(" ")' "$CFG")" "remote url and oauth"
  assert_eq 'context7 serena' "$(jq -r '.mcp.servers | keys | join(" ")' "$CFG")" "no other server (no codemode)"
}

test_enable_opencode_reminder_and_no_secret() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_contains "$OUT" "created: $CFG" "created line"
  assert_eq "$RESTART" "$(printf '%s\n' "$OUT" | tail -n 1)" "reminder is the last line"
  assert_not_contains "$OUT" dummy "secret in output"
}

test_enable_opencode_policy_is_last() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  local policy sub n agent
  policy="$(jq -c .policy "$T")"
  sub="$(jq -c '.policy + .subagentPolicy' "$T")"
  assert_eq "$policy" "$(jq -c .permissions "$CFG")" "top-level permissions"
  n="$(jq '.policy | length' "$T")"
  assert_eq "$policy" "$(jq -c ".agents.architect.permissions[-$n:]" "$CFG")" "architect ends with policy"
  n="$(jq '(.policy + .subagentPolicy) | length' "$T")"
  for agent in general explore reviewer; do
    assert_eq "$sub" "$(jq -c ".agents.$agent.permissions[-$n:]" "$CFG")" "$agent ends with policy + subagentPolicy"
  done
  for agent in architect general explore reviewer; do
    # the template's own rules stay in front of the appended ones
    assert_eq "$(jq -c ".config.agents.$agent.permissions" "$T")" \
      "$(jq -c ".agents.$agent.permissions[0:$(jq ".config.agents.$agent.permissions | length" "$T")]" "$CFG")" "$agent keeps its template rules first"
  done
  assert_eq null "$(jq -c '.agents.title.permissions' "$CFG")" "title has no permissions"
}

test_enable_opencode_rerun_keeps_values() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W" --lang bash
  run_install --enable-opencode "$P" --architect other/x
  assert_eq 0 "$RC" "rc"
  assert_eq "other/x $W $W other/x $W other/x" \
    "$(jq -r '[.agents[("architect","general","explore","reviewer","title")].model, .model] | join(" ")' "$CFG")" "architect changes, worker stays"
  assert_eq '"~/.dotfiles/languages/bash.md"' "$(jq -c '.instructions[-1]' "$CFG")" "language kept"
  run_install --enable-opencode "$P"
  assert_eq 0 "$RC" "rc without flags"
  assert_contains "$OUT" "unchanged: $CFG" "re-apply without flags changes nothing"
}

test_enable_opencode_lang_replaces_list() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W" --lang bash
  run_install --enable-opencode "$P" --lang java --lang java
  assert_eq 0 "$RC" "rc"
  assert_eq '["~/.dotfiles/agents/shared/roles.md","~/.dotfiles/agents/opencode/binding.md","~/.dotfiles/profiles/dev.md","~/.dotfiles/agents/shared/dev-tools.md","~/.dotfiles/languages/java.md"]' \
    "$(jq -c .instructions "$CFG")" "only java, listed once"
}

test_enable_opencode_idempotent() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W" --lang bash
  run_install --enable-opencode "$P" --architect "$A" --worker "$W" --lang bash
  assert_eq 0 "$RC" "rc"
  assert_contains "$OUT" "unchanged: $CFG" "unchanged"
  assert_not_contains "$OUT" "backed-up" "no backup"
  assert_not_contains "$OUT" "appended" "no second exclude line"
  assert_eq 1 "$(grep -cxF '**/.opencode/opencode.json' "$P/.git/info/exclude")" "config exclude lines"
  assert_eq 1 "$(grep -cxF '.superpowers/' "$P/.git/info/exclude")" "superpowers exclude lines"
  assert_eq opencode.json "$(ls -A "$P/.opencode")" "no temporary file left behind"
}

test_enable_opencode_change_backs_up() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  local old copy
  old="$(cat "$CFG")"
  run_install --enable-opencode "$P" --architect other/x
  assert_contains "$OUT" "backed-up: $CFG -> " "backup line"
  copy="$(printf '%s\n' "$OUT" | sed -n "s|^backed-up: $CFG -> ||p")"
  assert_eq "$old" "$(cat "$copy")" "the backup holds the old content"
}

test_enable_opencode_keeps_foreign_content() {
  setup_opencode
  mkdir -p "$P/.opencode"
  cat > "$CFG" <<'JSON'
{"theme":"dark",
 "agents":{"mine":{"mode":"subagent"},"explore":{"model":"stale/model"}},
 "mcp":{"servers":{"x":{"type":"local","command":["x"]},"serena":{"type":"local","command":["stale"]}}},
 "instructions":["~/.dotfiles/old.md","/abs/own.md"],
 "plugins":["superpowers@old","other@1"]}
JSON
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_eq dark "$(jq -r .theme "$CFG")" "foreign key"
  assert_eq subagent "$(jq -r .agents.mine.mode "$CFG")" "foreign agent"
  assert_eq '["x"]' "$(jq -c .mcp.servers.x.command "$CFG")" "foreign mcp server"
  assert_eq serena "$(jq -r '.mcp.servers.serena.command[0]' "$CFG")" "managed mcp server replaced"
  assert_eq "$W" "$(jq -r .agents.explore.model "$CFG")" "managed agent replaced"
  assert_eq '"/abs/own.md"' "$(jq -c '.instructions[0]' "$CFG")" "foreign instruction first"
  assert_eq 0 "$(jq '[.instructions[] | select(. == "~/.dotfiles/old.md")] | length' "$CFG")" "stale managed instruction dropped"
  assert_eq '"other@1"' "$(jq -c '.plugins[0]' "$CFG")" "foreign plugin first"
  assert_eq 2 "$(jq '.plugins | length' "$CFG")" "old superpowers entry replaced"
  assert_eq "$(jq -c '.config.plugins[0]' "$T")" "$(jq -c '.plugins[1]' "$CFG")" "managed plugin last"
}

test_enable_opencode_does_not_touch_committed_config() {
  setup_opencode
  printf '{"model":"committed/model"}\n' > "$P/opencode.json"
  git -C "$P" add opencode.json
  local before; before="$(sha256sum "$P/opencode.json")"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_eq "$before" "$(sha256sum "$P/opencode.json")" "committed config unchanged"
}

test_enable_opencode_tracked_file_refused() {
  setup_opencode
  mkdir -p "$P/.opencode"
  printf '{"theme":"x"}\n' > "$CFG"
  git -C "$P" add -f .opencode/opencode.json
  local excl before
  excl="$(cat "$P/.git/info/exclude")"; before="$(cat "$CFG")"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: $CFG (tracked by git)" "message"
  assert_eq "$before" "$(cat "$CFG")" "file untouched"
  assert_eq "$excl" "$(cat "$P/.git/info/exclude")" "exclude untouched"
}

test_enable_opencode_invalid_json_untouched() {
  setup_opencode
  mkdir -p "$P/.opencode"
  local content
  for content in '{not json' '[1,2]'; do
    printf '%s' "$content" > "$CFG"
    run_install --enable-opencode "$P" --architect "$A" --worker "$W"
    assert_eq 1 "$RC" "rc for $content"
    assert_contains "$OUT" "failed: $CFG (invalid JSON; left untouched)" "message for $content"
    assert_eq "$content" "$(cat "$CFG")" "file untouched for $content"
  done
  assert_eq opencode.json "$(ls -A "$P/.opencode")" "nothing else written"
  if grep -q 'opencode.json' "$P/.git/info/exclude"; then fail "exclude written despite the failure"; fi
}

test_enable_opencode_symlinked_file() {
  setup_opencode
  mkdir -p "$P/.opencode" "$TEST_HOME/real"
  printf '{"theme":"dark"}\n' > "$TEST_HOME/real/oc.json"
  ln -s "$TEST_HOME/real/oc.json" "$CFG"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  [ -L "$CFG" ] || fail "the link survives"
  assert_eq dark "$(jq -r .theme "$TEST_HOME/real/oc.json")" "written through the link"
  assert_eq "$A" "$(jq -r .agents.architect.model "$TEST_HOME/real/oc.json")" "target updated"
  rm "$CFG"; ln -s "$TEST_HOME/real/missing.json" "$CFG"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc for a dangling link"
  assert_contains "$OUT" "failed: $CFG (dangling symlink" "dangling message"
  [ ! -e "$TEST_HOME/real/missing.json" ] || fail "nothing created behind a dangling link"
}

test_enable_opencode_missing_agents_link_stops() {
  setup_opencode
  rm "$HOME/.config/opencode/AGENTS.md"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: opencode rules (~/.config/opencode/AGENTS.md missing; run install.sh --only agents)" "message"
  [ ! -e "$P/.opencode" ] || fail "nothing written"
  XDG_CONFIG_HOME="$TEST_HOME/xdg" run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc with XDG_CONFIG_HOME"
  assert_contains "$OUT" "failed: opencode rules ($TEST_HOME/xdg/opencode/AGENTS.md missing; run install.sh --only agents)" "XDG message"
  [ ! -e "$P/.opencode" ] || fail "nothing written with XDG"
}

test_enable_opencode_stale_anchor_stops() {
  setup_opencode
  rm "$HOME/.dotfiles"; mkdir -p "$HOME/.dotfiles"
  local before; before="$(cat "$P/.git/info/exclude")"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: ~/.dotfiles/agents/shared/roles.md missing (update ~/.dotfiles)" "message"
  [ ! -e "$P/.opencode" ] || fail "nothing written"
  assert_eq "$before" "$(cat "$P/.git/info/exclude")" "exclude untouched"
}

test_enable_opencode_model_not_listed_warns() {
  setup_opencode
  run_install --enable-opencode "$P" --architect "$A#high" --worker unknown/vendor/m
  assert_eq 0 "$RC" "rc"
  assert_contains "$OUT" "skipped: model check (unknown/vendor/m not listed by opencode)" "warning"
  assert_not_contains "$OUT" "$A" "a listed model with a variant does not warn"
  assert_eq unknown/vendor/m "$(jq -r .agents.general.model "$CFG")" "written anyway"
}

test_enable_opencode_without_opencode_binary() {
  setup_opencode
  run_opencode_no_binary --enable-opencode "$P" --architect unknown/a --worker unknown/b
  assert_eq 0 "$RC" "rc"
  assert_not_contains "$OUT" "model check" "no warning"
  assert_eq unknown/a "$(jq -r .agents.architect.model "$CFG")" "written"
}

test_enable_opencode_key_unset_warns() {
  setup_opencode
  NO_CONTEXT7_KEY=1 run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_contains "$OUT" "skipped: mcp context7 key (env CONTEXT7_API_KEY unset)" "warning"
  assert_eq '{env:CONTEXT7_API_KEY}' "$(jq -r '.mcp.servers.context7.headers.CONTEXT7_API_KEY' "$CFG")" "reference written"
}

test_enable_opencode_variant_model() {
  setup_opencode
  run_install --enable-opencode "$P" --architect openrouter/a/b#high --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_eq openrouter/a/b#high "$(jq -r .agents.architect.model "$CFG")" "variant written as given"
}

test_enable_opencode_usage_errors() {
  setup_opencode
  local m
  expect_usage() { # <label> <args...>
    local label="$1"; shift
    run_install "$@"
    assert_eq 2 "$RC" "rc: $label"
    [ ! -e "$P/.opencode" ] || fail "written: $label"
  }
  expect_usage "no such directory" --enable-opencode "$TEST_HOME/nope" --architect "$A" --worker "$W"
  expect_usage "no models" --enable-opencode "$P"
  expect_usage "worker missing" --enable-opencode "$P" --architect "$A"
  expect_usage "architect missing" --enable-opencode "$P" --worker "$W"
  for m in nomodel /x a/ 'a b/c' a/b# a/b#c#d a#x/b 'a/b c'; do
    expect_usage "bad architect '$m'" --enable-opencode "$P" --architect "$m" --worker "$W"
    expect_usage "bad worker '$m'" --enable-opencode "$P" --architect "$A" --worker "$m"
  done
  expect_usage "empty model" --enable-opencode "$P" --architect "" --worker "$W"
  expect_usage "unknown language" --enable-opencode "$P" --architect "$A" --worker "$W" --lang nope
  expect_usage "--architect alone" --architect "$A"
  expect_usage "--worker alone" --worker "$W"
  expect_usage "with --enable-dev" --enable-opencode "$P" --architect "$A" --worker "$W" --enable-dev "$P"
  expect_usage "with --only" --enable-opencode "$P" --architect "$A" --worker "$W" --only agents
  expect_usage "with --check" --enable-opencode "$P" --architect "$A" --worker "$W" --check
  expect_usage "with --check-updates" --enable-opencode "$P" --architect "$A" --worker "$W" --check-updates
  expect_usage "with --upgrade" --enable-opencode "$P" --architect "$A" --worker "$W" --upgrade
  # a value read back from an existing file goes through the same validation
  mkdir -p "$P/.opencode"
  printf '{"agents":{"architect":{"model":"bad model"},"general":{"model":"%s"}}}\n' "$W" > "$CFG"
  run_install --enable-opencode "$P"
  assert_eq 2 "$RC" "rc: bad architect in the file"
  assert_eq "bad model" "$(jq -r .agents.architect.model "$CFG")" "file untouched"
}

test_enable_opencode_dry_run_writes_nothing() {
  setup_opencode
  local before; before="$(cat "$P/.git/info/exclude")"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W" --lang bash --dry-run
  assert_eq 0 "$RC" "rc"
  [ ! -e "$P/.opencode" ] || fail "no .opencode directory"
  assert_eq "$before" "$(cat "$P/.git/info/exclude")" "exclude unchanged"
  assert_contains "$OUT" "DRY-RUN created: $CFG" "file action"
  assert_contains "$OUT" "DRY-RUN appended: " "exclude action"
  assert_eq "$RESTART" "$(printf '%s\n' "$OUT" | grep -v '^DRY-RUN ')" "only the reminder is not prefixed"
}

test_enable_opencode_subdir_of_repo_is_ignored() {
  setup_opencode
  local app="$P/sub/app"
  mkdir -p "$app"
  run_install --enable-opencode "$app" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  [ -f "$app/.opencode/opencode.json" ] || fail "file written in the subdirectory"
  mkdir -p "$app/.superpowers"; : > "$app/.superpowers/note"
  assert_eq "" "$(git -C "$P" status --porcelain)" "git status"
}

test_enable_opencode_path_with_spaces() {
  setup_opencode
  local d="$TEST_HOME/my proj"
  mkdir -p "$d"; git init -q "$d"
  run_install --enable-opencode "$d" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  [ -f "$d/.opencode/opencode.json" ] || fail "file written"
  assert_eq "" "$(git -C "$d" status --porcelain)" "git status"
}

test_enable_opencode_not_git() {
  setup_opencode
  mkdir "$TEST_HOME/plain"
  run_install --enable-opencode "$TEST_HOME/plain" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_contains "$OUT" "skipped: ignore (not a git repo)" "skip"
  [ -f "$TEST_HOME/plain/.opencode/opencode.json" ] || fail "file written"
}

# A managed container of the wrong type is a clean failure, never a silent rewrite.
test_enable_opencode_wrong_container_type_untouched() {
  setup_opencode
  mkdir -p "$P/.opencode"
  local content excl
  excl="$(cat "$P/.git/info/exclude")"
  for content in '{"plugins":{"a":1}}' '{"instructions":{"k":"~/.dotfiles/x","j":"mine"}}' \
    '{"plugins":false}' '{"instructions":"x"}' '{"agents":[1]}' '{"agents":false}' \
    '{"mcp":[1]}' '{"mcp":"x"}' '{"mcp":{"servers":"x"}}' '{"mcp":{"servers":false}}'; do
    printf '%s' "$content" > "$CFG"
    run_install --enable-opencode "$P" --architect "$A" --worker "$W"
    assert_eq 1 "$RC" "rc for $content"
    assert_contains "$OUT" "failed: $CFG (merge)" "message for $content"
    assert_eq "$content" "$(cat "$CFG")" "file untouched for $content"
    assert_eq "$excl" "$(cat "$P/.git/info/exclude")" "exclude untouched for $content"
  done
}

# A relative project path must not make the backup leave the backup directory (the ".." parts cancel it).
test_enable_opencode_relative_path_backs_up_inside_the_backup_dir() {
  setup_opencode
  local w="$TEST_HOME/work" decoy="$TEST_HOME/proj/.opencode" old copy
  mkdir -p "$w/x/y" "$decoy"; git init -q "$w/proj"
  printf '{"decoy":true}\n' > "$decoy/opencode.json"
  cd "$w/x/y"
  run_install --enable-opencode ../../proj --architect "$A" --worker "$W"
  old="$(cat "$w/proj/.opencode/opencode.json")"
  run_install --enable-opencode ../../proj --architect other/x
  assert_eq 0 "$RC" "rc"
  assert_eq '{"decoy":true}' "$(jq -c . "$decoy/opencode.json")" "the unrelated file is unchanged"
  assert_contains "$OUT" "changed: $w/proj/.opencode/opencode.json" "absolute path in the message"
  copy="$(printf '%s\n' "$OUT" | sed -n "s|^backed-up: $w/proj/.opencode/opencode.json -> ||p")"
  case "$copy" in "$HOME"/.dotfiles-backups/*) ;; *) fail "backup outside the backup dir: $copy" ;; esac
  assert_eq "$old" "$(cat "$copy")" "the backup holds the old content"
  assert_eq other/x "$(jq -r .agents.architect.model "$w/proj/.opencode/opencode.json")" "the right file changed"
}

# Only the dotfiles AGENTS.md carries the universal rules; another file at that path means they never load.
test_enable_opencode_foreign_agents_file_stops() {
  setup_opencode
  local link="$HOME/.config/opencode/AGENTS.md" before
  rm "$link"; printf 'my own rules\n' > "$link"
  before="$(cat "$P/.git/info/exclude")"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: opencode rules (~/.config/opencode/AGENTS.md is not the dotfiles AGENTS.md; run install.sh --only agents)" "message"
  [ ! -e "$P/.opencode" ] || fail "nothing written"
  assert_eq "$before" "$(cat "$P/.git/info/exclude")" "exclude untouched"
  # a copy with the same content is accepted
  rm "$link"; cp "$REPO_ROOT/AGENTS.md" "$link"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc for a copy of the file"
}

# A symlink that is not tracked may point at a tracked file: the personal models must not go into it.
test_enable_opencode_symlink_to_tracked_file_refused() {
  setup_opencode
  mkdir -p "$P/.opencode" "$P/shared"
  printf '{"theme":"x"}\n' > "$P/shared/oc.json"
  git -C "$P" add shared/oc.json
  ln -s ../shared/oc.json "$CFG"
  local before; before="$(cat "$P/shared/oc.json")"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: $CFG (tracked by git)" "message"
  assert_eq "$before" "$(cat "$P/shared/oc.json")" "tracked target untouched"
}

test_enable_opencode_tracked_file_refused_in_subdirectory() {
  setup_opencode
  local app="$P/sub/app"
  mkdir -p "$app/.opencode"
  printf '{"theme":"x"}\n' > "$app/.opencode/opencode.json"
  git -C "$P" add -f sub/app/.opencode/opencode.json
  run_install --enable-opencode "$app" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: $app/.opencode/opencode.json (tracked by git)" "message"
  assert_eq '{"theme":"x"}' "$(cat "$app/.opencode/opencode.json")" "file untouched"
}

test_enable_opencode_git_worktree_stays_clean() {
  setup_opencode
  git -C "$P" -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
  git -C "$P" worktree add -q "$TEST_HOME/wt" -b wt
  run_install --enable-opencode "$TEST_HOME/wt" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  [ -f "$TEST_HOME/wt/.opencode/opencode.json" ] || fail "file written in the worktree"
  mkdir -p "$TEST_HOME/wt/.superpowers"; : > "$TEST_HOME/wt/.superpowers/note"
  assert_eq "" "$(git -C "$TEST_HOME/wt" status --porcelain)" "git status of the worktree"
}

test_enable_opencode_project_gitignore_already_ignores_it() {
  setup_opencode
  printf '.opencode/\n.superpowers/\n' > "$P/.gitignore"
  git -C "$P" add .gitignore
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_contains "$OUT" "unchanged: ignore (**/.opencode/opencode.json already ignored)" "no exclude line needed"
  assert_not_contains "$OUT" "appended" "exclude untouched"
  assert_eq "" "$(git -C "$P" status --porcelain | grep -v '^A  .gitignore')" "git status"
}

# opencode reads the provider list from the project's own config, so the model check runs there.
test_enable_opencode_models_runs_in_the_project_dir() {
  setup_opencode
  # shellcheck disable=SC2016 # the stub's source is literal text
  printf '#!/usr/bin/env bash\n[ "$1" = models ] && pwd > "%s/models.cwd" && printf "%%s\\n" "%s" "%s"\nexit 0\n' "$TEST_HOME" "$A" "$W" > "$TEST_HOME/bin/opencode"
  mkdir "$TEST_HOME/elsewhere"; cd "$TEST_HOME/elsewhere"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  assert_eq "$P" "$(cat "$TEST_HOME/models.cwd")" "directory of opencode models"
}

# The rules come from ~/.dotfiles, never from the clone that runs the command.
test_enable_opencode_installed_copy_may_differ_from_the_running_clone() {
  setup_opencode
  rm "$HOME/.dotfiles" "$HOME/.config/opencode/AGENTS.md"
  mkdir "$HOME/.dotfiles"
  cp -r "$REPO_ROOT/agents" "$REPO_ROOT/profiles" "$REPO_ROOT/languages" "$REPO_ROOT/AGENTS.md" "$HOME/.dotfiles/"
  printf '\nan installed-only line\n' >> "$HOME/.dotfiles/AGENTS.md"
  ln -s "$HOME/.dotfiles/AGENTS.md" "$HOME/.config/opencode/AGENTS.md"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  [ -f "$CFG" ] || fail "file written"
}

test_enable_opencode_stale_anchor_reports_agents_md_once() {
  setup_opencode
  rm "$HOME/.dotfiles"; mkdir -p "$HOME/.dotfiles"
  run_install --enable-opencode "$P" --architect "$A" --worker "$W"
  assert_eq 1 "$RC" "rc"
  assert_contains "$OUT" "failed: ~/.dotfiles/AGENTS.md missing (update ~/.dotfiles)" "message"
  assert_not_contains "$OUT" "is not the dotfiles AGENTS.md" "no misleading second message"
}

# An exported CDPATH makes `cd proj` enter another directory and print its path.
test_enable_opencode_relative_path_ignores_cdpath() {
  setup_opencode
  mkdir -p "$TEST_HOME/cwd" "$TEST_HOME/other/proj"
  git init -q "$TEST_HOME/cwd/proj"
  cd "$TEST_HOME/cwd"
  CDPATH="$TEST_HOME/other" run_install --enable-opencode proj --architect "$A" --worker "$W"
  assert_eq 0 "$RC" "rc"
  [ -f "$TEST_HOME/cwd/proj/.opencode/opencode.json" ] || fail "written in the named project"
  [ ! -e "$TEST_HOME/other/proj/.opencode" ] || fail "the decoy directory got a file"
}
