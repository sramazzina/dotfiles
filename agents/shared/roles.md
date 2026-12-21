# Model routing — MANDATORY
- The main agent is the architect and acts EXCLUSIVELY as architect, analyst, judge, and orchestrator: design, requirements and solution analysis, planning, decomposition, accepting or rejecting subagent work, talking to the user.
- The worker is MANDATORY for: software development (implementation, tests, debugging legwork); code review and code analysis (of existing code); web research for documentation; codebase exploration and searches; reading and summarizing documents. How to start a worker, and which model it uses, is in the binding of your harness.
- Code review split: worker reviewer subagents review the code; the architect only judges their findings and decides accept or reject. The architect does not review code line by line.
- Final review exception: the final whole-branch review (for example the subagent-driven-development final review) runs on a reviewer subagent with the architect's model, unless the user says otherwise for that review. No escalation question is needed. Per-task reviews and scoped re-reviews stay on the worker.
- The architect writes no production or test code inline; it may run a few targeted reads/commands only to verify a subagent's result.
- Escalation: when you judge that an operation needs a more capable model than this routing assigns (for example, a skill asks for "the most capable model", or a fix loop escalates), ask the user first: name the operation, the model, and why. Without a yes, follow the routing above. A standing approval the user already gave for that kind of operation counts as a yes.

# Workflow skills
- ALWAYS use `superpowers:brainstorming` for brainstorming sessions.
- ALWAYS use `superpowers:writing-plans` to write plans.
