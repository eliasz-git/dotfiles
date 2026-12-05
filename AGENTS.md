# dotfiles — agent instructions

Cross-system congruency is mandatory. Every host runs the same repository at
the same path with the same file structure. A change to one system's layout
must be applied to all systems so builds stay deterministic.

## Canonical checkout path (all hosts)

- Location: `~/Developer/dotfiles`
- Identical on `macbook`, `laptop`, `desktop`, `mini1`, `mini2`.
- Do not clone to a per-machine path.

## Symlinks (required for tooling)

`tundra` resolves its config dir as `~/.config/dotfiles`, so on every host:

```sh
ln -s ~/Developer/dotfiles ~/.config/dotfiles
```

This is a symlink to the canonical checkout, not a second clone.

On Linux/NixOS hosts, also expose the checkout to system tooling:

```sh
sudo ln -s ~/Developer/dotfiles /etc/nix
```

The canonical copy stays at `~/Developer/dotfiles`; symlinks are read-only
access points.

## Supported hosts and flake outputs

| Host | Flake output | Platform | Role |
|------|--------------|----------|------|
| macbook | `darwinConfigurations.macbook` | aarch64-darwin (nix-darwin) | Personal macOS workstation |
| laptop | `nixosConfigurations.laptop` | x86_64-linux (NixOS) | Niri + Waybar |
| desktop | `nixosConfigurations.desktop` | x86_64-linux (NixOS) | Mango + mangobar + gaming |
| mini1 | `nixosConfigurations.mini1` | x86_64-linux (NixOS) | Headless infrastructure |
| mini2 | `nixosConfigurations.mini2` | x86_64-linux (NixOS) | Headless media services |

Standalone Home Manager outputs also exist for `mini1` and `mini2`
(`homeConfigurations.mini1`, `homeConfigurations.mini2`) — fallbacks only,
not replacements for the NixOS system outputs.

Host-specific config lives under `hosts/<host>/` (e.g. `hosts/darwin/`,
`hosts/laptop/`, `hosts/desktop/`, `hosts/mini/1/`, `hosts/mini/2/`).
Hardware files live at `hosts/<host>/hardware-configuration.nix` and must
never be copied between hosts.

Shared modules (`modules/shared/`, `modules/home/`, `modules/system/`,
`modules/nixos/`, `modules/darwin/`), `scripts/`, `themes/`, `wallpapers/`,
`docs/`, and `pkgs/` live at the same root-level paths everywhere.

Do not relocate, rename, or reorganize files per machine. If a file is added
or moved, apply the same change to all systems.

## Secrets

Never put secret values in the Nix store or the repo. Secrets go through
[agenix](https://github.com/ryantm/agenix) and are stored encrypted in
`secrets/`.

## Homebrew (macBook only)

Keep Homebrew declarations in `hosts/darwin/configuration.nix` in sync.
`cleanup = "zap"` removes anything undeclared, so an undeclared cask/formula
will be removed on the next rebuild.

## Validation workflow (read-only, never activates)

From the repository root, before any change:

```sh
./scripts/validate.sh --all
```

Then:

```sh
nix flake check --all-systems --no-build
nix build .#<output>.system --out-link <tmp>
```

`<tmp>` must be outside the repo. `<output>` is a flake output such as
`darwinConfigurations.macbook` or `nixosConfigurations.desktop`.

The gate never runs `nixos-rebuild`, `darwin-rebuild`, activation, or garbage
collection.

## The `tundra` CLI

The `tundra` command (Nix-managed at
`/etc/profiles/per-user/elias/bin/tundra`) runs from `~/.config/dotfiles`.
Usage: `tundra <command> [host]`. Hosts are explicit — unknown hosts fail
closed; it never guesses.

Read-only / build:
- `tundra eval <host>` — evaluate one output; no build or activation
- `tundra build <host>` — build one output; no activation
- `tundra doctor` — read-only repository and output health checks

System actions (these activate — do not run from the agent):
- `tundra switch <host>` — activate the selected host
- `tundra test <host>` — temporary NixOS activation (NixOS only)
- `tundra boot <host>` — add a boot generation without switching (NixOS only)
- `tundra rollback <host>` — roll back the active generation

Pull + activate:
- `tundra rb <host>` — `git pull --ff-only` from origin/main, then activate
- `tundra rb --no-pull <host>` — activate the current checkout only

Inputs:
- `tundra rbu <host>` — pull, update `flake.lock`, build; no activation
- `tundra rba <host>` — pull, update `flake.lock`, build, then activate

Equivalent raw commands:
- macOS: `darwin-rebuild switch --flake .#macbook`
- NixOS: `sudo nixos-rebuild switch --flake .#<host>`

Never switch or activate from the agent. Tell Elias the exact command to run
and what it will change.

## Remotes & push policy

- `origin` = `git@codeberg.org:eliasz/dotfiles.git` — primary, read/write.
- `mirror` = `https://github.com/eliasz-git/dotfiles.git` — GitHub mirror, read-only for the agent.

**Push only to `origin` (Codeberg).** Never push to `mirror` from the agent. The GitHub mirror is updated separately outside this agent's scope.

```sh
git push origin main   # only remote the agent may push to
```

- Branch tracks `origin/main`. Commit identity:
  `eliasz-git / 117379918+eliasz-git@users.noreply.github.com`.
- Commit in small, reviewable commits.
- If `origin` is force-updated: stash any local WIP, then
  `git fetch origin` and `git reset --hard origin/main`.
- Keep lockfile updates in separate commits from feature changes.
- Before adding a package, check `DEPRECATED.md` — purged projects must not
  be re-added. All packages must be actively maintained FOSS with first-class
  nixpkgs support.

## Darwin build failures

If a nixpkgs package fails to build on macOS (e.g. an install-phase bug) but
is already a Homebrew cask, drop it from `home.packages` or make it
Linux-only via `lib.optionals stdenv.hostPlatform.isLinux` (same pattern as
veracrypt).
