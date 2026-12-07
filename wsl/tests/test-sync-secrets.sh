#!/usr/bin/env bash
# Tests wsl/sync-secrets.sh with real sops and age, in a throwaway directory
# with throwaway keys. Nothing here touches this machine's secrets or the repo.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
if ! command -v sops >/dev/null || ! command -v age-keygen >/dev/null; then
  exec nix shell --inputs-from "$HERE/.." nixpkgs#age nixpkgs#sops -c bash "$0" "$@"
fi

SCRIPT=${SYNC_SCRIPT:-$HERE/../sync-secrets.sh}
PASS=0
FAIL=0

check() {
  if [[ "$2" == "$3" ]]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $1 (expected '$3', got '$2')"
  fi
}

contains() {
  if grep -qF -- "$3" <<<"$2"; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1))
    echo "FAIL: $1 (missing '$3')"
    printf '%s\n' "$2" | sed 's/^/    /'
  fi
}

lacks() {
  if grep -qF -- "$3" <<<"$2"; then
    FAIL=$((FAIL + 1))
    echo "FAIL: $1 (unexpected '$3')"
  else
    PASS=$((PASS + 1))
  fi
}

ROOT=$(mktemp -d)
trap 'rm -rf "$ROOT"' EXIT

# One throwaway instance: its own key, sops config, template and secrets file.
setup() {
  T=$(mktemp -d -p "$ROOT")
  mkdir -p "$T/secrets"
  KEY="$T/keys.txt"
  SECRETS="$T/secrets/secrets.yaml"
  CONFIG="$T/.sops.yaml"
  TEMPLATE="$T/template.yaml"
  age-keygen -o "$KEY" 2>/dev/null
  printf 'creation_rules:\n  - path_regex: secrets/secrets\\.yaml$\n    age: %s\n' \
    "$(age-keygen -y "$KEY")" >"$CONFIG"
  template "$@"
}

template() { printf '%s: null\n' "$@" >"$TEMPLATE"; }

# Encrypt a file holding a value for each name, the way an instance would
# already have it.
make_secrets() {
  local name
  : >"$T/plain.yaml"
  for name in "$@"; do printf '%s: v-%s\n' "$name" "$name" >>"$T/plain.yaml"; done
  sops --encrypt --age "$(age-keygen -y "$KEY")" --input-type yaml --output-type yaml \
    "$T/plain.yaml" >"$SECRETS"
  rm -f "$T/plain.yaml"
}

sync_secrets() {
  OUT=$(DOTFILES_WSL_SECRETS="$SECRETS" TEMPLATE="$TEMPLATE" SOPS_CONFIG="$CONFIG" \
    SOPS_AGE_KEY_FILE="${1:-$KEY}" bash "$SCRIPT" 2>&1)
  RC=$?
}

decrypted() { SOPS_AGE_KEY_FILE="$KEY" sops -d "$SECRETS" 2>&1; }

leftovers() { find "$T/secrets" -maxdepth 1 -name '*.yaml.*' -o -name 'tmp.*' | wc -l; }

# No secrets file: refuses and creates nothing.
setup alpha
sync_secrets
check "no file exit" "$RC" 1
contains "no file message" "$OUT" "no secrets file"
check "no file creates nothing" "$([[ -e "$SECRETS" ]] && echo yes || echo no)" no

# Everything the template wants is already there: nothing happens.
setup alpha beta
make_secrets alpha beta
BEFORE=$(sha256sum "$SECRETS")
sync_secrets
check "no-op exit" "$RC" 0
check "no-op says nothing" "$OUT" ""
check "no-op leaves file identical" "$(sha256sum "$SECRETS")" "$BEFORE"

# A new template name is added as null; existing values are kept exactly.
setup alpha beta
make_secrets alpha
ALPHA_LINE=$(grep '^alpha:' "$SECRETS")
sync_secrets
check "add exit" "$RC" 0
contains "add says so" "$OUT" "added to $SECRETS: beta"
check "add keeps value and adds null" "$(decrypted)" $'alpha: v-alpha\nbeta: null'
check "add leaves existing ciphertext alone" "$(grep '^alpha:' "$SECRETS")" "$ALPHA_LINE"
check "add keeps mode" "$(stat -c %a "$SECRETS")" 600
check "add leaves no temp file" "$(leftovers)" 0
contains "lists the unset name" "$OUT" "not set on this instance: beta"

# Running again is a no-op.
BEFORE=$(sha256sum "$SECRETS")
sync_secrets
check "second run exit" "$RC" 0
check "second run is a no-op" "$(sha256sum "$SECRETS")" "$BEFORE"
lacks "second run adds nothing" "$OUT" "added to"

# Several new names at once, and a name dropped from the template keeps its value.
setup alpha
make_secrets alpha
printf 'alpha: v-alpha\nbeta: v-beta\ngamma: v-gamma\n' >"$T/plain.yaml"
sops --encrypt --age "$(age-keygen -y "$KEY")" --input-type yaml --output-type yaml \
  "$T/plain.yaml" >"$SECRETS"
rm -f "$T/plain.yaml"
template alpha delta epsilon
sync_secrets
contains "adds several" "$OUT" "added to $SECRETS: delta epsilon"
contains "dropped name keeps its value" "$(decrypted)" "gamma: v-gamma"

# A key that cannot open the file: leaves it alone and says why.
setup alpha
make_secrets alpha
age-keygen -o "$T/other-keys.txt" 2>/dev/null
template alpha beta
BEFORE=$(sha256sum "$SECRETS")
sync_secrets "$T/other-keys.txt"
check "wrong key exit" "$RC" 1
contains "wrong key names the file" "$OUT" "$SECRETS is unchanged"
check "wrong key leaves file identical" "$(sha256sum "$SECRETS")" "$BEFORE"
check "wrong key leaves no temp file" "$(leftovers)" 0

if ((FAIL)); then
  echo "FAILED: $FAIL failed, $PASS passed"
  exit 1
fi
echo "OK ($PASS sync-secrets tests)"
