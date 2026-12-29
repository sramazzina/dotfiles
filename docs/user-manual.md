# User manual

How to install, check and update a machine with `install.sh`, what the installer manages, and what to do when something goes wrong. Developer topics (repo layout, adding a tool, tests, rule layers, agent internals) are in the [README](../README.md).

## Quick start

```bash
sudo apt-get install -y git
git clone https://github.com/sramazzina/dotfiles.git ~/.dotfiles
~/.dotfiles/install.sh
```

Then open a new login shell (the login shell is now zsh). If the installer added you to the `docker` group, log out and in again.

Day to day:

| Command | Use |
|---|---|
| `./install.sh --check` | Read-only report: what is missing or different. Expect `aligned`. |
| `./install.sh` | Make the machine match the repo. Safe to repeat; an aligned machine prints only `unchanged:` lines. |
| `./install.sh --check-updates` | Look for newer versions and write the update cache. |
| `./install.sh --upgrade` | Upgrade what is outdated. |

The clone goes to `~/.dotfiles` on purpose: every project that enables the dev profile imports rules with `@~/.dotfiles/...`, and the hook path in `~/.claude/settings.json` points there. A clone elsewhere also works: the installer creates `~/.dotfiles` as a symlink to it. If `~/.dotfiles` exists and is not this clone, the installer moves it to `~/.dotfiles-backups/<timestamp>/` and prints `backed-up:`.

During a run, `env` puts `~/.local/bin`, `~/.opencode/bin`, `~/.bun/bin` (and the bin directory of the nvm default Node) on `PATH`, so later steps and `agents` find the tools it just installed. Interactive shells get the same directories from the repo `.zshrc`.

Supported platforms: the `env` component targets Ubuntu 24.04-based systems (Ubuntu 24.04, Linux Mint 22, DGX OS 7). It needs `apt-get`, an `ID` or `ID_LIKE` of `debian` or `ubuntu` in `/etc/os-release`, and `x86_64` or `aarch64`. Older releases may lack packages (for example `eza` exists only in Ubuntu 24.04 or newer and Debian 13 or newer). On any other platform `env` stops with `unsupported platform: ...` and exit code 2, and `agents` does not start in a default run. `--only agents` skips the gate.

## `install.sh` modes and flags

```
install.sh [--only agents|env] [--check] [--dry-run]
install.sh --check-updates
install.sh --upgrade
install.sh --enable-dev <dir> [--lang <lang>]... [--dry-run]
install.sh --enable-opencode <dir> --architect <provider/model> --worker <provider/model> [--lang <lang>]... [--dry-run]
install.sh --help
```

| Flag | Effect |
|---|---|
| (none) | Full install: `env`, then `agents`. `env` runs first because `agents` needs `claude`, `jq` and `gh`. |
| `--only agents` | Agent configuration only. Works on any system; installs nothing and does not change `PATH`. |
| `--only env` | Environment only. |
| `--dry-run` | Prints each action prefixed `DRY-RUN ` and changes nothing. A step a real run would apply prints `DRY-RUN would apply: <step>`. |
| `--check` | Read-only alignment report, one line per item (see below). Implies a dry run. |
| `--check-updates` | Looks for newer versions of the installed components and writes the update cache. Never changes a tool. Prints `outdated:`, `skipped:`, `unknown:` and `note:` lines and ends with `updates: N available`. |
| `--upgrade` | Updates the dotfiles checkout, runs the normal install, upgrades every outdated component, then prints the notices. Prints `upgraded:`, `skipped:`, `unknown:`, `failed:`, `pulled:` and `note:` lines, plus the lines of the normal install. |
| `--enable-dev <dir>` | Enables the dev profile in one project (see "Enable the dev profile"). |
| `--lang <lang>` | With `--enable-dev`: also imports `languages/<lang>.md`. Repeatable. With `--enable-opencode`: lists the language file in `instructions`; repeatable. |
| `--enable-opencode <dir>` | Writes the architect/worker configuration of opencode for one project (see "Architect and worker roles in opencode"). |
| `--architect <provider/model>` | With `--enable-opencode`: model of the main agent (and of the final reviewer). |
| `--worker <provider/model>` | With `--enable-opencode`: model of the worker agents and of the session titles. |
| `--help`, `-h` | Prints the usage and exits 0. |

Combinations:

- `--check-updates` and `--upgrade` exclude each other and every other option (`--only`, `--check`, `--dry-run`, `--enable-dev`, `--lang`). Repeating the same flag is fine.
- `--enable-dev` cannot be combined with `--only` or `--check`.
- `--enable-opencode` cannot be combined with `--enable-dev`, `--only`, `--check`, `--check-updates` or `--upgrade`. The two enable commands are independent: a project can have either or both.
- `--architect` and `--worker` need `--enable-opencode`.
- `--lang` needs `--enable-dev` or `--enable-opencode`.
- `--only` accepts only `agents` or `env`.

Exit codes:

| Code | Meaning |
|---|---|
| `0` | Success (with `--check`: aligned). `--check-updates` exits 0, also when a look failed; it exits 2 only on an unsupported platform. |
| `1` | A `failed:` line; a missing `jq` or `claude`; a skipped MCP or settings step; with `--check`, a machine that is not aligned. |
| `2` | Usage error (any invalid combination, a missing or empty option argument, an unknown language, a model that is not `provider/model[#variant]`, a directory that does not exist, a first `--enable-opencode` run without both models) or an `env` platform refusal. |

A failing `env` step is reported and the other steps still run; the run ends with exit code 1.

Root work runs `sudo -v` lazily, just before the first step that needs root, so a run with nothing to do as root never asks for a password. If `sudo` is unavailable or the password fails, the installer prints `failed: sudo`, the step that needs root fails, the other steps still run and the run exits 1. The third-party user installers (Claude Code, herdr, hc, opencode, nvm, uv, bun) and `uv tool install` never run under sudo. `tools/install-nvim.sh` calls `sudo` by itself, so the neovim step may ask for the password separately.

`GITHUB_TOKEN`, when set in the environment, is used for GitHub API calls (rate limit).

### Summary lines

Every action prints one line. In `--dry-run` each line is prefixed `DRY-RUN `.

| Prefix | Meaning |
|---|---|
| `linked:` / `unchanged:` | Symlink created / already correct. `unchanged:` also covers settings and ignore entries. |
| `created:` / `appended:` | `--enable-dev`: `CLAUDE.local.md` created / import (or git exclude entry) appended. `--enable-opencode`: `.opencode/opencode.json` created / git exclude entry appended. |
| `backed-up:` | An existing file was moved (for `settings.json`: copied) to the backup directory. |
| `changed:` / `seeded:` | Enforced settings key changed / seeded key added. `changed: <item>` also marks an applied `env` step. |
| `mcp-added:` / `mcp-ok:` / `drift:` | MCP server registered / matches the manifest / differs (left alone). |
| `missing:` | A prerequisite was not found. |
| `stale:` | A link into this clone whose source is gone (reported, never deleted). |
| `skipped: <what>` | Step not attempted (for example `skipped: mcp context7 (env CONTEXT7_API_KEY unset)`). `--enable-dev` may print `skipped: ignore (not a git repo)` and `skipped: dev-profile-check (run install.sh first)`. `--enable-opencode` may print `skipped: model check (<model> not listed by opencode)` and `skipped: mcp context7 key (env CONTEXT7_API_KEY unset)`. |
| `failed: <what>` | Hard failure (for example `failed: link <target>`, `failed: mcp (invalid manifest)`). |

Backups go to `~/.dotfiles-backups/<YYYYmmdd-HHMMSS>[-N]/` (path preserved relative to `$HOME`). The directory is created only when something is backed up.

### `--check` statuses

`--check` compares the machine with the desired state for both components. It never prints secret values.

| Status | Meaning |
|---|---|
| `ok` | Matches the repo. |
| `missing` | Not installed or not linked. Also: the package list is unreadable, there is no passwd entry for the user, the key variable of an MCP server is unset, or an MCP server is not registered yet (`missing: mcp <name> (not registered: run install.sh)`). |
| `drift` | Present but different: `~/.zshrc` is a regular file, the login shell is not zsh, `universe` is disabled, settings keys differ from the fragment, neovim is not the pinned version, apt `nodejs` is installed next to nvm. |
| `skipped` | Not applicable (for example `apt_universe` on Debian) or not attempted. |
| `outdated` | A line `outdated: <item> (<old> → <new>)` under an `ok` item: a newer version exists. It is informational: not counted, no effect on the exit code, never printed when the version check fails or says `skip`. It needs network access. |

The last lines are `check: N ok, N missing, N drift, N skipped` and `aligned` or `not aligned`.

Apt `nodejs` next to nvm is `drift`: a normal run prints `unchanged: tool_nvm (drift: apt nodejs also installed)` and `--check` prints `drift: tool_nvm (apt nodejs also installed)`. The installer never removes it. Remove it by hand (`sudo apt-get remove nodejs npm`) to get `aligned`. In `--check` the settings merge counts each differing key once (one `drift: settings.<key>` line per key) and no backup is made. For neovim, `--check` compares the installed version with the pinned one without network access.

### Align an existing machine

1. `./install.sh --check`: see what is missing or different.
2. Move secrets and per-machine exports out of the old `~/.zshrc` into `~/.config/exports/` (see "Shell").
3. `./install.sh`.
4. `./install.sh --check`: expect `aligned`. Open a new login shell.

## Automatic update check

The repo `.zshrc` loads `shell/zsh/update-check.zsh`. In an interactive shell it behaves like oh-my-zsh's own reminder, but covers the whole machine.

### How it works

1. Once per interval (default 1 day) the shell starts `install.sh --check-updates` in the background and prints nothing. The time of the last look is stored in the cache. The background look never asks anything: it has no terminal, `ssh` runs in batch mode (no passphrase or host-key prompt) with connect timeouts, and `git fetch` gives up on a stalled transfer. The ssh command is `$GIT_SSH_COMMAND`, else the global `core.sshCommand` (so a custom key or config keeps working), else plain `ssh`; the batch-mode options are appended to it. A look that cannot connect fails silently. `--check-updates` run by hand may still prompt.
2. The check asks each installed component whether a newer version exists (see the components table) and writes the result to the cache.
3. The next interactive shell finds updates in the cache, lists them and asks:

```
[dotfiles] updates available:
  uv           0.5.1 → 0.5.2
  serena       2.0.0 → 2.1.0
  note: 3 apt packages upgradable (sudo apt upgrade)
Update now? [Y/n]
```

| Answer | Effect |
|---|---|
| Enter, `y`, `Y` | Runs `install.sh --upgrade` in the foreground: the normal install first, then the upgrades. The cache of pending updates is removed when it ends. |
| `n`, `N` | Dismisses the list. The cache entry is removed; the next look happens after the interval. |
| No answer within 30 s | The prompt ends for this shell. The cache is kept, so the next shell asks again. |
| Any other answer | Nothing is done and the cache is kept. |

If the cache has only notices and no updates, the shell prints the notices once and removes the cache. Only one shell prompts at a time: a second shell that opens meanwhile skips the prompt.

The check runs only in a shell that is interactive and has a terminal on input and output. Scripts, `zsh -c` and pipes never trigger it.

### Notices

A notice is shown but never applied:

- `N apt packages upgradable (sudo apt upgrade)`: the count comes from `apt list --upgradable` on the existing package index. The check never runs `apt update` or `sudo`.
- `neovim X available, pinned Y`: neovim is pinned in `tools/neovim.sh`. To move to a new version, change `NVIM_VERSION`.

### Opt-out and knobs

Set these in `~/.config/exports/` or in the environment of the shell:

| Variable | Default | Effect |
|---|---|---|
| `DOTFILES_UPDATE=off` | unset | Disables the check and the prompt. |
| `DOTFILES_UPDATE_DAYS` | `1` | Interval between background looks, in days. |
| `DOTFILES_UPDATE_TIMEOUT` | `30` | Seconds to wait for the answer to the prompt. |
| `DOTFILES_UPDATE_LOCK_WAIT` | `60` | Seconds `--upgrade` waits for a running background look (see "What `--upgrade` does"). A non-numeric value means `60`. |
| `DOTFILES_INSTALL` | `install.sh` of the checkout that holds the `.zshrc` | Installer to run. |

oh-my-zsh's own updater is disabled in `.zshrc` (`zstyle ':omz:update' mode disabled`). This check replaces it.

### Cache

Files in `${XDG_CACHE_HOME:-~/.cache}/dotfiles/`:

| File | Content |
|---|---|
| `updates` | The pending updates and notices (`item <id> <detail>`, `note <text>`). |
| `last-check` | Unix time of the last look. |
| `check.lock` | Held while a look runs. A second look at the same time does nothing; `--upgrade` waits for it. Child processes do not inherit the lock, so it ends with the look. |
| `prompt.lock` | Held while a shell shows the prompt. |

A run of `--check-updates` rewrites `updates` and `last-check`. Delete `last-check` to force a look in the next shell.

### The dotfiles repo itself

`dotfiles` is the first item of every check. It is checked and upgraded only when all of these hold:

- the checkout is on branch `main`;
- there are no local changes to tracked files (untracked files do not count);
- the checkout is behind `origin/main` and has no commits of its own that `origin/main` lacks. A diverged checkout is reported as `skipped: dotfiles (diverged from origin/main)`. The oh-my-zsh and plugin clones follow the same rule: a clone with local commits is reported as `skipped: oh_my_zsh (diverged)` or `skipped: zsh_plugins (diverged (<plugin>))` and is not pulled. When one plugin is behind and another has diverged, the plugin is upgraded and the detail names the other: `<plugin> <N> commits (diverged: <plugin>)`; when all behind plugins have diverged, the item is `skip diverged (<plugins>)`.

Otherwise it is reported as `skipped: dotfiles (not on main)` or `(local changes)` and left alone. This keeps the update from touching work in progress. The update is `git pull --ff-only`: it never merges.

After a successful pull, `install.sh --upgrade` restarts once from the new code (`pulled: dotfiles (N commits), restarting from the new code`), so the normal install and the upgrades use the new code. If the pull fails, `failed: dotfiles` is printed and the run continues with the old code.

### What `--upgrade` does with the other components

`--upgrade` first handles the dotfiles checkout (see above), then always runs the normal install (`env` and `agents`), also when there was nothing to pull, the pull was skipped or failed, or you pulled the checkout yourself. The normal install installs what is missing, applies drift it can fix (for example a new neovim pin), and updates links, settings and MCP servers. It runs once per `--upgrade` and may ask for the sudo password when a step needs root. On an unsupported platform `--upgrade` stops with exit code 2.

Then each outdated component is upgraded in turn; one failure does not stop the others (it prints `failed: <id>` and the exit code is 1). Before it starts, `--upgrade` takes `check.lock` and waits up to 60 s (`DOTFILES_UPDATE_LOCK_WAIT`, in seconds) for a background look to end (it prints `note: waiting for a running update check` when it has to wait), so the look does not rewrite the cache this run removes. On timeout it prints `note: update check still running, lock not taken` and continues. After the upgrades, the notices are printed again and the update cache is removed. See the "Upgrade" column below for the method of each component.

## Software components

`install.sh` manages the components below. "Version check" is what `--check-updates` and `--check` use to decide that a component is outdated. Tools are installed only when missing; the upgrade method in the last column applies to `--upgrade`. All tools install as the user, never under sudo, and none edits shell rc files (the repo `.zshrc` has the needed lines). Third-party scripts are used unpinned (latest) and rely on their own checksum checks.

### System

| Component | Purpose | Location | Installed with | Version check | Upgrade |
|---|---|---|---|---|---|
| apt `universe` | Repository that holds some packages (for example `eza`) | `/etc/apt/` | `add-apt-repository` (package `software-properties-common`, present on the desktop and server images of the target systems) on Ubuntu-family systems; `skipped` on Debian | none | not upgraded |
| apt packages | Base utilities, listed in `packages/apt.txt`: `git jq zip unzip python3 fzf zsh ncdu duf ripgrep fd-find bat ranger zoxide eza glances iotop lsof rsync curl make gcc xclip` (`make` and `gcc` build the neovim plugins, `xclip` gives neovim the system clipboard: the kickstart.nvim prerequisites) | system | one `apt-get install -y` for the missing ones; `unzip` is there because the bun installer needs it | none | notice only: `N apt packages upgradable (sudo apt upgrade)` |
| `bat` and `fd` links | Short command names for `batcat` and `fdfind` | `~/.local/bin/bat`, `~/.local/bin/fd` | symlinks, only when the target exists and the name is free (an existing file or other link is never replaced) | none | not upgraded |
| GitHub CLI (`gh`) | GitHub from the shell | system | official GitHub apt repo (keyring in `/etc/apt/keyrings`, source in `/etc/apt/sources.list.d/`) | none | with apt (not checked) |
| Docker | Containers | system | official Docker apt repo (`docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin`), only if `docker` is missing from `PATH`; adds the user to the `docker` group. An existing Docker is never touched | none | not upgraded |

On Mint and DGX OS the repository sources use `UBUNTU_CODENAME` from `/etc/os-release`.

### Tools

Order is the install order (`ENV_TOOLS`); `serena` needs `uv` before it.

| Component | Purpose | Location | Installed with | Version check | Upgrade |
|---|---|---|---|---|---|
| `claude` (Claude Code) | Coding agent CLI | `~/.local/bin/claude` | official installer script | none | self-updating, excluded from the check |
| `herdr` | Terminal workspace manager | `~/.local/bin/herdr` | official installer script | `herdr --version` against `https://herdr.dev/latest.json` (the manifest the installer reads) | re-runs the installer |
| `herdr-core` (`hc`) | Core of herdr | `~/.local/bin/herdr-core` | official installer script | `herdr-core --version` against `https://releases.herdr.dev/core/latest.json` | re-runs the installer |
| `opencode` | Coding agent CLI | `~/.opencode/bin/opencode` | official installer script (`--no-modify-path`) | `opencode --version` against `https://opencode.ai/update/api/latest/cli/npm` | re-runs the installer |
| `uv` | Python package and tool manager | `~/.local/bin/uv` | official installer script (`UV_NO_MODIFY_PATH=1`) | `uv --version` against the latest GitHub release of `astral-sh/uv` | re-runs the installer |
| `serena` | Code navigation MCP server (`serena-agent`); the `agents` component needs `serena` and `serena-hooks` | `~/.local/bin/serena`, `~/.local/bin/serena-hooks` (uv tool) | `uv tool install --python 3.13 --prerelease allow serena-agent` | `uv tool list` against PyPI: the newest non-yanked release by upload time, prereleases included; an update is reported when that version differs from the installed one and is not numerically older (an older backport uploaded last is ignored). Releases that `uv` cannot resolve are a known limit of this check | `uv tool upgrade --prerelease allow serena-agent` |
| `bun` | JavaScript runtime | `~/.bun/bin/bun` | official installer script, run with `SHELL=/bin/sh` so it does not edit `~/.zshrc` | `bun --version` against the latest GitHub release of `oven-sh/bun` | re-runs the installer |
| `nvm` | Node version manager | `~/.nvm` | official nvm script of the latest release (`PROFILE=/dev/null`), then `nvm install --lts` only when no Node LTS is installed | `nvm --version` against the latest GitHub release of `nvm-sh/nvm` | re-runs the installer; installs an LTS only when none exists (otherwise the Node LTS item upgrades Node) |
| `tree-sitter` | tree-sitter CLI (needed by nvim-treesitter) | the global bin dir of the nvm default Node (`nvm which default`) | `npm install -g tree-sitter-cli` with that Node, never sudo; fails when nvm or its default Node is missing | `tree-sitter --version` against the `version` field of `registry.npmjs.org/tree-sitter-cli/latest`; silent when not installed | re-runs `npm install -g tree-sitter-cli`; kept across Node LTS upgrades by `--reinstall-packages-from=current` |
| `neovim` | Editor | system (`tools/install-nvim.sh`, removes the apt package; asks for sudo) | pinned version (`NVIM_VERSION` in `tools/neovim.sh`) | `--check`: installed against the pin (no network). Update check: a notice when upstream has a newer release | pinned: reinstalled only when the version differs from the pin; a newer release is a notice |
| `lazygit` | Git terminal UI | `~/.local/bin/lazygit` | GitHub release asset for the architecture, checksum verified | `lazygit --version` against the latest GitHub release of `jesseduffield/lazygit` | re-installs the release asset |
| `lazydocker` | Docker terminal UI | `~/.local/bin/lazydocker` | GitHub release asset, checksum verified | `lazydocker --version` against the latest release of `jesseduffield/lazydocker` | re-installs the release asset |
| `procs` | Process viewer | `~/.local/bin/procs` | GitHub release asset (no checksum published) | `procs --version` against the latest release of `dalance/procs` | re-installs the release asset |
| `glow` | Markdown reader | `~/.local/bin/glow` | GitHub release asset, checksum verified; only `~/.local/bin/glow` counts as installed; a snap (`/snap/bin/glow`) or system (apt, other) glow is reported as drift and never removed | `glow --version` against the latest release of `charmbracelet/glow` | re-installs the release asset |
| Node LTS | Node runtime (update only: it is installed by the `nvm` step) | `~/.nvm/versions/node/` | `nvm install --lts` | `nvm version "lts/*"` against `nvm version-remote --lts`; silent without nvm or an installed LTS | `nvm install --lts --reinstall-packages-from=current`, then `nvm alias default 'lts/*'`: global npm packages move to the new Node and new shells use it. When nvm and Node are both outdated, one `--upgrade` installs the new LTS once, through this item, with the packages carried over (so `tree-sitter-cli` follows) |

No tool needs an always-upgrade run: every checked tool compares versions. `claude` is excluded because it updates itself.

### Shell

| Component | Purpose | Location | Installed with | Version check | Upgrade |
|---|---|---|---|---|---|
| neovim starter config | Starting configuration for neovim | `${XDG_CONFIG_HOME:-~/.config}/nvim/init.lua` | `init.lua` of kickstart.nvim (`master`), seeded once and only when no nvim config dir exists (an existing dir, even empty, is never touched); the first `nvim` start installs the plugins with `vim.pack`. To be replaced later by your own config | none | never updated or overwritten |
| oh-my-zsh | zsh framework | `~/.oh-my-zsh` | official unattended installer (`RUNZSH=no CHSH=no KEEP_ZSHRC=yes`) | git: commits behind upstream | `git pull --ff-only` |
| `zsh-autosuggestions`, `zsh-syntax-highlighting` | zsh plugins | `$ZSH_CUSTOM/plugins/` | `git clone --depth 1` from `zsh-users` | git: commits behind upstream, per plugin | `git pull --ff-only` per plugin |
| theme `robbyrussell` | Prompt theme from this repo | `$ZSH_CUSTOM/themes/robbyrussell.zsh-theme` | symlink to `shell/zsh/themes/` | none | follows the repo |
| `~/.zshrc` | Shell configuration from this repo | `~/.zshrc` | symlink to `shell/zsh/.zshrc`; the old file is backed up | none | follows the repo |
| login shell | zsh as the login shell | passwd entry | `sudo chsh -s "$(command -v zsh)" "$USER"` | none | not upgraded |
| `dotfiles` | This checkout | `~/.dotfiles` | `git clone` | git: commits behind `origin/main` (only on a clean `main`) | `git pull --ff-only`, then a restart (see above) |

The repo `.zshrc` puts `~/.local/bin` and `~/.opencode/bin` on `PATH`, initialises nvm, keeps the guarded bun and sdkman lines, loads the update check, and loads `~/.config/exports/` through `load_exports`. Secrets and per-machine values (API keys, hosts) belong in `~/.config/exports/`, never in this repo; the installer does not manage that directory. When it replaces an old `~/.zshrc`, it prints `note: move to ~/.config/exports/: <names>` for the variables the old file exported (names only, never values; the file is parsed, never sourced).

### Agents

`./install.sh --only agents` runs these on any system. Prerequisites: `jq` and `claude` (without them the settings and MCP steps are skipped and the run exits 1). Also reported when missing: `git`, `gh`, `serena`, `serena-hooks`, `uvx`, `node`, `npx`. `claude` and `gh` should be logged in. These items have no version check; `--upgrade` re-applies them because it always runs the normal install, also after a manual `git pull`.

| Item | Purpose | Location | How it is applied |
|---|---|---|---|
| Anchor | Fixed path for all imports | `~/.dotfiles` | symlink to the clone (left as is if the clone is there) |
| Global rules | Universal rules for every project | `~/.claude/CLAUDE.md` | symlink to `agents/claude/CLAUDE.md` |
| Dev profile | Development rules, opt-in per project | `~/.claude/profiles/dev.md` | symlink to `agents/claude/dev.md` |
| opencode rules | Neutral rules only, so opencode does not fall back to the Claude-only `~/.claude/CLAUDE.md` | `${XDG_CONFIG_HOME:-$HOME/.config}/opencode/AGENTS.md` | symlink to the clone's `AGENTS.md` (`~/.dotfiles/AGENTS.md` when installed from the anchor); an existing real file is backed up; other files in that directory are never touched. Restart the opencode service (`opencode service restart`) or the herdr-started opencode sessions to pick it up |
| Skills | Skills from `skills/` (today `serena-query-project`) | `~/.claude/skills/<name>` | symlink per skill; `~/.claude/skills/synced` is never touched |
| Settings | Enforced and seeded Claude Code settings | `~/.claude/settings.json` | merge of `agents/claude/settings.fragment.json`. Enforced keys always win; seeded keys (`model`, `effortLevel`) only when absent; `permissions` and `autoMode` lists are merged as a union with local entries; other local keys are kept |
| MCP servers | `context7` and `serena` | user scope in `~/.claude.json` | `claude mcp add`. An existing server with a different definition is reported as `drift` and never overwritten |
| Guard hook | Friction before irreversible commands | `hooks/guard-irreversible.sh` | wired through the settings fragment |

Enforced settings include `permissions.defaultMode: auto`, `CLAUDE_CODE_SUBAGENT_MODEL: sonnet`, the Serena and guard hooks, `statusLine`, `attribution` (empty), `enabledPlugins`, `skillOverrides`, the `autoMode` block and `language: italian`. The `voice` key is never touched.

`CONTEXT7_API_KEY` must be exported for the first `context7` registration on a machine. The manifest references it by name only. The value is passed to `claude mcp add -H`, so it is briefly visible in the process list (a CLI limitation); the installer never prints it. Servers already registered are only compared, so later runs do not need the variable.

## Enable the dev profile in a project

The universal rules apply everywhere. The development layer is opt-in per project:

```bash
~/.dotfiles/install.sh --enable-dev /path/to/project [--lang <lang>]...    # --dry-run supported
```

- Adds `@~/.claude/profiles/dev.md` to `<project>/CLAUDE.local.md` (created if absent, no-op if present).
- In a git repo, adds `CLAUDE.local.md` to `.git/info/exclude` (no tracked file changes).
- Each `--lang <lang>` appends `@~/.dotfiles/languages/<lang>.md` after the dev import, once per language. An unknown name prints `unknown language: <name>` and `available: ...`, exits 2 and writes nothing.
- Old `@~/.agent-dotfiles/` imports are rewritten to `@~/.dotfiles/`.
- It never commits. The first Claude session in the project shows a one-time import approval dialog: accept it (declining disables the import for that project).

## Architect and worker roles in opencode

`--enable-opencode` configures one project so that opencode works as architect and workers: the main agent (`architect`) designs and delegates, and worker agents edit the code. Each role has its own model, and any `provider/model` fits either role. Use it to move the work to a cheaper or local model.

```bash
~/.dotfiles/install.sh --enable-opencode /path/to/project \
  --architect openrouter/google/gemini-3.5-flash-lite \
  --worker openrouter/deepseek/deepseek-v4.1-flash \
  --lang bash                                    # --dry-run supported
opencode service restart                         # load the new configuration
```

| Flag | Effect |
|---|---|
| `--enable-opencode <dir>` | The project directory. |
| `--architect <provider/model[#variant]>` | Model of the `architect` and `reviewer` agents, and the top-level `model`. |
| `--worker <provider/model[#variant]>` | Model of the `general` and `explore` agents and of the `title` agent. |
| `--lang <lang>` | Language rule file for the project. Repeatable. |
| `--dry-run` | Prints the summary lines (`DRY-RUN` prefix) and the restart reminder, and writes nothing. |

- The first run needs both models. A later run without `--architect` or `--worker` keeps the value in the file, so after a pull that changes the permissions you re-apply with `install.sh --enable-opencode <dir>`. `--lang` works the same way: none keeps the current languages, and one or more replace the whole list.
- A model has the form `provider/model`, where the model part may contain `/`, with an optional `#variant`. Anything else exits with code 2.
- The command refuses to write (`failed:` line, exit code 1) when the global file `~/.config/opencode/AGENTS.md` is missing or is not the dotfiles `AGENTS.md` (run `install.sh --only agents`) or when a rule file it lists is missing under `~/.dotfiles` (update that clone).

### What it writes

- `<dir>/.opencode/opencode.json`, mode 600 when created. opencode loads it with no wrapper and it outranks a committed `opencode.json`.
- `**/.opencode/opencode.json` and `.superpowers/` in the repo-local `.git/info/exclude` (`appended:` lines), unless already ignored. The command never commits.
- If git tracks `.opencode/opencode.json`, it prints `failed: ... (tracked by git)` and changes nothing: the file belongs to the project. A file that is not valid JSON is reported and left untouched.
- The command owns these keys and keeps every other key: `default_agent` (`architect`), `model`, `permissions`, `agents`, `instructions`, `plugins`, `mcp.servers`. In `instructions` it owns only its own `~/.dotfiles/...` entries, and in `plugins` only the superpowers entry. An existing file is copied to the backup directory when its content changes.
- `instructions`: the role rules (`agents/shared/roles.md`, `agents/opencode/binding.md`), the dev profile, `agents/shared/dev-tools.md` and one `languages/<lang>.md` per language. The global `AGENTS.md` is loaded by the link that `--only agents` creates.
- `plugins`: superpowers, pinned to a git tag.
- `mcp.servers`: context7 and serena, generated from `mcp/servers.json`. The context7 key is written as `{env:CONTEXT7_API_KEY}`, never as a value.

| Agent | Mode | Model | Purpose |
|---|---|---|---|
| `architect` | primary | architect | Main agent. Starts every session. |
| `general` | subagent | worker | All worker tasks, including per-task code reviews. |
| `explore` | subagent | worker | Searches. |
| `reviewer` | subagent | architect | Final whole-branch review. Cannot edit. |
| `title` | built-in | worker | Session titles, so that no third model is called. |

Summary lines: `created:`, `changed:` or `unchanged:` for the file, `appended:` for the exclude entries, `backed-up:` when an existing file changed. Two warnings never stop the command: `skipped: model check (<model> not listed by opencode)` (a provider that is not reachable yet, see below) and `skipped: mcp context7 key (env CONTEXT7_API_KEY unset)`. The command ends with a reminder to restart opencode.

### Prerequisites

- opencode with a configured provider.
- Serena: the generated server command passes `--agent-interface tools`, so the global Serena setting does not matter. A project whose own `.serena/project.yml` sets `agent_interface: REPL` wins over that flag: the agents then get only `serena_repl`, not the symbolic tools. Leave that key empty in projects that you enable.
- The global link of `install.sh --only agents` (see "Agents").

### Keys, restart and when to run it again

- The keys must be in the environment of the opencode process: the provider key (for example `OPENROUTER_API_KEY`) and `CONTEXT7_API_KEY`. Without the provider key a session can start on another provider's model. A terminal started by a tool such as `hc` does not inherit your shell environment: pass the keys explicitly.
- opencode reads the file at start. After every change run `opencode service restart` (or restart your own opencode sessions).
- The text of a rule file is live: after a `git pull` that only edits the text of a rule file, a restart is enough. Run the command again after you change a model or a language, and after a `git pull` that changes the permissions, the agents, the MCP servers or the list of rule files.
- A git worktree does not contain the generated file: git does not track it. In a new worktree opencode behaves as in a project that is not enabled (agent `build`, your default model). Before you start opencode there, run the command for the worktree with both models, or copy `.opencode/opencode.json` into it.

### Permissions

- `architect` edits only `docs/**` and `*.md`. Every other edit goes to a worker.
- The shell of `architect`, `explore` and `reviewer` asks by default. Reading commands, git for inspection, branches and commits, and `gh issue` and `gh pr` are allowed for the `architect`; `explore` and `reviewer` are read-only, so for them `git switch`, `git add` and `git commit` ask. A listed command that has a redirection or a command substitution asks again. `general` has no shell limit.
- Every `git push` of the `architect` asks. The `general`, `explore` and `reviewer` agents have a deny rule for `git push`, also with a leading assignment or `env` (`HUSKY=0 git push`) and with a git option before the subcommand (`git --no-pager push`, `git -c k=v push`, `git -C dir push`). `gh pr merge`, `gh release create|edit|delete|upload`, `gh workflow run`, `gh secret set|delete|remove`, `gh variable set|delete`, `gh api`, `mvn deploy`, `./mvnw deploy` and `docker push` ask for every agent, also with a leading assignment (`FOO=1 gh pr merge 1`). `gh repo delete` and a force push that names `main` or `master` are denied for every agent, also with a leading assignment. A force push of the `architect` with a git option before `push` (`git -C . push --force origin main`) only asks. Not covered: a command behind `sudo`, `command` or `bash -c`; a worker command that starts with a git option and contains ` push` later (`git -C dir commit -m "fix push"`) is denied by mistake. Claude Code is different: its guard script lets a feature-branch push through.
- The read-only agents (`architect`, `explore`, `reviewer`) have only the read tools of Serena. A Serena write tool, and `query_project`, are denied for them. To explore another codebase with `query_project`, delegate to `general`.
- `architect`, `general`, `explore` and `reviewer` have a deny rule for the `opencode_*` and `automation_*` tools, so through opencode's tools they cannot create or prompt another session (for example a `build` session, which has none of these limits), call the opencode API, or manage automations. The shell is not covered: `general` can still start another opencode session from a command.
- The shell rules match the command text. They are friction for normal cases, not a sandbox: a listed command can still write through its own options, and a command hidden in `bash -c` can escape. A worker is not confined to the project directory: it can read files outside it.
- To work without the roles in a session, switch to the built-in `build` agent by hand (the TUI footer shows `shift+tab agents`). A project that is not enabled has no `architect`: opencode starts on `build`.

### Another provider in a role

Any `provider/model` fits either role. A model on the DGX Spark, for example, needs configuration only: define the provider in your own opencode configuration, then name it in the command, here as the worker. This case is not tested yet (#34):

```bash
~/.dotfiles/install.sh --enable-opencode /path/to/project --worker <spark-provider>/<model>
```

`<spark-provider>` is the provider id of your opencode configuration. If opencode does not list the model yet, the command prints the `skipped: model check` warning and writes the file anyway.

### How to disable it

If the file holds only what the command wrote, delete `<dir>/.opencode/opencode.json` and restart opencode. The two exclude entries can stay.

If the file also has content of your own, remove only the managed entries: `default_agent`, `model` and `permissions`; the agents `architect`, `general`, `explore`, `reviewer` and `title` inside `agents`; the servers `context7` and `serena` inside `mcp.servers`; the `~/.dotfiles/...` entries of `instructions`; and the superpowers entry of `plugins`. Your own agents and servers in `agents` and `mcp.servers` stay. An edit inside a managed agent (for example an extra allow rule for a test command) is replaced on every run of the command.

## Migrate an existing machine to `~/.dotfiles`

Run these steps back to back:

0. `git -C ~/.agent-dotfiles pull`
1. `~/.agent-dotfiles/install.sh`: creates the `~/.dotfiles` link to the clone; both paths work and the legacy anchor is reported as drift.
2. `~/.dotfiles/install.sh --enable-dev <project> --lang <lang>...` in each dev project.
3. `rm ~/.dotfiles`, then `mv ~/.agent-dotfiles ~/.dotfiles`. Check with `[ -L ~/.dotfiles ]` first: `mv` fails while the link exists.
4. `~/.dotfiles/install.sh`: relinks everything to the new real path. `--check` shows `aligned`.

In two short gaps (after step 0 and after step 3) the global rules and the guard hook do not load. Start a new Claude session only after step 4, and open a new login shell. The installer never moves, deletes or relinks `~/.agent-dotfiles` itself. Other machines that cloned the old `agent-dotfiles` URL keep working through the GitHub redirect; update the remote anyway:

```bash
git -C ~/.dotfiles remote set-url origin https://github.com/sramazzina/dotfiles.git
```

## Troubleshooting

| Symptom | Cause and action |
|---|---|
| `unknown: <id>` in `--check-updates` or `--upgrade`; no `outdated:` line | The version check failed, usually without network or the vendor endpoint is down. Nothing is changed. Run again later. A tool is never upgraded on a failed check. |
| `unknown:` for many GitHub-based tools at once | GitHub API rate limit (unauthenticated calls). Export `GITHUB_TOKEN` (see below). API calls time out after 30 s. |
| Offline shell start | The background look fails silently and still counts as done for the interval. Run `./install.sh --check-updates` by hand when online. |
| Prompt never appears | `DOTFILES_UPDATE=off` is set; the shell is not interactive; the last look is younger than `DOTFILES_UPDATE_DAYS`; another shell holds `prompt.lock`; or there is nothing to update. Delete `~/.cache/dotfiles/last-check` to force a look. |
| Prompt appears in every shell | You did not answer. Answer `n` to dismiss, or `y` to upgrade. A timeout keeps the list. |
| `skipped: dotfiles (not on main)`, `(local changes)`, `(diverged from origin/main)` | The checkout is not in a state the installer may update. Switch to `main`, commit or stash tracked changes, or reconcile with `origin/main` by hand. |
| New `GITHUB_TOKEN` or changed token, but shells still fail | Open shells keep the old environment. Open a new shell, or `export GITHUB_TOKEN=...` in the current one, then run `./install.sh --check-updates`. |
| Another check or prompt seems stuck | A second `--check-updates` running at the same time does nothing (it holds `check.lock`). Wait for the first to end. `--upgrade` waits up to 60 s for the running one, then continues without the lock. A lock is released when its process ends; a stale file is harmless. |
| `--upgrade` asks for the sudo password | It runs the normal install first; a missing apt package, a new neovim pin or another step may need root. |
| `--check` says `drift: tool_nvm (apt nodejs also installed)` | Remove the apt package by hand: `sudo apt-get remove nodejs npm`. |
| `failed: <id>` after `--upgrade` | Run `./install.sh --upgrade` again (a plain `./install.sh` only installs missing tools); the exit code was 1. Other components were still upgraded. |

### `GITHUB_TOKEN`

Without a token, GitHub allows about 60 API calls per hour per address. The update check calls the API once per GitHub-based component (uv, bun, nvm, lazygit, lazydocker, procs, glow, neovim). Export a token to raise the limit (it is sent only to the GitHub API):

```bash
export GITHUB_TOKEN=<token>   # never commit it
```

Put it in `~/.config/exports/` so every shell has it. The `herdr`, `herdr-core`, `opencode`, `serena` and `tree-sitter` (registry.npmjs.org) checks use their own endpoints and are not affected by the limit.
