# MONOLITH on NixOS

[Português (Brasil)](nixos.pt-br.md) · **English**

On NixOS the MONOLITH Shell is installed as a **Nix flake**: a NixOS module for the system
side, a Home Manager module for each user and, NixOS-only, a boot experience (GRUB theme, Plymouth splash and a
Quickshell greeter) that carries the shell's look from power-on to the desktop.

This guide covers **NixOS**; Arch Linux and CachyOS use the shell installer ([installation.md](installation.md)).

## Contents

- [How it is built](#how-it-is-built)
- [Installing](#installing)
- [Options](#options)
- [Boot, splash and login](#boot-splash-and-login)
- [NVIDIA](#nvidia)
- [Notes](#notes)
- [Development mode](#development-mode)
- [Checking and troubleshooting](#checking-and-troubleshooting)

## How it is built

Everything in `configs/` is used as it is; nothing is duplicated for Nix.

| Piece | Source | On NixOS |
|---|---|---|
| Shell (bar, menus, settings) | `configs/.config/quickshell/` | package `shell`, linked as `~/.config/quickshell` |
| Other configs (Hyprland, fish, ghostty...) | `configs/.config/*` | linked file by file from the Nix store |
| Files programs rewrite (btop, micro, nvim, GTK settings, wpgtk, HyprMod) | same | copied once, writable ("seeded") |
| `~/.local/bin` helpers | `configs/.local/bin/` | package `scripts` (tools on `PATH`), linked into `~/.local/bin` |
| THP-free start | `configs/.config/quickshell/scripts/start.sh` | `monolith-nothp` (a few lines of C, no python3) |
| Packages | `nix/packages.nix` | Home Manager (user programs) + NixOS services |
| Boot identity | `branding/` | packages `branding`, `plymouth-theme`, `grub-theme` |
| Greeter | `greeter/` + the shell's `Txt`, `Btn`, `Avatar` | package `greeter`, run by greetd |

```
flake.nix
nix/
  meta.nix              version / revision shown in Settings
  packages.nix          user programs, required and optional
  pkgs/                 shell, scripts, nothp, branding, plymouth-theme, grub-theme, greeter
  modules/home.nix      programs.monolith (Home Manager)
  modules/nixos/        monolith.* (system.nix, boot.nix, greeter.nix)
  checks/               machine evaluated by `nix flake check`
branding/               snowflake mark composition, wordmark, Plymouth script, GRUB template, build.sh
greeter/                Quickshell greeter (shell.qml, GreeterWindow.qml, core/Theme.qml)
templates/nixos/        starting configuration (nix flake init -t)
```

The shell recognises NixOS (logo and name), finds the RNNoise plugin in the Nix profiles, offers a Nix garbage
collection in Settings > Storage, keeps the battery charge limit in `/var/lib/monolith` (`/etc` is read-only)
and reads `~/.config/monolith/nix.json` (written by the Home Manager module) for Settings > System and
Settings > Update.

## Installing

### Guided installer (NixOS ISO, recommended)

Boot the NixOS installer ISO (the minimal one is enough), connect to the network and run:

```bash
sudo nix --extra-experimental-features "nix-command flakes" \
  run github:jhonatanoliveira2/monolith-dotfiles#install
```

It asks for the language, the target disk, user, hostname, time zone, locale, keyboard, disk encryption (LUKS),
swap and the theme (default or [Nothing](nothing-theme.md): `monolith.nothingTheme.enable`; `-- --theme default|nothing`
skips the question), shows a summary and only erases the disk after its name is typed back. Then it partitions
(GPT + 1 GiB EFI partition on UEFI, MBR on BIOS), formats ext4, runs `nixos-generate-config`, fills the
template with the answers, installs, sets the user's password (root stays locked: use `sudo`) and reboots.

- Its look follows the branch (`MONOLITH_INSTALL_THEME=monolith|nothing` changes it); no colours without a
  terminal or with `NO_COLOR`.
- **Where to install**: *a whole disk* (erased, as above) or *existing partitions*, next to another system
  (Windows, another Linux). In the second mode only the partition chosen for NixOS (20 GiB or more) is
  formatted (ext4); on UEFI an existing EFI partition is kept as it is and mounted at `/boot/efi` (the kernels
  stay on the ext4 root, so even Windows' 100 MiB ESP is enough); without one, an **empty** partition you choose
  becomes NixOS's ESP. No LUKS in this mode; create the partition beforehand (gparted, cfdisk, or shrink
  Windows' from Windows itself).
- **Dual boot: the other system's boot is never touched.**
  - Every partition is read first, read-only (the block device itself is set read-only while it is looked at,
    journals are not replayed). Partitions that hold a system (`os-release`, Windows), another system's
    `/boot`, an ESP, LUKS / LVM / RAID or a swap are listed as *protected* and never offered; one with other
    files can be chosen, but only after typing `ERASE` as well as its name. The swap of a hibernated system
    stops the installer before anything is written.
  - UEFI: NixOS's GRUB goes only into its own `EFI/NixOS-*` folder (`canTouchEfiVariables = false`, so
    `grub-install --no-nvram`, now and on every rebuild). The firmware boot order recorded before the install is
    restored with NixOS added at its **end**: the other system stays the default. Every file already on a shared
    ESP is checksummed and copied (`/var/lib/monolith-install/esp-before.tar`) before the install and checked
    after it; anything changed outside NixOS's folder is put back.
  - os-prober is **not** used: its guessed entries for another Linux (Arch with the kernel on the ESP, microcode
    as the first initrd) can start it with the wrong kernel / initrd, which ends in a kernel panic. The other
    boot loaders on the ESP are chainloaded from NixOS's menu instead (`boot.loader.grub.extraEntries`).
  - BIOS: the MBR is left alone (`device = "nodev"`, GRUB only writes `/boot/grub/grub.cfg`) unless replacing
    it is asked for.
  - `/etc/nixos/DUAL-BOOT.txt` has the entry to add NixOS to the other system's GRUB (`/etc/grub.d/40_custom`);
    meanwhile it starts from the firmware boot menu (F12 / F11 / F8 / Esc) -> "NixOS MONOLITH".
  - Installed with an earlier version of this installer? Remove `useOSProber = true;` and set
    `boot.loader.efi.canTouchEfiVariables = false;` in `/etc/nixos/configuration.nix`, then
    `sudo nixos-rebuild switch --flake /etc/nixos`; `sudo efibootmgr -o <order>` puts the other system first again.
- Safety: the ISO stick, mounted disks, disks in use (swap, LUKS, LVM, RAID) and disks under 20 GiB are never
  offered; `-- --dry-run` shows every command without changing anything.
- Little RAM (8 GB with part of it taken by an integrated GPU): the swap asked for only exists in the installed
  system, so during the install the installer adds a temporary swap file on the new root (`/mnt/.monolith-install-swap`,
  up to 8 GiB, enough for 16 GiB of RAM + swap, leaving 15 GiB free), builds one package at a time under 8 GiB
  of RAM (`--max-jobs 1`), limits the compiler processes of each build to about one per 2 GiB of RAM (`--cores`:
  a package missing from the binary cache, such as Hyprland, would otherwise compile with every thread) and keeps
  the build trees on the new root (`TMPDIR`), not in the ISO's RAM. The file is switched off and deleted right after `nixos-install`. Installing by hand:
  `fallocate -l 8G /mnt/swapfile && chmod 600 /mnt/swapfile && mkswap /mnt/swapfile && swapon /mnt/swapfile` before
  `nixos-install`, then `swapoff` and `rm` before rebooting; `NIX_CONFIG=$'cores = 2\nmax-jobs = 1'` limits the builds.
- If the install stops after the disk was prepared (network, an error fixed on the branch), run the same command
  again: it offers to resume and fetches the latest version of the branch (`--refresh`).
- The configuration takes MONOLITH from the same place as the installer: run with `?ref=<branch>`, its
  `/etc/nixos/flake.nix` follows that branch (the commit itself when the branch is not found);
  `MONOLITH_FLAKE=<flake ref>` chooses another source.
- After installing: `sudo nixos-rebuild switch --flake /etc/nixos`.

### From the NixOS installer ISO, by hand

The live ISO has no `/etc/nixos/hardware-configuration.nix` yet: it is generated for the target disk after
partitioning. Flakes are also off on the ISO, hence `--extra-experimental-features`. Example for a UEFI machine
and one whole disk (`/dev/nvme0n1`, **erased**; check the name with `lsblk`):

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

On a BIOS machine use an msdos label and the root partition only, and in `configuration.nix` set
`boot.loader.grub.device = "/dev/sda"` (the disk), `efiSupport = false` and remove `canTouchEfiVariables`.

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

Standalone Home Manager works too: import `monolith.homeManagerModules.default` and set
`programs.monolith.enable = true`; the system still needs `programs.hyprland.enable` (or `monolith.enable`).

> Files already in `~/.config` (from an earlier manual install) block Home Manager. `backupFileExtension` renames
> them instead of failing.

## Options

### NixOS (`monolith.*`)

| Option | Default | What it does |
|---|---|---|
| `enable` | `false` | Hyprland, PipeWire, NetworkManager, Bluetooth + Blueman, UPower, udisks2, power-profiles-daemon, gvfs, polkit, portals (Hyprland + GTK), hyprlock PAM, fonts, gpu-screen-recorder |
| `language` | `"pt"` | `pt` or `en`: GRUB, Plymouth prompts, greeter |
| `homeUsers` | `[ ]` | users that get `programs.monolith.enable` (Home Manager NixOS module) |
| `battery.chargeLimit` | `null` | initial charge limit in %; Settings > Battery changes it later |
| `gpuScreenRecorder` | `true` | SUPER+R recording with the needed capabilities |
| `bluetooth.autoReconnect` | `true` | user service that reconnects the paired, trusted devices that were connected (boot, resume, back in range); see [Bluetooth auto-reconnect](config.md#bluetooth-auto-reconnect) |
| `nvidia.enable` | `false` | NVIDIA driver, see [NVIDIA](#nvidia) |
| `nvidia.open` | `true` | open kernel modules (Turing / GTX 16xx and newer); `false` for older cards |
| `nvidia.package` | `nvidiaPackages.stable` | driver branch (`config.boot.kernelPackages.nvidiaPackages.<name>`) |
| `nvidia.prime.nvidiaBusId`, `intelBusId`, `amdgpuBusId` | `""` | hybrid laptop: PRIME offload (`PCI:1:0:0`, decimal); the guided installer fills them |
| `boot.enable` | `false` | the boot experience below |
| `boot.silent` | `true` | `quiet` and low log levels (messages stay in the journal) |
| `boot.plymouth.enable` | `true` | MONOLITH splash, also for LUKS passwords |
| `boot.seamless` | `true` | splash's last frame stays until the greeter draws the same frame |
| `boot.gpuModules` | `[ ]` | GPU driver in the initrd (`i915`, `xe`, `amdgpu`, `nouveau`...): the splash starts at once and is not cut when the driver loads; the guided installer fills it |
| `boot.splashMinSeconds` | `6` | minimum loading screen time: at startup the splash lasts until this many seconds after the kernel starts (fast NVMe boots), at reboot / power off at least this long; `0` = off. Initial value: **Settings › System › Startup** changes it without a rebuild (`/var/lib/monolith/splash-min-seconds`) |
| `boot.grub.enable` | GRUB in use | GRUB theme |
| `boot.grub.resolution` | `"1920x1080"` | theme drawn for this size; GRUB's preferred mode (`,auto` fallback) |
| `boot.recovery` | `true` | extra boot entry "recovery" (no splash, verbose, text login) |
| `greeter.enable` | `false` | Quickshell greeter on greetd |
| `greeter.background` | `null` | wallpaper behind the login (black by default, continuous with the splash) |
| `greeter.defaultUser` / `defaultSession` | `null` / `"hyprland"` | used until a login is remembered |
| `greeter.allowOtherUsers` / `consoleSession` | `true` / `true` | type another user name / "Console" session |
| `greeter.clock24`, `animations`, `keyboard` | `true`, `true`, xkb layout | footer and behaviour |
| `greeter.output` | `null` | with several monitors, the one showing the login (e.g. `"HDMI-A-1"`); the others show the night sky. `null` = the built-in panel unless the lid is closed, else the first monitor |
| `greeter.startTimeout`, `fallback` | `25`, `true` | seconds before the text greeter (tuigreet) takes over |

### Home Manager (`programs.monolith.*`)

| Option | Default | What it does |
|---|---|---|
| `enable` | `false` | configs, shell, helpers and packages |
| `optionalPackages` | `true` | the optional group of `nix/packages.nix` (RNNoise, cava, pavucontrol, btop, neovim, and Loupe, mpv, Papers, LibreOffice and ffmpegthumbnailer to open files from Nautilus...) |
| `micNoise.deepfilternet`, `micNoise.speex` | `false` | more microphone noise suppression engines: DeepFilterNet 3 (nixpkgs `deepfilternet`) and SpeexDSP (`nix/pkgs/speex-ladspa.nix`); see [Microphone noise suppression](noise-suppression.md) |
| `defaultApps` | `optionalPackages` | default applications (`~/.config/mimeapps.list`, managed by Home Manager): images in Loupe, videos and audio in mpv, PDFs in Papers, documents, spreadsheets and presentations in LibreOffice, folders in Nautilus, text files, shell scripts and source code in micro inside the terminal (`apps.terminal`, Ghostty; a hidden `monolith-micro.desktop`), web links in Firefox (when `browserPackage` is Firefox). The table is `nix/default-apps.nix`; change one type with `xdg.mimeApps.defaultApplications."image/png" = "gimp.desktop";` |
| `extraPackages` | `[ ]` | more packages |
| `apps` | `{ browser = "firefox"; }` | programs of the binds (`terminal`, `fileManager`, `ide`, `browser`, `lockScreen`) |
| `browserPackage` | `pkgs.firefox` | package for `apps.browser` (`null` if installed otherwise, e.g. Zen from its flake) |
| `updateCommand` | `null` | what Settings > Update > Update now runs in a terminal |
| `mutableFiles` | btop, micro, nvim, nwg-look, GTK settings, wpg, HyprMod | copied instead of linked |
| `fetch.enable` | `true` | [fetch](https://github.com/areofyl/fetch): the NixOS logo spinning in 3D next to the system info, in the MONOLITH greys (`~/.config/fetch/`). Run `fetch`; any key stops it, the mouse turns the logo |
| `fetch.atShellStart` | `false` | run `fetch` when fish opens (not on the Linux console; `MONOLITH_NO_FETCH=1` skips it) |
| `fetch.shadingMode`, `extraConfig` | `"ascii"`, `""` | `ascii` (the `#` relief), `blocks`, or `sextants` (sharpest, Ghostty / Kitty); extra lines for `~/.config/fetch/config` (e.g. `"speed=1.2"`) |
| `wallpapers` | `true` | copy `wallpapers/` into `~/Pictures/Wallpapers` and `~/Videos/wallpaper-live` |
| `gtk` | `true` | `Materia-dark`, the dark colour scheme and the `Monolith-Icons` icon theme (dconf) |
| `dev.enable`, `dev.source`, `dev.modules` | `false`, `null`, `null` | [development mode](#development-mode): configuration linked to an editable checkout |

## Boot, splash and login

The three stages share one visual line: black, the **NixOS snowflake drawn in the Monolith style** (light grey,
a faint halo, standing above a lit horizon), the `MONOLITH` wordmark in JetBrains Mono and a 2 px line.

1. **GRUB**: the mark and wordmark at the top, grey entries, the selected one white in a thin light frame (the
   shell's selected rows). The timeout is the 2 px line, emptying. Keys are listed at the bottom. Once an entry
   is chosen, the screen turns black with only the small snowflake in the bottom-right corner while the kernel
   loads, until the splash takes over.
2. **Plymouth**: the mark appears at the centre with a breathing bloom, a light sweep crosses it right away and
   then every ~2 s, and the line (with its own glow) fills with the boot progress. Shutdown and reboot show the
   mark at once. Disk passwords and questions take the line's place; systemd messages show at the bottom.
3. **Greeter**: opens on Plymouth's last frame (same place, same size) — the splash is kept on screen until then
   (`plymouth quit --retain-splash`) — then the mark rises and turns white with its bloom and a light sweep, the line fades,
   a night sky appears (star dust and stars drifting down in two layers, twinkles, sparkles, falling stars whose
   bloom fades as they cross) and the minimal login fades in: clock, user,
   a password line that glows when focused, the session and three power icons. A successful login flares the
   bloom, fades to black and starts the session.

The greeter authenticates through PAM (greetd): extra prompts (second factor, expired password) appear in the
same field. Up / Down choose the user, Ctrl+Left / Right the session, Esc cancels. The last user and session
are remembered in `/var/lib/monolith-greeter`. Profile pictures come from AccountsService.

**Recovery paths**

- GRUB keeps every generation, the configured timeout, `e` (edit the kernel line, e.g. remove `quiet`) and `c`.
- The **recovery** entry boots the same system without splash or graphical greeter, with full messages.
- Esc during the splash shows the boot log.
- If the greeter fails to load or shows nothing within `greeter.startTimeout`, **tuigreet** starts instead.
- The "Console" session gives a login shell; Ctrl+Alt+F2… reach the other consoles.
- Each stage can be turned off alone (`boot.plymouth.enable`, `boot.grub.enable`, `greeter.enable`).

With LUKS nothing else is needed: the initrd is always systemd-based (the scripted stage 1 and its
`boot.initrd.verbose` / `boot.initrd.systemd.enable` options were removed from nixpkgs), and it asks for the
password through the splash.

The splash scripts and images are built from `branding/` by `branding/build.sh`, which can be run by hand to
preview them (needs `rsvg-convert`, `magick`, `grub-mkfont` and the snowflake SVG from `nixos-icons`).

## NVIDIA

`monolith.nvidia.enable = true;` sets up the NVIDIA driver: `services.xserver.videoDrivers = [ "nvidia" ]` (it also
loads the driver on Wayland), the open kernel modules (`nvidia.open`), KMS (`nvidia-drm.modeset=1`, Hyprland
needs it), suspend that keeps the video memory, VA-API (`nvidia-vaapi-driver`) and, with the `prime` bus IDs of a
hybrid laptop, PRIME offload: the integrated GPU draws the desktop, the NVIDIA one turns off while unused
(`powerManagement.finegrained`) and `nvidia-offload <app>` runs an app on it.

The guided installer finds the card on the ISO, asks, and writes these options (for a laptop, the bus IDs of both
GPUs). It also takes `nouveau` out of the initrd and allows the driver's unfree packages:

```nix
nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) [ "nvidia-x11" "nvidia-settings" "nvidia-persistenced" ];
```

Add your other unfree packages to that same list (a second `allowUnfreePredicate` replaces the first). Cards older
than Turing (GTX 10xx and earlier) get `nvidia.open = false;`; when the build says the card is not supported by the
current driver, pick a legacy branch in `nvidia.package` (see the NVIDIA page of the NixOS wiki). Hyprland's NVIDIA
variables (`LIBVA_DRIVER_NAME`, `__GLX_VENDOR_LIBRARY_NAME`, `NVD_BACKEND`) are set at login by
`hypr/modules/environment.lua` when the NVIDIA GPU draws the desktop, as on Arch.

## Notes

- **Updates:** Settings > Update compares the pinned revision with GitHub; "Update now" runs
  `programs.monolith.updateCommand` in a terminal (flake update + rebuild).
- **Storage:** Settings > Storage collects Nix garbage (`nix-collect-garbage --delete-older-than 14d`, user +
  system) and keeps recent generations.
- **Battery:** the charge limit is kept in `/var/lib/monolith/charge-limit` and applied at boot by
  `monolith-charge-limit.service`.
- **Browser:** `apps.browser` (Firefox by default; Zen is not in nixpkgs, use its flake and `browserPackage = null`).
- **THP:** the shell starts through `monolith-nothp` (no python3).

Editing a linked file does not work (it is in the read-only store): change it in your fork of the repository, or
add it to `mutableFiles`. Everything the Settings app writes (`~/.config/hypr/generated/`,
`~/.local/state/quickshell-monolith/`) stays writable.

## Nothing theme

The Nothing theme is an optional dot-matrix / LED look (greys, Doto / Space fonts, LED meters, edge glow,
LED-matrix wallpapers), off by default: `monolith.nothingTheme.enable = true;` turns it on. See
[`nothing-theme.md`](nothing-theme.md).

## Development mode

Normally Home Manager links every file of `configs/.config` from the Nix store: read-only, so each change needs
a rebuild. **Development mode** links the same files to a checkout of the repository instead, so you edit them
in place and see the result at once:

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

`sudo nixos-rebuild switch --flake /etc/nixos` once; from then on:

| You edit (in the checkout) | Takes effect |
|---|---|
| `configs/.config/quickshell/...` | at once (Quickshell reloads itself) |
| `configs/.config/hypr/...` | `hyprctl reload` |
| `configs/.config/fastfetch/...`, `fish/...`, `ghostty/...` | next run of the program |
| a **new** file outside `quickshell/` | after one rebuild (it gets its link) |

- `~/.config/<file>` becomes a link to `<checkout>/configs/.config/<file>` (`mkOutOfStoreSymlink`); files are
  linked one by one, so what programs write next to them (`fish_variables`, `hypr/generated/`) stays in
  `~/.config`, never in the repository. Quickshell's folder is linked whole.
- Everything else stays declarative: packages, services, generated files (`monolith/nix.json`,
  `monolith/programs.lua`) and the writable copies of `mutableFiles`.
- A rebuild never writes into the checkout or replaces its files. No permissions are changed: the checkout is
  your own folder.
- `dev.enable = false` and a rebuild put the store links back. The activation says which mode is in effect
  and warns when `source` is not a checkout.
- Keep the checkout on the branch the system is built from; commit and push from it as usual, and
  Settings > Update (or `nix flake update monolith`) brings the published version back to the store.
- The Nothing theme's own files follow it too: `nix/nothing/fastfetch.jsonc`,
  `fastfetch-logo.txt` (module `fastfetch`) and `cava.conf` (module `cava`).
- Modules can follow the same switch with `config.programs.monolith.dev.link { module; path; store; }`
  (`nix/modules/dev.nix`): the store source normally, the checkout's file in dev mode.

## Checking and troubleshooting

```bash
nix flake check                         # builds every package, evaluates a full example machine
nix build .#greeter .#grub-theme        # one package
nixos-rebuild build-vm --flake .#host   # try the whole boot in a VM
```

- **"Existing file ... is in the way"**: set `home-manager.backupFileExtension`.
- **The shell did not pick up a new version**: Home Manager swaps `~/.config/quickshell` atomically; restart the
  shell (log out, or `pkill quickshell` and start it from the launcher).
- **Greeter fell back to the text one**: `journalctl -u greetd -b` shows why (the wrapper logs the status).
- **No splash with LUKS**: check `monolith.boot.plymouth.enable` and that the GPU driver loads in the initrd
  (`boot.initrd.kernelModules`, e.g. `amdgpu`, `i915`).
- **GRUB text too small or large**: set `monolith.boot.grub.resolution` to the screen's resolution.
- **`grub rescue>` with "file '/grub/x86_64-efi/normal.mod' not found" right after a whole-disk install**:
  installers before this fix deleted GRUB's modules and the kernels from NixOS's own ESP when another system
  (or the Ventoy stick) was on another disk. The system itself is intact; put the boot files back from a live
  ISO (NixOS ISO: `nixos-enter` does the mounts and the chroot):

  ```bash
  mount /dev/nvme0n1p2 /mnt && mount /dev/nvme0n1p1 /mnt/boot      # root (ext4 "nixos"), ESP (FAT32 "BOOT")
  nixos-enter --root /mnt -c 'NIXOS_INSTALL_BOOTLOADER=1 /nix/var/nix/profiles/system/bin/switch-to-configuration boot'
  # another live ISO (Arch): for d in dev proc sys; do mount --rbind /$d /mnt/$d; done
  #   chroot /mnt /nix/var/nix/profiles/system/sw/bin/bash, then /nix/var/nix/profiles/system/activate
  #   and the same NIXOS_INSTALL_BOOTLOADER=1 ... switch-to-configuration boot
  ```
