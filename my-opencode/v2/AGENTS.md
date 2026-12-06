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

## Create sandbox templates

Add a language or purpose template to the repository with
`/create-new-sandbox-template` (opencode and Claude) or
`$create-new-sandbox-template` (fx):

`/create-new-sandbox-template for <purpose> development using <language>`

The workflow scaffolds with `new-template`, fills in packages, files, and a
smoke test, runs `bash tests/run.sh --unit`, commits
`feat: add <name> <kind> template`, and pushes the current branch. If the
repository is absent it clones it to `/tmp` first; if it has no remote it
reports that and stops. Never force-push.
