source "$(dirname "${BASH_SOURCE[0]}")/lib_env.sh"

# Update check of the git components: the dotfiles checkout (with the re-exec after a pull), oh-my-zsh and
# the zsh plugins. Real git on throwaway repos under $TEST_HOME: a bare "origin" and clones; no network.

# git_ready: upd_ready with the real git (not the shim) and a dotfiles clone in $CLONE that
# install.sh runs from. $ORIGIN is its bare origin, $PUSHER a second clone used to add upstream commits.
git_ready() {
  upd_ready
  rm -f "$TEST_HOME/bin/git"
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
  export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
  local seed="$TEST_HOME/seed"
  mkdir -p "$seed"
  (cd "$REPO_ROOT" && git ls-files -z | tar --null --ignore-failed-read -T - -cf - 2>/dev/null) | tar -xf - -C "$seed"
  git -C "$seed" init -q -b main
  git -C "$seed" add -A
  git -C "$seed" commit -q -m seed
  ORIGIN="$TEST_HOME/origin.git"; CLONE="$TEST_HOME/clone"; PUSHER="$TEST_HOME/pusher"
  git clone -q --bare "$seed" "$ORIGIN"
  git clone -q "$ORIGIN" "$CLONE"
  git clone -q "$ORIGIN" "$PUSHER"
  export UPD_INSTALL="$CLONE/install.sh"
}

# push_commits <clone> <n> [<file>]: n commits on the upstream of <clone>'s origin, made from <clone>.
push_commits() {
  local dir="$1" n="$2" file="${3:-upstream.txt}" i
  for i in $(seq "$n"); do
    echo "$i" >> "$dir/$file"
    git -C "$dir" add -A
    git -C "$dir" commit -q -m "upstream $i"
  done
  git -C "$dir" push -q origin HEAD
}

# git_pair <dest>: a bare origin plus a clone in <dest> (with an oh-my-zsh.sh file); the pusher clone is <dest>.pusher.
git_pair() {
  local dest="$1" seed="$1.seed"
  mkdir -p "$seed"; echo x > "$seed/oh-my-zsh.sh"
  git -C "$seed" init -q -b main; git -C "$seed" add -A; git -C "$seed" commit -q -m seed
  git clone -q --bare "$seed" "$dest.git"
  git clone -q "$dest.git" "$dest"
  git clone -q "$dest.git" "$dest.pusher"
}

test_dotfiles_behind_listed_first() {
  git_ready
  push_commits "$PUSHER" 3
  run_upd --check-updates
  assert_eq 0 "$RC" "rc: $OUT"
  assert_eq "item dotfiles 3 commits" "$(head -n 1 "$CACHE/updates")" "first updates line"
  assert_contains "$OUT" "outdated: dotfiles (3 commits)" "summary"
}

test_dotfiles_skip_local_changes() {
  git_ready
  push_commits "$PUSHER" 1
  echo dirty >> "$CLONE/README.md"
  local head; head="$(git -C "$CLONE" rev-parse HEAD)"
  run_upd --check-updates
  assert_contains "$OUT" "skipped: dotfiles (local changes)" "check-updates"
  assert_not_contains "$(cat "$CACHE/updates")" "dotfiles" "a skip is not cached"
  run_upd --upgrade
  assert_contains "$OUT" "skipped: dotfiles (local changes)" "upgrade"
  assert_eq "$head" "$(git -C "$CLONE" rev-parse HEAD)" "HEAD unchanged"
}

test_dotfiles_skip_not_main() {
  git_ready
  git -C "$CLONE" checkout -q -b wip
  push_commits "$PUSHER" 1
  local head; head="$(git -C "$CLONE" rev-parse HEAD)"
  run_upd --upgrade
  assert_contains "$OUT" "skipped: dotfiles (not on main)" "upgrade"
  assert_eq "$head" "$(git -C "$CLONE" rev-parse HEAD)" "HEAD unchanged"
  assert_eq wip "$(git -C "$CLONE" rev-parse --abbrev-ref HEAD)" "branch unchanged"
}

test_dotfiles_skip_diverged() {
  git_ready
  push_commits "$PUSHER" 1
  echo local >> "$CLONE/local.txt"
  git -C "$CLONE" add -A; git -C "$CLONE" commit -q -m local
  local head; head="$(git -C "$CLONE" rev-parse HEAD)"
  run_upd --check-updates
  assert_contains "$OUT" "skipped: dotfiles (diverged from origin/main)" "check-updates"
  run_upd --upgrade
  assert_contains "$OUT" "skipped: dotfiles (diverged from origin/main)" "upgrade"
  assert_eq "$head" "$(git -C "$CLONE" rev-parse HEAD)" "local commit is still HEAD"
  assert_eq 0 "$(git -C "$CLONE" rev-list --merges --count HEAD)" "no merge commit"
}

# The upstream commit adds REEXEC-MARK to install.sh: it prints only when the new install.sh runs.
mark_install() {
  sed -i 's/^main "\$@"$/echo REEXEC-MARK\nmain "$@"/' "$PUSHER/install.sh"
  git -C "$PUSHER" add -A; git -C "$PUSHER" commit -q -m "mark install.sh"; git -C "$PUSHER" push -q origin HEAD
}

test_upgrade_reexecs_once_after_pull() {
  git_ready
  mark_install
  run_upd --upgrade
  # rc is not checked: the normal install after the re-exec tries the missing tools, which have no fixtures
  assert_eq 1 "$(printf '%s\n' "$OUT" | grep -c '^REEXEC-MARK$')" "new install.sh ran exactly once"
  assert_eq "$(git -C "$CLONE" rev-parse '@{u}')" "$(git -C "$CLONE" rev-parse HEAD)" "pulled"
}

test_upgrade_reexec_keeps_lock_no_deadlock() {
  git_ready
  mark_install
  # the re-exec'd install.sh reports whether it still has the inherited lock fd
  sed -i 's/^main "\$@"$/[ -e \/proc\/self\/fd\/9 ] \&\& echo FD9-OPEN\nmain "$@"/' "$PUSHER/install.sh"
  git -C "$PUSHER" add -A; git -C "$PUSHER" commit -q -m "probe fd 9"; git -C "$PUSHER" push -q origin HEAD
  DOTFILES_UPDATE_LOCK_WAIT=2 run_upd --upgrade
  # rc is not checked: the normal install after the re-exec tries the missing tools, which have no fixtures
  assert_eq 1 "$(printf '%s\n' "$OUT" | grep -c '^REEXEC-MARK$')" "exactly one re-exec"
  assert_not_contains "$OUT" "still running" "the re-exec waited on its own lock"
  assert_contains "$OUT" "FD9-OPEN" "fd 9 stayed open across the exec"
}

test_upgrade_children_do_not_inherit_lock_fd() {
  git_ready
  # a git wrapper that records whether it inherited the lock fd (the _status of dotfiles runs `git status`)
  local real; real="$(command -v git)"
  cat > "$TEST_HOME/bin/git" <<SHIM
#!/bin/sh
if [ -e /proc/self/fd/9 ]; then echo "fd9=present" >> "$TEST_HOME/fd.log"; else echo "fd9=absent" >> "$TEST_HOME/fd.log"; fi
exec "$real" "\$@"
SHIM
  chmod +x "$TEST_HOME/bin/git"
  run_upd --upgrade
  [ -s "$TEST_HOME/fd.log" ] || fail "the git wrapper never ran"
  assert_not_contains "$(cat "$TEST_HOME/fd.log")" "fd9=present" "an --upgrade child inherited the lock fd"
}

test_upgrade_reexec_runs_normal_install_first() {
  git_ready
  mark_install
  shim_bin lazygit "version=0.44.1"
  upd_lazygit v0.45.0
  run_upd --upgrade
  # rc is not checked: lazydocker and procs have no release fixture here
  local first_unchanged first_upgraded
  first_unchanged="$(printf '%s\n' "$OUT" | grep -n '^unchanged:' | head -n 1 | cut -d: -f1)"
  first_upgraded="$(printf '%s\n' "$OUT" | grep -n '^upgraded:' | head -n 1 | cut -d: -f1)"
  [ -n "$first_unchanged" ] || fail "no 'unchanged:' line (normal install did not run): $OUT"
  [ -n "$first_upgraded" ] || fail "no 'upgraded:' line: $OUT"
  [ "$first_unchanged" -lt "$first_upgraded" ] || fail "normal install must come before the upgrades: $OUT"
}

# The line of env_main's first item: the marker that the normal install ran. (`platform:` will not do:
# updates_prepare logs it too.)
NORMAL_INSTALL_MARK='^(unchanged|changed): apt_universe$'
normal_install_runs() { printf '%s\n' "$OUT" | grep -cE "$NORMAL_INSTALL_MARK"; }

test_upgrade_current_checkout_runs_normal_install() {
  git_ready
  # shellcheck source=/dev/null
  source "$REPO_ROOT/tools/neovim.sh"
  # neovim in drift from the pin, as after a pin bump pulled by a plain `git pull`
  shim_bin nvim "NVIM v0.10.4"
  run_upd --upgrade
  # rc is not checked: the normal install tries the missing tools, which have no fixtures
  assert_eq 1 "$(normal_install_runs)" "normal install ran once: $OUT"
  assert_eq 1 "$(grep -c "^nvim-script -v $NVIM_VERSION --remove-apt\$" "$TEST_HOME/calls.log")" "pin applied"
  assert_contains "$OUT" "changed: tool_neovim" "drift applied"
}

test_upgrade_with_pull_runs_normal_install_once() {
  git_ready
  mark_install
  run_upd --upgrade
  # rc is not checked: the normal install tries the missing tools, which have no fixtures
  assert_eq 1 "$(printf '%s\n' "$OUT" | grep -c '^REEXEC-MARK$')" "one re-exec"
  assert_eq 1 "$(normal_install_runs)" "normal install ran once: $OUT"
  local mark install
  mark="$(printf '%s\n' "$OUT" | grep -n '^REEXEC-MARK$' | cut -d: -f1)"
  install="$(printf '%s\n' "$OUT" | grep -nE "$NORMAL_INSTALL_MARK" | cut -d: -f1)"
  [ "$mark" -lt "$install" ] || fail "normal install must run from the new code: $OUT"
}

test_upgrade_skipped_pull_still_runs_normal_install() {
  git_ready
  git -C "$CLONE" checkout -q -b wip
  push_commits "$PUSHER" 1
  run_upd --upgrade
  # rc is not checked: the normal install tries the missing tools, which have no fixtures
  assert_contains "$OUT" "skipped: dotfiles (not on main)" "pull skipped"
  assert_eq 1 "$(normal_install_runs)" "normal install ran once: $OUT"
}

test_upgrade_failed_pull_still_runs_normal_install() {
  git_ready
  push_commits "$PUSHER" 1
  # git works (the fetch finds the new commit) except `pull`
  local real; real="$(command -v git)"
  printf '#!/bin/sh\ncase " $* " in *" pull "*) exit 1 ;; esac\nexec "%s" "$@"\n' "$real" > "$TEST_HOME/bin/git"
  chmod +x "$TEST_HOME/bin/git"
  run_upd --upgrade
  assert_eq 1 "$RC" "rc: $OUT"
  assert_contains "$OUT" "failed: dotfiles" "pull failed"
  assert_eq 1 "$(normal_install_runs)" "normal install ran once: $OUT"
}

test_upgrade_gate_failure_stops_before_upgrades() {
  git_ready
  shim_bin lazygit "version=0.44.1"
  upd_lazygit v0.45.0
  write_os_release fedora fedora x
  run_upd --upgrade
  assert_eq 2 "$RC" "rc: $OUT"
  assert_not_contains "$OUT" "upgraded:" "no upgrade on an unsupported platform"
}

test_omz_and_plugin_behind_upgraded() {
  git_ready
  upd_tools_present
  rm -rf "$HOME/.oh-my-zsh"
  git_pair "$HOME/.oh-my-zsh"
  local plugins="$HOME/.oh-my-zsh/custom/plugins"
  mkdir -p "$plugins"
  git_pair "$plugins/zsh-autosuggestions"
  git_pair "$plugins/zsh-syntax-highlighting"
  push_commits "$HOME/.oh-my-zsh.pusher" 1
  push_commits "$plugins/zsh-autosuggestions.pusher" 2
  run_upd --check-updates
  assert_contains "$(cat "$CACHE/updates")" "item oh_my_zsh 1 commits" "omz listed"
  assert_contains "$(cat "$CACHE/updates")" "item zsh_plugins zsh-autosuggestions 2 commits" "plugin listed"
  assert_not_contains "$(cat "$CACHE/updates")" "zsh-syntax-highlighting" "current plugin not listed"
  run_upd --upgrade
  assert_eq 0 "$RC" "rc: $OUT"
  local d
  for d in "$HOME/.oh-my-zsh" "$plugins/zsh-autosuggestions"; do
    assert_eq "$(git -C "$d" rev-parse '@{u}')" "$(git -C "$d" rev-parse HEAD)" "HEAD of $d"
  done
}

test_git_behind_fetch_has_low_speed_limit() {
  upd_ready
  : > "$TEST_HOME/calls.log"
  # the git shim logs its argv and prints nothing: the count is empty, i.e. 0
  (source "$REPO_ROOT/lib/common.sh"; source "$REPO_ROOT/lib/env.sh"; PATH="$TEST_HOME/bin:$PATH" git_behind /nonexistent >/dev/null)
  local fetch; fetch="$(grep -- ' fetch ' "$TEST_HOME/calls.log")"
  assert_contains "$fetch" "http.lowSpeedLimit=1000" "low speed limit"
  assert_contains "$fetch" "http.lowSpeedTime=30" "low speed time"
}

test_omz_diverged_skipped_not_listed_not_pulled() {
  git_ready
  rm -rf "$HOME/.oh-my-zsh"
  git_pair "$HOME/.oh-my-zsh"
  push_commits "$HOME/.oh-my-zsh.pusher" 1
  echo local >> "$HOME/.oh-my-zsh/local.txt"
  git -C "$HOME/.oh-my-zsh" add -A; git -C "$HOME/.oh-my-zsh" commit -q -m local
  local head; head="$(git -C "$HOME/.oh-my-zsh" rev-parse HEAD)"
  run_upd --check-updates
  assert_contains "$OUT" "skipped: oh_my_zsh (diverged)" "check-updates"
  assert_not_contains "$(cat "$CACHE/updates")" "oh_my_zsh" "a skip is not cached"
  run_upd --upgrade
  assert_contains "$OUT" "skipped: oh_my_zsh (diverged)" "upgrade"
  assert_eq "$head" "$(git -C "$HOME/.oh-my-zsh" rev-parse HEAD)" "local commit is still HEAD"
}

test_plugin_diverged_skipped_not_pulled() {
  git_ready
  rm -rf "$HOME/.oh-my-zsh"
  git_pair "$HOME/.oh-my-zsh"
  local plugins="$HOME/.oh-my-zsh/custom/plugins" p="$HOME/.oh-my-zsh/custom/plugins/zsh-autosuggestions"
  mkdir -p "$plugins"
  git_pair "$p"
  git_pair "$plugins/zsh-syntax-highlighting"
  push_commits "$p.pusher" 1
  echo local >> "$p/local.txt"
  git -C "$p" add -A; git -C "$p" commit -q -m local
  local head; head="$(git -C "$p" rev-parse HEAD)"
  run_upd --check-updates
  assert_contains "$OUT" "skipped: zsh_plugins (diverged (zsh-autosuggestions))" "check-updates"
  assert_not_contains "$(cat "$CACHE/updates")" "zsh_plugins" "a skip is not cached"
  run_upd --upgrade
  assert_eq "$head" "$(git -C "$p" rev-parse HEAD)" "local commit is still HEAD"
}

test_plugin_behind_and_other_diverged_both_reported() {
  git_ready
  rm -rf "$HOME/.oh-my-zsh"
  git_pair "$HOME/.oh-my-zsh"
  local plugins="$HOME/.oh-my-zsh/custom/plugins"
  local behind="$plugins/zsh-autosuggestions" div="$plugins/zsh-syntax-highlighting"
  mkdir -p "$plugins"
  git_pair "$behind"
  git_pair "$div"
  push_commits "$behind.pusher" 2
  push_commits "$div.pusher" 1
  echo local >> "$div/local.txt"
  git -C "$div" add -A; git -C "$div" commit -q -m local
  local bhead dhead; bhead="$(git -C "$behind" rev-parse HEAD)"; dhead="$(git -C "$div" rev-parse HEAD)"
  run_upd --check-updates
  assert_contains "$(cat "$CACHE/updates")" "item zsh_plugins zsh-autosuggestions 2 commits (diverged: zsh-syntax-highlighting)" "behind plus diverged"
  run_upd --upgrade
  assert_eq "$dhead" "$(git -C "$div" rev-parse HEAD)" "diverged clone untouched"
  assert_eq "0" "$(git -C "$behind" rev-list --count "HEAD..@{u}")" "behind clone pulled"
  assert_eq "false" "$([ "$bhead" = "$(git -C "$behind" rev-parse HEAD)" ] && echo true || echo false)" "behind clone moved"
}
