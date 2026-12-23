#!/usr/bin/env bash
# dotfiles installer. Idempotent. Components: env (Linux environment) and agents (Claude Code adapter).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$(readlink -f "$0")")" && pwd -P)"
DRY_RUN=0
FAILED=0
ONLY=""
CHECK=0
ENABLE_DEV_DIR=""
ENABLE_OPENCODE_DIR=""
ARCHITECT_MODEL=""
WORKER_MODEL=""
UPDATE_MODE=""
LANGS=()

source "$REPO_ROOT/lib/common.sh"
source "$REPO_ROOT/lib/agents.sh"
source "$REPO_ROOT/lib/opencode.sh"
source "$REPO_ROOT/lib/env.sh"
source "$REPO_ROOT/lib/updates.sh"

usage() {
  cat <<'USAGE'
Usage:
  install.sh [--only agents|env] [--check] [--dry-run]
                                             full install (env, then agents); --only runs one component;
                                             --check reports state without changing anything
  install.sh --check-updates                 look for newer versions of the installed tools and write the update cache
  install.sh --upgrade                       update the dotfiles checkout, run the install, upgrade what is outdated
                                             (--check-updates and --upgrade exclude every other option)
  install.sh --enable-dev <dir> [--lang <lang>]... [--dry-run]
                                             enable dev profile (and language rules) in one project
  install.sh --enable-opencode <dir> --architect <provider/model[#variant]> --worker <provider/model[#variant]>
                                      [--lang <lang>]... [--dry-run]
                                             bind an architect and a worker model to opencode in one project
                                             (a later run without --architect, --worker or --lang keeps the current values;
                                             excludes --enable-dev, --only, --check, --check-updates and --upgrade)
  install.sh --help
USAGE
}

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
      --check) CHECK=1; DRY_RUN=1 ;;
      --only)
        { [ $# -ge 2 ] && [ -n "$2" ]; } || { usage >&2; exit 2; }
        case "$2" in agents|env) ONLY="$2" ;; *) usage >&2; exit 2 ;; esac
        shift ;;
      --check-updates|--upgrade)
        { [ -z "$UPDATE_MODE" ] || [ "$UPDATE_MODE" = "$1" ]; } || { usage >&2; exit 2; }
        UPDATE_MODE="$1" ;;
      --enable-dev)
        [ $# -ge 2 ] && [ -n "$2" ] || { usage >&2; exit 2; }
        ENABLE_DEV_DIR="$2"; shift ;;
      --enable-opencode)
        if [ $# -lt 2 ] || [ -z "$2" ]; then usage >&2; exit 2; fi
        ENABLE_OPENCODE_DIR="$2"; shift ;;
      --architect)
        if [ $# -lt 2 ] || [ -z "$2" ]; then usage >&2; exit 2; fi
        ARCHITECT_MODEL="$2"; shift ;;
      --worker)
        if [ $# -lt 2 ] || [ -z "$2" ]; then usage >&2; exit 2; fi
        WORKER_MODEL="$2"; shift ;;
      --lang)
        [ $# -ge 2 ] && [ -n "$2" ] || { usage >&2; exit 2; }
        LANGS+=("$2"); shift ;;
      --help|-h) usage; exit 0 ;;
      *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
  done

  if [ ${#LANGS[@]} -gt 0 ] && [ -z "$ENABLE_DEV_DIR" ] && [ -z "$ENABLE_OPENCODE_DIR" ]; then
    usage >&2
    exit 2
  fi

  if { [ -n "$ARCHITECT_MODEL" ] || [ -n "$WORKER_MODEL" ]; } && [ -z "$ENABLE_OPENCODE_DIR" ]; then
    usage >&2
    exit 2
  fi

  if [ -n "$ENABLE_OPENCODE_DIR" ] && { [ -n "$ENABLE_DEV_DIR" ] || [ -n "$ONLY" ] || [ "$CHECK" = 1 ] || [ -n "$UPDATE_MODE" ]; }; then
    usage >&2
    exit 2
  fi

  if [ -n "$ENABLE_DEV_DIR" ] && { [ -n "$ONLY" ] || [ "$CHECK" = 1 ]; }; then
    usage >&2
    exit 2
  fi

  if [ -n "$UPDATE_MODE" ] && { [ "$CHECK" = 1 ] || [ "$DRY_RUN" = 1 ] || [ -n "$ONLY" ] || [ -n "$ENABLE_DEV_DIR" ]; }; then
    usage >&2
    exit 2
  fi

  if [ -n "$UPDATE_MODE" ]; then
    updates_prepare || exit "$?"
    if [ "$UPDATE_MODE" = --upgrade ]; then updates_upgrade_main; else updates_check_main; fi
    exit "$FAILED"
  fi

  if [ -n "$ENABLE_DEV_DIR" ]; then
    enable_dev "$ENABLE_DEV_DIR"
    exit "$FAILED"
  fi

  if [ -n "$ENABLE_OPENCODE_DIR" ]; then
    enable_opencode "$ENABLE_OPENCODE_DIR"
    exit "$FAILED"
  fi

  [ "$ONLY" = agents ] || env_main || exit "$?"
  [ "$ONLY" = env ] || agents_main
  if [ "$CHECK" = 1 ]; then
    print_check_summary
    [ $((CHECK_MISSING + CHECK_DRIFT)) = 0 ] || FAILED=1
  fi
  exit "$FAILED"
}

main "$@"
