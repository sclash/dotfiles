# Agents guidelines

> [./CLAUDE.md](./CLAUDE.md)

## Mandatory
When spawnign subagents or an agent teams, ALWAYS ask the user for authorization, in case of approval ask the user which model and which provider wants to use for each agent and FOLLOW his instructions.

## Agent sandbox source

`github:sclash/agent-sandbox` is the source of truth for jailed coding-agent
sandboxes. Create one with `/new-sandbox` (opencode and Claude) or
`$new-sandbox` (fx):

`/new-sandbox with <agent> for <purpose> project using <language>`

Run agents in YOLO mode only inside the sandbox. The jail is the boundary, not
the permission prompt: do not grant `--full-access`, `--yolo`, or
`--dangerously-skip-permissions` on the host.
