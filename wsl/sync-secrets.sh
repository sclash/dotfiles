#!/usr/bin/env bash
# Keeps the WSL secrets file in step with nixos/secrets/template.yaml, the same
# way nixos/sync-secrets.sh does for a NixOS machine: adds any new name as null,
# never changes a value already there, and reports the names still unset.
#
# Target: DOTFILES_WSL_SECRETS when set (a per-instance file), otherwise
# wsl/secrets/secrets.yaml. sops leaves names and nulls readable, so no key is
# needed unless something actually has to be added.
set -uo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO=$(dirname "$SCRIPT_DIR")
FLAKE=${FLAKE:-$SCRIPT_DIR}
TEMPLATE=${TEMPLATE:-$REPO/nixos/secrets/template.yaml}
SOPS_CONFIG=${SOPS_CONFIG:-$SCRIPT_DIR/.sops.yaml}
SECRETS=${DOTFILES_WSL_SECRETS:-$SCRIPT_DIR/secrets/secrets.yaml}
export SOPS_AGE_KEY_FILE=${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}

NAME_PATTERN='[A-Za-z0-9_.-]+'
TMP=""
trap '[[ -z "$TMP" ]] || rm -f "$TMP"' EXIT

fail() {
  echo "sync-secrets: $*" >&2
  exit 1
}

# The flake's pinned sops, unless one is already on PATH (the flake check).
# --config/--filename-override match bootstrap.sh and update.sh, so a
# per-instance file is handled by the same creation rule.
sops_cmd() {
  if command -v sops >/dev/null 2>&1; then
    sops --config "$SOPS_CONFIG" --filename-override secrets/secrets.yaml "$@"
  else
    nix run "$FLAKE#sops" -- --config "$SOPS_CONFIG" --filename-override secrets/secrets.yaml "$@"
  fi
}

[[ -f "$TEMPLATE" ]] || fail "no template at $TEMPLATE"
[[ -f "$SECRETS" ]] || fail "no secrets file at $SECRETS (run wsl/bootstrap.sh first)"

# Names already in the file and names the template wants. Values are encrypted,
# keys are not, so neither read needs the private key.
declare -A present=()
while read -r name; do present[$name]=1; done < <(sed -nE "s/^($NAME_PATTERN):.*/\\1/p" "$SECRETS")
missing=()
while read -r name; do
  [[ -n "${present[$name]:-}" ]] || missing+=("$name")
done < <(sed -nE "s/^($NAME_PATTERN): null\$/\\1/p" "$TEMPLATE")
((${#missing[@]})) || exit 0

TMP=$(umask 077 && mktemp -p "$(dirname "$SECRETS")" --suffix=.yaml) ||
  fail "could not create a temporary file"
cp "$SECRETS" "$TMP" || fail "could not copy $SECRETS"
for name in "${missing[@]}"; do
  sops_cmd set "$TMP" "[\"$name\"]" null || fail "could not add $name; $SECRETS is unchanged"
done

# Replace the file only if the additions changed nothing else.
before=$(sops_cmd -d "$SECRETS") || fail "could not read $SECRETS; it is unchanged"
after=$(sops_cmd -d "$TMP" | grep -vxFf <(printf '%s: null\n' "${missing[@]}"))
[[ "$before" == "$after" ]] || fail "adding names would change existing values; $SECRETS is unchanged"

mv "$TMP" "$SECRETS" || fail "could not update $SECRETS"
TMP=""
echo "sync-secrets: added to $SECRETS: ${missing[*]}"

unset_names=()
while read -r name; do unset_names+=("$name"); done < <(sed -nE "s/^($NAME_PATTERN): null\$/\\1/p" "$SECRETS")
if ((${#unset_names[@]})); then
  echo "sync-secrets: not set on this instance: ${unset_names[*]}"
  echo "sync-secrets: fill them with: nix run ~/dotfiles/wsl#sops -- --config ~/dotfiles/wsl/.sops.yaml secrets/secrets.yaml"
fi
