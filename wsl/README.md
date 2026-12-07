# WSL home-manager

A standalone [home-manager](https://github.com/nix-community/home-manager) flake that sets up the same CLI/TUI
environment as `../nixos` on any Linux WSL instance (tested on Ubuntu and Arch). GUI apps and NixOS system services are left out.

- `flake.nix`: inputs (pinned to the same revisions as `nixos/flake.lock`) and `homeConfigurations.default`
- `home.nix`: imports, links, session variables, build limits
- `packages.nix`: the package set
- `modules/`: WSL-specific modules (zsh, herdr, sops, gh, opencode, claude-code)
- `opencode/`: WSL copies of the `my-opencode/v2` files that don't fit this host (see below)
- `bootstrap.sh`: brings a fresh instance up to this flake
- Shared modules come unchanged from `../nixos/programs`. Nothing outside `wsl/` is edited for WSL.

## Prerequisites (Windows side)

- WSL 2 with a Linux distro (tested on Ubuntu and Arch) and any username. The repo must be cloned at `~/dotfiles`: the flake takes the
  account name and home directory from `$USER`/`$HOME`.
- Docker Desktop with WSL integration enabled for this distro, if you want `docker` and `lazydocker`.
- A Nerd Font (e.g. JetBrainsMono Nerd Font) set in Windows Terminal. Terminal fonts are a Windows concern.
- Claude Code and opencode come from `nixpkgs-unstable` via the flake, not native installers.

## Fresh instance

```bash
git clone --recurse-submodules https://github.com/sclash/dotfiles ~/dotfiles
cd ~/dotfiles && git switch quickshell
bash ~/dotfiles/wsl/bootstrap.sh
```

`bootstrap.sh` is idempotent: re-run it after each "ACTION NEEDED" message. In order, it:

1. enables systemd in `/etc/wsl.conf` (then asks you to run `wsl.exe --shutdown` from Windows)
2. installs zsh, git and curl from the distro package manager (apt, pacman, dnf, zypper), makes zsh the login shell, and generates `en_US.UTF-8`
3. installs Determinate Nix if it's missing
4. initialises the `neovimrc` submodule
5. **generates this instance's age key** at `~/.config/sops/age/keys.txt`, which is never copied
6. creates this instance's secrets file `~/.config/sops-nix/wsl-secrets.yaml` from `wsl/secrets/template.yaml`
   with every name `null` (see Secrets); nothing has to be filled in to finish
7. runs `home-manager switch -b hm-backup`. Existing files in the way are moved to `<file>.hm-backup`.

Then remove the pre-Nix installs, so nothing shadows the Nix versions. It lists what it found and asks before removing:

```bash
bash ~/dotfiles/wsl/bootstrap.sh --cleanup
```

`--dry-run` prints every mutating command instead of running it.

## Daily use

```bash
update          # alias: bash ~/dotfiles/wsl/update.sh
```

`--impure` is required because `home.nix` reads the account name and home directory from the environment. Without it,
pure evaluation falls back to `/home/asergi`.

`update` first syncs new template names into this machine's secrets file, warns about any name still without a
value, and only then checks that the flake resolves to this account. None of that stops the switch.

To add a package, edit `packages.nix`, `git add`, then `update`. Flakes only see files in the git index, so stage new
files before `nix` commands.

## Secrets

Same model as NixOS. `nixos/secrets/template.yaml` is the one list of names, and `wsl/secrets/template.yaml` is a
symlink to it, so WSL inherits exactly the keys a NixOS machine gets — every one set to `null`.

Each WSL instance has **its own** encrypted file, `~/.config/sops-nix/wsl-secrets.yaml`, created by
`bootstrap.sh` from that template and encrypted to this instance's own age key (`~/.config/sops/age/keys.txt`,
never copied). The sops-nix user service decrypts the filled-in names to `~/.config/sops-nix/secrets/<name>`.

`update` runs `wsl/sync-secrets.sh` before switching: it adds any template name the file lacks as `null` and
never changes a value already there, the same contract as `nixos/sync-secrets.sh`. Only a line with a real value
(`name: ENC[...]`) is installed, exactly like `nixos/sops.nix`, so a `null` is never an error — the switch goes
ahead and `update` prints which names are still unset.

Fill them on the machine that owns the file:

```bash
EDITOR="${EDITOR:-vi}" nix run ~/dotfiles/wsl#sops -- --config ~/dotfiles/wsl/.sops.yaml \
  ~/.config/sops-nix/wsl-secrets.yaml
```

`--new-secrets` recreates the per-machine file from the template when it is missing, and `--dry-run` prints what
would happen. `DOTFILES_WSL_SECRETS` points at a different encrypted file explicitly.

### Legacy shared file

`wsl/secrets/secrets.yaml`, with several instances' public keys on the `age:` line of `wsl/.sops.yaml`, still
works but only when named explicitly:
`DOTFILES_WSL_SECRETS=~/dotfiles/wsl/secrets/secrets.yaml update`. Without it, an instance uses its own file, as
on NixOS. To grant a new instance access to the shared file, run `bootstrap.sh --add-recipient age1...` on an
instance that can decrypt it, then commit both files.

## opencode, Claude Code and MCP

MCP servers are defined once, in `../nixos/programs/mcpservers.nix`, and imported here unchanged.
`opencode` comes from Home Manager's `programs.opencode` with `enableMcpIntegration`, which writes
`~/.config/opencode/opencode.json`; never add an `mcp` block to the linked `opencode.jsonc`, it would
win. `fx` consumes the same list (see below).

`~/.config/opencode` is linked from `../my-opencode/v2`. Where a v2 file is wrong for this host,
`wsl/opencode/` holds a copy at the same relative path, and that copy is linked instead. Today that
means:

- `opencode.jsonc`: secrets read from the sops-nix paths. It's static and portable (`~` and wildcards). The sync
  script is a maintainer tool, not part of activation:
  `python3 wsl/opencode/sync_opencode_jsonc.py my-opencode/v2/opencode.jsonc wsl/opencode/opencode.jsonc`.
- `CLAUDE.md` and a few skills: no NixOS paths or nix-ld prefixes.

The `nix-ld-env.js` plugin is not linked. `wsl/opencode/BASE.sha256` records the v2 originals. When one changes,
`nix flake check` fails with `drift: <file>`. Re-derive the copy, then refresh the checksum:

```bash
cd ~/dotfiles/my-opencode/v2 && sha256sum $(awk '{print $2}' ../../wsl/opencode/BASE.sha256) > ../../wsl/opencode/BASE.sha256
```

Claude Code comes from `nixpkgs-unstable` and keeps `~/.claude/settings.json` as its own. It gets four
v2 skills, the three shared `.agents` skills (`agent-browser`, `new-sandbox`,
`create-new-sandbox-template`), `.claude/commands` and the global `.claude/CLAUDE.md` linked.

## fx

`fx` is the launcher from `../nixos/programs/fx-sh.nix`, imported unchanged: the wrapper syncs
`~/.config/fx/settings.json` into a real `~/.fx/settings.json` (fx rejects links), writes
`~/.fx/mcp.json` from the shared MCP list plus the tracked overrides, and links `~/.fx/agents`,
`~/.fx/themes` and `~/.fx/AGENTS.md` to the repo. `fx` itself is `pkgs-master.fx-sh`, which is 0.0.18
again, so no local build.

## Python

`uv` uses its own managed Pythons (`wsl/uv/uv.toml`: `python-preference = "managed"`). PyPI wheels then load the distro's
`libstdc++` directly. Don't set `LD_LIBRARY_PATH`: it would break the distro's own programs.

## Build limits

The VM has about 3.6 GiB of RAM, so `~/.config/nix/nix.conf` sets `max-jobs = 1` and `cores = 2`. The first switch
passes the same values as flags. On a VM with more memory (Windows `%UserProfile%\.wslconfig`: `[wsl2]` and
`memory=8GB`), raise them in `home.nix`.

Packages are picked so that nothing heavy compiles locally. ripwire is the cached nixpkgs-master build
(0.7.0), not NixOS's v0.6.1 source pin, and lldb comes from nixos-unstable.

## Tests

```bash
nix flake check ~/dotfiles/wsl            # generation, overlay, overlay-links, sync-secrets
bash ~/dotfiles/wsl/tests/test-bootstrap.sh
bash ~/dotfiles/wsl/tests/test-sync-secrets.sh
bash ~/dotfiles/wsl/tests/check-live.sh   # after a switch: PATH, links, secrets, apps
```

`check-live.sh` expects the native `claude` and `opencode` binaries to be removed first: run
`bootstrap.sh --cleanup` so the Nix profile versions win.

## Troubleshooting

- `Existing file '…' would be clobbered`: a `*.hm-backup` from an earlier switch is in the way. Inspect it, delete it, and re-run.
- Secrets missing: `update` says which names have no value; fill them with sops (see Secrets). If a filled-in
  name is still absent, run `systemctl --user status sops-nix` and `ls ~/.config/sops-nix/secrets`.
- Out of memory during a build: check `nix build … --dry-run` for derivations that would compile locally, and prefer
  a cached variant.
