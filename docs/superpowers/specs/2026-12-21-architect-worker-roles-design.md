# Architect/worker roles for every harness — design

Issue: #33. Status: approved by the user on 2026-12-21.

Origin of each decision: **[user]** = decided by the user; **[call]** = proposed by the designer, open to correction. Facts marked **[spike]** were observed on opencode 2.6.6 on 2026-12-21; **[docs]** were only read.

## 1. Intent

The user codes either with Claude Code or with opencode. With opencode, no Claude model is involved by default: the user picks two models per project, an **architect** (the role Opus has today) and a **worker** (the role Sonnet has today). Both work under the same delegation rules as in Claude Code.

Why: lower cost at the same work quality and, later, code that stays on the company network with a model served from the DGX Spark (#34).

## 2. Goals, non-goals, anti-goals

**Goals**
- The delegation rules exist once and serve both harnesses. [user]
- Claude Code: always Opus and Sonnet, globally. [user]
- opencode: models chosen per project, no machine-wide default pair. [user]
- One installer command enables a project; its files stay out of git.
- In opencode, permissions back the rule that the architect does not edit code. [user]
- Any `provider/model` fits either role, so the Spark needs configuration only. [user]

**Non-goals**
- Claude Code driving opencode through `hc` (the previous scope of #33).
- Serving a model on the Spark (#34).
- Adapters for pi and goose.
- Permission enforcement of the architect role in Claude Code: it keeps the written rule. [call]
- An opencode equivalent of the `serena-hooks` reminders. [call]

**Anti-goals**
- Claude Code behaves differently after the rules move.
- The architect does the worker's job because delegation is blocked or awkward.
- A model that the user did not choose receives project code without notice.
- Secrets or personal choices end up in a project's git history.

## 3. Approaches considered

1. **Generated per-project file (chosen by the user).** The installer writes `.opencode/opencode.json` with models, permissions and references to the rule files in `~/.dotfiles`. Bash and JSON like the rest of the repo, and mostly proven by the spikes. Rule text is live; a change to permissions, agents or MCP needs the command to be run again in each project.
2. **opencode plugin.** The project holds only the two models and a plugin of ours injects the rest. Everything is live, but it adds JavaScript to the repo and depends on opencode's plugin API. Not tested.
3. **Global opencode config with per-project models.** Rejected: it would turn the roles on in projects that are not enabled.

## 4. Shared rule files

| File | Content | Read by |
|---|---|---|
| `agents/shared/roles.md` (new) | Delegation rules in terms of architect and worker; the workflow-skill obligations | Claude Code (global), opencode (enabled projects) |
| `agents/shared/dev-tools.md` (new) | Rule 15, "Plan execution" and "Tools", moved from `agents/claude/dev.md` | Claude Code (dev projects), opencode (enabled projects) |
| `agents/claude/CLAUDE.md` | Imports `roles.md`; keeps the Claude binding and the dev profile check | Claude Code |
| `agents/claude/dev.md` | Imports `profiles/dev.md` and `dev-tools.md` | Claude Code |
| `agents/opencode/binding.md` (new) | The opencode binding | opencode |

These files live in `agents/shared/`, not `profiles/`, because they name tools (superpowers, Serena, context7) and the neutral files must not. [call]

**`roles.md`** carries every rule of today's "Model routing" section with the model names replaced by roles:
- The main agent is the architect: design, analysis, planning, decomposition, accepting or rejecting work, talking to the user.
- The worker is mandatory for development, code review and analysis, web research, exploration, and reading and summarizing documents.
- Worker reviewers review the code; the architect judges their findings.
- The final whole-branch review runs on a subagent with the architect's model. No escalation question.
- The architect writes no production or test code; it may run a few targeted reads or commands to verify a result.
- Escalation to a more capable model than the routing assigns: ask the user first (operation, model, reason). A standing approval counts.

**Claude binding** (stays in `agents/claude/CLAUDE.md`): architect = Opus (`opus` alias, currently Opus 5.5); worker = Sonnet through the Agent tool with `model: "sonnet"`, with `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` as fallback; final review = `model: "opus"`.

**opencode binding**: the main agent is `architect`; the worker agents are `general` (all worker tasks) and `explore` (searches); the final review goes to `reviewer`. A skill's "general-purpose" subagent means `general`. Never pass `model` to the subagent tool: the agent's configured model decides, and "model" lines in skill templates are ignored. If a delegation is denied, report it; do not do the work yourself.

In `dev-tools.md`, Claude tool names (`Read`, `Grep`, `Edit`) become "built-in read, search and edit tools". No other wording changes in meaning.

## 5. The per-project opencode configuration

### 5.1 Command

```
install.sh --enable-opencode <dir> --architect <provider/model> --worker <provider/model> [--lang <lang>]... [--dry-run]
```

- The first run needs both models. A later run without `--architect` or `--worker` keeps the value already in the file, so re-applying after a permission change is `--enable-opencode <dir>`. Languages work the same way: no `--lang` keeps the current ones; one or more `--lang` replace the whole list. [call]
- A model value has the form `provider/model`, where the model part may contain `/`, with an optional `#variant`. Anything else exits 2.
- If `opencode` is installed and does not list the model, print a warning and continue: a provider such as the Spark may not be reachable yet. [call]
- It excludes `--enable-dev`, `--only`, `--check`, `--check-updates` and `--upgrade`. The two enable commands are independent: a project can have either or both.
- It always includes the dev profile, because opencode is used for coding. [call]
- Two preconditions, checked before writing; if one fails, stop with an error that names the fix. The global opencode link to `AGENTS.md` exists (otherwise the universal rules would silently not load), and every referenced rule file exists under `~/.dotfiles` (that clone may be older than the one running the command). [call]
- If `CONTEXT7_API_KEY` is unset, print a warning and continue.
- Output uses the installer's existing summary lines, then a reminder to restart opencode (`opencode service restart`).

### 5.2 File and git

The command writes `<dir>/.opencode/opencode.json`. opencode loads it with no wrapper or environment variable, and it outranks a committed `opencode.json` [spike].

- `.opencode/opencode.json` and `.superpowers/` go into the repo-local `info/exclude`, unless already ignored. Superpowers writes working files into the second one [spike].
- If git already tracks `.opencode/opencode.json`, stop with an error and change nothing: it belongs to the project.
- Merge, do not overwrite: the installer owns the keys in 5.3 and keeps every other key. In `instructions` and `plugins` it owns only its own entries (paths under `~/.dotfiles/`; the superpowers entry).
- Invalid JSON: report the failure and leave the file untouched. Copy an existing file to the backup directory only when its content changes, as `merge_settings` does (`copy_to_backup`).

### 5.3 Managed content

- `default_agent`: `architect`.
- `model`: the architect's model, so that built-in agents without their own model do not fall back to an unknown one.
- `instructions`: `agents/shared/roles.md`, `agents/opencode/binding.md`, `profiles/dev.md`, `agents/shared/dev-tools.md` and one `languages/<lang>.md` per language, all as `~/.dotfiles/...` paths. `AGENTS.md` is not listed: the existing global link loads it. opencode expands `~/` here and concatenates `instructions` from all sources [spike].
- `plugins`: superpowers from its git repository, pinned to a tag kept in one place in this repo. 7.0.2 is the version tested. [call]
- `mcp.servers`: generated from `mcp/servers.json`. `http` becomes `remote`, `stdio` becomes `local`. Header values are written as `{env:NAME}`, never as the secret. Serena gets a new `agents.opencode.args` override in that manifest, with a non-Claude context; the Claude registration reads only `agents.claude` and is not affected.
- `agents`:

| Agent | Mode | Model | Purpose |
|---|---|---|---|
| `architect` | primary | architect | main agent |
| `general` | subagent | worker | all worker tasks; the name superpowers uses |
| `explore` | subagent | worker | searches |
| `reviewer` | subagent | architect | final whole-branch review; cannot edit |
| `title` | built-in | worker | session titles, so no third model is used |

Each managed agent also has a short `system` text that states its role. All agents, subagents included, read the same `instructions`, so without it a worker could take the architect's rules as its own.

The built-in `build` agent stays available: switching to it by hand is the user's way out of the roles for a session. [call]

The format is the opencode v2 schema used in the spikes: `agents.<name>` with `permissions` as an array of `{action, resource, effect}`. The static part (agents, permissions, plugin) is a JSON template under `agents/opencode/`; the installer fills in the models, languages and MCP servers.

## 6. Permissions

opencode applies the **last** matching rule, and agent rules come after top-level ones [docs]. A top-level `deny` is therefore cancelled by a broad agent rule placed later. So the policy block of 6.2 is the last part of every managed agent's list, and is also present at top level for the built-in agents.

### 6.1 Architect

- `edit`: deny everything, then allow `docs/**` and `*.md`. `*.md` also matches in subdirectories [spike]; this is intended.
- `subagent`: deny everything, then allow `general`, `explore` and `reviewer`.
- `shell`: **ask by default**, then allow a list of routine commands: reading (`ls`, `cat`, `head`, `tail`, `grep`, `rg`, `wc`, `pwd`), git for inspection, branches and commits, and `gh` for issues and PRs. A listed command that contains a redirection or a command substitution goes back to ask. [call]

Why shell needs rules: in the spikes a blocked architect wrote the file through the shell. Why ask and not deny: test commands differ per project, and a denied architect cannot verify the worker's result; the user sees the command and decides. Known limit: a listed command can still write through its own options (`git log --output=...`). This is friction for normal cases, not a sandbox.

Rule order for shell: `*` ask, then the allowed commands, then ask for redirections and substitutions, then the policy block.

The other managed agents (the policy block always follows): [call]

| Agent | edit | shell | subagent |
|---|---|---|---|
| `general` | allow | allow | deny |
| `explore` | deny | as the architect, but `git switch`, `git add` and `git commit` ask | deny |
| `reviewer` | deny | as the architect, but `git switch`, `git add` and `git commit` ask | deny |

`edit` rules do not cover MCP tools: in the live check the architect changed a file through Serena's `replace_content`. So `architect`, `explore` and `reviewer` also deny `serena_*` and then allow a list of Serena read tools. `query_project` is not in the list, because it shows the user's other projects; exploring another codebase goes to `general`. [call]

### 6.2 Policy for all managed agents

Equivalent of the irreversible-operations guard and the push policy:

- Deny: `gh repo delete`; a force push that names `main` or `master`.
- Ask: every other `git push`, and the `ask` list in `agents/claude/settings.fragment.json` (merge, releases, deploy, `docker push`, workflow runs, secrets, variables), plus `gh api`.
- Every rule above also has a prefixed copy (`*=* ` + pattern, same effect), because opencode keeps a leading assignment or `env` (`FOO=1 gh pr merge 1`, `HUSKY=0 git push`) in the matched text. All prefixed asks come before all denies, so the last match is still a deny. A push with a git global option (`git --no-pager push`, `git -c k=v push`) asks (`git -* push*`).
- Worker agents: deny every `git push`, also with a leading assignment, `env` or a git global option: `git push*`, `git -C * push*`, `git -* push*` and the `*=* ` copies of the three. Rule 16 already says that they never push. A worker's `git -C dir commit -m "fix push"` is denied too (accepted false positive). A force push of the architect with a git option before `push` only asks.

Difference from Claude Code: the guard script reads the push destination and lets feature-branch pushes through. Patterns cannot do that reliably, so in opencode every architect push asks. Rule 16 keeps pushes few. [call]

Patterns match command text, so a command behind `sudo`, `command` or `bash -c` can escape; the rules cover leading assignments, `env` and git global options only. The guard has the same purpose (friction, not a boundary), but parses more.

## 7. Testing

Automated, in the existing suite, with temporary homes and no network:
- `roles.md` and `dev-tools.md` name no Claude model; every rule of the current routing section is present; rule numbers stay unique; import and `instructions` targets exist.
- The existing assertions in `tests/test_rules.sh` that look for the moved text (model routing, Rule 15, the Rule 6 note) are updated to the new files, not dropped. The review compares the text Claude Code loads before and after the move: only the role names and the built-in tool names may differ.
- Command: first run, re-run that keeps models and languages, model change, foreign keys preserved, tracked file refused, invalid JSON untouched, exclude entries, `--dry-run` writes nothing, invalid flags and models exit 2.
- Generated file: each agent has the right model; the policy block comes last in every managed agent; no secret value appears even when `CONTEXT7_API_KEY` is set.

Manual, on real opencode, before the PR (not covered by the spikes):
1. The TUI, not only `opencode run`, starts on `architect` with the right model.
2. An `ask` raised in a background subagent reaches the user.
3. Serena and context7 connect, and the agents can call them under the names the rules use. MCP tools are exposed through Code Mode by default [docs]; turn it off for these servers if it gets in the way.
4. Superpowers loads from the pinned git reference.
5. The permission patterns give the expected result on a table of real commands, compound ones included.
6. A project that is not enabled behaves as today.

`~/.dotfiles` is a separate clone on `main` and is the live configuration, so these tests must not switch its branch. They run with a temporary `HOME` whose `.dotfiles` points to the work clone, and with the opencode credentials made available there without copying them into the repo.

If 2 or 3 fails, stop and return to the user: the design depends on them.

## 8. Pilot and success measures

Pilot, after the merge and the update of `~/.dotfiles`: this repository, on one small real issue: no customer code, and a fast test suite. [call] The user picks the model pair at that point.

Success:
- The issue goes from design to PR in opencode with no Claude model involved.
- Session data and the OpenRouter activity log show only the two chosen models. The log is the reference: the title call was not visible from opencode [spike].
- Every code edit comes from a worker agent.
- Total cost and number of rework rounds are recorded in #33, as the baseline for #34.

## 9. Documentation

README and `docs/user-manual.md`: the command, what it writes, when to run it again, how to disable it (delete the file), and how to use another provider in a role. `agents/opencode/NOTES.md`: what is implemented and the spike facts that remain useful.

## 10. Left to the builder

Exact wording of the rule files, the full shell allowlist and patterns, template layout and `jq` structure, the Serena context, the order of tasks.
