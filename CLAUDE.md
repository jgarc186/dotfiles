# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

Personal dotfiles for a Hyprland-based Arch Linux desktop environment. All configs are symlinked from this repo into `~/.config/` via the `install` script.

## Setup

```bash
./install    # symlinks all configs to their proper locations
```

The install script removes existing configs and creates symlinks. Re-run it after adding new config directories.

## Tests

Four suites, each documented in its own section below:

```bash
luajit hypr/tests/run_tests.lua                          # Hyprland Lua config (mocked `hl`)
nvim --headless -u NONE -i NONE -l nvim/tests/run_tests.lua   # real headless Neovim
quickshell/tests/run_tests.sh                            # qmllint, must stay at zero warnings
tmux/tests/run_tests.sh                                  # real tmux server on a private socket
```

Anything touching the theming runs in **both modes**: the suites assert against
whichever mode matugen last ran in, so a light-only run proves half of it.
`theme-mode light && <suite> && theme-mode dark && <suite>`.

## Git Hooks

`./install` sets `core.hooksPath` to `scripts/hooks`, so the hooks live as
tracked files in the repo rather than untracked ones under `.git/hooks` that a
fresh clone would never get. Two hooks:

- **`scripts/hooks/pre-commit`** — formats and lints the files being staged,
  re-adding anything a formatter rewrites:
  - `*.lua` → `stylua` (format), then `luacheck` (lint; any warning blocks the
    commit). Config: `stylua.toml` (spaces, width 4, `AutoPreferDouble` —
    stylua's own default is tabs, which would reformat the whole repo) and
    `.luacheckrc` (declares `hl` and `vim` as known globals, since hypr's
    Hyprland-Lua-API global and nvim's own aren't in plain `luajit` std).
  - `*.qml` → `qmlformat -i` per file, then — if any `.qml` was staged — the
    existing `quickshell/tests/run_tests.sh` for linting. That suite (not a
    per-file `qmllint` call here) is what resolves `import qs.*`, which needs
    the whole tree mirrored; see Quickshell Config Tests.
  - `*.sh`, or an extensionless file with a bash/sh/dash shebang → `shfmt -i 4
    -w` (format only). No lint step: `shellcheck` isn't packaged for
    aarch64/Asahi and isn't installed here — add the check once it is.
  - A tool missing from `PATH` fails the commit rather than skipping silently.
- **`scripts/hooks/pre-push`** — runs only the test suites (see Tests above)
  affected by what's being pushed. Reads `<local ref> <local sha> <remote ref>
  <remote sha>` from stdin per git's pre-push protocol, diffs each range being
  pushed (falling back to a merge-base against `origin/HEAD`/`origin/main` for
  a brand-new branch) and unions the changed paths across all refs in the
  push — so pushing several local commits at once still catches every one of
  them, not just the tip. A tool missing from `PATH` fails the push.

Since the linters are new, a pre-existing file with a lint warning will block
the first commit that touches it, not just ones that introduce a new warning —
that's expected, not a regression.

## Color Theming (Matugen)

The central theming system is **Matugen** (Material Design 3 color generator). Running it regenerates color files across all apps:

```bash
matugen image <path-to-wallpaper>
```

Prefer `theme-mode wallpaper <path>` for a wallpaper change: matugen's `--mode`
defaults to **dark**, so a bare `matugen image` run drags the palette to dark
regardless of the mode the desktop is in (see Light/Dark Mode below).

This reads `matugen/config.toml` and writes generated color files to:
- `hypr/colors.conf` — Hyprland colors
- `waybar/colors.css` — Waybar colors (sends `SIGUSR2` to reload live)
- `rofi/colors.rasi` — Rofi colors
- `ghostty/themes/Matugen` — Ghostty theme (sends `SIGUSR2` to reload live)
- `kitty/themes/Matugen.conf` — Kitty theme (reloads via kitten)
- `kitty/themes/MatugenGlass.conf` — what kitty lays over it in glass mode
- `nvim/colors/matugen.vim` — Neovim colorscheme; nvim reads the mode from it
  and otherwise uses catppuccin (see Neovim Colours below)
- `tmux/colors.conf` — the desktop's light/dark mode as `@theme_mode`; tmux
  turns it into a catppuccin flavour (see Tmux Theming below)
- `quickshell/services/Scheme.qml` — Quickshell M3 palette (Quickshell hot-reloads on file change)

**Never manually edit these generated files** — they are overwritten on next `matugen` run. Edit the templates in `matugen/templates/` instead.

**The quickshell template's root type is `M3Palette`, not `QtObject`.** The role
names live in `quickshell/services/M3Palette.qml` and the template only assigns
to them, so the generated scheme and the *preview* palette the wallpaper picker
fills are one component and can't drift apart (see Quickshell Wallpaper Picker).
Adding a colour means editing both. The template also writes `mode: "{{mode}}"`:
`Colours` used to infer light/dark from the surface luminance, which is not safe
once a preview palette exists.

**`.default.hex` is the template engine's spelling; the `-j` dump uses
`.default.color`.** `matugen ... --dry-run -j hex` emits
`colors.<role>.default.color`, and its roles are snake_case where ours are camel
(`on_primary_fixed_variant` ↔ `m3onPrimaryFixedVariant`). `Colours.load()` does
that conversion. Reading `.hex` there returns undefined and silently previews
nothing.

**Templates must read `.default.hex`, never `.dark.hex`/`.light.hex`.** `default`
is whatever `--mode` the run used; a hardcoded mode renders dark colours into a
light-mode run, which is how kitty and nvim spent a while stuck on the dark
palette while everything else followed the toggle. `{{mode}}` renders `light`
or `dark` where a file needs to name the mode itself (nvim's `set background=`).

**Use `colors.*` roles for accents, not `base16.base08`–`base0F`.** Only
`base00`–`base07` (the greyscale ramp) invert with the mode; `base08`–`base0F`
are byte-identical in light and dark, so a syntax or ANSI palette built from
them renders near-white text on a light background — and on a low-saturation
wallpaper several of them collapse into each other. `X` and `on_X_container`
(primary/secondary/tertiary/error) give two legible tones per hue and both flip
with the mode. Compare candidates with
`matugen image <wall> -m light --source-color-index <n> --dry-run -j hex`. A matugen
palette only has four hues, so an eight-slot palette will reuse some — that's
the palette being monochromatic, not a mapping bug.

The limit of that approach is why **nvim and tmux don't use the wallpaper
palette at all**: four hues spread over a syntax palette or catppuccin's
fourteen colour names leaves the categories reading as the same tone. Both
take only the *mode* from matugen and get their colours from catppuccin —
latte in light, mocha in dark. The wallpaper still drives everything whose
palette is mostly surfaces: hyprland, waybar, rofi, quickshell, kitty and
ghostty.

## Architecture

### Configuration Structure

Each top-level directory maps to one tool:
- `hypr/` — Hyprland WM; entry point `hypr/hyprland.lua` (Hyprland 0.55+ Lua config, `hl.*` API), modular config split across `hypr/modules/*.lua` (binds, monitors, autostart, animations, input, workspaces, etc.). Legacy hyprlang `hyprland.conf`/`modules/*.conf` have been removed — fully migrated. `hyprlock.conf` and `hyprsunset.conf` are separate tools still on hyprlang, unaffected by this migration.
- `nvim/` — Neovim; entry point `init.lua`, plugins via Lazy.nvim, per-plugin configs in `lua/user/plugins/`
- `waybar/` — Status bar; layout in `config.jsonc`, styling in `style.css`
- `quickshell/` — Quickshell (QML) shell in the style of [caelestia-dots/shell](https://github.com/caelestia-dots/shell); entry `shell.qml`
- `rofi/` — App launcher; extensive theme collection in `launchers/` and `colors/`
- `ghostty/` + `kitty/` — Terminal emulators with custom cursor shaders in `ghostty/shaders/`
- `tmux/` — Terminal multiplexer; plugins via TPM (git submodules in `tmux/plugins/`); colours from catppuccin, flavour chosen by the mode in `colors.conf`
- `matugen/` — Theme generator config and templates
- `dbus/services/` — user D-Bus activation overrides, linked per file into
  `~/.local/share/dbus-1/services` (see Quickshell Notifications)
- `scripts/` — `t`: fzf-based tmux session switcher (symlinked to `~/.local/bin/t`); `theme-mode`: switches the desktop between light and dark (see below); `roadmap-to-jira`: reads `ROAD_MAP.md` in a git repo, uses Claude Opus to generate tickets, and pushes an Epic + Stories to Jira (requires `atlassian-python-api` and `PyYAML`; needs env vars `JIRA_URL`, `JIRA_EMAIL`, `JIRA_API_TOKEN`, `JIRA_PROJECT_KEY`); `hooks/`: the tracked pre-commit/pre-push hooks, see Git Hooks
- `zshrc/zshrc.conf` — Shell config (Oh-My-Zsh, aliases for git/dotnet/laravel)
- `starship/starship.toml` — Shell prompt (Catppuccin Mocha palette)

### Neovim Colours

`nvim/lua/user/theme.lua` owns the colourscheme. nvim follows the desktop's
**light/dark mode**, not its wallpaper palette: catppuccin latte in light,
mocha in dark. A generated matugen colourscheme was tried first and read badly
— four hues over a whole syntax palette collapses the categories together — so
it now serves two smaller jobs:

- **The mode signal.** `colors/matugen.vim` carries `set background=<mode>` from
  the run that wrote it; `theme.lua` greps that rather than trusting
  `vim.o.background`, which any plugin can change.
- **The fallback scheme**, if catppuccin isn't installed yet.

`Normal` is deliberately transparent, so the terminal — matugen-themed —
shows through. Two traps live there, both hit in practice:

- `nvim_set_hl` replaces a group outright, so clearing the background also
  drops the flavour's foreground unless it is carried over explicitly.
- catppuccin gives `NvimTreeNormal` an opaque background, which paints a solid
  slab over the transparent editor whenever the tree is open. The overrides
  clear it, along with `NvimTreeNormalNC`/`NvimTreeEndOfBuffer`.

nvim has no signal to reload a colourscheme (unlike waybar's `SIGUSR2` or
kitty's themes kitten), so instead of a `post_hook` in `matugen/config.toml`
the config watches the generated file with a `vim.uv` fs_event. That also
catches a `matugen image` run by hand, which no hook of ours would see. Two
things shape that code, both found by running it:

- Applying a colourscheme clears everything set on top of it, so the local
  overrides (transparency, plus the derived `FloatBorder`/`CursorLineBg`/
  `StatusLineNonText` groups other configs link to) hang off a `ColorScheme`
  autocmd rather than running once at startup. The autocmd's pattern is `*`,
  since the scheme applied changes with the mode.
- A writer that replaces the file rather than truncating it leaves the watch on
  a dead inode, so the watch re-arms after every event. Events are debounced
  50ms, since matugen writes in several chunks.

**Config changes only reach newly started nvim.** A long-running session keeps
the colourscheme — and the absence of the watch — it started with, which shows
up as a session that is half-themed (transparent editor over the new terminal
colours, but an opaque tree pane from the old scheme). Re-theme one in place
with `:lua package.loaded['user/theme'] = nil; require('user/theme').setup()`.

### Neovim Plugin Management

Plugins are declared in `nvim/lua/user/plugins.lua` and managed by Lazy.nvim. Individual plugin configurations live in `nvim/lua/user/plugins/`. Lock file: `nvim/lazy-lock.json`.

### Neovim Config Tests

`nvim/tests/` is a regression harness for the config. Unlike `hypr/tests` (which must mock the `hl` global — there's no local Wayland), Neovim IS present, so these load the real config modules inside a real headless Neovim and assert on actual `vim` state. Everything is network-free.

- Run: `nvim --headless -u NONE -i NONE -l nvim/tests/run_tests.lua`
- `nvim/tests/support/` — `assert_util.lua` (assertions) + `harness.lua` (paths, module loading, lazy-spec capture).
- `nvim/tests/test_*.lua` — one concern each, in tiers:
  - **Real state:** `test_options`, `test_keymaps`, `test_init` — `dofile` the module, assert resulting `vim.o` / keymaps / autocmds.
  - **Spec validation:** `test_plugins_spec` — mocks `require('lazy')` to capture the spec (no plugin install), checks for duplicate repos, valid `owner/repo` ids, and that every `require('user/plugins/X')` target file exists.
  - **Generated-file checks:** `test_theme` — asserts the matugen nvim template
    is mode-agnostic (`.default.hex`, `set background={{mode}}`), then applies
    `theme.lua` for real and checks that the flavour follows the generated mode
    (latte/mocha), the overrides, that a `reload()` keeps them, that syntax
    stays legible against the terminal surface — a tripwire for the flavour
    being on the wrong side of the mode, not an audit of catppuccin's palette —
    and that the file watch arms and re-arms without leaking handles.
  - **Source checks:** `test_highlights` — greps `theme.lua`/config source for highlight-group correctness (e.g. a group DEFINED under a misspelled name silently fails to match the name other configs `highlight link` against). Catches the spelling even where the group's consumer (telescope, lualine) can't load headless.
  - **Compile check:** `test_compile` — `loadfile`s every config `.lua` (incl. per-plugin config files whose plugins aren't installed in the headless env), catching syntax regressions without executing anything.

When editing an `nvim/lua/**` file: update its test first (red), then the config (green). Per-plugin config files (`lua/user/plugins/*.lua`) require their plugins at runtime, so they're only compile-checked, not executed. A passing suite doesn't replace opening real Neovim — it guarantees the config is structurally correct and the owned options/keymaps/spec are intact.

### Quickshell Shell (QML)

`quickshell/` is a Material 3 shell for Hyprland modelled on
[caelestia-dots/shell](https://github.com/caelestia-dots/shell). It is a
from-scratch implementation, not a copy: upstream needs `quickshell-git` plus a
C++ plugin (`Caelestia.Config`, `Caelestia.Blobs`, `M3Shapes`), while this runs
on the stock Arch `quickshell` package with no compiled dependencies.

Run it with `qs -p ~/developer/dotfiles/quickshell` (or `qs` once installed, since
the install script symlinks it to `~/.config/quickshell`). It **is** the bar
`hypr/modules/autostart.lua` starts, in waybar's old slot — the switch is done.
It is also the notification daemon, in swaync's (see Quickshell Notifications).
`waybar/` is still in the repo and still themed by matugen, so starting it by
hand works, but running both at once gives you two bars.

Layout: a left vertical bar sitting inside a rounded frame drawn around the whole
screen — OS icon, workspaces, spacer, tray, status icons, vertical clock, power.

Structure:
- `config/Appearance.qml` — M3 design tokens (rounding/spacing/padding 4→48, font
  sizes, motion durations and bezier curves). Values match upstream's, so the
  visual rhythm matches. **Inline components can't nest in QML**, so the token
  sub-groups are declared at document level and wired together by wrapper
  components.
- `config/Config.qml` — the knobs worth changing: border thickness/rounding, bar
  entry order, workspace count, per-workspace icons, clock format. Workspace
  indicators have three `displayType`s: `shapes` (morphing Material shapes),
  `text` (numbers), `icons` (a Material Symbols glyph per workspace, from the
  `icons` list, falling back to `defaultIcon`).
- `services/` — singletons wrapping system state: `Colours` (matugen palette plus
  M3 layer/transparency helpers), `Hypr`, `Time`, `Audio` (Pipewire), `Batt`
  (UPower, plus cycles/temperature/design capacity from the battery's sysfs
  `uevent` for the battery popout), `Bt`, `Net` (nmcli, driven by `nmcli monitor` rather than polling;
  also scans, connects and disconnects for the Wi-Fi popout), `Mem`
  (`/proc/meminfo`), `Cpu` (temperature from hwmon, found by driver name at
  startup since `hwmonN` numbering moves between boots; shown in the memory
  tooltip), `Theme` (light/dark, see `scripts/theme-mode`), `SysInfo`,
  `ShellState`, `Wallpapers` (the list, the one in use, and the live preview),
  `Disk` (`df` for the tooltip, plus a by-file-kind breakdown for the storage
  popout from `quickshell/scripts/disk-usage`), `Notifs` (the notification
  server, its history and do-not-disturb).
  `services/Scheme.qml` is matugen output — never edit it; it is an instance of
  `services/M3Palette.qml`, which is the writable shape `Colours` keeps a second
  copy of for previewing.

  `Mem` polls: procfs files report a size of 0 and inotify never fires on them,
  so `watchChanges` is out, but `FileView` reads them correctly and `reload()`
  re-reads rather than serving a cache. It polls every 5s, or every second while
  something is showing the numbers (`Mem.watch()` / `Mem.unwatch()`).

  `Batt` keeps two UPower devices apart. `UPower.displayDevice` drives the icon
  and tooltip, but it is a composite and reports **no health** (`healthSupported`
  false, 0%) even when the battery behind it does — so health comes from the
  real laptop battery, found in `UPower.devices` by `isLaptopBattery`. Its
  `healthPercentage` is 0–100, unlike `percentage`, which is 0–1. The sysfs
  `uevent` is polled every 5s, only while the popout is open (`Batt.watch()`).
- `components/` — `StyledRect`/`StyledText`/`MaterialIcon`/`StateLayer` (M3 hover
  + press ripple), `StyledSlider`, `Anim`/`CAnim` (the motion tokens as animation
  presets), `Tooltip`, `IconButton`, and `MaterialShape`.
- `modules/` — `border/` (the frame and its exclusion zones), `bar/`, `session/`,
  `network/` (the Wi-Fi popout), `volume/` (the sink volume popout),
  `storage/` (what the disk is used for, opened from the disk icon),
  `battery/` (charge and battery health, opened from the battery icon),
  `wallpapers/` (the bottom-edge wallpaper picker),
  `notifications/` (popups from the top-right corner, and the history popout
  opened from the bell).

Popouts and tooltips are owned by `modules/ShellWindow.qml`, not by the bar
widget that triggers them: `BarWrapper` sets `clip: true`, so anything a bar
widget drew beside itself would be cut off at the bar's edge. A widget flips a
flag on `ShellState` (`session`, `network`, `audio`, `disk`, `battery`, `notifs` — mutually exclusive, each
handler closing the others) or calls `ShellState.showTooltip(owner, text, y)`
with its own centre in window coordinates, and `ShellWindow` renders it, adds it
to the input `mask`, and turns on layershell keyboard focus when a popout needs
typing (the Wi-Fi one, for its password field; the volume one deliberately not,
so opening it doesn't take keys off the focused app).

**A popout anchored to the screen rather than to its icon only looks right on
one monitor size.** The network popout was `anchors.verticalCenter:
parent.verticalCenter`, which coincides with the status icons on a 15" laptop
panel and sits far below them on a 32" one — reading as the popout floating up
away from the button. So a bar widget that opens a popout also records its own
centre in window coordinates (`ShellState.networkY`, `audioY`, the same
`mapToItem(null, 0, height / 2).y` the tooltips use), and `ShellWindow` clamps
that against `Config.border.thickness` at both ends. The clamp is what makes
icon-tracking safe for a tall popout near a screen edge, which is why the
screen-centred version existed in the first place.

`StyledSlider` holds no value of its own: `value` is bound to what it controls
and `moved` is the only way it changes. A local drag copy drifts from the real
value the moment something else moves it (a volume key, another mixer). Its one
piece of state is the drag itself — the `Behavior on value` is disabled while
pressed, since easing a value the pointer is already dragging makes the handle
lag the cursor.

`components/MaterialShape.qml` replaces upstream's `M3Shapes` C++ plugin: each
shape is a polar radius function sampled at fixed angles, so morphing between two
shapes is elementwise interpolation of the samples. Polygons get rounded corners
from a moving average over the radii. The focused workspace picks a random shape
each time focus lands on it, which is where most of the "expressive" feel lives.

**Gotchas found by running it (the linter can't catch these):**
- **`left`, `right`, `top`, `bottom` can't be property names on anything that
  is an Item** — they are its anchor lines (`parent.left`) and FINAL. qmllint
  passes it; the load fails with `Cannot override FINAL property`, and a
  *first* launch that fails takes the whole bar down rather than keeping the
  old config.
- **A write that leaves the content unchanged does not reload.** Rewriting a
  file with what it already holds - the usual way to re-arm a dead watch - is
  a no-op; the content has to differ.
- **Create a new module's files before importing it.** Quickshell reloads the
  moment a watched file changes, so adding `import "foo"` to `ShellWindow.qml`
  before `modules/foo/` exists fails the reload (`Foo is not a type`) — and a
  failed reload keeps the *previous* config running and doesn't watch the new
  directory, so creating it afterwards changes nothing. The new feature looks
  dead with no visible error; `qs log` shows it. `touch` doesn't retrigger
  (attribute change only); rewriting a watched file's contents does.
- **Edit in place, never by rename.** The watch is on the inode, so `sed -i`
  (and any tool that writes a temp file and renames it over) leaves that file
  unwatched: the edit never reloads, and later edits to it won't either until
  some *other* file triggers a reload, which re-arms every watch. Confirm a
  reload happened by the count of `Reloading` lines in `qs log` going up — the
  tail alone just shows the previous reload.
- **A `Loader` never shrinks back to zero.** Once `active` has been true, the
  loader keeps that size after `active` goes false (a loader that was never
  activated is 0). So `mask: Region { item: <loader> }` leaves the popout's whole
  rectangle in the input region permanently — invisible, but `ShellWindow` spans
  the screen at `WlrLayer.Top`, so it eats every click there. It showed up as a
  browser going dead in patches: open the Wi-Fi popout once and a 320px strip of
  the window below stops responding, and the wallpaper picker — nearly
  screen-wide, opened by hovering the bottom edge — kills most of the bottom of
  the screen. Every popout region is `item: <loader>.active ? <loader> : null`
  for that reason; `active` stays true through the fade-out, so a closing popout
  still takes its own clicks.
- `implicitWidth`/`implicitHeight` are read-only on `Text`, so `MaterialIcon` is
  an `Item` wrapping a `StyledText` rather than a `Text` subclass. That's also
  what keeps the bar layout intact when Material Symbols isn't installed and
  glyph *names* render as words.
- Reading `width`/`height` inside a `Shape`'s path binding is a binding loop —
  `Shape` feeds its content bounds back into its implicit size. Derive from an
  explicit size property instead.
- JS `%` keeps the sign of the dividend, which silently collapses every
  odd-sided `MaterialShape` polygon to a sliver. Use a positive modulo.

**The storage breakdown is a walk of the whole home directory**, ~1.8M files
and ~18s here, so `Disk` runs `scripts/disk-usage` only when the popout opens
and the last result is older than `Config.bar.statusIcons.diskScanMaxAge`
(10 min), at `nice`/`ionice` idle priority, and keeps showing the old result
while it rescans. It walks `$HOME` and `/var/cache` only; "System & apps" is
`df used - scanned`, not a walk of `/usr`. Two things in the script were found
by running it: sizes are allocated blocks (`%b`), since Docker Desktop's sparse
`Docker.raw` claims 915G and occupies 74G; and the awk runs under `LC_ALL=C`
with no per-line `split()`, which took it from 60s to 18s.

### Quickshell Notifications

`services/Notifs.qml` owns `org.freedesktop.Notifications`, which swaync used
to; `hypr/tests/test_autostart.lua` asserts swaync stays out of autostart.
**Only one process can own that name and the first to ask keeps it**, so if
another daemon is running, Quickshell's server never registers and every
notification keeps going to the other one with nothing on screen saying so.
`busctl --user status org.freedesktop.Notifications` names the owner.

swaync and dunst both ship D-Bus activation files for the name, so a
notification arriving while *nothing* owns it (before Quickshell is up at login,
or while it restarts) would have the bus start one of them, which then keeps the
name. `dbus/services/org.freedesktop.Notifications.service` (linked by `install`
into `~/.local/share/dbus-1/services`, the file rather than the directory)
claims the name first with `Exec=/usr/bin/false`: dbus-broker takes the first
file per name in search order, user directory first, and logs the system ones as
`Ignoring duplicate name`. So a notification sent while Quickshell is down fails
(`NameHasNoOwner ... unit failed`, and a failed `dbus-:1.2-org.freedesktop.Notifications@N`
unit in the user journal) instead of handing the desktop to another daemon.
After changing the file, `busctl --user call org.freedesktop.DBus
/org/freedesktop/DBus org.freedesktop.DBus ReloadConfig` makes the broker
re-read it; its journal shows which file won.

**Popups are a drawer the frame grows**, not a window over the corner.
`modules/notifications/Popups.qml` is painted in the frame's own colour and
joined to the top and right borders by concave fillets of the frame's corner
radius, so the frame bulges out to hold the cards. Cards move sideways, in and
out of the right border: a new card's place in the column opens while it slides
in from the right, and a closing one slides out to the right before its place
closes up. The drawer is only as wide as its furthest-out card, so the first
card brings it out of the border and the last takes it back in, rather than an
empty drawer dropping down from the top edge. The slide deliberately doesn't
overshoot: past its place, the card would be clipped at the drawer's left edge.
Its input region is the drawer only; the fillets are frame and pass clicks through.
Popups show on the focused monitor.

The server's `Notification` is destroyed the moment it closes, which is exactly
when its popup still has an absorb animation to play. So each one is wrapped in
a `Notif` that binds to it while it lives and freezes a copy (assigning a
property drops its binding) when it closes; cards only ever read the wrapper.
History (`Notifs.list`) and the drawer (`Notifs.popups`) are separate lists for
the same reason: a dismissed popup leaves the history at once and the drawer
only once it has been absorbed.

Clicking a card runs the sender's default action, or otherwise sends the popup
into the frame and keeps it in the history; the ✕ dismisses it outright. The
pointer on a popup holds its timeout. Critical ones stay until dismissed and
are the only ones do-not-disturb lets through. DND is a `PersistentProperties`,
since every theme change reloads the config.

**Gotchas found by running it:**
- **`expireTimeout` is in milliseconds**, as the sender gave it, and -1 when it
  gave none.
- **A reload re-announces every retained notification** through `onNotification`,
  flagged `lastGeneration` (that is what `keepOnReload` means). Wrapping
  `trackedNotifications` at startup as well doubles the history; popping the
  re-announced ones shows them all again on every theme change.
- **`notify-send -i` arrives as an image, not an icon**: libnotify sends it as the
  `image-path` hint, which Quickshell serves as `image://icon/<name>`. The icon
  provider answers a missing name with a magenta checkerboard that loads
  successfully, so `status === Image.Ready` can't catch it; `Notif` moves those
  to the icon slot, where `Quickshell.iconPath(name, true)` returns "" instead.
- **`Timer.restart()` ignores a `running` binding.** Restarting the timeout of a
  critical notification (no timeout, so `running` bound false) started a 1ms
  timer and the popup vanished as it appeared.
- **A reload can leave the server live on the bus with no handler connected.**
  Twice, after a burst of writes, notifications were accepted (an id came back,
  `GetServerInformation` answered) and silently dropped until a restart. A
  reloaded server is only connected in a post-reload hook, and `Notifs` runs
  that hook by hand if it hasn't fired within 3s, logging
  `Notifs: the reload never handed ...`. Not reproduced since, in ~50 reloads,
  so the recovery itself is unexercised; a restart is the fallback. A dropped
  notification is closed on the bus immediately, so
  `timeout 2 notify-send --wait -t 2000 x` exiting 124 means it was delivered.
- **The server doesn't keep arrival times**, and the wrappers are rebuilt on a
  reload, so `Notifs` persists them by id in its `PersistentProperties`.
  Without that every theme change restamped the whole history "now". The
  record is only pruned on a fresh arrival, since pruning mid re-announce
  drops times for notifications not yet re-added.
- **A transient notification goes wherever its popup goes** (`onPopupChanged`
  expires it), so it leaves the history whether it timed out, was clicked away
  or was pushed out by `maxPopups`. Ones that will never pop up (DND, or
  re-announced after a reload) are left untracked in `onNotification` instead:
  `expire()` from inside that handler is a no-op, because the server only
  records the id once the handler returns.
- **A generation's teardown destroys the wrappers before the cards**, so card
  bindings read `root.notif?.` - without it every reload logs a screenful of
  `Cannot read property ... of null`.

### Quickshell Config Tests

`quickshell/tests/run_tests.sh` type-checks every QML file with `qmllint`. The
shell can't run headless (it needs a live Wayland compositor and Hyprland), so
unlike `nvim/tests` this asserts nothing about behaviour — it catches the
regressions that actually happen when editing QML: typo'd property names, a
component that no longer exists, a bad enum, an unregistered singleton.

`qmllint` can't resolve `import qs.foo` on its own, because Quickshell
synthesises that module at runtime, so the harness mirrors the tree into a temp
dir and generates the `qmldir` files Quickshell would have generated (marking
every `pragma Singleton` file as a singleton).

It also lints against a corrected copy of Quickshell's own type information.
qmllint 6.12.1 can't import a module that only re-exports submodules
(`Quickshell.Hyprland`) and lets an empty opaque stub hide the real type
(`UntypedObjectModel`), which reads as errors in our files; 6.12.0 did neither.

- Run: `quickshell/tests/run_tests.sh`
- Requires `qmllint` (ships with `qt6-declarative`, at
  `/usr/lib/qt6/bin/qmllint`; override with `QMLLINT=`).
- The suite must stay at zero warnings. Where a warning is a false positive
  (`PanelWindow` reported as uncreatable, Quickshell's Bluetooth types not being
  declaratively exposed, `Process.onExited` handlers being uncompilable because
  the signal's `exitStatus` is an unregistered `QProcess::ExitStatus`), suppress
  it narrowly with a `// qmllint disable <check>` comment and a note on why.
  Start that note with anything but the word "qmllint" — a comment whose first
  word is `qmllint` is parsed as a directive, and every word in it is then
  reported as an unknown lint category.

Fonts: the shell wants `ttf-material-symbols-variable-git` (icons — without it
every icon renders as its literal name) and `ttf-rubik-vf` (text). Both are in
`arch_linux/pkglist.txt`. `CaskaydiaCove NF` covers the mono font.

### Quickshell Wallpaper Picker

`quickshell/modules/wallpapers/` is a carousel of wallpapers that rises out of
the bottom edge of the frame. Ported from caelestia-dots/shell's
`modules/launcher/WallpaperList.qml` + `items/WallpaperItem.qml`, with its three
plugin-backed pieces swapped for stock ones: a plain asynchronous `Image` for
`CachingImage`, a `MultiEffect` shadow for `Elevation`, a path string for
`FileSystemEntry`.

**Scrolling previews; only a click writes anything.** `Wallpapers.preview()`
runs `matugen ... --dry-run -j hex` and hands the JSON to `Colours.load()`,
which fills `Colours.preview`; `Colours.palette` is
`showPreview ? preview : current`, so the whole shell retints. Clicking goes
through `Theme.setWallpaper()`, sharing the `busy` guard with the light/dark
switch — both end in a matugen run over the same template outputs, and two at
once interleave their writes.

**Moving through it: the arrows or a drag. The wheel does not work here, and it
is not obvious why.** `PathView` drags on its own, and that is confirmed working.
The wheel is wired two ways — a `WheelHandler` on the view and a panel-wide
`MouseArea.onWheel`, both feeding `view.wheelStep()`, which accumulates deltas
rather than acting per event (a mouse notch arrives as one 120 while a touchpad
sends a stream of small ones that would each fly a whole wallpaper past). Neither
has ever fired. Probes on the carousel, on the panel root, on a panel-wide
MouseArea *and* on the window itself all logged zero wheel events, so this is not
hit-testing — nothing is reaching the QML scene. Both paths are left in place so
it starts working if delivery ever does.

That is why the ◀ ▶ arrows exist. They are not decoration: clicks are the one
input on this panel proven to work end to end, a drag needs the pointer already
on a thumbnail, and there is no keyboard path since the panel deliberately takes
no keyboard focus. Before rewriting the wheel handling, check whether scrolling
over the *bar* is seen at all — if it isn't, the problem is shell-wide rather
than the picker's.

**`Theme` reads `Colours.currentLight`, never `Colours.light`.** `light` follows
the preview. `Theme.syncToPalette()` runs `theme-mode apply`, which moves the
portal key and the GTK3 theme, so scrolling past a light wallpaper in dark mode
would flip Firefox and every GTK3 app to match a palette that was never
committed. The failure is invisible from inside the shell — everything there
already looks light — which is why it is worth stating twice.

**The trigger is a masked strip of the bottom border.** Everything outside
`ShellWindow`'s `mask` passes clicks through to the desktop, so the hot zone has
to be a `Region` — and every pixel of it is a pixel the desktop below stops
receiving clicks on, hence 120px wide and centred. It collapses to zero size
under a fullscreen window, where the frame is already gone and a live strip
would swallow clicks meant for the video. Opening is on a dwell so that crossing
the bottom edge on the way somewhere else doesn't drag the panel up, and closing
is on a grace timer so the pointer can cross the gap from the zone to the panel.
The panel's own hover is a `HoverHandler`, not a `MouseArea`: the thumbnails are
`MouseArea`s, and a parent `MouseArea` never sees the pointer once it is over a
child one — which is every part of the panel worth hovering.

**The handoff from the zone to the panel is a race, and the grace timer is the
budget for it.** The panel's hover does not arrive the instant the pointer
reaches it: the enlarged input region has to be committed and picked up by the
compositor first, and it was routinely losing that race — both the zone and the
panel would read un-hovered for long enough that the close timer fired and the
panel shut just as you got to it. The zone grows to the panel's whole footprint
while open, which helps but cannot remove the race (that region change needs the
same round trip), so `closeDelay` is deliberately generous at 1200ms. Shortening
it will bring the bug back.

**This panel takes no `HyprlandFocusGrab`,** unlike the three click-opened
popouts. It closes on pointer-out, so it never needs click-outside-to-dismiss —
and a grab is actively harmful here: two shell instances running at once (easy to
do by accident, since quickshell is started by hand rather than autostarted) clear
each other's grabs, each `onCleared` closing the other's panel. That looked
exactly like the panel closing itself at random while still hovered.

**Gotchas found by running it (the picker's, not the shell's):**
- **`find` does not follow a symlinked starting directory.** The default
  wallpaper directory *is* one — `install` symlinks `~/Pictures/wallpapers` to
  the repo — so `-type f` matched nothing and the list came up empty. `find -L`.
- **The listing has to `realpath` the directory.** `theme-mode` writes the
  wallpaper it themed from through `realpath`, so paths listed through the
  symlink compare unequal to `$image` and the "current" ring never lands on
  anything.
- **`file --mime-type -N -F '\t'` still writes a space after the separator**, so
  the mime has to be matched as an awk field rather than against the line. Doing
  it by field is also what stops a directory named `image` from passing
  everything.
- **Extensions are not usable as the filter.** This directory holds an HTML
  document with no extension and a JPEG with no extension, which is why the
  listing shells out to `file` instead of using `Qt.labs.folderlistmodel` with
  `nameFilters`.
- **A path is not a URL.** Qt percent-decodes what it is given, and one wallpaper
  here has a literal `%C3%AB` in its *name*; `file://${path}` resolved to a
  decoded name that doesn't exist and the thumbnail silently failed to open.
  `Wallpapers.fileUrl()` encodes per path segment.
- **The carousel can't seek to the current wallpaper in `Component.onCompleted`.**
  The listing is a process, so the model is still empty when the panel is built
  and the panel came up on item 0 every time. It tracks the index instead.
- Previewing the wallpaper already in use is skipped — the committed palette
  already is that palette, so it would spend a matugen run arriving back at what
  is on screen. That is the common case, since the carousel opens on it.

### Light/Dark Mode

The bar also has a third look, glass, on top of light: see Glass Mode below.

`scripts/theme-mode [light|dark|toggle|status]` (symlinked to
`~/.local/bin/theme-mode` by `./install` — the bar calls it by that absolute
path, so a tree that hasn't been re-installed since the script was added has a
toggle that does nothing) switches the desktop. There is no single light/dark
switch on Linux, so it drives the three layers that between them cover
everything here:

1. `matugen --mode` — regenerates every colour file in the dotfiles; each app
   reloads through the `post_hook`s in `matugen/config.toml`. Hyprland needs no
   hook: `misc:disable_autoreload` is false and it watches sourced files.
2. `gsettings … color-scheme` — the key `xdg-desktop-portal-gtk` publishes as
   `org.freedesktop.appearance`. Firefox, Chromium, Electron and GTK4/libadwaita
   read it and switch live.
3. `gsettings … gtk-theme` — GTK3 apps, which predate the portal. The script
   swaps the variant of whatever theme is set rather than hardcoding one, and
   leaves it alone if the other variant isn't installed. There is no single
   naming convention — most themes suffix both variants (`Materia-Light` /
   `Materia-Dark`) while `adw-gtk3`, the one on this machine, leaves the light
   one unsuffixed (`adw-gtk3` / `adw-gtk3-dark`), and the casing varies — so
   each mode tries a list of candidates and takes the first one installed.

The wallpaper to re-theme from is recovered from the `$image` line the hyprland
template writes as line 1 of `hypr/colors.conf`, so no path is hardcoded. The
quickshell `Wallpapers` service reads that same line for the same reason — one
record, so the picker's highlight can't disagree with what was themed from. It
is written through `realpath`, which is why anything comparing against it has to
resolve symlinks too.

**To re-render every template without changing mode** — what you want after
editing a template — run `theme-mode "$(theme-mode status)"`. A bare
`matugen image` would drag the palette to dark, and `theme-mode toggle` would
land in the other mode.

Two subcommands exist for the halves of that: `theme-mode wallpaper <image>
[index]` re-themes from a new wallpaper in whatever mode the desktop is already
in (what you want instead of `matugen image`, whose `--mode` defaults to dark),
and `theme-mode apply <light|dark>` writes layers 2 and 3 only, skipping matugen.

**The source-colour index is stored, not just passed.** It lives in
`${XDG_STATE_HOME:-~/.local/state}/theme-mode/source-index`; `theme-mode index`
prints it, `theme-mode wallpaper <image> <index>` sets it, and
`MATUGEN_SOURCE_INDEX` overrides it for one run. It has to persist because a
light/dark toggle re-themes from the same wallpaper: an index that only lived in
the environment of the run that chose it was silently discarded by the next
toggle, and the palette jumped back to candidate 0 with nothing on screen
explaining why.

How many candidates an image actually has varies by image — the flag itself caps
at `0..3`, but the real bound comes from the picture and matugen only reports it
by failing (`Source color index 1 is out of bounds (0-0)`). The wallpaper this
setup ships with has exactly one; `astronaut.png` has four.

**The palette and the portal key can each move without the other**, and the
toggle's first click goes the wrong way whenever they disagree — it is leaving a
mode only half the desktop is in. `Theme` reconciles both directions: the
palette moving (a hand-run `matugen image`) pulls the other two layers to it via
`apply`, and the key moving (a hand-run `gsettings set`) triggers the full
re-theme. Each is caught by its own source — `gsettings monitor` for the key,
and, for the palette, the **startup status read** rather than a change handler:
rewriting `Scheme.qml` reloads the config, so the singleton that would have seen
`Colours.light` change no longer exists by the time it does.

**Answering matugen's source-colour question up front is not optional.** When
an image yields several candidate source colours, matugen asks which to use, and
*aborts* (`IO error: not a terminal`) rather than guessing when it can't find a
terminal to ask in — which is every invocation that isn't a human at a shell,
the bar button included. The script passes `--source-color-index 0`, the
candidate that reproduces the palette this setup already had; override with
`MATUGEN_SOURCE_INDEX`. Compare candidates with
`matugen image <wall> -m dark --source-color-index <n> --dry-run -j hex`.

The flag has moved between versions: matugen ≤3 spelled this
`--prefer <saturation|…>`, 4.0 dropped it for `--source-color-index`, and 4.2
accepts **both** (`matugen image --help` lists them side by side). So an upgrade
can break the toggle silently — the bar's click runs the script, the script's
matugen call exits non-zero, and nothing on screen moves. Check
`matugen image --help` after upgrading rather than assuming either spelling
survived.

For this wallpaper the two agree: `--source-color-index 0` reproduces what
`--prefer saturation` produced, so the switch moved no colours.

The bar entry (`modules/bar/components/ThemeToggle.qml`, entry name
`themeMode`) reads state from the portal key via the `Theme` service rather than
from our own palette, so a `gsettings` change made by hand shows up too. It
shows the mode *in effect*, not the one clicking moves to.

`Theme` sets `light` optimistically on click rather than waiting for the script,
which otherwise makes the one control that should feel immediate the last thing
on screen to move. Two things fight that, both found by running it: rewriting
`Scheme.qml` reloads the whole config and recreates the singleton mid-switch
(hence seeding `light` from `Colours` in `Component.onCompleted`), and the
status `Process` also runs at construction, so its answer — taken before the
script reaches its gsettings writes — lands on top of the optimistic value
unless it is guarded by `busy`.

### Glass Mode

The bar button cycles dark → light → glass. **Glass is a flag over light mode,
not a third palette**: everything outside the shell only knows light and dark,
so `theme-mode status` still prints just those, and light ↔ glass needs no
matugen run. Outside the shell only kitty changes; ghostty, rofi and the rest
look the same as in light.

- `theme-mode glass on|off|status` owns the flag, stored in
  `${XDG_STATE_HOME:-~/.local/state}/theme-mode/glass`. `glass on` from dark
  switches to light first. `apply_mode dark` clears it, so leaving dark lands on
  plain light; setting *light* leaves it alone, or re-rendering the templates
  with `theme-mode "$(theme-mode status)"` would drop it.
- `Colours.glass` is that flag **and** `currentLight`. It is read with a
  blocking `FileView`, since every matugen run reloads the config and a late
  read would flash the frame opaque.
- The alphas are in `Appearance.transparency`. `base` (the frame) is 0.55,
  which only stays above 3:1 contrast over dark wallpapers because the bar's
  icons and clock switch to the palette's darkest roles in glass. A new one
  needs the same. A popout's
  root uses `tPalette.m3popout` (0.8), not
  `m3surfaceContainer`: that is 0.5 in glass, meant for containers on an already
  translucent surface, and unreadable directly over a window.
- **Glass is tinted from the wallpaper, not from the light surface**, which is
  all but white and turned to grey milk over a dark wallpaper. The frame and
  drawer use `Colours.sheet` (`m3primaryFixedDim` in glass, `m3surface`
  otherwise); containers and popouts lean towards `m3primaryContainer` by
  `Appearance.transparency.tint`. The accent is darker than the surface was, so
  lowering `base` costs contrast faster than it used to.
- **The frame and the notification drawer's background are one flattened item**
  in `ShellWindow`. They overlap on purpose, so both paint opaque and the layer
  is faded as a whole; giving either its own alpha brings back a darker seam.
- **kitty is tinted by an overlay**, `kitty/themes/MatugenGlass.conf`, rendered
  by every matugen run but only loaded in glass. kitty's config has no
  conditionals, so `store_glass` writes `kitty.conf` next to the flag, either
  empty or an `include` of the overlay, and `kitty/kitty.conf` includes that
  after the theme. Its background is `primary_container`, lighter than the
  frame's accent: on that one coloured text falls to about 3:1, and nvim and
  tmux draw catppuccin latte straight onto it. `background_opacity` can't move
  with the mode, since kitty ignores it on a reload unless
  `dynamic_background_opacity` was on when it started.
- The blur is Hyprland's, from the `blur-quickshell-shell` layer rule in
  `hypr/modules/workspaces.lua`. The shell's layer spans the screen, so
  `ignore_alpha` is what keeps the blur off the desktop in the middle; it has to
  stay below `base`.

### Tmux Plugins

TPM and Catppuccin are git submodules under `tmux/plugins/`. To install plugins: `<prefix>I` inside tmux.

### Tmux Theming

tmux follows the desktop's light/dark mode with a catppuccin flavour — latte in
light, mocha in dark — the same arrangement as nvim, and for the same reason
(see the accent rule under Color Theming).

`tmux/colors.conf` is matugen output that carries one line, `@theme_mode`.
`.tmux.conf` maps it to `@catppuccin_flavor` with `if-shell -F`, which tests a
tmux format instead of spawning a shell. The mapping lives in tmux rather than
in the template because matugen's engine has no conditionals — `{% if %}`
renders verbatim, only `{{mode}}` expands.

Order matters, and each way of getting it wrong half-works:

- **Source the mode, then map it, then run `catppuccin.tmux`.** The plugin
  reads `@catppuccin_flavor` at load; anything after the run line is a mode
  behind. The `set -g @catppuccin_flavor "mocha"` above the source is the
  fallback for a fresh clone with no `colors.conf` yet.
- **A reload has to clear `@catppuccin_*` and `@thm_*` first.** catppuccin sets
  both with `set -ogq` (only if unset) and bakes module colours at load with
  `-ogqF`, so on a re-source the previous flavour's values survive and win —
  the flavour option would flip while every colour stayed put. `.tmux.conf`
  unsets them via `run-shell` before re-setting its own, which is what makes
  both `prefix r` and the matugen `post_hook` re-theme a live server.

tmux has no reload signal, so the `post_hook` in `matugen/config.toml`
re-sources `.tmux.conf` on the default socket, guarded by `tmux info` since
there may be no server running.

The status line is deliberately transparent (`bg=default`) so the
matugen-themed terminal shows through.

### Tmux Config Tests

`tmux/tests/run_tests.sh` — tmux is installed locally, so this starts a real
server on a private socket (`-L matugen-tmux-tests-$$`) with the repo's config
and asserts on the options it ends up with, then kills it. The rest is
source-level.

- Run: `tmux/tests/run_tests.sh` (needs `tmux`; skips the live section cleanly
  without it).
- Covers: the template carrying the mode and *only* the mode (no `@thm_*` of
  its own, which would fight the flavour); `[templates.tmux]` existing in
  `matugen/config.toml` with a reload `post_hook`; the source → map → run
  ordering; both flavour arms being present, since a run only exercises the
  current mode; the live server's flavour matching the generated mode and its
  palette matching that flavour's own theme file; and — the one that caught a
  real half-fix — planted stale values being cleared by a re-source.
- Run it in both modes when changing this wiring. The live section can only
  test the mode the desktop is in.

### Hyprland Lua Config + Tests

`hypr/hyprland.lua` is a sequence of `require("modules.xxx")` calls. The hyprlang `.conf` originals are gone (migration complete); `hypr/modules/*.lua` is now the source of truth.

`hypr/tests/` is a TDD harness for this config, since there's no local Hyprland/Wayland to run it against:
- `hypr/tests/support/mock_hl.lua` — fake `hl` global that records every call a module makes.
- `hypr/tests/test_<module>.lua` — one per module, asserts the exact calls it should make.
- Run: `luajit hypr/tests/run_tests.lua` (requires `luajit`, e.g. `brew install luajit`).

When editing a `hypr/modules/*.lua` file: update its `test_*.lua` first (red), then the module (green). A passing suite doesn't replace a real `hyprctl reload` check on the actual machine — it only guarantees the Lua is structurally correct.

**Gotchas found via live `hyprctl reload` (mock can't catch these):**
- `hl.bind` key combos: every modifier needs its own `+` — `"Ctrl SHIFT + 4"` fails (`Unknown keysym: "Ctrl SHIFT", did you forget a +?"`). Modifier names are also case-sensitive uppercase — `"Ctrl + SHIFT + 4"` still fails (`Unknown keysym: "Ctrl"`); it must be `"CTRL + SHIFT + 4"`.
- `hl.curve` bezier control point values cap at 2.00 — going over errors at load (`point ...: value X is more than the maximum of 2.00`) rather than clamping silently.

## Key Files

- `hypr/hyprland.lua` — Main Hyprland entry point (requires all `modules/*.lua`)
- `hypr/modules/binds.lua` — All Hyprland keybindings
- `hypr/modules/autostart.lua` — Programs launched on login
- `nvim/init.lua` — Neovim entry point (auto-format on save enabled)
- `nvim/lua/user/keymaps.lua` — Neovim keybindings
- `nvim/lua/user/theme.lua` — Owns the colourscheme; picks the catppuccin flavour from the desktop mode and watches for changes
- `scripts/theme-mode` — The light/dark switch everything else hangs off
- `tmux/.tmux.conf` — tmux config; the theming here is load-order sensitive (see Tmux Theming)
- `quickshell/shell.qml` — Quickshell entry point
- `quickshell/config/Appearance.qml` — M3 design tokens for the Quickshell shell
- `quickshell/config/Config.qml` — Quickshell shell settings
- `matugen/config.toml` — Template mapping for color generation
- `arch_linux/pkglist.txt` — Pacman package list for system reproducibility
- `scripts/hooks/pre-commit` — Formats/lints staged files; see Git Hooks
- `scripts/hooks/pre-push` — Runs test suites affected by what's being pushed; see Git Hooks

