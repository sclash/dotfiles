---
name: new-sandbox
description: Create a jailed coding-agent sandbox from an agent, purpose, and language. Use when the user types /new-sandbox, invokes $new-sandbox, or asks to set up a new sandbox with a coding agent. Maps "with <agent> for <purpose> project using <language>" to `nix run github:sclash/agent-sandbox#new-sandbox -- --agent ... --language ... --purpose ...`.
---

# New Sandbox

Create a jailed project sandbox with the deterministic `new-sandbox` generator.

`/new-sandbox` in fx means **load the `new-sandbox` skill**. fx has no custom
slash commands, so when a user types `/new-sandbox`, treat it as an invocation
of this skill and follow the instructions below.

The user invokes:

```text
$new-sandbox with <agent> for <purpose> project using <language>
```

Request: $ARGUMENTS

## Map the prompt

Parse `with <agent> for <purpose> project using <language>` into flags:

| Part | Accepted values | Flag |
| --- | --- | --- |
| `<agent>` | `fx`, `claude`, `opencode` | `--agent` |
| `<purpose>` | `cli`, `web-app`, `service` | `--purpose` |
| `<language>` | `rust`, `go`, `zig`, `python` | `--language` |

- `purpose` defaults to `cli` when the request omits `for <purpose>`.
- Normalize purpose phrases: `new web app`, `web app`, `web application` ->
  `web-app`; `service`, `backend service` -> `service`; `cli`, `command line`
  -> `cli`.
- `language` is the word after `using`.

Examples:

- `with fx for new web app project using rust` ->
  `--agent fx --language rust --purpose web-app`
- `with claude for service project using python` ->
  `--agent claude --language python --purpose service`
- `with opencode using go` ->
  `--agent opencode --language go --purpose cli`

## Generate the sandbox

Run exactly this command, substituting only the values parsed above:

```bash
nix run github:sclash/agent-sandbox#new-sandbox -- \
  --agent "$agent" --language "$language" --purpose "$purpose" \
  --dir "${dir:-.}" --source github:sclash/agent-sandbox
```

Do not edit the generated `flake.nix`, do not invent or rename templates, and do
not substitute a different flake reference.

## Report

On success, print the generated path and the next commands:

```bash
cd <generated-dir> && nix develop
agent
```

Remind the user that the agent runs in YOLO mode only inside the jail, and that
the jail, not the permission prompt, is the safety boundary.

On failure, print the generator's stderr verbatim, report that generation
failed, and stop. Do not improvise a flake or a project scaffold.
