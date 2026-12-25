# Dependencies and packages

[Português (Brasil)](dependencias.md) · **English**

The package list in [`../packages.txt`](../packages.txt) is the source used by the installer. This guide summarises the criteria and explains the categories.

## How the categories work

- **Required**: used by a shortcut, service started by the configuration, active Quickshell component or included script.
- **Optional**: needed only for applications or features that are not started automatically, or for specific hardware.
- **AUR**: some packages may be available in the official repositories. The installer checks with `pacman` before calling an AUR helper. "Official" means the repositories in your `pacman.conf`: on CachyOS that includes its own repositories, which ship many packages that are AUR-only on Arch.
- **Conflicts**: a package that conflicts with one already installed is skipped and reported; the installed one is kept (see [Arch Linux and CachyOS](installation.md#arch-linux-and-cachyos)).
- **Manual**: items not installed through `pacman` or the AUR. The current manifest has no entries in this category.

The installer does not run `pacman -Sy`. If a package cannot be found, update the system with `sudo pacman -Syu` and try again.

## Official repositories — required

| Package | Main use |
|---|---|
| `hyprland`, `hyprlock`, `hypridle`, `xdg-desktop-portal-hyprland` | Compositor, lock screen, idle handling and screen sharing |
| `xdg-desktop-portal-gtk`, `zenity` | File chooser: the same GTK dialog for browsers, Flatpak apps and the **Choose** buttons of Settings (`xdg-desktop-portal/hyprland-portals.conf`) |
| `quickshell`, `upower` | Desktop shell bar, menus and battery status |
| `qt6ct`, `dconf`, `materia-gtk-theme` | Appearance settings (the polkit authentication dialog is the shell's own) |
| `git`, `base-devel` | Setup dependencies and building packages when needed |
| `openssh` | `ssh-keygen`, which checks the signature of updates |
| `rofi` | Fallback for the launcher, the wallpaper picker and the clipboard history when the shell is not running; requires Wayland support |
| `ghostty`, `fish`, `starship`, `atuin` | Terminal and shell environment |
| `nautilus` | File manager launched by a shortcut |
| `ttf-jetbrains-mono-nerd` | Desktop typography |
| `grim`, `slurp`, `wl-clipboard`, `libnotify`, `jq` | Screenshots, area selection, clipboard, notifications and data parsing |
| `cliphist` | Clipboard history (Super+V): `hypr/scripts/clipboard.sh` stores each copy, the shell lists them |
| `ffmpeg` | Wallpaper-menu previews |
| `pipewire`, `pipewire-pulse`, `wireplumber`, `playerctl` | Audio and media controls |
| `brightnessctl` | Brightness controls |
| `networkmanager`, `bluez`, `bluez-utils`, `python`, `python-gobject`, `curl` | Network (iwd and systemd-networkd also work), Bluetooth (bluetoothd; bluetoothctl is the pairing agent; `python-gobject` runs `monolith-bt-reconnect`, which reconnects devices after a reboot; `python` also runs `monolith-shots`, which sorts the screenshots) and connectivity checks |
| `udisks2`, `pciutils`, `pacman-contrib` | Disk health, GPU name and pacman cache cleanup (Settings app) |

## Official repositories — optional

| Package | Needed when |
|---|---|
| `fastfetch`, `btop`, `micro` | You use these manually launched configured applications |
| `neovim`, `gcc`, `tree-sitter-cli`, `ripgrep`, `fd` | You use Neovim/LazyVim and its search or parser-building features |
| `nwg-look` | You want to adjust GTK themes through a graphical interface |
| `pavucontrol` | You open the audio mixer from a Quickshell menu |
| `cava` | You want the real audio spectrum when a song has no lyrics (without it, bars follow the volume peak) |
| `loupe`, `mpv`, `papers`, `libreoffice-fresh`, `ffmpegthumbnailer` | You open files from Nautilus: images, videos, PDFs and office documents, with video thumbnails (on NixOS: `libreoffice`) |
| `python-numpy`, `python-pillow` | You turn on the [Nothing theme](nothing-theme.md) (`scripts/nothing-theme.sh`): dot-matrix wallpapers and the LED cursor |
| `noise-suppression-for-voice` | You turn on microphone noise suppression in Settings > Microphone (RNNoise, the default engine) |
| `deepfilternet-ladspa`, `noise-repellent`, `speexdsp` | Other noise suppression engines, installed from Settings > Microphone on request ([details](noise-suppression.md); AUR: `deepfilternet-plus-bin`, `hushmic-bin`) |
| `power-profiles-daemon` | You use power-profile controls on supported hardware |
| `xorg-xwayland` | You run X11 applications |

## AUR

| Package | Category | Use |
|---|---|---|
| `awww`, `mpvpaper`, `wpgtk` | Required in the manifest | Wallpapers, colour integration and themes |
| `ttf-material-icons-git` | Required in the manifest | Quickshell icons |
| `zen-browser-bin`, `gpu-screen-recorder` | Optional | Shortcut browser and screen recording |

The manifest is the final reference for each package category and may change as the project evolves.

## NVIDIA (only with an NVIDIA GPU)

Not in `packages.txt`: `install.sh` picks them for the machine ([NVIDIA GPUs](installation.md#nvidia-gpus)).

| Package | Use |
|---|---|
| `nvidia-open`, `nvidia-open-lts`, `<kernel>-nvidia-open` or `nvidia-open-dkms` + `<kernel>-headers` | Driver: open kernel modules (Turing and newer) |
| `nvidia-utils` | Driver libraries, `nvidia-smi` (GPU load and temperature in the bar) |
| `libva-nvidia-driver` | Video decoding (VA-API) |
| `nvidia-prime` | Hybrid laptops: `prime-run <app>` |
| `nvidia-580xx-dkms`, `nvidia-580xx-utils` (AUR) | Legacy driver for Maxwell, Pascal and Volta cards; suggested, not installed |

## Check your system

```bash
./scripts/check-dependencies.sh
./scripts/check-dependencies.sh --list-missing=required
./scripts/check-dependencies.sh --strict
```

The first command prints the full report. The second lists missing required packages. `--strict` returns a non-zero status when a required dependency is missing. The check also reports files used by the configuration that are not available.
