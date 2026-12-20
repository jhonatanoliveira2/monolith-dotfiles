# Installation and recovery

[Português (Brasil)](instalacao.md) · **English**

This guide installs the configuration already included in the repository. You do not need to import files from your home directory to get started.

## Requirements

- Arch Linux, CachyOS or another distribution based on Arch that uses `pacman` (see [Arch Linux and CachyOS](#arch-linux-and-cachyos)).
- Bash 4.4+, Git and a regular user account. The installer refuses to run as root.
- Hyprland 0.55 or newer for the included Lua configuration.
- `paru` or `yay` only if you want AUR packages built automatically. Without a helper, the installer prints the commands for manual installation (on CachyOS it offers to install one from the repositories).

## Install

Clone the repository and review the hardware-specific settings before applying them:

```bash
git clone https://github.com/jhonatanoliveira2/monolith-dotfiles.git
cd monolith-dotfiles

```

Preview the plan, then run the installer if it looks right:

```bash
./scripts/install.sh
```

The installer checks prerequisites and dependencies, plans the files to deploy, snapshots files that will be replaced, and then copies the configuration. It also makes the project wallpapers available in `~/Pictures/Wallpapers` and `~/Videos/wallpaper-live`.

## Signature

The published revisions are signed with an SSH key. Before the first installation, inside the clone:

```bash
git -c gpg.ssh.allowedSignersFile="$PWD/configs/.config/quickshell/scripts/allowed_signers" verify-commit HEAD
```

It must answer `Good "git" signature for monolith-dotfiles` with this key:

```
SHA256:KviAKSJ9dv9g743GSgeU47sIuj4oxH+1iQBA4SwSErg
```

- The first time, the list of keys comes with the clone itself, so compare the fingerprint with one seen somewhere
  else (another network, another computer). After that, the list already installed decides.
- **Settings → Update** checks the new revision with the installed list before any of its files is written or run. An
  unsigned revision, or one signed with another key, is not installed. The page
  says whether the version is signed, by which key, and what that means.
- `install.sh` shows the result too. It warns about an unsigned revision, because your own commits are not signed,
  and asks before going on when the signature is wrong (with `--yes` it only warns).
- The signature says who published the code, not that the code has no bugs. Packages come from your distribution and
  are checked by it. On NixOS, the flake's lock file pins the revision and this check does not run.
- **Forks:** sign with your own key and put it in `configs/.config/quickshell/scripts/allowed_signers`, or delete the
  key line there to turn the check off. Then run `install.sh` once by hand on
  computers that already have the shell: the button still trusts the old key. Steps in the [README](../README.md).

Checking needs `ssh-keygen`, from the `openssh` package.

## Arch Linux and CachyOS

The installer reads `/etc/os-release` and reports what it found: Arch Linux (`ID=arch`), CachyOS (`ID=cachyos`) or another `pacman` distribution (`ID_LIKE=arch`). All of them go through the same steps; the differences between them are handled by checks that also run on Arch, not by separate code paths:

- **Repositories.** Every package is looked up first in the repositories configured in `pacman.conf`. On CachyOS these include its own repositories (optimised builds, plus packages that on Arch only exist in the AUR), so those are installed with `pacman` instead of being built.
- **AUR helper.** When neither `paru` nor `yay` is installed but the repositories ship one (CachyOS does), the installer offers to install it with `pacman` and then uses it. On Arch nothing changes: without a helper, the manual commands are printed.
- **Conflicts.** A package that conflicts with something already installed (an audio server or power daemon the distribution chose, for example) is left out and listed in the summary; the installed one is kept. Otherwise `pacman` would abort the whole installation. Replace it by hand if you prefer the MONOLITH choice.
- **Kernel and system tools.** Nothing depends on the kernel package (`linux`, `linux-cachyos`, ...): the shell reads `/proc` and `/sys`. Partitions with several btrfs subvolumes (the CachyOS default) are shown once in the Performance tab, with the number of extra mount points.
- **fish.** On CachyOS, `~/.config/fish/config.fish` normally just loads `cachyos-fish-config`. The installer replaces it with the MONOLITH version (the original goes into the backup snapshot). To keep the CachyOS aliases, add `source /usr/share/cachyos-fish-config/cachyos-config.fish` inside the `status is-interactive` block.
- **Hyprland edition.** An existing `~/.config/hypr/hyprland.conf` does not get in the way: when both files exist, Hyprland loads `hyprland.lua`.
- **NVIDIA.** With an NVIDIA GPU the installer offers its driver right after the packages (`--no-nvidia` skips it); see [NVIDIA GPUs](#nvidia-gpus).
- **Logo.** The shell shows the logo of the distribution it runs on (bar, quick menu, welcome screen, dashboard). The CachyOS logo comes from the `linux-cachyos` glyph of the Nerd Font (present in `ttf-jetbrains-mono-nerd` 3.5).

## NVIDIA GPUs

When an NVIDIA card is found (`/sys/bus/pci/devices`), the installer shows it and, after asking, installs with `pacman`:

| Case | Packages |
|---|---|
| Turing (GTX 16xx / RTX 20xx) or newer, no NVIDIA driver yet | the open kernel modules of each installed kernel: `nvidia-open` (`linux`), `nvidia-open-lts` (`linux-lts`), the kernel's own prebuilt package when the repositories have one (`linux-cachyos-nvidia-open` on CachyOS), else `nvidia-open-dkms` with that kernel's `-headers`; plus `nvidia-utils` |
| an NVIDIA driver already installed (any branch, also one set up by CachyOS's `chwd`) | kept as it is |
| always | `libva-nvidia-driver` (video decoding, VA-API) |
| hybrid laptop (another GPU too) | `nvidia-prime` (`prime-run <app>` runs an app on the NVIDIA GPU) |
| older than Turing (Maxwell, Pascal, Volta) | nothing: the legacy driver is in the AUR (`nvidia-580xx-dkms`, `nvidia-580xx-utils`); the command is printed |

It then enables `nvidia-suspend`, `nvidia-hibernate` and `nvidia-resume` (suspend keeps the video memory) and warns
when `nvidia-drm` runs without modeset (Hyprland needs `nvidia_drm.modeset=1`, the default of `nvidia-utils`).
Reboot afterwards to load the driver.

At login, `~/.config/hypr/modules/environment.lua` sees whether the NVIDIA GPU draws the desktop (the only GPU, or
the one the firmware starts on) and then sets `LIBVA_DRIVER_NAME=nvidia`, `__GLX_VENDOR_LIBRARY_NAME=nvidia` and
`NVD_BACKEND=direct`. On a hybrid laptop it sets nothing: the integrated GPU draws the desktop and the NVIDIA one
sleeps until an app asks for it. `MONOLITH_NVIDIA=1` (or `0`) in the session's environment forces the variables on
(or off). The bar's GPU load and temperature come from `nvidia-smi`, only for a card that never sleeps (polling the
dedicated GPU of a hybrid laptop would keep it awake).

## Installer options

| Option | Effect |
|---|---|
| `--lang en\|pt_BR` | Selects the interface language and skips the interactive picker. Also accepts `MONOLITH_LANG`. |
| `-y`, `--yes` | Accepts defaults without prompting; optional packages are included (use `--no-optional` to skip them). |
| `-n`, `--dry-run` | Shows the planned actions without applying changes. |
| `--no-deps` | Does not install packages. |
| `--with-optional` | Installs the optional packages in `packages.txt` without asking. |
| `--no-optional` | Skips the optional packages. |
| `--no-aur` | Does not call an AUR helper; prints manual commands. |
| `--aur-helper NAME` | Selects the AUR helper (defaults to `paru`, then `yay`). |
| `--force-symlinks` | Allows writes through symlinked directories under `$HOME`. Review their targets first. |
| `--no-nvidia` | Never installs the NVIDIA driver packages (offered otherwise when an NVIDIA GPU is found). |
| `--theme default\|nothing` | The theme, otherwise asked after the welcome screen: the default theme or the [Nothing theme](nothing-theme.md) (`scripts/nothing-theme.sh`). `default` turns the Nothing theme off if it was on; without a choice (`--yes`) the theme in use stays. `--nothing-theme` = `--theme nothing`. |
| `--no-color`, `--no-clear` | Disables colours or screen clearing. |
| `--version`, `-h`, `--help` | Shows the version or help. |

Use `--yes` when there is no interactive terminal. Check `./scripts/install.sh --help` for the syntax supported by the installed version.

## Backup and recovery

The installer runs as a regular user; `sudo` is used only for `pacman` operations that need elevated privileges. A snapshot is created when existing files will be replaced. Identical files are skipped, and personal files absent from the repository are not removed.

```bash
./scripts/backup.sh --list
./scripts/backup.sh --dry-run
./scripts/restore.sh --dry-run
./scripts/restore.sh
```

`restore.sh` uses the latest snapshot by default and asks for confirmation. To select one, run `./scripts/restore.sh --id ID`. The `--remove-new` option also removes files that did not exist before installation; review the plan with `--dry-run` first. Restore snapshots the current state before overwriting it, so the restore can be undone as well.

Snapshots are stored in `~/.local/share/monolith-dotfiles/backups/`. Their manifest records which files were replaced and which were created. Technical logs are in `~/.local/state/monolith-dotfiles/`.

## Import your own configuration

Importing is optional. It prepares a working copy from `~/.config`; it is not required to install the included payload.

```bash
./scripts/import-configs.sh --dry-run
./scripts/import-configs.sh --with-local-bin
```

The importer handles only the folders it recognises, preserves their structure and never deletes files from the source. It excludes caches, Micro editor backups, `fish_variables`, generated `.env.fish` files and other local artefacts; see [Configuration](config.md#import-exclusions). Review everything that will be published: the filter cannot identify every possible secret.

## Uninstall

To reverse an installation, list snapshots, identify the one from before the first install and preview the restore:

```bash
./scripts/restore.sh --list
./scripts/restore.sh --id SNAPSHOT_ID --dry-run
./scripts/restore.sh --id SNAPSHOT_ID --remove-new
```

This can restore replaced files and remove files created in that snapshot. Packages installed through `pacman` or the AUR are not removed automatically.

## Known limitations

- Some settings depend on your hardware and installed software; review [Configuration](config.md) before starting the session.
- Package availability can vary between the official repositories and the AUR. The installer checks the official repositories before using an AUR helper.
- Restore recovers files, not packages, services or settings outside the payload.
