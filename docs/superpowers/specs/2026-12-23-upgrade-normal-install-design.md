# `install.sh --upgrade` always runs the normal install — design (#98)

Short design, approved by the user on 2026-12-23.

## Intent

`--upgrade` must bring the machine to the state of the repo, however the dotfiles checkout was updated. Today the normal install (`env_main` + `agents_main`) runs only in the restarted run that follows `--upgrade`'s own pull. When the checkout was already pulled by any other `git pull`, repo changes that only the normal install applies are skipped. Seen on sera01 on 2026-12-21: after the Neovim pin bump (#96), nvim stayed at 0.12.7 and `--check` reported drift.

## Goals

- The normal install runs on every `--upgrade`: nothing to pull, pull skipped (checkout not on `main` or not clean), pull failed, or restarted run after a pull.
- It runs once per `--upgrade`: with a pull, only in the restarted run (from the new code).
- Order unchanged: normal install first, then the other upgrades, then the notices.

## Non-goals

- No change to `--check`, `--check-updates`, the background check or the shell prompt.
- No change to the upgrade method of any component.

## Approaches

- **A (picked by the user): handle `dotfiles` first, then always run the normal install, then the rest.** One run, one install, current order.
- Normal install at the start, before the pull: runs with the old code, then again after the restart (twice). Rejected.
- Normal install at the end: upgrades would run before the install, the reverse of today. Rejected.
- (Earlier option B, rejected on 2026-12-21: re-apply only drift of pinned tools; misses other repo changes.)

## Design

In `updates_upgrade_main` (`lib/updates.sh`):

1. Lock and tool loading as today.
2. Process the `dotfiles` id first, as today (skip reason, `_outdated`, `updates_dotfiles_pull_reexec`). A successful pull `exec`s the restarted run, so nothing below runs in the old process. In the restarted run `dotfiles` is skipped, as today.
3. Whenever execution reaches this point: `env_main 9>&- || return "$?"`, then `agents_main 9>&-` (same failure handling as today).
4. The loop over the other ids, the `_always_upgrade` loop and the notices, as today.

Side effect (accepted): the daily `Update now?` prompt runs the full set of checks every time. On an aligned machine it takes a few seconds and does not ask for sudo (apt status uses `dpkg-query`).

## Tests

- Checkout already current, a tool in applicable drift (e.g. neovim pin): `--upgrade` applies it (`changed:` line).
- With a pull: the normal install runs exactly once (in the restarted run) and before the upgrades (existing tests in `tests/test_updates_git.sh` keep passing).
- Pull fails or is skipped: the normal install still runs, from the current code.

## Docs

User manual: "What `--upgrade` does" (normal install always runs first), the `Update now?` row if it describes the install, and the troubleshooting rows that assume the install runs only after a pull. README only if it describes this behaviour. Remove the workaround from the handoff once merged.

## Left to the builder

Exact refactor shape of the loop (separate `dotfiles` handling vs a flag in the loop), fixture details of the new tests.
