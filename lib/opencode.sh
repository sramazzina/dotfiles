# opencode adapter: per-project architect/worker configuration. Sourced, not executed.
# Expects REPO_ROOT, DRY_RUN, FAILED, LANGS, ARCHITECT_MODEL and WORKER_MODEL from install.sh.

# Exit 2 unless <model> is provider/model with an optional #variant (the model part may contain "/").
require_model() {
  local re='^[^/[:space:]#]+/[^[:space:]#]+(#[^[:space:]#]+)?$'
  if [[ ! "$1" =~ $re ]]; then
    echo "invalid model: $1 (expected provider/model[#variant])" >&2
    exit 2
  fi
}

# The rule files the project config loads, one "~/.dotfiles/..." path per line (a literal tilde:
# opencode expands it). Languages are listed once each.
opencode_instructions() {
  local root=\~/.dotfiles lang seen=""
  printf '%s\n' "$root/agents/shared/roles.md" "$root/agents/opencode/binding.md" \
    "$root/profiles/dev.md" "$root/agents/shared/dev-tools.md"
  for lang in "$@"; do
    case " $seen " in *" $lang "*) continue ;; esac
    seen="$seen $lang"
    printf '%s\n' "$root/languages/$lang.md"
  done
}

# Print the managed document: the template with the models filled in, the policy blocks appended to the
# agent permissions (the last matching rule wins), the instructions and the MCP servers of the manifest.
opencode_render() {
  local architect="$1" worker="$2"
  shift 2
  jq -n --arg a "$architect" --arg w "$worker" --arg ins "$(opencode_instructions "$@")" \
    --slurpfile t "$REPO_ROOT/agents/opencode/config.template.json" \
    --slurpfile m "$REPO_ROOT/mcp/servers.json" '
    def server: if .transport == "http"
      then {type: "remote", url: .url, oauth: false, headers: ((.headers // {}) | map_values("{env:" + .env + "}"))}
      else {type: "local", command: ([.command] + (.agents.opencode.args // .args // []))} end;
    $t[0] as $t
    | $t.config
    | walk(if . == "@ARCHITECT@" then $a elif . == "@WORKER@" then $w else . end)
    | .permissions = $t.policy
    | .agents |= with_entries(
        if .value.permissions
        then .value.permissions += $t.policy + (if .key | IN("general", "explore", "reviewer") then $t.subagentPolicy else [] end)
        else . end)
    | .instructions = ($ins | split("\n"))
    | .mcp.servers = ($m[0].servers | map({key: .name, value: server}) | from_entries)'
}

# Print <current> with the managed keys of <managed> merged in; every other key and array entry is kept.
opencode_merge() {
  jq -n --argjson c "$1" --argjson m "$2" '
    def list: if . == null then [] elif type == "array" then . else error("not an array") end;
    def map_: if . == null then {} elif type == "object" then . else error("not an object") end;
    $c
    | .default_agent = $m.default_agent
    | .model = $m.model
    | .permissions = $m.permissions
    | .agents = ((.agents | map_) + $m.agents)
    | .mcp.servers = ((.mcp | map_ | .servers | map_) + $m.mcp.servers)
    | .instructions = ([(.instructions | list)[] | select(type == "string" and startswith("~/.dotfiles/") | not)] + $m.instructions)
    | .plugins = ([(.plugins | list)[] | select(type == "string" and startswith("superpowers@") | not)] + $m.plugins)'
}

# Opt one project into the architect/worker roles: <dir>/.opencode/opencode.json + repo-local git exclude.
# Every check runs before the first write. Never commits.
enable_opencode() {
  local dir="$1" cfg target cur="{}" architect="$ARCHITECT_MODEL" worker="$WORKER_MODEL"
  local managed merged tmp mode m name var rule oc_link shown
  if [ ! -d "$dir" ]; then
    echo "not a directory: $dir" >&2
    exit 2
  fi
  # Absolute: copy_to_backup joins the path to the backup directory, and ".." parts would leave it.
  dir="$(CDPATH='' cd -- "$dir" && pwd)"
  cfg="$dir/.opencode/opencode.json"
  target="$cfg"
  require_langs
  [ -z "$architect" ] || require_model "$architect"
  [ -z "$worker" ] || require_model "$worker"
  if ! have jq; then
    log "failed: opencode config (jq missing)"
    FAILED=1
    return 0
  fi
  if git -C "$dir" ls-files --error-unmatch -- .opencode/opencode.json >/dev/null 2>&1; then
    log "failed: $cfg (tracked by git)"
    FAILED=1
    return 0
  fi
  # Write through a symlinked file so the user's link survives.
  if [ -L "$cfg" ]; then
    if [ ! -e "$cfg" ]; then
      log "failed: $cfg (dangling symlink)"
      FAILED=1
      return 0
    fi
    target="$(readlink -f "$cfg")"
    if git -C "$dir" ls-files --error-unmatch -- "$target" >/dev/null 2>&1; then
      log "failed: $cfg (tracked by git)"
      FAILED=1
      return 0
    fi
  fi
  if [ -e "$target" ]; then
    if ! jq -e 'type == "object"' "$target" >/dev/null 2>&1; then
      log "failed: $cfg (invalid JSON; left untouched)"
      FAILED=1
      return 0
    fi
    cur="$(cat "$target")"
  fi

  # A value that is not given keeps the one in the file; the same checks apply to it.
  if [ -z "$architect" ]; then
    architect="$(jq -r '(.agents.architect.model? // empty) | strings' <<<"$cur")"
    [ -z "$architect" ] || require_model "$architect"
  fi
  if [ -z "$worker" ]; then
    worker="$(jq -r '(.agents.general.model? // empty) | strings' <<<"$cur")"
    [ -z "$worker" ] || require_model "$worker"
  fi
  if [ -z "$architect" ] || [ -z "$worker" ]; then
    echo "--architect and --worker are required on the first run" >&2
    exit 2
  fi
  if [ ${#LANGS[@]} -eq 0 ]; then
    while IFS= read -r m; do LANGS+=("$m"); done < <(jq -r '
      (.instructions // [])[]? | strings
      | select(startswith("~/.dotfiles/languages/") and endswith(".md"))
      | ltrimstr("~/.dotfiles/languages/") | rtrimstr(".md")' <<<"$cur")
    require_langs
  fi

  oc_link="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/AGENTS.md"
  shown="$oc_link"
  [ -n "${XDG_CONFIG_HOME:-}" ] || shown=\~/.config/opencode/AGENTS.md
  if [ ! -e "$oc_link" ]; then
    log "failed: opencode rules ($shown missing; run install.sh --only agents)"
    FAILED=1
  elif [ ! -f "$HOME/.dotfiles/AGENTS.md" ]; then
    log "failed: ~/.dotfiles/AGENTS.md missing (update ~/.dotfiles)"
    FAILED=1
  elif ! cmp -s "$oc_link" "$HOME/.dotfiles/AGENTS.md"; then
    log "failed: opencode rules ($shown is not the dotfiles AGENTS.md; run install.sh --only agents)"
    FAILED=1
  fi
  while IFS= read -r rule; do
    if [ ! -f "$HOME/${rule:2}" ]; then
      log "failed: $rule missing (update ~/.dotfiles)"
      FAILED=1
    fi
  done < <(opencode_instructions ${LANGS[@]+"${LANGS[@]}"})
  [ "$FAILED" = 0 ] || return 0

  if ! managed="$(opencode_render "$architect" "$worker" ${LANGS[@]+"${LANGS[@]}"})" \
    || ! merged="$(opencode_merge "$cur" "$managed")"; then
    log "failed: $cfg (merge)"
    FAILED=1
    return 0
  fi

  # Warnings: neither stops the command.
  if [ "$DRY_RUN" = 0 ] && have opencode && m="$(cd "$dir" && timeout 20 opencode models 2>/dev/null)"; then
    while IFS= read -r name; do
      grep -qxF -- "${name%%#*}" <<<"$m" || log "skipped: model check ($name not listed by opencode)"
    done < <(printf '%s\n' "$architect" "$worker" | sort -u)
  fi
  while IFS=$'\t' read -r name var; do
    [ -n "${!var:-}" ] || log "skipped: mcp $name key (env $var unset)"
  done < <(jq -r '.servers[] | select(.transport == "http") | .name as $n | (.headers // {})[] | [$n, .env] | @tsv' "$REPO_ROOT/mcp/servers.json")

  exclude_locally "$dir" '**/.opencode/opencode.json' .opencode/opencode.json || return 0
  exclude_locally "$dir" '.superpowers/' .superpowers/x || return 0

  mode=600
  if [ ! -e "$target" ]; then
    log "created: $cfg"
  elif [ "$(jq -S . <<<"$cur")" = "$(jq -S . <<<"$merged")" ]; then
    log "unchanged: $cfg"
    merged=""
  else
    log "changed: $cfg"
    mode="$(stat -c %a "$target")"
    copy_to_backup "$target" || return 0
  fi
  if [ "$DRY_RUN" = 0 ] && [ -n "$merged" ]; then
    if ! mkdir -p "$(dirname "$target")"; then
      log "failed: $cfg (mkdir)"
      FAILED=1
      return 0
    fi
    if ! tmp="$(mktemp "$target.XXXXXX")"; then
      log "failed: $cfg (mktemp)"
      FAILED=1
      return 0
    fi
    if ! { printf '%s\n' "$merged" > "$tmp" && chmod "$mode" "$tmp" && mv -f "$tmp" "$target"; }; then
      rm -f "$tmp"
      log "failed: $cfg (write)"
      FAILED=1
      return 0
    fi
  fi
  echo "Restart opencode to load the new configuration: opencode service restart"
}
