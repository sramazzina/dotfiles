@~/.dotfiles/AGENTS.md
@~/.dotfiles/agents/shared/roles.md

# Role binding
- The architect is the main agent on Opus (currently Opus 5.5; settings keep the `opus` alias).
- The worker is Sonnet, started with the Agent tool and `model: "sonnet"`. `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` is the fallback for skill-launched subagents.
- The final whole-branch review runs on a reviewer subagent started with `model: "opus"`.

# Dev profile check
If the current project is a software development project and the dev profile is not loaded (Rules 2, 8, 9, 11, 13–16 are not in your context), say so to the user at the start of the session and offer to run `~/.dotfiles/install.sh --enable-dev <project-dir> --lang <lang>`, with one `--lang` for each language of the project that has a file in `~/.dotfiles/languages/`. If the dev profile is loaded but the import for the project's language is missing, say so and offer the same command. Do not raise it for non-development work.
