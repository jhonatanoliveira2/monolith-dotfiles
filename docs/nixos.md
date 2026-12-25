# MONOLITH on NixOS

[Português (Brasil)](nixos.pt-br.md) · **English**

On NixOS, MONOLITH is a **Nix flake**: a NixOS module for the system, a Home Manager module for each user, and a matching boot (GRUB, splash and login screen).

This guide covers **NixOS**. Arch Linux and CachyOS use the shell installer ([installation.md](installation.md)).

## Contents

- [Installing](#installing)
- [Options](#options)
- [Boot, splash and login](#boot-splash-and-login)
- [NVIDIA](#nvidia)
- [Notes](#notes)
- [Nothing theme](#nothing-theme)
- [Development mode](#development-mode)
- [Checking and troubleshooting](#checking-and-troubleshooting)

## Installing

### Guided installer (NixOS ISO, recommended)

Boot the NixOS installer ISO (the minimal one is enough), connect to the network and run:

```bash
sudo nix --extra-experimental-features "nix-command flakes" \
  run github:jhonatanoliveira2/monolith-dotfiles#install
```

The installer asks for the language, disk, user, hostname, time zone, locale, keyboard, disk encryption (LUKS), swap and theme. It shows a summary, and erases the disk only after you type its name back. At the end it sets the user's password and reboots. Root stays locked: use `sudo`.

- **Try it first:** `-- --dry-run` shows every command without changing anything.
- **Never offered:** the ISO stick, mounted disks, disks in use (swap, LUKS, LVM, RAID) and disks under 20 GiB.
- **If it stops after the disk was prepared**, run the same command again: it offers to resume.
- **Another branch:** run it with `?ref=<branch>`, and the installed system follows that branch. `MONOLITH_FLAKE=<flake ref>` picks another source.
- **Little RAM:** the installer adds a temporary swap file and limits the builds by itself. By hand, create a swap file before `nixos-install`, and limit the builds with `NIX_CONFIG=$'cores = 2\nmax-jobs = 1'`.
- **After installing**, apply changes with `sudo nixos-rebuild switch --flake /etc/nixos`.

#### Next to another system (dual boot)

Choose *existing partitions* instead of a whole disk. Create the partition first (20 GiB or more) with gparted or cfdisk, or shrink Windows' from Windows. Only that partition is formatted, and LUKS is not available in this mode.

- **Other systems are protected.** Partitions with a system, a `/boot`, an ESP, LUKS, LVM, RAID or swap are never offered. One with other files needs `ERASE` typed as well as its name. A hibernated system stops the installer before anything is written.
- **UEFI:** the existing EFI partition is kept, and NixOS writes only to its own `EFI/NixOS-*` folder. The other system stays first in the boot order. The files already there are copied to `/var/lib/monolith-install/esp-before.tar` and checked after the install. Without an EFI partition, an **empty** partition you choose becomes one.
- **BIOS:** the MBR is left alone, unless you ask for it to be replaced.
- **To start NixOS**, use the firmware boot menu (F12 / F11 / F8 / Esc) → "NixOS MONOLITH", or add the entry in `/etc/nixos/DUAL-BOOT.txt` to the other system's GRUB.
- **Installed with an earlier version of this installer?** In `/etc/nixos/configuration.nix`, remove `useOSProber = true;` and set `boot.loader.efi.canTouchEfiVariables = false;`, then rebuild. `sudo efibootmgr -o <order>` puts the other system first again.

### From the NixOS installer ISO, by hand

Example for a UEFI machine and a whole disk (`/dev/nvme0n1`, **erased**; check the name with `lsblk`):

```bash
sudo -i                                    # everything below as root
export NIX_CONFIG="experimental-features = nix-command flakes"
[ -d /sys/firmware/efi ] && echo UEFI || echo BIOS

# 1. partition, format, mount
parted /dev/nvme0n1 -- mklabel gpt
parted /dev/nvme0n1 -- mkpart ESP fat32 1MiB 1GiB
parted /dev/nvme0n1 -- set 1 esp on
parted /dev/nvme0n1 -- mkpart root ext4 1GiB 100%
mkfs.fat -F 32 -n boot /dev/nvme0n1p1
mkfs.ext4 -L nixos /dev/nvme0n1p2
mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot && mount -o umask=077 /dev/disk/by-label/boot /mnt/boot

# 2. hardware-configuration.nix for this machine (in /mnt/etc/nixos)
nixos-generate-config --root /mnt

# 3. the MONOLITH template next to it (it replaces the generated configuration.nix)
cd /mnt/etc/nixos && rm configuration.nix
nix flake init -t github:jhonatanoliveira2/monolith-dotfiles
nano configuration.nix                     # user, hostname, time zone, keyboard (and BIOS, see the file)

# 4. install, set the user's password, reboot
nixos-install --flake /mnt/etc/nixos#monolith-pc
nixos-enter --root /mnt -c 'passwd alice'  # your user name: the greeter needs a password
reboot
```

On a BIOS machine, use an msdos label and the root partition only. In `configuration.nix`, set `boot.loader.grub.device = "/dev/sda"` (the disk), `efiSupport = false` and remove `canTouchEfiVariables`.

### On an installed NixOS

```bash
mkdir ~/nixos && cd ~/nixos
nix --extra-experimental-features "nix-command flakes" flake init -t github:jhonatanoliveira2/monolith-dotfiles
cp /etc/nixos/hardware-configuration.nix .
# edit configuration.nix: user name, hostname, keyboard, bootloader (keep the one you already use)
sudo nixos-rebuild switch --flake .#monolith-pc
```

### Existing flake

Add the input and the module, then enable the options.

```nix
inputs.monolith = {
  url = "github:jhonatanoliveira2/monolith-dotfiles";
  inputs.nixpkgs.follows = "nixpkgs";
  inputs.home-manager.follows = "home-manager";
};
# in nixosSystem { modules = [ ... ]; }
home-manager.nixosModules.home-manager
monolith.nixosModules.default
```

```nix
monolith = {
  enable = true;
  homeUsers = [ "alice" ];
  boot.enable = true;
  greeter.enable = true;
};
home-manager.backupFileExtension = "pre-monolith";
```

`backupFileExtension` renames the files already in `~/.config`, which would otherwise block Home Manager.

Standalone Home Manager works too: import `monolith.homeManagerModules.default` and set `programs.monolith.enable = true`. The system still needs `programs.hyprland.enable` (or `monolith.enable`).

## Options

The ones used most. The rest are described in [`nix/modules/`](../nix/modules).

### NixOS (`monolith.*`)

| Option | Default | What it does |
|---|---|---|
| `enable` | `false` | Hyprland, PipeWire, NetworkManager, Bluetooth, UPower, udisks2, power-profiles-daemon, gvfs, polkit, portals (Hyprland + GTK), hyprlock PAM, fonts, gpu-screen-recorder |
| `language` | `"pt"` | `pt` or `en`: GRUB, Plymouth prompts, greeter |
| `homeUsers` | `[ ]` | users that get `programs.monolith.enable` (Home Manager NixOS module) |
| `battery.chargeLimit` | `null` | initial charge limit in %; Settings > Battery changes it later |
| `gpuScreenRecorder` | `true` | SUPER+R recording with the needed capabilities |
| `bluetooth.autoReconnect` | `true` | user service: reconnects paired, trusted devices that were connected (boot, resume, back in range). See [Bluetooth auto-reconnect](config.md#bluetooth-auto-reconnect) |
| `boot.enable` | `false` | the boot experience below |
| `boot.gpuModules` | `[ ]` | GPU driver in the initrd (`i915`, `xe`, `amdgpu`, `nouveau`...): the splash starts at once and is not cut when the driver loads. The guided installer fills it |
| `boot.splashMinSeconds` | `6` | minimum splash time: at startup, until this many seconds after the kernel starts (fast NVMe boots); at reboot / power off, at least this long. `0` = off. **Settings › System › Startup** changes it without a rebuild (`/var/lib/monolith/splash-min-seconds`) |
| `boot.grub.resolution` | `"1920x1080"` | theme drawn for this size; GRUB's preferred mode (`,auto` fallback) |
| `greeter.enable` | `false` | Quickshell greeter on greetd |
| `greeter.background` | `null` | wallpaper behind the login (black by default, continuous with the splash) |
| `greeter.output` | `null` | with several monitors, the one showing the login (e.g. `"HDMI-A-1"`); the others show the night sky. `null`: the built-in panel, unless the lid is closed, else the first monitor |

### Home Manager (`programs.monolith.*`)

| Option | Default | What it does |
|---|---|---|
| `enable` | `false` | configs, shell, helpers and packages |
| `optionalPackages` | `true` | the optional group of `nix/packages.nix` (RNNoise, cava, pavucontrol, btop, neovim, and Loupe, mpv, Papers, LibreOffice and ffmpegthumbnailer to open files from Nautilus...) |
| `micNoise.deepfilternet`, `micNoise.speex` | `false` | extra noise suppression engines: DeepFilterNet 3 (nixpkgs `deepfilternet`) and SpeexDSP (`nix/pkgs/speex-ladspa.nix`). See [Microphone noise suppression](noise-suppression.md) |
| `defaultApps` | `optionalPackages` | default apps in `~/.config/mimeapps.list` (Home Manager): images in Loupe, video and audio in mpv, PDFs in Papers, documents, spreadsheets and presentations in LibreOffice, folders in Nautilus, text, shell scripts and source code in micro inside the terminal (`apps.terminal`, Ghostty; hidden `monolith-micro.desktop`), web links in Firefox (when `browserPackage` is Firefox). The table is `nix/default-apps.nix`; change one type with `xdg.mimeApps.defaultApplications."image/png" = "gimp.desktop";` |
| `extraPackages` | `[ ]` | more packages |
| `apps` | `{ browser = "firefox"; }` | programs of the binds (`terminal`, `fileManager`, `ide`, `browser`, `lockScreen`) |
| `browserPackage` | `pkgs.firefox` | package for `apps.browser` (`null` if installed otherwise, e.g. Zen from its flake) |
| `updateCommand` | `null` | what Settings > Update > Update now runs in a terminal |
| `mutableFiles` | btop, micro, nvim, nwg-look, GTK settings, wpg, HyprMod | copied instead of linked |
| `fetch.enable` | `true` | [fetch](https://github.com/areofyl/fetch): the NixOS logo spinning in 3D beside the system info, in MONOLITH greys (`~/.config/fetch/`). Run `fetch`; any key stops it, the mouse turns the logo |
| `wallpapers` | `true` | copy `wallpapers/` into `~/Pictures/Wallpapers` and `~/Videos/wallpaper-live` |
| `gtk` | `true` | `Materia-dark`, the dark colour scheme and the `Monolith-Icons` icon theme (dconf) |
| `dev.enable`, `dev.source`, `dev.modules` | `false`, `null`, `null` | [development mode](#development-mode): configuration linked to an editable checkout |

## Boot, splash and login

`boot.enable` gives GRUB and the splash the shell's look, and `greeter.enable` adds the login screen. Disk passwords (LUKS) are asked for on the splash.

On the login screen, Up / Down choose the user, Ctrl+Left / Right the session, and Esc cancels. The last user and session are remembered.

**If something goes wrong**

- GRUB keeps every generation. The **recovery** entry starts without splash or graphical login, with full messages.
- Esc during the splash shows the boot log.
- If the login screen fails to load, or shows nothing for 25 s, a text one (**tuigreet**) starts instead.
- Ctrl+Alt+F2… reach the other consoles.
- Each stage can be turned off alone (`boot.plymouth.enable`, `boot.grub.enable`, `greeter.enable`).

## NVIDIA

The guided installer finds the card, asks, and writes these options. By hand:

| Option | Default | What it does |
|---|---|---|
| `nvidia.enable` | `false` | the NVIDIA driver, with what Hyprland and suspend need, and VA-API |
| `nvidia.open` | `true` | open kernel modules (Turing / GTX 16xx and newer); `false` for older cards |
| `nvidia.package` | `nvidiaPackages.stable` | driver branch (`config.boot.kernelPackages.nvidiaPackages.<name>`) |
| `nvidia.prime.nvidiaBusId`, `intelBusId`, `amdgpuBusId` | `""` | hybrid laptop: PRIME offload (`PCI:1:0:0`, decimal); the guided installer fills them |

On a hybrid laptop with the `prime` bus IDs, the integrated GPU draws the desktop, the NVIDIA GPU stays off while unused, and `nvidia-offload <app>` runs an app on it.

The driver's packages are unfree and must be allowed:

```nix
nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "nvidia-x11" "nvidia-settings" "nvidia-persistenced" ];
```

Add your other unfree packages to that list, because a second `allowUnfreePredicate` replaces the first. If the build says the driver does not support the card, pick a legacy branch in `nvidia.package` (see the NVIDIA page of the NixOS wiki).

## Notes

- **Editing a file in `~/.config`:** most are links to the read-only store. Change them in your fork, add them to `mutableFiles`, or use the [development mode](#development-mode). What the Settings app writes stays writable.
- **Updates:** Settings > Update compares the pinned revision with GitHub. "Update now" runs `updateCommand` in a terminal.
- **Storage:** Settings > Storage collects Nix garbage and keeps recent generations.
- **Another browser:** set `apps.browser` and `browserPackage`. Zen is not in nixpkgs, so use its flake and `browserPackage = null`.

## Nothing theme

An optional dot-matrix look, off by default: `monolith.nothingTheme.enable = true;`. See [`nothing-theme.md`](nothing-theme.md).

## Development mode

Links the configuration to a checkout of the repository instead of the read-only store, so edits show without a rebuild:

```bash
git clone https://github.com/jhonatanoliveira2/monolith-dotfiles ~/monolith-dotfiles
```

```nix
# configuration.nix, inside home-manager.users.<you>.programs.monolith
dev = {
  enable = true;
  source = "/home/<you>/monolith-dotfiles";   # a string (a Nix path would be copied into the store)
  # modules = [ "quickshell" "hypr" "fastfetch" ];   # only these; null (default) = everything
};
```

Run `sudo nixos-rebuild switch --flake /etc/nixos` once. From then on:

| You edit (in the checkout) | Takes effect |
|---|---|
| `configs/.config/quickshell/...` | at once (Quickshell reloads itself) |
| `configs/.config/hypr/...` | `hyprctl reload` |
| `configs/.config/fastfetch/...`, `fish/...`, `ghostty/...` | next run of the program |
| a **new** file outside `quickshell/` | after one rebuild (it gets its link) |

- A rebuild never writes into the checkout. Packages, services and generated files still come from the flake.
- Keep the checkout on the branch the system is built from. After a push, `nix flake update monolith` brings the published version to the store.
- `dev.enable = false` and a rebuild put the store links back.

## Checking and troubleshooting

```bash
nix flake check                         # builds every package, evaluates a full example machine
nix build .#greeter .#grub-theme        # one package
nixos-rebuild build-vm --flake .#host   # try the whole boot in a VM
```

- **"Existing file ... is in the way"**: set `home-manager.backupFileExtension`.
- **The shell did not pick up a new version**: log out and in again.
- **The login screen fell back to the text one**: `journalctl -u greetd -b` shows why.
- **No splash with LUKS**: check `monolith.boot.plymouth.enable`, and that the GPU driver loads in the initrd (`monolith.boot.gpuModules`, e.g. `amdgpu`, `i915`).
- **GRUB text too small or large**: set `monolith.boot.grub.resolution` to the screen's resolution.
- **`grub rescue>` with "file '/grub/x86_64-efi/normal.mod' not found" right after a whole-disk install**: an older installer deleted the boot files from NixOS's EFI partition when another disk had a system. The installed system is intact. Restore the boot files from a live ISO:

  ```bash
  mount /dev/nvme0n1p2 /mnt && mount /dev/nvme0n1p1 /mnt/boot      # root (ext4 "nixos"), ESP (FAT32 "BOOT")
  nixos-enter --root /mnt -c 'NIXOS_INSTALL_BOOTLOADER=1 /nix/var/nix/profiles/system/bin/switch-to-configuration boot'
  # another live ISO (Arch): for d in dev proc sys; do mount --rbind /$d /mnt/$d; done
  #   chroot /mnt /nix/var/nix/profiles/system/sw/bin/bash, then /nix/var/nix/profiles/system/activate
  #   and the same NIXOS_INSTALL_BOOTLOADER=1 ... switch-to-configuration boot
  ```
