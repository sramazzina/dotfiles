# HANDOFF — 2026-11-25 — project migration (#14) and dotfiles merge progress (last update 2026-12-21 evening; read the last section first; supersedes HANDOFF-2026-11-25-resume.md)

Conversation language with the user: Italian. Artifacts: English. Dev clone: `/home/sramazzina/work/sramazzina/dotfiles` (the older handoff named a wrong path under `work/serasoft/`). Installed clone: `~/.dotfiles` since PR #53 (sera01 migrated 2026-12-11; other known servers still at `~/.agent-dotfiles`; may lag the dev clone by docs-only commits — pull when convenient). All projects live under `/home/sramazzina/work/serasoft/`.

## Migration procedure (#14), as refined today

Per project, one at a time, the user names it:

1. Inspect: branch, unpushed commits, tracked `.claude/` files, secrets in tracked files or `.claude/settings.local.json` (report location/kind only, never values).
2. Ask the user whether the project is a development project. Dev → dry-run `install.sh --enable-dev <dir> [--lang <lang>]` (one `--lang` per language with a file in `languages/`; `java` and `bash` exist; a multi-language project passes several, e.g. `--lang java --lang bash`). Non-dev → no install.
3. Analyse `CLAUDE.md` against the layers (Sonnet subagent for long files) and trim it to non-derivable guidance (criterion recorded on #14): remove versions/trees/standard commands/architecture restating code/layer duplicates/precedence claims/heavy emphasis; keep pointer line (dev projects), purpose, non-standard build needs, deliberate choices with reasons, invariants, conventions, project policies. Source: https://code.claude.com/docs/en/memory and https://code.claude.com/docs/en/best-practices (neither user nor project instructions override each other; target < 200 lines; plain wording over IMPORTANT/MUST).
4. Propose, act on approval. `CLAUDE.md` and handoffs go directly on `main`. Push only when the user asks.

## Projects done

| Project | Type | Install | Notes |
|---|---|---|---|
| cardine | dev, Java | `--lang java` (earlier) | CLAUDE.md already minimal (Rules 17–19 + header) |
| data-loader-v2 | dev, Java | `--lang java` (earlier) | CLAUDE.md 162 → 66, pushed |
| hop-opentelemetry-plugin | dev, Java, development paused (Hop parent intentionally behind) | `--lang java` (earlier) | CLAUDE.md 137 → 76, pushed |
| hop-sqlserver-bulk-loader | dev, Java | `--lang java` today | CLAUDE.md trimmed, release doc fixed (patch by default, minor when planned, CHANGELOG decides), pushed |
| hop-parquet-plugin-enhanced | dev, Java, development paused | `--lang java` today | CLAUDE.md 95 → 35, tracked memory files removed, project `docs/HANDOFF-2026-11-25-resume.md` lists release inconsistencies; pushed. Local branch `fix/39-propagate-previous-fields` unpushed (user's WIP) |
| hop-process-template-plugins | dev, Java | `--lang java` today | CLAUDE.md 160 → 45 (commit `394f04b` on `main`, pushed after rebase on 6 new remote commits). Untracked `.claude/` removed (held an expired hard-coded GitHub token). Tracked `.serena/memories/*.md` overlap the removed content (left as is); `.serena/project.yml` has an unrelated uncommitted Serena regeneration |
| serasoft-vscan | dev, Bash | `--lang bash` today | CLAUDE.md 90 → 39 (`fdde61d`, `4992191`, pushed). Tracked `.claude/settings.local.json` removed and `.claude/` ignored. Stale `tests/run.sh` description and nonexistent Markdown report fixed. Untracked `targets/hop-*.yaml` and `.serena/` are the user's, left as is |
| coster-hop-plugins (`/home/sramazzina/work/customers/Coster/`) | dev, Java, customer project | `--lang java` 2026-11-26 | CLAUDE.md 87 → 28 (`4e0f980` on `main`). Untracked `.claude/` removed and ignored. JDK 11 fixed (Coster runtime). `Encrypted` passwords in `integration/metadata/rdbms/*.json` are dev passwords (user: not a concern). README/pom/adoc leftovers in SeraSoft/coster-hop-plugins#53, left to the project agent |
| iceberg-platform-lab (`/home/sramazzina/work/sramazzina/`; renamed from `iceberg-platform-poc` on 2026-11-26: directory, GitHub repo, remote URL, `~/.claude/projects` dir, Serena config; Compose stack stopped before the rename) | non-dev (lab platform) | none, by choice | CLAUDE.md 19 → 13 (`727b51a`, pushed): all previous content duplicated the layers; now purpose, git workflow (lab changes via branch + PR, docs direct to `main`, confirmed by the user) and the `NOTES.md` `Dnn`/`Fnn` convention |
| dbt-project-iceberg-lab (`/home/sramazzina/work/sramazzina/`, cloned on sera01 on 2026-12-30) | non-dev (dbt skeleton for exercises) | none, by choice | Old lab name replaced and obsolete overrides of global rules removed from `CLAUDE.md` (its issue #1, PR #2, merged). Its verified lab facts and its workflow rule (skeleton changes via issue + branch + PR, exercises direct to `main`) stay |
| clickup-to-odoo | non-dev (Hop flow files) | none, by choice | CLAUDE.md trimmed; project keeps a temporary override: no issues, no branches, no PRs, commit on `main`. 29 local commits NOT pushed (user pushes). Odoo-write hook item recorded in its `docs/HANDOFF-2026-10-31.md` |
| openmetadata-demo | non-dev (demo environment) | none, by choice | CLAUDE.md 66 → 12 with an explicit git workflow (environment changes via branch + PR; docs/runbooks/slides/handoff direct to `main` — inferred from history, user to confirm); pushed |

## Session 2026-12-02 (layer changes, done on this machine)

- **Final review on Opus** (`d2080d7`): `agents/claude/CLAUDE.md` now runs the final whole-branch review (e.g. the SDD final review) on an Opus reviewer subagent (`model: "opus"`) unless the user says otherwise for that review; no escalation question. Per-task reviews and scoped re-reviews stay on Sonnet. The memory note that held this as a standing approval was deleted.
- **Idle compaction off** (`47ef3df`): `settings.fragment.json` enforces `"idleCompaction": false` (Claude Code ≥ 2.1.290; turns off only idle compaction, normal auto-compaction stays on — do not use `autoCompactEnabled: false` or `DISABLE_AUTO_COMPACT`, they turn off both). Test added in `tests/test_install_settings.sh` (107 pass). `install.sh` run on this machine: `changed: settings.idleCompaction`. Other servers get it with `git pull` + `install.sh`; `HANDOFF-2026-11-25-other-servers.md` step 3 now also checks that no project settings file sets `idleCompaction` or `autoCompactEnabled` (none does under `~/work` on this machine).
- **Cleanup**: removed the stale Claude project folder `~/.claude/projects/-home-sramazzina-work-serasoft-claude-config` (7 old session transcripts and memory), the leftover directory `~/work/serasoft/claude-config` (only a `.claude/settings.local.json`), and an empty untracked `CLAUDE.md` in this repo. `~/.agent-dotfiles` is in sync with `main`.
- Dev profile for this repo: enabled on 2026-12-03.

## Open items (the user picks; do not start on your own)

1. **#14 migration** — continue with the next project the user names.
2. **#29** — company-wide changelog/versioning/release strategy for company projects (cardine, data-loader-v2). Hop plugins are out of scope (they follow upstream). Comment on #29 proposes "the CHANGELOG content decides the bump".
3. **#30** — reduce emphasis (MANDATORY/NEVER/ALWAYS) in layers and project CLAUDE.md files; move never-bend rules to hooks/permissions.
4. **Unification list** → issue + PR into `profiles/dev.md`: merge guard (superseded on 2026-12-03: cardine Rule 19 now accepts an explicit merge statement or `gh pr view` state `MERGED`, asks only when ambiguous — use that version, not the literal-`merged` one); `git pull` of `main` at task start. Then trim cardine Rule 19.
5. **Permissions phase 2** (DONE 2026-12-14, see the last session section): prune per-project `.claude/settings.local.json` (data-loader-v2 holds a hard-coded API key in a curl entry — security-relevant; hop-sqlserver-bulk-loader has one-off entries, a broad `Bash(git push *)` allow overlapping the push policy, old `mcp__plugin_serena_serena__*` names, stale `scheduled_tasks.lock`).
6. **Close #14** at the end: comment with server, date, enabled projects, and the non-dev projects left without the dev profile by choice (clickup-to-odoo, openmetadata-demo).
7. **Language files**: add `languages/<lang>.md` only with the first real project in that language (no placeholders). Done for Bash (#31, PR #32, with serasoft-vscan).
8. **Deferred minors** (unchanged from the previous handoff): guard `mvn -pl deploy verify` false ask; `docker -H x push` not caught; README `gh api` bullet lacks `--method`; push-policy and lang-import parked minors (dry run logs `created:` twice for `CLAUDE.local.md`).
9. Interactive live check of `--lang` (verification item 11) still open.
10. Issues opened after this handoff was first written: #33 (delegate worker phases to DeepSeek via opencode, deferred), #34 (local coding model on the DGX Spark, spike), #35 (Windows / Git Bash support in `install.sh`, deferred).

## Session 2026-12-03 (auto mode, voice, dotfiles merge design)

- **`gh pr create` blocked in cardine**: cause verified from cardine transcripts — the auto-mode classifier (`[Destructive or Unwanted Actions]`), not the guard hook, not settings; `permissions.allow` does not override the classifier. Fix `13cd3be`: `autoMode.allow` = `"$defaults"` + a rule for routine gh collaboration (create/edit PRs from a non-default branch, comment on PRs/issues, create/edit issues; merge/close/delete/approve and protected pushes excluded). Installed on this machine. **Live check open**: the user reports on the next cardine PR.
- **cardine Rule 19** (`7ad8a42` in cardine, pushed): merge confirmed by an explicit user statement or `gh pr view` state `MERGED`; the fixed question only when ambiguous; branch deletion only after a confirmed merge.
- **Voice**: `2509fd1` enforced `language: italian` + `voice.enabled`; `215ddc3` stopped enforcing `voice` (Claude Code runs on the office server `sera01`, driven remotely from herdr-app; `/voice` records on the machine running Claude Code → ALSA `snd_func_concat` error there). `language: italian` stays enforced. `voice` key removed by hand from this machine's `~/.claude/settings.json`. The user dictates on the local Linux Mint PC with Handy (installed, works into herdr-app).
- **README** `981f402`: model routing, voice dictation, full enforced-settings list. Tests: 109 pass. All commits pushed; `~/.agent-dotfiles` in sync with `main`.
- Note: the classifier denied a `git push origin main` after "procedi con la correzione" (not an explicit push request) — the push-policy `soft_deny` working as designed.

### Dotfiles merge — Tasks 1–10 DONE, merged (PR #46, squash `7f42f55`, 2026-12-09)

- Spec `docs/superpowers/specs/2026-12-03-dotfiles-merge-design.md`, plan `docs/superpowers/plans/2026-12-03-dotfiles-merge.md` (both amended during execution, see below). Issues #36–#45 (one per Task 1–10, created after the fact, closed by the PR).
- Delivered: `install.sh` = `env` (gate, apt + universe, bat/fd links, gh + Docker repos, tools, oh-my-zsh, `.zshrc` link, login shell) then `agents`; `--only agents|env`; read-only `--check` (`ok/missing/drift/skipped`, exit 0 aligned / 1 not / 2 gate). Code in `lib/{common,agents,env,github_release}.sh`, `tools/*.sh`, `packages/apt.txt`, `shell/zsh/`. README rewritten. 215 hermetic tests (PATH shims; opt-in stateful shims prove bare run 1 → quiet run 2 → `--check` aligned). shellcheck: no warnings beyond the 21 already on `main`.
- Decisions taken during execution (now in spec/README): uv + bun added (script tools; bun run with `SHELL=/bin/sh` so it never edits `~/.zshrc`), `unzip` in apt list; serena-agent installed by env (`uv tool install --python 3.13 --prerelease allow serena-agent`, unpinned); nvm resolves its latest release at install time; **neovim pinned to 0.12.7** (`NVIM_VERSION` in `tools/neovim.sh`, user decision 2026-12-04; status ok/drift/missing, applied only when not ok); login shell not zsh and universe disabled report `drift`; env puts `~/.local/bin`, `~/.opencode/bin`, `~/.bun/bin` and nvm's Node bin on PATH for the run; `GITHUB_TOKEN` never on argv (incl. `tools/install-nvim.sh`, wget via 0600 `WGETRC` temp file) and unset in tests.
- Known minors left: `install-nvim.sh` curl `--retry` may resend without auth; wget temp config left on SIGINT; apt `nodejs` + nvm is report-only drift (installer never removes it).
- First real-machine run: sera01, 2026-12-09/10 (see Task 11 below). Mint PC and DGX Spark (arm64) still open.
- Branch `feat/dotfiles-merge` deleted locally and on the remote (2026-12-09, on the user's explicit request).

### Task 11 — align `sera01` (2026-12-09/10, DONE: `--check` aligned, 29 ok)

Done:
- Installed clone pulled; first `--check`: 22 ok, 6 missing, 1 drift.
- User rotated the GitHub PAT and the OpenRouter key and moved them to `~/.config/exports/secrets` (agent set mode `600`; it was `664`). How they leaked on 2026-12-03, from the transcripts: a `diff mydotfiles/.zshrc ~/.zshrc` in the main session printed the export lines; a subagent printed the test `calls.log` that held the real token on a `curl` argv (fixed in PR #46).
- `install.sh` run by the user (sudo needed for apt). `tool_nvm` and `tool_procs` failed with HTTP 401: the shell still exported the old, revoked `GITHUB_TOKEN`. Rerun of `--only env` with the new token: exit 0. Old shells (and Claude sessions started before) keep the stale token until restarted.
- `~/.zshrc` is now the repo link. Its backup (old secrets in clear) was deleted on the user's request.
- Found on the real run: `tool_nvm_status` always `missing` with real nvm 0.41 → #47, PR #48 merged (`4dccf62`, 216 tests).
- PR #48 went out with the "Generated with Claude Code" footer (agent followed the harness reminder over the Commit hygiene rule; footer removed). Fix at the source: #49, PR #50 merged (`4f331f2`, 217 tests) enforces `attribution: {commit: "", pr: "", sessionUrl: false}`; applied on sera01, and the harness reminder now says no attribution. Memory note `no-attribution-footer` added.
- `gh`: the old revoked PAT stored in `~/.config/gh/hosts.yml` made `gh auth status` exit 1 (installer logged `skipped: gh-auth`). User ran `env -u GITHUB_TOKEN -u GH_TOKEN gh auth logout -h github.com -u sramazzina` (gh refuses logout while `GITHUB_TOKEN` is set), then `gh config set git_protocol ssh -h github.com` (the logout reset it to https). `gh auth status` now exit 0 via `GITHUB_TOKEN`.
- New login shell checked by the user: zsh, theme, `GITHUB_TOKEN` set, node = nvm default 22, `gh` ok.
- apt `nodejs`/`npm` removed by the user (only those two were manual; 149 auto deps; nothing in systemd/cron used `/usr/bin/node`). `npm` left in `config-files` state (harmless; `sudo apt purge npm` to clear).
- All installer backups in `~/.agent-dotfiles-backups/` deleted on the user's request.
- Old-secret cleanup (all values were the rotated ones; same-length in-place masks `ghp_REDACTEDXXX…`, files stay valid): Claude transcripts of 2026-12-03 (main session + Task 7 subagent, 14 tokens), `~/.claude/agent-dashboard/dashboard.db` (50, `integrity_check` ok), `~/.local/share/opencode/opencode.db` (2, after stopping the herdr-started `opencode serve --service` + `opencode-pty daemon`, running since 2026-11-20 with the old env). Orphan `~/.config/zsh/exports/keys` (old OpenRouter key, loaded by nothing) deleted with its folder. Rescan of `~/.claude ~/.config ~/.cache ~/.local/share`: only `~/.config/exports/secrets` holds tokens. Not scanned: system dirs, other machines.

Still open as live checks for the user: Mint PC and DGX Spark (arm64) runs.

### Task 12 — rename to `dotfiles` (2026-12-10)

- Step 1: no change needed. README already used the `dotfiles` URL (rewritten in Task 10); `README.md:13` links the historical spec filename; `docs/verification.md` names a historical fixture; the `install.sh:2` header comment keeps "agent-dotfiles" (user decision: not worth a branch + PR). Anchor `~/.agent-dotfiles` and `~/.agent-dotfiles-backups` keep their names by design.
- Step 2: GitHub repo renamed `sramazzina/agent-dotfiles` → `sramazzina/dotfiles` (old URL redirects).
- Step 3: `origin` = `git@github.com:sramazzina/dotfiles.git` in the dev clone and in `~/.agent-dotfiles`; `git fetch` ok in both.
- Step 5: `sramazzina/mydotfiles` archived.
- Step 6 (last action of the session): dev clone moves to `/home/sramazzina/work/sramazzina/dotfiles`; Claude project folder `~/.claude/projects/-home-sramazzina-work-sramazzina-agent-dotfiles` → `-home-sramazzina-work-sramazzina-dotfiles`; Serena: `.serena/project.yml` has `project_name: "agent-dotfiles"` (untracked, rename to `dotfiles`) and `~/.serena/serena_config.yml` lists the old path under `projects` (update it). Start the next session from the new directory and verify these.
- Step 6 verified on 2026-12-10 (new session): directory, `origin`, Claude project folder, `.serena/project.yml` and `serena_config.yml` all correct. Cleanup on the user's request: `mydotfiles` entry removed from `~/.serena/serena_config.yml` (no other entry points to a missing dir); local clone `~/work/sramazzina/mydotfiles` deleted (no unpushed commits or stashes; untracked `nvim/install-nvim.sh` was the Italian predecessor of `tools/install-nvim.sh`); stale Claude project folders `-home-sramazzina-work-serasoft-agent-dotfiles`, `-home-sramazzina-work-sramazzina-mydotfiles`, `-home-sramazzina-work-sramazzina-mydotfiles-hop-dev-git-info` deleted. Also deleted on the user's request (2026-12-11): `-home-sramazzina-work-customers-rfid-gate` and `-home-sramazzina-work-serasoft-faketory` (only `memory/`, project dirs missing on sera01).

Still open: other machines update `origin` (README "Other machines" section); live runs on the Mint PC and the DGX Spark (arm64).

- **Security:** secrets now live in `~/.config/exports/secrets` (mode `600`); the old values were rotated on 2026-12-09. Never print that file, `~/.zshrc`, or env values; compare tokens by hash only.
- Dev profile enabled for this repo on 2026-12-03 (`install.sh --enable-dev . --lang bash`; `CLAUDE.local.md` is git-excluded). Dev-profile reminders learned the hard way: create one issue per plan Task before execution; run `shellcheck` on changed Bash; include the Rule 15 Serena line in implementer prompts; at the end open the PR directly (no merge/PR menu), the user merges.
- Pending outside this project: cardine live check of the `autoMode.allow` rule on the next PR, and of the new Rule 19 on the next merge (user reports).

Optional: move root `HANDOFF-2026-11-23-bootstrap.md` into `docs/`.

## Session 2026-12-11 (anchor rename, PR #53 merged)

- Anchor renamed `~/.agent-dotfiles` → `~/.dotfiles` (spec `docs/superpowers/specs/2026-12-11-anchor-rename-design.md`, plan `docs/superpowers/plans/2026-12-11-anchor-rename.md`, issues #51 #52, squash `c428abd`). Backups go to `~/.dotfiles-backups`. A leftover `~/.agent-dotfiles` is reported as `drift: legacy anchor …`, never touched. `--enable-dev` rewrites legacy `@~/.agent-dotfiles/` imports. README "Migrate an existing machine to `~/.dotfiles`" has the tested order (pull; old-path install; `--enable-dev` per project; `rm` link + `mv`; install). `docs/HANDOFF-2026-11-25-other-servers.md` step 1 points to it.
- The user already uses `~/.dotfiles` on one fresh machine (not one of the known servers).
- sera01 migrated on 2026-12-11 with the README procedure, no sudo needed: legacy imports rewritten in 10 projects (found by scanning `~/work` for `CLAUDE.local.md`; includes `debezium-lab`, not in the table above, and this repo); `--check` aligned, 29 ok, no legacy line. Dangling old links (`.zshrc`, theme, `CLAUDE.md`, `dev.md`, skill) were backed up to `~/.dotfiles-backups/20261211-133213/`. Stale entries for the old paths remain in `~/.claude.json` (`githubRepoPaths`, two `projects` keys): Claude Code internal state, harmless, left alone. Restart Claude sessions and shells started before the migration.
- Parked minors from the reviews (follow-up issue only if the user wants): rewritten `CLAUDE.local.md` gets mode 0600 (mktemp); a symlinked `CLAUDE.local.md` is replaced by a file; `--enable-dev --dry-run --lang` preview logs `appended` where the real run logs `unchanged`; `scan_stale` does not see skill links still pointing into the old path; test polish (no-backup assert in legacy real-dir test, `CHECK_OUT` not local, CRLF dedupe, write-failure path); README cosmetics (hook-gap wording, `~` vs `$HOME` in the prefix table, list starting at 0); `~/.dotfiles` is a common name, an unrelated one gets backed up (documented in README).
- Pre-existing on `main`: `test_second_run_quiet` fails on sera01 (`unexpected 'missing: '` in run 1, prerequisite not on PATH); not investigated.
- **Next feature (brainstorm started, user request):** `install.sh` upgrade of installed components when newer versions exist. Survey: no upgrade path exists today; `env_step` applies only on `missing` (or non-report-only `drift`), so `ok` components are never updated. Per component: apt packages and gh/Docker repos (apt, no version check); claude, herdr, herdr-core, opencode, uv, bun (curl installers, status = binary exists); serena (`uv tool install`); nvm (latest tag at install, `nvm install --lts`); neovim pinned `NVIM_VERSION=0.12.7` (only pin, drift reinstalls); lazygit, lazydocker, procs (latest GitHub release via `lib/github_release.sh`); oh-my-zsh and zsh plugins (curl / `git clone --depth 1`, no pull). Flags in `install.sh:21-47`: `--dry-run`, `--check`, `--only`, `--enable-dev`, `--lang`. Brainstorming still to do: what "upgrade" should cover and how.

## Session 2026-12-11 (afternoon: first Mint and WSL runs, PR #56 merged)

- First real `install.sh` runs on a Linux Mint 22 machine and on a fresh WSL Ubuntu machine. Diagnosis via throwaway scripts run by the user (outside the repo).
- **#54** (false `drift: apt_universe` on Mint): `apt-cache policy | grep -q` under `pipefail` → SIGPIPE 141 with large output (8.6 KB on Mint, 3 KB on sera01, so never seen there). Fixed by capturing the output first.
- **#55** (`tool_nvm` fails on fresh machines): the repo `.zshrc` exports `XDG_CONFIG_HOME` and `NVM_DIR=$HOME/.nvm`; the nvm installer refuses a non-default `NVM_DIR` that does not exist. Fixed: `mkdir -p ~/.nvm` and `NVM_DIR="$HOME/.nvm"` passed explicitly to the installer.
- PR #56 merged (`1a8e3c1`), 227 tests (known `test_second_run_quiet` failure unchanged). Branch deleted. sera01 `~/.dotfiles` pulled.
- Mint machine: aligned except report-only `drift: tool_nvm (apt nodejs also installed)` (user's choice whether to remove apt `nodejs`/`npm`); universe drift disappears after `git pull`. context7 registered: `--check` never registers MCP servers, only the real run does (and needs `CONTEXT7_API_KEY` exported). Claude Code not yet logged in there (`skipped: claude-auth`), expected.
- Reported only, not fixed: `lib/agents.sh:224` has the same `producer | grep -q` pattern under pipefail on rc files (theoretical, files far below 64 KiB).
- Next: the user runs `install.sh` on `nvidia01` (DGX Spark, arm64, first arm64 real run). The upgrade-feature brainstorm (previous section) is still pending.
- Later the same day: WSL and `nvidia01` (DGX Spark, arm64 — first real arm64 run) aligned after `git pull` + `install.sh`. All known machines are now aligned (sera01, Mint PC, WSL, nvidia01). On `nvidia01` context7 looked missing only because `--check` was run instead of the real run; possible small UX follow-up (user to decide): make the check-mode message say `missing: mcp context7 (not registered: run install.sh)`.
- **Next session: start the upgrade-feature brainstorm** (`superpowers:brainstorming`, survey in the "Session 2026-12-11 (anchor rename …)" section above).

## Session 2026-12-11 (evening: update check, PR #64 merged)

- **Update check at shell start** (spec `docs/superpowers/specs/2026-12-11-update-check-design.md`, plan `docs/superpowers/plans/2026-12-11-update-check.md`, issues #57–#61, squash `062bbcf`): `install.sh --check-updates` / `--upgrade`; `--check` prints `outdated:`; dotfiles repo first (main, clean, ff-only, one re-exec); version checks for every `ENV_TOOLS` tool except claude, Node LTS (update-only), oh-my-zsh, zsh plugins; neovim pin and apt are notices only. `shell/zsh/update-check.zsh` sourced right before the SDKMAN lines (they must stay last — user requirement, tested): once a day background check (`setsid`, ssh `BatchMode`), next shell asks `Update now? [Y/n]` (30 s timeout). oh-my-zsh's own updater disabled. User manual `docs/user-manual.md` (README is now an overview). 280 tests pass (known `test_second_run_quiet` failure unchanged).
- sera01: `~/.dotfiles` pulled to `062bbcf`; the hook is live in new interactive shells. Other machines get it with `git pull` (no `install.sh` run needed for the hook; run it for the rest as usual).
- glow on sera01 was a snap (cannot write `~/.config/glow`): removed by the user; reinstall comes with #62.
- Subagent hygiene: background polling loops like `until pgrep -f "tests/run.sh"` match themselves and never end (left agents "waiting on 1 shell"). Tell implementers to run the suite in the foreground.
- The local `main` held the unpushed handoff commit `4738aca`; its content went in with the #64 squash (verified), local `main` reset to `origin/main`.

**Next (user: urgent):** #62 — glow (GitHub release, snap = drift), tree-sitter-cli (npm global on nvm Node), neovim starter config from kickstart.nvim `init.lua` (latest, no pin; only when `~/.config/nvim` does not exist; add missing kickstart prerequisites to `packages/apt.txt`). Then #63 follow-ups (non-blocking). Stale remote branch `origin/feat/bash-language-layer` noticed, not touched.

## Session 2026-12-11 (late: #62 planned, execution not started)

- Branch `feat/inventory-additions` (local only, not pushed) holds the approved short design `docs/superpowers/specs/2026-12-11-inventory-additions-design.md` (`24649f3`) and the plan `docs/superpowers/plans/2026-12-11-inventory-additions.md` (`48b5ab7`). Task issues: #65 glow, #66 tree-sitter-cli, #67 nvim starter config + apt prerequisites (all part of #62).
- Finding: kickstart.nvim `master` now uses the built-in `vim.pack` (Neovim >= 0.12, our pin 0.12.7 is fine), not lazy.nvim; nvim-treesitter `main` needs tree-sitter CLI + a C compiler. Missing apt prerequisites: make, gcc, xclip.
- **Next:** the user approved the plan direction and asked to start execution right after clearing context: `git switch feat/inventory-additions`, then `superpowers:subagent-driven-development` on the plan (Sonnet implementers and per-task reviewers, final review on Opus, suite in the foreground, never `pgrep -f` polling loops), then open the PR (Closes #65 #66 #67 #62). The user wants this fast.

## Session 2026-12-11 (night: #62 done, PR #68 merged)

- #62 delivered via subagent-driven execution (Sonnet implementers and task reviewers, final review on Opus): PR #68 merged (squash `445d896`), closes #62 #65 #66 #67. Branch `feat/inventory-additions` deleted locally and on the remote.
- `tools/glow.sh` (GitHub release v3.1.0 assets `glow_<ver>_Linux_{x86_64,arm64}.tar.gz` + `checksums.txt`; snap-only glow = report-only drift, `GLOW_SNAP_DIR`); `tools/tree-sitter.sh` (`npm install -g` with the nvm default Node's npm by absolute path; registry.npmjs.org update check); env step `nvim_config` (kickstart.nvim `master` `init.lua` seeded only when `${XDG_CONFIG_HOME:-$HOME/.config}/nvim` does not exist; temp file then move); `make`, `gcc`, `xclip` in `packages/apt.txt`. 294 tests pass, 0 fail: `test_second_run_quiet` passes again (stateful nvm fixture now creates `node`/`npx` stubs).
- Unverified: the `tree-sitter --version` format (`tree-sitter <semver> (<sha>)`) was taken from upstream `crates/cli/build.rs`, because tree-sitter was not installed on sera01; the glow `--version` format was not checked on a real binary either. A mismatch shows as `unknown` in the update check. Confirm on the first real run.
- Parked minors (accepted by the final review): `*/snap/*` also matches `~/snap` paths; glow test duplicates the clean-PATH setup; tree-sitter sudo assertion is substring-only; `NPM_CONFIG_PREFIX`/`.npmrc` prefix edge; seeded `init.lua` has mode 0600 (mktemp); temp `.nvim-init.*` left on SIGINT; empty `~/.config` left after a failed download; no `--dry-run` test for `nvim_config`.
- Subagent hygiene: one implementer claimed a report file it never wrote; the controller re-ran the suite. Keep "write the report with the Write tool" explicit in dispatches.
- sera01: `~/.dotfiles` pulled to `445d896`. **Next for the user:** run `~/.dotfiles/install.sh` (sudo for the new apt packages), then `--check`, and report `tree-sitter --version`. Other machines: `git pull` + `install.sh`.
- Still open: #63 follow-ups (non-blocking); stale remote branch `origin/feat/bash-language-layer`.

## Session 2026-12-14 (sera01 verified, agent-monitor removed, permissions phase 2 done)

- Merged after the previous section, not recorded before: PR #72 (`bf477c7`: hermetic tests keep XDG dirs inside the test home; a glow outside `~/.local/bin` — apt or any other PATH entry — is report-only drift `system install (<path>)`, never removed; fixes #70) and PR #73 (`f018c19`: `~/.config/opencode/AGENTS.md` links to the neutral rules).
- **sera01 verified** after `install.sh`: `--check` aligned, 33 ok, only notice `outdated: oh_my_zsh (1 commits)`. Version formats confirmed on real binaries: `tree-sitter 0.27.3 (<sha>)` and `glow version 3.1.0 (<sha>)` both match the parsers in `tools/tree-sitter.sh` and `tools/glow.sh` (no `unknown` in the update check). This closes the "Unverified" note of the #62 session.
- **Hook errors on every tool call**: cause was the old `agent-monitor` container (Compose project `~/work/oss/Claude-Code-Agent-Monitor`, `restart: unless-stopped`, mounted `~/.claude` as `/root/.claude`). On each start it wrote 8 hooks into `~/.claude/settings.json` calling `node /app/scripts/hook-handler.js`, a path that exists only inside the container. On the user's request: the 8 hook entries removed (rest of `settings.json` verified unchanged), container, image, network and volume removed, source folder and `~/.claude/agent-dashboard/` deleted. The `serena-hooks remind` hook also shows as "PreToolUse:Bash hook error" when it blocks a run of consecutive `grep` calls; that one is by design (left as is).
- **Permissions phase 2** (Sonnet analysis, approved by the user):
  - data-loader-v2: the "hard-coded API key" was `test-api-key-local` and the passwords were test-env defaults, all already committed in `test-env/`; the file is untracked (global git ignore). Not a security issue. `permissions.allow` 113 → 40: removed `git:*` (included push), `python3:*`, `curl:*` (now `curl -s http://localhost:8080/*` only), `Read(//tmp/**)`, `gh auth:*` (could print the token; now `gh auth status`), `docker run/exec/rm/network`, `gh api *`, one-offs, stale `mcp__plugin_serena_serena__*` and unverified `mcp__plugin_github_github__*` names.
  - hop-sqlserver-bulk-loader: 41 → 14: removed `git push *`, `Read(//home/**)`, `find /`, `python3 *`, `gh api *`, fixed-message commits, stale Serena names; Maven variants → `Bash(mvn *)`. Tracked `.m2/settings.xml` is clean: credentials are `${env.GITHUB_ACTOR}`/`${env.GITHUB_TOKEN}` in every committed version.
  - Serena tools are not re-added to project allow lists: the global `serena-hooks auto-approve` hook already approves `mcp__serena__*`. Global `ask`/`deny` rules still apply over project `allow`.
  - Stale `scheduled_tasks.lock` (dead PIDs) removed in hop-sqlserver-bulk-loader and hop-distro-optimizer.
  - Not yet checked live: the next Claude session in those two projects (missing rules show up as prompts or auto-mode decisions).

**Next (user picks):** #63 follow-ups; #14 next project; #29; #30; unification list (item 4); parked minors (context7 `--check` message, `lib/agents.sh:224` `grep -q` under pipefail, stale `origin/feat/bash-language-layer`).

### SSH push to GitHub on sera01 (2026-12-15/16; resolved with agent forwarding)

**Decision 2026-12-16:** the user chose agent forwarding. The dangling `IdentityFile ~/.ssh/github-ssh-key` line was removed from the `Host github.com` block of `~/.ssh/config` (backup `~/.ssh/config.bak-20261216`, delete when no longer needed). `ssh -T git@github.com` still answers "Hi sramazzina!". Known limit: sessions without the forwarded agent (e.g. a detached tmux) cannot push; a key that stays on sera01 and is registered on GitHub would remove it.

**Update 2026-12-16 (later):** `ssh -T git@github.com` answers "Hi sramazzina!". GitHub accepts `SHA256:42N6hmSm/NVwR895oFYsfZjVOIYZNTy7rPhpb/Hw4iM`, offered by the SSH agent (most likely the agent forwarded from the client machine), not by a file in `~/.ssh`. `~/.ssh/github-ssh-key` is still missing, and `~/.ssh/id_ed25519` (`hLmsA8…`) is still not used for GitHub. The pending handoff commit was pushed. Push from sera01 works only while the session has the forwarded agent (a detached tmux or a session without forwarding fails again). **Durable fix (user decides):** keep agent forwarding and drop the dangling `IdentityFile` line, or register a key that stays on sera01 and point `IdentityFile` to it.

History:


- `git push origin main` fails with `Permission denied (publickey)`. This handoff commit is local only until the push works.
- `~/.ssh/config` sends `IdentityFile ~/.ssh/github-ssh-key` for `github.com`. That file was missing on 2026-12-14, appeared on 2026-12-15 (ED25519, `SHA256:42N6hmSm/NVwR895oFYsfZjVOIYZNTy7rPhpb/Hw4iM`, rejected by GitHub), and was gone again on 2026-12-16.
- On 2026-12-16 a new pair `~/.ssh/id_ed25519` / `.pub` appeared (matching, `SHA256:hLmsA8qMQg1O7KKwzax0NvRWVBmbOjVgpm6rDTqGuTM`, comment from the Windows workstation `SERA-SRAMAZZINA`). GitHub rejects it too (`ssh -T -i ~/.ssh/id_ed25519 -o IdentitiesOnly=yes`), so it is not registered on any GitHub account. The SSH agent holds no identities.
- The token has no `admin:public_key` scope, so the registered keys cannot be listed from here.
- To fix (user): register the chosen key on GitHub, point `IdentityFile` in `~/.ssh/config` to it, check `ssh -T git@github.com` answers "Hi sramazzina!", then push. Fallback for a single push without config changes: `git -c credential.helper='!gh auth git-credential' push https://github.com/sramazzina/dotfiles.git main`.

## Session 2026-12-16/21 (#63 done, PR #83 merged; #82 closed, oh-my-zsh stays)

- **#63 closed** by PR #83 (squash `01c7067`), with task issues #74–#81. Plan: `docs/superpowers/plans/2026-12-16-update-check-followups.md`. Branch deleted locally and on the remote; local `main` pulled.
- Delivered: nvm upgrade leaves the Node LTS to `tool_node_lts` (global npm packages and default alias follow); serena ignores a numerically older PyPI upload; diverged zsh plugins named next to behind ones; `--upgrade` takes `check.lock` (waits up to 60 s, `DOTFILES_UPDATE_LOCK_WAIT`) and children do not inherit fd 9; the background check honours the global `core.sshCommand` (includes followed); hook tests wait for the prompt; README/manual pass.
- User decisions (2026-12-16): serena numeric guard; bounded lock wait; read `core.sshCommand`; diverged plugins appended to the detail line.
- Tests: 319 pass, 2 fail: `test_mcp_secret_missing` and `test_mcp_secret_missing_in_check_is_missing_not_failure` (`tests/test_install_mcp.sh`). An implementer reported the same 2 failures on unmodified `main`. Suspected, not verified: the exported `CONTEXT7_API_KEY` leaks into the tests. No issue opened yet (offered to the user).
- Known limits: serena releases that uv cannot resolve still show as outdated; the old hook-test flake was never reproduced (the fix is by construction).
- Parked minors (not blocking): substring instead of exact cache-line assert and a double-negative HEAD check in the diverged-plugin test; orphan `sleep` of up to 20 s after the lock-timeout test (holds no lock); long comment lines in `tools/nvm.sh` and `tools/serena.sh`.
- sera01 installed clone `~/.dotfiles` pulled on 2026-12-21 (#63 fixes active); `--check` aligned, 33 ok. Updates available, not applied: opencode 2.6.6, uv 0.14.0, bun 1.5.0, oh-my-zsh (4 commits). Other machines: the daily update check offers the new version.
- Conversation rule: `AskUserQuestion` text is conversation, so it is in Italian (memory `ask-user-in-italian`).

**#82 closed as not planned (2026-12-21):** the user keeps oh-my-zsh. The reasons are in the closing comment of the issue. No code changed. The local startup benchmark was stopped before it gave results.

**#84 closed (2026-12-21)** by PR #85 (squash `924e74b`): an exported `CONTEXT7_API_KEY` leaked into the tests. The suite is now 321 pass, 0 fail with and without the variable; the 2 failures listed above are gone. Branch deleted locally and on the remote.

**On hold:** #35, native Windows for colleagues (WSL is already covered). Brainstorming started; the findings, options A1/A2/B/C and open points are in the two issue comments of 2026-12-21. Colleagues do not need Claude to use PowerShell, but they know Windows better than a Linux shell. The user is thinking it over and will resume it: do not start a design doc or code before the choice. Reservation of the user about A: relying on Bash feels like staying on Linux in WSL.

**Next:** nothing is assigned. **Open (user picks):** #14 next project; #29; #30; unification list (item 4); older parked minors (context7 `--check` message, `lib/agents.sh:224` `grep -q` under pipefail, stale `origin/feat/bash-language-layer`).

## Session 2026-12-21 (evening: #33 roles design implemented, PR #91 merged)

- **PR #91 merged** (squash `364b22b`), closes the task issues #86–#90. Spec `docs/superpowers/specs/2026-12-21-architect-worker-roles-design.md`, plan `docs/superpowers/plans/2026-12-21-architect-worker-roles.md`. Branch deleted locally and on the remote; local `main` pulled. Suite: 376 pass, 0 fail.
- Delivered: shared rule files `agents/shared/roles.md` and `agents/shared/dev-tools.md` (Claude Code imports them, same meaning as before); `agents/opencode/binding.md`; template `agents/opencode/config.template.json`; `install.sh --enable-opencode <dir> --architect <provider/model> --worker <provider/model> [--lang <lang>]... [--dry-run]` (`lib/opencode.sh`) writes the private `<dir>/.opencode/opencode.json`. Docs: user manual section "Architect and worker roles in opencode", README, `agents/opencode/NOTES.md` ("Verified on 2.6.6" holds the live facts).
- Changes to the approved design, all live-checked on opencode 2.6.6: `edit` rules do not cover MCP tools, so `architect`, `explore`, `reviewer` get only Serena's read tools (`query_project` goes to `general`); the Serena command passes `--agent-interface tools` (a fresh Serena config defaults to REPL; a project-level `agent_interface: REPL` still wins); `explore`/`reviewer` ask before `git switch/add/commit`; every policy rule has a `*=* ` copy for leading assignments, and `git -* push*` covers git options before `push` (both escapes were proven live before the fix).
- Known limits (documented): shell rules are friction, not a sandbox (`sudo`, `command`, `bash -c` not covered; workers can read outside the project); the architect's force push with a git option before `push` only asks; a rejected command can be delegated to `general`; a git worktree has no generated file (enable it before opencode starts there); precedence against a project's own committed permissions is not tested live.
- Live runs used only `openrouter/google/gemini-3.5-flash-lite` and `openrouter/deepseek/deepseek-v4.1-flash`, total about $0.5. Side effects: the global `AGENTS.md` and the rule files reached those two models; one failed request (toy text, no cost) went to OrcaRouter by a set-up error; a toy project entry is in `~/.serena/serena_config.yml`. The user was asked to check the OpenRouter activity log for 2026-12-21 19:49–20:05 and 21:00–21:32 UTC (title calls are invisible in exports); checked by the user on 2026-12-21: consistent with expectations.
- Parked minor: the "every policy rule has a prefixed copy" test checks `policy` only, not `subagentPolicy`.

**Next (the user asked to clear the context first):**
1. DONE 2026-12-21: installed clone `~/.dotfiles` pulled to `6bb84d0`. `.serena/project.yml` has an empty `agent_interface:` (global setting applies).
2. Pilot of spec section 8 on this repository: `~/.dotfiles/install.sh --enable-opencode . --architect <model> --worker <model> --lang bash`; the user picks the model pair; one small real issue from design to PR in opencode; record cost and rework rounds in #33, then close #33. Before it: `.serena/project.yml` of this repo must not set `agent_interface`.

**Still open (user picks):** #35 on hold; #14 next project; #29; #30; unification list (item 4); older parked minors.

## Session 2026-12-21 (late: #33 pilot done, #33 closed)

- Pilot of spec section 8 on this repository: `.opencode/opencode.json` generated (architect `openrouter/google/gemini-3.5-flash-lite`, worker `openrouter/deepseek/deepseek-v4.1-flash`, `--lang bash`; `.opencode/` in `.git/info/exclude`). Issue #92 (`--check` logs `missing: mcp <name> (not registered: run install.sh)` instead of `mcp-added:`) done in opencode by the user: cost $0.074, 0 rework rounds. Controller verified: 377 pass, 0 fail; no new shellcheck findings.
- opencode stopped before the PR and did not tick the checklist; the controller did both. **PR #93 open** (branch `feature/issue-92-mcp-check-message`, closes #92), waiting for the user's merge. Branch prefix `feature/` differs from the repo's `feat/`/`fix/` (noted in #33).
- #33 closed with the pilot results in a comment.
- The `--check` context7 parked minor is solved by #92 once #93 is merged.

**PR #93 merged** (`0755232`), #92 closed; branch deleted locally and on the remote; `main` and the installed clone `~/.dotfiles` pulled to `0755232`.

## Session 2026-12-21 (night: #94 and #96 merged)

- **#94 closed**: PR #95 (`fb9a73c`) adds to `profiles/dev.md` the merge guard (explicit statement or `gh pr view` `MERGED`; ambiguous → check, then ask; cleanup only on a confirmed merge) and `git pull --ff-only` of `main` before a task branch. cardine Rule 19 trimmed to handoff pruning (cardine `e13c3b2`, direct to `main`, via a temporary worktree: the user's WIP branch `fix/api-error-status-mapping` was not touched). Unification list (item 4) done.
- **Neovim pin 0.13.0**: PR #97 (`cd4091d`), issue #96 still open for its last item: real run on sera01 by the user (`install.sh --upgrade`, `nvim --version`, `--check` ok, `:checkhealth vim.deprecated` / `vim.pack`). Readiness check in #96. Expected: deprecation warning for `vim.hl.on_yank()` in the user's `~/.config/nvim/init.lua` (line 252; kickstart PR #2095 open). Milestone 0.13.1 due 2026-12-31 with security fixes: bump again when it ships. arm64 not yet executed (nvidia01).
- `~/.dotfiles` on sera01 left at `fb9a73c` on purpose: `--upgrade` reinstalls neovim only through the normal install that follows its own pull (a pin drift is a notice in the update check).
- Side effect: a research subagent started `nvim` with the real config at 22:58; `vim.pack` installed kickstart plugins into `~/.local/share/nvim/site/pack/core/opt` and created `~/.config/nvim/nvim-pack-lock.json` (what the first start does anyway). Tell research subagents not to start `nvim`.
- Parked: `tools/neovim.sh` header says a bump is "one line", but the test stubs must follow; `tools/install-nvim.sh` `MIN_GLIBC="2.31"` looks too low (0.12.7 and 0.13.0 both need `GLIBC_2.34`; unverified on an old system); `drafts/global-CLAUDE.md.proposed` still has the old merge wording.

- sera01 run (2026-12-21): the checkout was already pulled by a plain `git pull`, so `--upgrade` did not restart and never ran the normal install; nvim stayed 0.12.7. `install.sh --only env` then installed 0.13.0 (SHA256 verified). Gap opened as #98 (option A, user decision: `--upgrade` always runs the normal install). Fixed by #98 (see below).

**#96 closed** (2026-12-21): sera01 `--check` aligned, `:checkhealth vim.deprecated` / `vim.pack` ok. arm64 (nvidia01) not run yet: check `nvim --version` there.

## Session 2026-12-23 (#98 done, PR #99 merged)

- **#98 closed** by PR #99 (squash `0a93a04`). Spec `docs/superpowers/specs/2026-12-23-upgrade-normal-install-design.md`, plan `docs/superpowers/plans/2026-12-23-upgrade-normal-install.md`. Every `install.sh --upgrade` now runs the normal install once: after the restart when it pulls, directly otherwise (current checkout, skipped or failed pull). Loop body moved into `updates_upgrade_id`. 383 pass, 0 fail. Branch deleted locally and on the remote.
- Behaviour change for users: `--upgrade` and the daily `Update now?` prompt install what is missing (also a tool removed on purpose) and may ask for sudo; offline, a missing tool makes it exit 1.
- Accepted minors: the gate-failure test was green before the change (`updates_prepare` gates first); the rc assert in the failed-pull test proves little alone. Optional docs touch-ups: say explicitly that a removed tool comes back; README developer note could mention `--upgrade`.
- To check (user): on sera01, `~/.dotfiles/install.sh --upgrade` with a current checkout shows `unchanged: tool_neovim`.

## Session 2026-12-29 (new project garmin-mcp initialized)

- `/home/sramazzina/work/sramazzina/garmin-mcp` (new, dev, Java; personal Garmin MCP server): `git init` on `main`, `install.sh --enable-dev . --lang java`, Serena `project create --language java`, prompt renamed to `docs/SPEC.md`, minimal `.gitignore` (secrets, `.env*`, Serena local/cache, Java build/IDE), initial commit `33f8129` pushed to `origin` `git@github.com:sramazzina/garmin-mcp.git`. The GitHub repo is public: the user's choice, although the spec asks for a private one (health data; filled-in parameters will expose IPs, DNS names, admin network).
- Development happens in another session/agent. Left to it: gitleaks (not installed; the spec asks for a scan before commits), spec parameters, `CLAUDE.md` (Phase 0), approve the `CLAUDE.local.md` imports at the first session.
- Later the same day: the user wants garmin-mcp developed with **opencode** (test), open source (Apache-2.0 `LICENSE`, `a6788a6`), public repo kept on purpose, secrets and sensitive configuration outside the project directory. Spec updated by garmin-mcp PR #2 (`0d96950`, closes garmin-mcp #1): public repo, example-only parameters, INV-8, external config directory (section 10). `CLAUDE.md` vs `AGENTS.md` left as is: the user is still deciding.
- **opencode 2.7.0 checked** (live, toy project, ~$0.07): config valid, 2.6.6 facts hold, but `architect` could escalate through `session.create` with a `build` session (not new; 2.6.6 had no check). Fixed by dotfiles PR #101 (`b9b2f39`, closes #100): role agents deny `opencode_*` and `automation_*`; NOTES.md "Verified on 2.7.0"; manual states the shell is not covered. `~/.dotfiles` pulled to `b9b2f39`; this repo's `.opencode/opencode.json` regenerated (pilot models). The user's opencode service still ran 2.6.6: `opencode service restart` needed.
- **Model choice for garmin-mcp pending (user decides; step 4 then: `install.sh --enable-opencode` there).** Research (OpenRouter prices 2026-12-29): cheapest `deepseek/deepseek-v4.1-flash-1214` for both (~$27-54 for an assumed 30 architect sessions + 150 worker tasks); recommended architect `anthropic/claude-sonnet-5.6` + worker `deepseek/deepseek-v4.1-flash-1214` (~$63-88); quality `claude-opus-5.6` + `claude-sonnet-5.6` (~$510). Use the dated `-1214` id, not `deepseek-v4.1-flash`. Suggest OpenRouter data collection `deny` / ZDR.

- **Decision (user, 2026-12-29): garmin-mcp is developed with Claude Code, not opencode** (after a cost analysis of Kimi K3.1 Pro + DeepSeek 1214: typical ~$80-105, close to Sonnet + DeepSeek; Kimi's high output volume is the main cost risk). No `.opencode/` in garmin-mcp. Claude Code readiness checked: `CLAUDE.local.md` imports resolve, ignored by git; `main` in sync; Serena `java`; context7 connected; `install.sh --check` aligned (33 ok). Spec then changed by garmin-mcp PR #4 (`c31ffb5`, closes #3): Java 21 LTS (matches the installed OpenJDK 21); new phase 7 "Analisi UI" (dedicated analysis session; the UI is not read-only, e.g. it configures the IP allowlist; the analysis resolves the conflict with spec sections 6 and 10; no UI code before approval). Gaps for the dev session: gitleaks not installed; the folder must be trusted at the first `claude` start (Serena then starts).

**Next:** nothing assigned. garmin-mcp development continues in its own session. Possible follow-up (user decides): make the opencode flow open the PR and use the repo branch prefixes. **Still open (user picks):** #35 on hold; #14 next project; #29; #30; `lib/agents.sh` `grep -q` under pipefail; stale `origin/feat/bash-language-layer`.
