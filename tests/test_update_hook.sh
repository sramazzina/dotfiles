source "$(dirname "${BASH_SOURCE[0]}")/lib_env.sh"

# Zsh update hook (shell/zsh/update-check.zsh) run with `zsh -f` against a temp copy and a stub installer.
# The stub exits at once, so no test leaves a background process behind.

hook_require_zsh() { command -v zsh >/dev/null 2>&1 || fail "zsh is not installed: the update hook tests need it"; }

hook_ready() {
  hook_require_zsh
  setup_home
  export XDG_CACHE_HOME="$TEST_HOME/xdg"
  HCACHE="$XDG_CACHE_HOME/dotfiles"
  HDIR="$TEST_HOME/hook"
  mkdir -p "$HCACHE" "$HDIR"
  cp "$REPO_ROOT/shell/zsh/update-check.zsh" "$HDIR/update-check.zsh" 2>/dev/null || : > "$HDIR/update-check.zsh"
  cat > "$HDIR/install.stub" <<STUB
#!/usr/bin/env bash
echo "\$*" >> "$TEST_HOME/calls.log"
echo "stdin=\$(readlink /proc/self/fd/0) git_prompt=\${GIT_TERMINAL_PROMPT:-} ssh=\${GIT_SSH_COMMAND:-}" >> "$TEST_HOME/env.log"
exit 0
STUB
  chmod +x "$HDIR/install.stub"
  : > "$TEST_HOME/calls.log"
}

# hook_answer_when_prompted OUTFILE ANSWER: wait (max 5 s) until OUTFILE shows the prompt, then print ANSWER.
# Waiting is safe: the hook drains pending input before it prints the prompt, so once the prompt text is visible
# the drain is done and the answer is not discarded as typed-ahead input.
# On timeout the answer is printed anyway, so the hook ends and the test fails on its assertions, not by hanging.
hook_answer_when_prompted() {
  local _
  for _ in $(seq 1 100); do
    grep -q -F 'Update now? [Y/n]' "$1" 2>/dev/null && break
    sleep 0.05
  done
  printf '%s' "$2"
}

# run_hook [stdin-text]: HOOK_TTY=1 treats the shell as interactive; extra env goes in HOOK_ENV (array).
run_hook() {
  local input="${1-}"
  local env_args=(DOTFILES_INSTALL="$HDIR/install.stub")
  [ "${HOOK_TTY:-1}" = 1 ] && env_args+=(DOTFILES_UPDATE_TTY=1)
  [ -n "${HOOK_ENV[*]:-}" ] && env_args+=("${HOOK_ENV[@]}")
  # The answer is sent once the prompt is on screen: the hook discards input that is already pending (type-ahead).
  local out="$TEST_HOME/hook.out"
  : > "$out"
  # shellcheck disable=SC2094 # the helper only reads the file while the pipeline writes it
  { trap '' PIPE; [ -z "$input" ] || hook_answer_when_prompted "$out" "$input" 2>/dev/null || true; } \
    | env "${env_args[@]}" zsh -f -c "source '$HDIR/update-check.zsh'" > "$out" 2>&1
  HOUT="$(cat "$out")"
}

# hook_calls_wait PATTERN: poll up to 2 s for PATTERN in calls.log.
hook_calls_wait() {
  for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    grep -q -- "$1" "$TEST_HOME/calls.log" && return 0
    sleep 0.1
  done
  return 1
}

hook_item_cache() {
  printf 'item tool_lazygit 0.44.1 → 0.45.0\nitem dotfiles 3 commits\nnote 12 apt packages upgradable (sudo apt upgrade)\n' > "$HCACHE/updates"
  date +%s > "$HCACHE/last-check"
}

test_hook_noop_when_not_interactive() {
  hook_ready
  echo 1 > "$HCACHE/last-check"
  HOOK_TTY=0 run_hook
  assert_eq "" "$HOUT" "output"
  sleep 1
  assert_eq "" "$(cat "$TEST_HOME/calls.log")" "calls"
}

test_hook_starts_background_check_when_stale() {
  hook_ready
  run_hook
  assert_eq "" "$HOUT" "output"
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
}

test_hook_background_check_has_no_stdin_and_no_git_prompt() {
  hook_ready
  run_hook
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
  sleep 0.2
  assert_contains "$(cat "$TEST_HOME/env.log")" "stdin=/dev/null" "stdin of the background check"
  assert_contains "$(cat "$TEST_HOME/env.log")" "git_prompt=0" "GIT_TERMINAL_PROMPT"
}

test_hook_background_check_runs_ssh_in_batch_mode_with_timeouts() {
  hook_ready
  run_hook
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
  sleep 0.2
  assert_contains "$(cat "$TEST_HOME/env.log")" "-o BatchMode=yes" "ssh must never ask for a passphrase"
  assert_contains "$(cat "$TEST_HOME/env.log")" "-o ConnectTimeout=15" "ssh connect limit"
  assert_contains "$(cat "$TEST_HOME/env.log")" "-o ServerAliveInterval=15" "ssh stall limit"
}

test_hook_background_check_extends_user_git_ssh_command() {
  hook_ready
  HOOK_ENV=(GIT_SSH_COMMAND="ssh -i /k/id")
  run_hook
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
  sleep 0.2
  assert_contains "$(cat "$TEST_HOME/env.log")" "ssh=ssh -i /k/id -o BatchMode=yes" "user command kept, options appended"
}

# hook_git_isolate: only the .gitconfig in the test HOME may supply git config (no system file, no host override).
hook_git_isolate() {
  unset GIT_SSH_COMMAND GIT_CONFIG_GLOBAL GIT_CONFIG_COUNT
  export GIT_CONFIG_NOSYSTEM=1
  printf '[core]\n\tsshCommand = ssh -i /k/custom\n' > "$TEST_HOME/.gitconfig"
}

test_hook_background_check_uses_core_sshcommand() {
  hook_ready
  hook_git_isolate
  run_hook
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
  sleep 0.2
  assert_contains "$(cat "$TEST_HOME/env.log")" "ssh=ssh -i /k/custom -o BatchMode=yes" "core.sshCommand kept, options appended"
}

test_hook_core_sshcommand_from_included_file() {
  hook_ready
  hook_git_isolate
  printf '[core]\n\tsshCommand = ssh -i /k/included\n' > "$TEST_HOME/.gitconfig.local"
  printf '[include]\n\tpath = %s\n' "$TEST_HOME/.gitconfig.local" > "$TEST_HOME/.gitconfig"
  run_hook
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
  sleep 0.2
  assert_contains "$(cat "$TEST_HOME/env.log")" "ssh=ssh -i /k/included -o BatchMode=yes" "core.sshCommand from an included file kept"
}

test_hook_user_git_ssh_command_wins_over_core_sshcommand() {
  hook_ready
  hook_git_isolate
  HOOK_ENV=(GIT_SSH_COMMAND="ssh -p 2222")
  run_hook
  hook_calls_wait -- "--check-updates" || fail "no background --check-updates within 2 s"
  sleep 0.2
  assert_contains "$(cat "$TEST_HOME/env.log")" "ssh=ssh -p 2222 -o BatchMode=yes" "GIT_SSH_COMMAND wins"
}

test_hook_default_install_resolved_through_symlink() {
  hook_ready
  hook_item_cache
  mkdir -p "$TEST_HOME/X/shell/zsh" "$TEST_HOME/Y"
  cp "$HDIR/update-check.zsh" "$TEST_HOME/X/shell/zsh/update-check.zsh"
  cp "$HDIR/install.stub" "$TEST_HOME/X/install.sh"
  ln -s "$TEST_HOME/X/shell/zsh/update-check.zsh" "$TEST_HOME/Y/hook.zsh"
  local out
  : > "$TEST_HOME/sym.out"
  # shellcheck disable=SC2094 # the helper only reads the file while the pipeline writes it
  { hook_answer_when_prompted "$TEST_HOME/sym.out" $'y\n'; } | env DOTFILES_UPDATE_TTY=1 zsh -f -c "source '$TEST_HOME/Y/hook.zsh'" > "$TEST_HOME/sym.out" 2>&1
  out="$(cat "$TEST_HOME/sym.out")"
  assert_contains "$out" "Update now? [Y/n]" "question"
  assert_contains "$(cat "$TEST_HOME/calls.log")" "--upgrade" "default install.sh found through the symlink"
}

test_hook_no_check_when_fresh() {
  hook_ready
  date +%s > "$HCACHE/last-check"
  run_hook
  assert_eq "" "$HOUT" "output"
  sleep 1
  assert_eq "" "$(cat "$TEST_HOME/calls.log")" "calls"
}

test_hook_prompt_yes_runs_upgrade() {
  hook_ready
  hook_item_cache
  run_hook $'y\n'
  assert_contains "$HOUT" "[dotfiles] updates available:" "header"
  assert_contains "$HOUT" "lazygit" "item id"
  assert_contains "$HOUT" "0.44.1 → 0.45.0" "item detail"
  assert_contains "$HOUT" "note: 12 apt packages upgradable (sudo apt upgrade)" "note"
  assert_contains "$HOUT" "Update now? [Y/n]" "question"
  assert_contains "$(cat "$TEST_HOME/calls.log")" "--upgrade" "upgrade call"
}

test_hook_prompt_empty_answer_runs_upgrade() {
  hook_ready
  hook_item_cache
  run_hook $'\n'
  assert_contains "$(cat "$TEST_HOME/calls.log")" "--upgrade" "Enter means yes"
}

test_hook_prompt_discards_typed_ahead_input() {
  hook_ready
  hook_item_cache
  # An Enter typed before the prompt appeared must not count as the default yes; the real answer (n) comes later.
  : > "$TEST_HOME/hook.out"
  # shellcheck disable=SC2094 # the helper only reads the file while the pipeline writes it
  { printf '\n'; hook_answer_when_prompted "$TEST_HOME/hook.out" $'n\n'; } | env DOTFILES_INSTALL="$HDIR/install.stub" DOTFILES_UPDATE_TTY=1 \
    zsh -f -c "source '$HDIR/update-check.zsh'" > "$TEST_HOME/hook.out" 2>&1
  HOUT="$(cat "$TEST_HOME/hook.out")"
  assert_contains "$HOUT" "Update now? [Y/n]" "question"
  assert_not_contains "$(cat "$TEST_HOME/calls.log")" "--upgrade" "stray Enter must not start the upgrade"
  [ ! -e "$HCACHE/updates" ] || fail "the later n was not read"
}

test_hook_prompt_no_clears_cache() {
  hook_ready
  hook_item_cache
  run_hook $'n\n'
  assert_not_contains "$(cat "$TEST_HOME/calls.log")" "--upgrade" "upgrade call"
  [ ! -e "$HCACHE/updates" ] || fail "updates not removed after n"
}

test_hook_prompt_timeout_keeps_cache() {
  hook_ready
  hook_item_cache
  HOOK_ENV=(DOTFILES_UPDATE_TIMEOUT=1)
  HOUT="$( { sleep 2; } | env DOTFILES_INSTALL="$HDIR/install.stub" DOTFILES_UPDATE_TTY=1 DOTFILES_UPDATE_TIMEOUT=1 \
    zsh -f -c "source '$HDIR/update-check.zsh'" 2>&1)"
  assert_contains "$HOUT" "Update now? [Y/n]" "question"
  assert_not_contains "$(cat "$TEST_HOME/calls.log")" "--upgrade" "upgrade call"
  [ -s "$HCACHE/updates" ] || fail "updates removed on timeout"
}

test_hook_silent_when_cache_has_no_items() {
  hook_ready
  : > "$HCACHE/updates"
  date +%s > "$HCACHE/last-check"
  run_hook
  assert_eq "" "$HOUT" "output"
  sleep 1
  assert_eq "" "$(cat "$TEST_HOME/calls.log")" "calls"
}

test_hook_notes_only_printed_once() {
  hook_ready
  printf 'note neovim 0.12.8 available, pinned 0.12.7\n' > "$HCACHE/updates"
  date +%s > "$HCACHE/last-check"
  run_hook
  assert_contains "$HOUT" "note: neovim 0.12.8 available, pinned 0.12.7" "note"
  assert_not_contains "$HOUT" "Update now?" "no question for notes"
  [ ! -e "$HCACHE/updates" ] || fail "updates not removed after notes"
  run_hook
  assert_eq "" "$HOUT" "second run"
}

test_hook_stale_lock_file_does_not_block() {
  hook_ready
  hook_item_cache
  : > "$HCACHE/prompt.lock"
  run_hook $'n\n'
  assert_contains "$HOUT" "[dotfiles] updates available:" "prompt shown"
}

test_hook_held_lock_returns_silently() {
  hook_ready
  hook_item_cache
  : > "$HCACHE/prompt.lock"
  # another zsh holds the lock while the hook runs
  HOUT="$(zsh -f -c "zmodload zsh/system; zsystem flock '$HCACHE/prompt.lock' && env DOTFILES_INSTALL='$HDIR/install.stub' DOTFILES_UPDATE_TTY=1 zsh -f -c \"source '$HDIR/update-check.zsh'\" </dev/null" 2>&1)"
  assert_eq "" "$HOUT" "output while locked"
  [ -s "$HCACHE/updates" ] || fail "updates removed while locked"
}

test_hook_lock_released_after_prompt_while_shell_lives() {
  hook_ready
  hook_item_cache
  # first shell answers n, then stays alive for 2 s (bounded); a second shell must still get a prompt
  : > "$TEST_HOME/first.out"
  # shellcheck disable=SC2094 # the helper only reads the file while the pipeline writes it
  ( { hook_answer_when_prompted "$TEST_HOME/first.out" $'n\n'; } | env DOTFILES_INSTALL="$HDIR/install.stub" DOTFILES_UPDATE_TTY=1 \
      zsh -f -c "source '$HDIR/update-check.zsh'; sleep 2" > "$TEST_HOME/first.out" 2>&1 ) &
  local bg=$!
  for _ in $(seq 1 20); do [ ! -e "$HCACHE/updates" ] && break; sleep 0.1; done
  [ ! -e "$HCACHE/updates" ] || { wait "$bg"; fail "first shell did not finish its prompt"; }
  hook_item_cache
  run_hook $'n\n'
  wait "$bg"
  assert_contains "$HOUT" "[dotfiles] updates available:" "second shell prompt while first shell lives"
}

test_hook_opt_out() {
  hook_ready
  hook_item_cache
  echo 1 > "$HCACHE/last-check"
  HOOK_ENV=(DOTFILES_UPDATE=off)
  run_hook $'y\n'
  assert_eq "" "$HOUT" "output"
  sleep 1
  assert_eq "" "$(cat "$TEST_HOME/calls.log")" "calls"
}

test_zshrc_sdkman_lines_last() {
  local last2
  last2="$(grep -v '^[[:space:]]*$' "$REPO_ROOT/shell/zsh/.zshrc" | tail -2)"
  assert_eq 'export SDKMAN_DIR="$HOME/.sdkman"' "$(printf '%s\n' "$last2" | sed -n 1p)" "SDKMAN_DIR line"
  assert_contains "$(printf '%s\n' "$last2" | sed -n 2p)" "sdkman-init.sh" "sdkman-init line"
}

test_zshrc_omz_update_disabled_before_source() {
  local z="$REPO_ROOT/shell/zsh/.zshrc" dis src hook exp sdk
  dis="$(grep -n "^zstyle ':omz:update' mode disabled" "$z" | head -1 | cut -d: -f1)"
  src="$(grep -n '^source \$ZSH/oh-my-zsh.sh' "$z" | head -1 | cut -d: -f1)"
  [ -n "$dis" ] || fail "uncommented zstyle ':omz:update' mode disabled missing"
  [ "$dis" -lt "$src" ] || fail "zstyle (line $dis) must precede oh-my-zsh source (line $src)"
  hook="$(grep -n 'update-check.zsh' "$z" | head -1 | cut -d: -f1)"
  exp="$(grep -n '^load_exports$' "$z" | tail -1 | cut -d: -f1)"
  sdk="$(grep -n 'THIS MUST BE AT THE END' "$z" | head -1 | cut -d: -f1)"
  [ -n "$hook" ] || fail "hook source line missing"
  [ "$hook" -gt "$exp" ] || fail "hook line must come after load_exports"
  [ "$hook" -lt "$sdk" ] || fail "hook line must come before the SDKMAN block"
}
