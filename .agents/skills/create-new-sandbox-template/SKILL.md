---
name: create-new-sandbox-template
description: Add a language or purpose template to agent-sandbox, test it, commit, and push. Use when the user types /create-new-sandbox-template, invokes $create-new-sandbox-template, or asks to add a template to sclash/agent-sandbox. Runs `nix run .#new-template -- --kind ... --name ... --repo ...`, fills in the template, runs `bash tests/run.sh --unit`, then commits and pushes the current branch. Never force-pushes.
---

# Create New Sandbox Template

Add a template to `sclash/agent-sandbox` with the deterministic `new-template`
scaffolder, then verify, commit, and push it.

`/create-new-sandbox-template` in fx means **load the
`create-new-sandbox-template` skill**. fx has no custom slash commands, so when
a user types `/create-new-sandbox-template`, treat it as an invocation of this
skill and follow the instructions below.

The user invokes:

```text
$create-new-sandbox-template for <purpose> development using <language>
```

Request: $ARGUMENTS

## Map the request

| Part | Kind | Flag |
| --- | --- | --- |
| `<language>` after `using` | language | `--kind language --name <language>` |
| `<purpose>` before `development` | purpose | `--kind purpose --name <purpose>` |

Normalize the name to lowercase and hyphens (`web app` -> `web-app`,
`Data Pipeline` -> `data-pipeline`). It must match `^[a-z][a-z0-9-]*$`.

Examples:

- `for web app development using django` ->
  `--kind language --name django`
- `add a data pipeline purpose` ->
  `--kind purpose --name data-pipeline`

## Locate the repository

Use an existing checkout when the current directory is an agent-sandbox
checkout. Otherwise clone into `/tmp`:

```bash
repo=$(git rev-parse --show-toplevel 2>/dev/null || true)
if [ -z "$repo" ] || [ ! -f "$repo/packages/new-template.nix" ]; then
  repo=$(mktemp -d "/tmp/agent-sandbox-XXXXXX")
  git clone https://github.com/sclash/agent-sandbox "$repo"
fi
cd "$repo"
```

If the repository has no remote, report that and stop. Do not invent a remote
and do not push anywhere else:

```bash
if ! git -C "$repo" remote get-url origin >/dev/null 2>&1; then
  echo "no remote configured in $repo; stopping" >&2
  exit 1
fi
```

## Scaffold the template

Run exactly this command, substituting only the parsed kind and name:

```bash
nix run .#new-template -- --kind "$kind" --name "$name" --repo "$repo"
```

Do not hand-write the directory layout. If the eval inside the scaffolder
fails, print its stderr verbatim and stop.

## Fill in the template

1. Add the toolchain or purpose packages to
   `templates/<kind>s/<name>/template.nix` and keep `packages` sorted.
2. Add project scaffolding under `templates/<kind>s/<name>/files/`. A collision
   with the other axis is an error, so use distinct file names.
3. Add a smoke test at `tests/unit/template-<name>.sh` that generates a project
   with the template and asserts the expected files and packages.

## Verify

Run both checks and keep the output:

```bash
system=$(nix eval --raw --impure --expr builtins.currentSystem)
nix eval --raw "path:$repo#templates.$system.${kind}s.$name.name"
bash tests/run.sh --unit
```

Do not continue when either command fails.

## Commit and push

```bash
git -C "$repo" add "templates/${kind}s/$name" "tests/unit/template-$name.sh"
git -C "$repo" commit -m "feat: add $name $kind template"
branch=$(git -C "$repo" rev-parse --abbrev-ref HEAD)
git -C "$repo" push origin "$branch"
git -C "$repo" rev-parse HEAD
```

Push only the current branch. Never force-push, never rewrite published
history, and never use `--force` or `--force-with-lease`. If the push is
rejected, report the error and stop.

## Report

Print the commit SHA, the branch, and the test result:

```text
template: <name> (<kind>)
commit: <sha> on <branch>
tests: bash tests/run.sh --unit PASS
```

If any step fails, print the failing command and its stderr and stop. Do not
improvise a template or a replacement push target.
