#!/usr/bin/env bash
set -euo pipefail
flake=$HOME/dotfiles/wsl
local_secrets=$HOME/.config/sops-nix/wsl-secrets.yaml
if [[ -z "${DOTFILES_WSL_SECRETS:-}" && -f "$local_secrets" ]]; then
  export DOTFILES_WSL_SECRETS="$local_secrets"
fi
secrets_file=$flake/secrets/secrets.yaml
if [[ -n "${DOTFILES_WSL_SECRETS:-}" ]]; then
  if [[ "$DOTFILES_WSL_SECRETS" != /* ]]; then
    echo "update: DOTFILES_WSL_SECRETS must be an absolute path: $DOTFILES_WSL_SECRETS" >&2
    exit 1
  fi
  if [[ ! -e "$DOTFILES_WSL_SECRETS" ]]; then
    echo "update: DOTFILES_WSL_SECRETS does not exist: $DOTFILES_WSL_SECRETS" >&2
    exit 1
  fi
  secrets_file=$DOTFILES_WSL_SECRETS
else
  echo "update: warning: no per-machine secrets file at $local_secrets" >&2
  echo "update: warning: using the shared $secrets_file; run wsl/bootstrap.sh to create one" >&2
fi

# New names in nixos/secrets/template.yaml are added to the active file as null,
# exactly as nixos/sync-secrets.sh does on NixOS. Never changes a value, and a
# failure (no key yet, say) is not fatal: the names simply stay undeclared.
if [[ -f "$flake/sync-secrets.sh" ]]; then
  SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}" \
    bash "$flake/sync-secrets.sh" ||
    echo "update: warning: could not sync new names from the template (continuing)" >&2
fi

# sops-nix declares only the names with a value in the active file (see
# wsl/modules/sops.nix), so a null or missing one is a warning, not a
# failure: the switch goes ahead with the rest.
required=()
if [[ -f "$flake/secrets/template.yaml" ]]; then
  mapfile -t required < <(sed -nE 's/^([A-Za-z0-9_.-]+): null$/\1/p' "$flake/secrets/template.yaml")
fi
if decrypted=$(SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}" \
  nix run "$flake#sops" -- --config "$flake/.sops.yaml" \
    --filename-override secrets/secrets.yaml -d "$secrets_file" 2>/dev/null); then
  missing=()
  for name in "${required[@]}"; do
    value=$(sed -n "s/^${name}:[[:space:]]*//p" <<<"$decrypted" | head -1)
    value=${value%$'\r'}
    case "$value" in
      "" | "null" | '""' | "''") missing+=("$name") ;;
    esac
  done
  if (( ${#missing[@]} )); then
    echo "update: warning: $secrets_file has no value for ${missing[*]}" >&2
    echo "update: they stay undeclared until you set them:" >&2
    echo "update:   nix run ~/dotfiles/wsl#sops -- --config ~/dotfiles/wsl/.sops.yaml $secrets_file" >&2
  fi
  unset decrypted
else
  echo "update: warning: cannot decrypt $secrets_file with $SOPS_AGE_KEY_FILE" >&2
  echo "update: sops-nix will fail at activation; see wsl/README.md (Secrets)" >&2
fi
want_user=$(id -un)
want_home=${HOME%/}
got_user=$(nix eval --raw --impure --no-write-lock-file "$flake#homeConfigurations.default.config.home.username") || {
  echo "update: cannot evaluate the flake identity (see error above)" >&2
  exit 1
}
got_home=$(nix eval --raw --impure --no-write-lock-file "$flake#homeConfigurations.default.config.home.homeDirectory") || {
  echo "update: cannot evaluate the flake identity (see error above)" >&2
  exit 1
}
if [[ "$got_user" != "$want_user" || "${got_home%/}" != "$want_home" ]]; then
  echo "update: flake resolves to ($got_user, $got_home) but this account is ($want_user, $want_home)." >&2
  echo "update: run as the WSL login user; unset stale SUDO_USER or USER overrides." >&2
  exit 1
fi

args=(switch --flake "$flake#default" -b hm-backup --impure --max-jobs 1 --cores 2)
if command -v home-manager >/dev/null 2>&1; then
  exec home-manager "${args[@]}"
else
  exec nix run "$HOME/dotfiles/wsl#home-manager" -- "${args[@]}"
fi
