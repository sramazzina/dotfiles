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
