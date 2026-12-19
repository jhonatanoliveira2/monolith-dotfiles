# Product

<!-- impeccable:product-schema 1 -->

## Platform

desktop-linux

## Users

The maintainer, who runs MONOLITH as their daily desktop, and the public: people on Arch Linux, CachyOS or NixOS who install the dotfiles to get a complete Hyprland desktop without assembling it piece by piece. Both use it all day, at a desk, for work, media and games, so the shell has to stay out of the way and be reliable before it is impressive.

## Product Purpose

A complete, monochrome Linux desktop in one repository: compositor (Hyprland, configured in Lua), graphical shell (Quickshell / QML: bar, menus, OSD, notifications, Settings app, desktop widgets, central menu, lock screen, screen capture, clipboard history), terminal, editor, themes and installers. Success means a fresh install looks and works as one coherent product, and every setting a user needs is reachable from the shell instead of a config file.

## Positioning

One configuration, two systems: `configs/` is identical on Arch/CachyOS and NixOS, and the differences are detected at runtime. The shell is native QML driven by events (D-Bus, `ip monitor`, `gdbus monitor`, Hyprland's socket) instead of polling scripts, and it ships its own Settings app that applies changes live through Hyprland's Lua API.

## Operating Context

- Wayland session under Hyprland 0.55+, on one or more monitors, including fullscreen games (Steam / Proton / gamescope).
- Installed with `scripts/install.sh` (Arch/CachyOS, with backups and rollback) or the flake (`flake.nix`, NixOS + Home Manager, guided installer on the ISO).
- Verified by the test suites in `tests/` (shell, scripts, docs, smoke in both themes) and CI on every push to `main`.

## Capabilities and Constraints

- UI stack is Quickshell (QML / Qt 6), not HTML. Web-only tooling (browser screenshots, `impeccable detect`, CSS advice) does not apply directly: translate design guidance into QML (`configs/.config/quickshell/core/Theme.qml`, `Palettes.qml`, `Behavior`/`NumberAnimation`, easing curves).
- Two visual themes must both keep working: the default theme and the optional Nothing theme (LED-matrix look, greys, Doto / Space Grotesk / Space Mono, dotted wallpapers). Any visual change is checked in both.
- Monochrome: greys only; red is reserved for errors and critical alerts.
- Bilingual: every user-facing string exists in English and Brazilian Portuguese (`configs/.config/quickshell/core/Strings.qml`), and the tests check the pairs.
- Event-driven: no polling loops in the shell; backends watch event streams.
- Safe by default: back up before writing, write atomically, never put secrets on a command line.
- Performance matters on real hardware (hybrid GPUs, games running): avoid always-running animations and per-frame JS repaints.

## Brand Commitments

- Name: MONOLITH (repository `monolith-dotfiles`), MIT license, version in `nix/meta.nix`.
- Visual identity is monochrome; branding assets live in `branding/` and the default wallpapers in `wallpapers/`.
- Documentation and UI copy are plain and direct, in EN and PT-BR.

## Evidence on Hand

- `README.md` / `README.pt-br.md` and `docs/` (installation, configuration, keybinds, Nothing theme, NixOS, troubleshooting) in both languages.
- The project's history and decisions are recorded in the Obsidian vault (`~/monolith-dotfiles-vault`), outside the repository.
- No screenshots or previews are kept in the repository (removed on purpose); do not invent testimonials, user counts or benchmarks.

## Product Principles

1. One coherent desktop: every surface (bar, menus, Settings, lock screen, capture, widgets) belongs to the same visual system in each theme.
2. Quiet by default: monochrome, restraint, motion only where it explains a change of state.
3. Reliable before clever: event-driven, safe writes, a fallback for every shell feature (hyprlock, grim + slurp).
4. Same experience on Arch and NixOS.
5. Every word in two languages.
