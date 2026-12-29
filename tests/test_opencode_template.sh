# Tests for the opencode role, permission and MCP template (issue #88).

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
  assert_contains "$args" "--context ide" "context flag"
  assert_contains "$args" "--agent-interface tools" "interface flag (Serena's default is the REPL)"
  assert_contains "$args" "--project-from-cwd" "project flag"
  assert_not_contains "$args" "claude-code" "context"
}

# --- Effect of the rules, computed from the rendered file --------------------------------------
# A small model of opencode's matching, proven live on 2.6.6 (agents/opencode/NOTES.md, "Verified on 2.6.6"):
# the last matching rule wins; `*` matches any text; a trailing " *" also matches the bare command; with no
# matching rule the call runs without a dialog (the worker's shell and edits). The agent's list is the
# top-level `permissions` followed by the agent's own. Expected values come from the spec (section 6) and
# the permission table of the NOTES, never from the template.

render_rules() {
  # shellcheck disable=SC1091 # the library is found at run time through REPO_ROOT
  source "$REPO_ROOT/lib/opencode.sh"
  RENDERED="$(opencode_render vendor/architect vendor/worker)"
}

# effect <agent> <action> <resource>: allow, ask or deny. opencode judges the parts of a compound command
# one by one (observed: `pwd && ls` runs without a dialog; `git status; git push origin feature` asks), so
# the parts are evaluated and the strictest result is the effect.
effect() {
  jq -r --arg ag "$1" --arg ac "$2" --arg r "$3" '
    def esc: gsub("(?<c>[.+?^${}()|\\[\\]\\\\])"; "\\" + .c);
    def rx: (if endswith(" *") then (.[:-2] | split("*") | map(esc) | join(".*")) + "( .*)?"
             else split("*") | map(esc) | join(".*") end) | "^(" + . + ")$";
    def fits($pattern; $text): $text | test($pattern | rx; "s");
    def rank: {allow: 0, ask: 1, deny: 2}[.];
    . as $doc
    | def one($res): ($doc.permissions + $doc.agents[$ag].permissions
        | map(select(fits(.action; $ac) and fits(.resource; $res))) | last | .effect) // "allow";
    [$r | splits("\\s*(&&|;)\\s*")] | map(one(.)) | max_by(rank)' <<<"$RENDERED"
}

# expect_effects <agent> <action> <expected> <resource>...
expect_effects() {
  local agent="$1" action="$2" want="$3" res got
  shift 3
  for res in "$@"; do
    got="$(effect "$agent" "$action" "$res")"
    [ "$got" = "$want" ] || fail "$agent $action '$res': expected $want, got $got" || return 1
  done
}

# The NOTES table: shell, architect.
test_effect_architect_shell() {
  render_rules
  expect_effects architect shell allow 'git status' 'git log --oneline -3' 'gh issue view 1' 'pwd' 'ls -la' 'pwd && ls'
  # shellcheck disable=SC2016 # the commands are literal text
  expect_effects architect shell ask './run-tests.sh' 'touch a.sh' 'ls && touch a.sh' 'echo x > a.sh' 'cat a > b' 'git log `id`' \
    'cat $(id)' 'git push origin feature' 'git -C . push' 'gh pr merge 1' 'gh api repos/x/y' 'git status && gh api repos/x/y' \
    'git status; git push origin feature' 'mvn deploy' 'docker push img' 'git branch -D x' 'gh pr close 1'
  expect_effects architect shell deny 'git push --force origin main' 'git push origin main -f' 'git push origin +main' \
    'git push --force origin master' 'gh repo delete x/y'
}

# The read-only agents: the shell of the architect, and no push at all (spec 6.1, 6.2).
test_effect_read_only_agents_shell() {
  render_rules
  local a
  for a in explore reviewer; do
    expect_effects "$a" shell allow 'git status' 'git log --oneline -3' 'gh issue view 1' 'pwd'
    # shellcheck disable=SC2016 # the commands are literal text
    expect_effects "$a" shell ask './run-tests.sh' 'touch a.sh' 'echo x > a.sh' 'cat a > b' 'git log `id`' 'cat $(id)' \
      'gh pr merge 1' 'gh api repos/x/y' 'docker push img' 'mvn deploy'
    expect_effects "$a" shell deny 'git push origin feature' 'git -C . push' 'git push --force origin main' 'gh repo delete x/y'
  done
}

# The worker has no shell limit, but the policy still reaches it.
test_effect_worker_shell() {
  render_rules
  expect_effects general shell allow 'touch a.sh' './run-tests.sh' 'git status' 'echo x > a.sh'
  expect_effects general shell ask 'docker push img' 'mvn deploy' 'gh pr merge 1' 'gh api repos/x/y'
  expect_effects general shell deny 'git push origin feature' 'git -C . push' 'gh repo delete x/y' 'git push --force origin main'
}

# opencode keeps leading assignments (and `env`) in the text it matches, so `git push*` alone lets a prefixed push through.
test_effect_prefixed_push_is_denied_for_workers() {
  render_rules
  local a
  for a in general explore reviewer; do
    expect_effects "$a" shell deny 'HUSKY=0 git push origin feature' 'A=1 B=2 git push' 'env HUSKY=0 git push' 'HUSKY=0 git -C . push'
  done
  # The deny must not catch work that only has an assignment or `=` in its text.
  expect_effects general shell allow 'FOO=1 ./run-tests.sh' 'git commit -m "fix: x=1"'
  # The architect asks for a push, prefixed or not.
  expect_effects architect shell ask 'HUSKY=0 git push origin feature'
}

# opencode keeps leading assignments and `env` in the matched text, and a git global option sits between `git`
# and the subcommand, so every policy rule needs a prefixed form and a push needs a `git -*` form.
test_effect_policy_covers_prefixed_and_git_option_forms() {
  render_rules
  expect_effects general shell deny 'FOO=1 gh repo delete x/y' 'git --no-pager push origin feature' 'git -c k=v push' \
    'FOO=1 git -c k=v push'
  expect_effects general shell ask 'FOO=1 gh pr merge 1' 'FOO=1 docker push img' 'env FOO=1 gh api repos/x/y' 'A=1 B=2 mvn deploy'
  expect_effects general shell allow 'FOO=1 ./run-tests.sh' 'git -C . status' 'git commit -m "fix: x=1"'
  expect_effects architect shell deny 'HUSKY=0 git push --force origin main' 'HUSKY=0 git push origin +master'
  expect_effects architect shell ask 'HUSKY=0 git push origin feature' 'git --no-pager push origin feature' 'FOO=1 git -c k=v push'
  expect_effects architect shell allow 'git status'
}

# A rule added to the policy later must come with its prefixed copy, with the same effect.
test_template_every_policy_rule_has_a_prefixed_copy() {
  jq -e '.policy | . as $p | all(.[] | select(.resource | startswith("*=* ") | not);
      . as $r | any($p[]; .action == $r.action and .effect == $r.effect and .resource == "*=* " + $r.resource))' "$T" >/dev/null \
    || fail "a policy rule has no prefixed copy"
}

# A read-only agent changes nothing, so it must not stage, commit or switch branch without a dialog; the architect may.
test_effect_read_only_agents_ask_before_changing_git_state() {
  render_rules
  local a
  for a in explore reviewer; do
    expect_effects "$a" shell ask 'git switch x' 'git add a' 'git commit -m x'
  done
  expect_effects architect shell allow 'git switch x' 'git add a' 'git commit -m x'
}

test_effect_edit() {
  render_rules
  expect_effects architect edit deny src/a.sh
  expect_effects architect edit allow docs/x.md notes.md sub/dir/y.md
  expect_effects explore edit deny src/a.sh docs/x.md
  expect_effects reviewer edit deny src/a.sh docs/x.md
  expect_effects general edit allow src/a.sh docs/x.md
}

test_effect_subagent() {
  render_rules
  expect_effects architect subagent allow general explore reviewer
  expect_effects architect subagent deny build other
  expect_effects general subagent deny general explore reviewer
  expect_effects explore subagent deny general reviewer
  expect_effects reviewer subagent deny general explore
}

test_effect_serena_tools() {
  render_rules
  local a
  for a in architect explore reviewer; do
    expect_effects "$a" serena_replace_content deny '*'
    expect_effects "$a" serena_query_project deny '*'
    expect_effects "$a" serena_find_symbol allow '*'
    expect_effects "$a" serena_get_symbols_overview allow '*'
  done
  expect_effects general serena_replace_content allow '*'
  expect_effects general serena_find_symbol allow '*'
}

# Without these denies an agent can open a `build` session, or call POST /api/session, and edit code
# that its own rules deny (#100).
test_effect_agents_cannot_escalate_through_sessions_or_automations() {
  render_rules
  local a
  for a in architect general explore reviewer; do
    expect_effects "$a" opencode_session_create deny '*' build
    expect_effects "$a" opencode_session_prompt deny '*' build
    expect_effects "$a" opencode_api deny '*' 'POST /api/session'
    expect_effects "$a" automation_create deny '*' build
    # The last rule wins, and an action pattern can be any wildcard: after each deny, only further
    # denies and shell rules may follow.
    jq -e --arg ag "$a" '.agents[$ag].permissions as $p
      | all("opencode_*", "automation_*"; . as $act
          | ($p | map(.action == $act and .resource == "*" and .effect == "deny") | rindex(true)) as $i
          | $i != null and ($p[$i + 1:] | all(.effect == "deny" or .action == "shell")))' \
      <<<"$RENDERED" >/dev/null || fail "$a: missing or overridden opencode_*/automation_* deny" || return 1
  done
}
