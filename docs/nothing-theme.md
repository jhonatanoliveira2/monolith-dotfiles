# Nothing theme (LED / dot matrix)

[Português (Brasil)](nothing-theme.pt-br.md) · **English**

The Nothing theme is an optional visual identity for the MONOLITH Shell inspired by
[NIHIL Shell](https://github.com/poligle/Nihil-Shell) (MIT) and by the dot-matrix look of Nothing devices. It is
**off by default** and works on both install paths, from the same sources: on **NixOS** one line
(`monolith.nothingTheme.enable = true;`) turns it on; on **Arch Linux / CachyOS** one command
(`./scripts/nothing-theme.sh on`, see [below](#arch-linux--cachyos)). Without it the shell
is exactly the standard MONOLITH one.

> This project is not affiliated with Nothing Technology Limited. No Nothing logo or proprietary font (Ndot) is
> used; the type is Doto, Space Grotesk and Space Mono (SIL OFL). Credits: [`THIRD-PARTY-CREDITS.md`](../THIRD-PARTY-CREDITS.md).

## What changes

| Area | Nothing theme |
|---|---|
| Colours | greys from OLED black to `#F2F2F2`; red `#D71921` **only** for critical alerts |
| Type | Space Mono for the interface, Space Grotesk for headings, Doto for the clocks |
| Bar and menus | a black frame around the screen, with the bar on the left the first time (Settings > Bar changes it); sliders, gauges and progress bars become LEDs |
| Launcher, clipboard, capture | pill fields, a lit LED for the selection, upper-case labels |
| Lock screen | a dashboard over the current wallpaper, lightly blurred, with a Doto clock and a password field of LEDs; a padlock of LEDs shuts when it locks and opens when it unlocks |
| Boot and login | the boot progress and the password as rows of LEDs |
| Cursor and icons | **MONOLITH Dots** and **MONOLITH Dots Icons**, for Hyprland and GTK apps |
| Terminal | Ghostty at 80 % opacity, fastfetch and cava drawn with LEDs |
| Notifications | an optional light that runs around the edge of the screen |
| Wallpapers | still pictures shown as LED matrices at each monitor's resolution; the original files are never changed, and videos stay as they are |

Settings > Bar > **No transparency in the shell** makes the bar, menus and widgets opaque, with or without the theme.

## Turning it on

### Arch Linux / CachyOS

From the MONOLITH clone (the one `install.sh` ran from):

```sh
./scripts/nothing-theme.sh on        # turn it on, or bring it up to date
./scripts/nothing-theme.sh status    # what it installed
./scripts/nothing-theme.sh off       # turn it off and put back what it replaced
./scripts/install.sh --theme nothing # or together with the installation (it also asks)
```

It works in your home folder and offers `python-numpy` and `python-pillow` when they are missing. A file of yours that it
replaces is saved in `~/.local/state/monolith-dotfiles/nothing-theme/saved` and comes back with `off`. To leave a part
out: `--no-cursor`, `--no-icons`, `--no-nautilus`, `--no-fastfetch`, `--no-cava`. `--cursor-size 32` sets the size of the
cursor. The boot splash and the login screen are separate:
[`scripts/boot-theme.sh install --nothing`](installation.md#boot-splash-and-login-screen).

### NixOS

A new install from the ISO asks for the theme. Otherwise, add the option to the configuration in `/etc/nixos` and rebuild:

```nix
monolith.nothingTheme.enable = true;   # false = the standard MONOLITH look
```

```sh
sudo nixos-rebuild switch --flake /etc/nixos
```

A system installed from one of the old branches (`feature/nixos-support`, `feature/nothing-theme`): see
[Updating from an old branch](migrating.md#nixos).

On both systems, log out and in to load the new fonts and the cursor.

## Settings

**Settings > Themes > Nothing** turns the theme on and off and changes the LEDs and the wallpapers at once. **Reset to the theme's defaults** drops your changes. The section only appears when `~/.config/monolith/nothing.json` exists.

On NixOS these are the options of `monolith.nothingTheme` (or `programs.monolith.nothingTheme` in Home Manager). The
first group is only the default Settings starts from; the second needs a rebuild.

| Option | Default | Effect |
|---|---|---|
| `led.size`, `led.spacing`, `led.shape` | `6`, `3`, `"circle"` | size and gap in px; `circle`, `rounded` or `square` |
| `monochrome` | `true` | grey shell and wallpapers; off: the colour theme and the picture's colours |
| `edgeGlow` | `true` | light along the screen edge on notifications |
| `wallpaper.style` | `"dotmatrix"` | `dotmatrix` or `original` |
| `wallpaper.dither`, `wallpaper.levels`, `wallpaper.invert` | `"none"`, `2`, `false` | `none`, `floyd` or `bayer`; brightness steps; light the dark parts |
| `wallpaper.contrast`, `wallpaper.brightness` | `100`, `100` | in %, from 50 to 200 |
| **Need a rebuild** | | |
| `cursor.enable`, `cursor.size` | `true`, `24` | the LED cursor |
| `icons`, `nautilus`, `fastfetch`, `cava` | `true` | each of these parts |
| `wallpaper.colors.{lit,off,background}` | `f2f2f2`, `141414`, `000000` | LED colours of the wallpapers |
| `wallpaper.outputs`, `wallpaper.dirs` | `{ }`, the project's wallpapers | monitors and folders rendered during the build |

## Wallpapers

Pick a wallpaper as usual: it is converted for each monitor and kept in `~/.cache/monolith/dotmatrix`. The picker already
shows the still ones as LEDs.

To convert a picture by hand (`monolith-dotmatrix --help` lists the options):

```sh
monolith-dotmatrix photo.jpg -o photo-dots.png --resolution 2560x1440 --size 5 --shape square
```

Set the style to `original` before using the result as a wallpaper, or it is converted again.

## Files

- `nix/nothing/`: colours, fonts, wallpaper renderer, cursor and icons, shared by both systems.
- `~/.config/monolith/nothing.json`: written by Nix or by `scripts/nothing-theme.sh`, read by
  `quickshell/core/Nothing.qml`. Without it the theme is off.

## Troubleshooting

- **Square boxes instead of the fonts:** log out and in. On Arch, check that `nothing-theme.sh status` lists the fonts.
- **The wallpaper stays the original:** check Settings > Themes > Nothing > Wallpaper = LED matrix, and that
  `monolith-dotmatrix --help` works in a terminal. Animated pictures and videos are never converted.
- **A rendering looks stale:** Settings > Themes > Nothing > Delete converted wallpapers, then pick it again.
- **No section in Settings:** the theme is off. Run `./scripts/nothing-theme.sh on` (Arch / CachyOS), or set
  `monolith.nothingTheme.enable = true;` and rebuild (NixOS).
