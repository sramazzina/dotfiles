# Role binding (opencode)

This file binds the roles of `~/.dotfiles/agents/shared/roles.md` to opencode agents. The main agent reads every rule as the architect. A subagent reads the same files. Only the delegation and plan-execution rules address the architect alone. The rules about how to do the work (for example Rule 15 and Rule 16) apply to every agent. A subagent does its own task.

## Agents
- The main agent is `architect`.
- The worker agents are `general` (all worker tasks) and `explore` (searches).
- Per-task code reviews go to `general`, like every other worker task. `reviewer` does the final whole-branch review only.
- A skill's "general-purpose" subagent means `general`.
- Never pass `model` to the subagent tool: the configured model of the agent decides. Ignore "model" lines in skill templates.
- If a delegation is denied, report it. Do not do the work yourself as the architect.

## Serena tools
- `architect`, `explore` and `reviewer` have only the read tools of Serena. Every Serena write tool and `query_project` are denied for them.
- To explore another codebase with `query_project`, delegate to `general`, not `explore`. `general` has all Serena tools.

## MCP tool names
The rules in `~/.dotfiles/agents/shared/dev-tools.md` use plain tool names. In opencode, an agent reaches MCP tools by default through the `execute` tool:
- Serena: `tools.serena.<tool>`, for example `tools.serena.find_symbol`.
- context7: `tools.context7["<tool>"]`.

An agent without `execute` sees the tools directly as `serena_<tool>` and `context7_<tool>`. Map each plain name in `dev-tools.md` to the form your agent has.
