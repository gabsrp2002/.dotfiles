# .dotfiles

My dotfiles managed with `stow`

## Packages

| Package      | Platform       | Description                                 |
| ------------ | -------------- | ------------------------------------------- |
| `rift`       | macOS          | Rift window manager configuration         |
| `git`        | Cross-platform | Git configuration and aliases               |
| `hypr`       | Linux          | Hyprland (Wayland compositor) configuration |
| `kitty`      | Cross-platform | Kitty terminal emulator configuration       |
| `latex`      | Cross-platform | LaTeX configuration for writing documents   |
| `nvim`       | Cross-platform | Neovim text editor configuration            |
| `rofi`       | Cross-platform | Rofi application launcher configuration     |
| `sketchybar` | macOS          | Sketchybar (macOS status bar) configuration |
| `tmux`       | Cross-platform | Tmux terminal multiplexer configuration     |
| `utils`      | macOS          | macOS utility scripts                       |
| `utils-arch` | Linux          | Arch Linux-specific utility scripts         |
| `waybar`     | Linux          | Waybar (Wayland status bar) configuration   |
| `wlogout`    | Linux          | Wlogout (Wayland logout menu) configuration |
| `zsh`        | Cross-platform | Zsh shell configuration                     |

## Installation

1. Install `git` with your package manager (if not already installed).

Using homebrew (macOS):

```sh
brew install git
```

Using pacman (Arch Linux):

```sh
sudo pacman -S git
```

2. Clone the repository in your home directory:

```sh
git clone https://github.com/gabsrp2002/.dotfiles.git
```

3. Install `stow` with your package manager.

Using homebrew (macOS):

```sh
brew install stow
```

Using pacman (Arch Linux):

```sh
sudo pacman -S stow
```

4. Go to the repository directory:

```sh
cd .dotfiles
```

5. Install the dotfiles:

### macOS

Install core macOS packages:

```sh
stow git kitty rift sketchybar tmux utils zsh
```

Optional packages (`nvim`, `latex`, `rofi`):

```sh
stow nvim latex
```

### Arch Linux

Install all Arch Linux packages:

```sh
stow git hypr kitty latex nvim rofi tmux utils-arch waybar wlogout zsh
```

If you want to install a specific package, for example `zsh`:

```sh
stow zsh
```

## Themes (macOS)

All color palettes are defined once in `utils/.local/share/themes/palettes/*.json` (currently `catppuccin.json` and `frost.json`).

### Switching themes

- Use the **Apple menu** dropdown on the left side of Sketchybar, or run:

```sh
switch_theme <name>
```

### What gets updated

- **macOS**: Enforces Dark Mode and updates the desktop wallpaper if a matching file exists.
- **Sketchybar**: Generates `~/.config/theme/sketchybar.sh` and reloads the bar.
- **Kitty**: Generates `~/.config/kitty/current-theme.conf` (gitignored) and live-reloads open windows via `SIGUSR1`.
- **Tmux**: Generates `~/.config/theme/tmux.conf` and reloads `tmux.conf` if running.
- **Neovim / Neovide**: Reads `~/.config/theme/current` and loads the matching palette JSON directly on startup.
- **Antigravity**: Writes `~/.gemini/config/plugins/dotfiles-theme/themes/dotfiles-sync.json` so the **Dotfiles Sync** preset updates automatically.

Google Chrome is intentionally left on system appearance (macOS Dark Mode).

### Optional wallpapers

Place wallpapers at:

```text
~/Pictures/Wallpapers/<theme>.jpg   # .jpeg, .heic, and .png are also supported
```

If a wallpaper file is missing (for example on another computer), `switch_theme` leaves the current desktop wallpaper unchanged and still updates all app colors.

### New machine setup

You do not need to run `switch_theme` manually after stowing:

- On first launch, Sketchybar automatically runs `switch_theme catppuccin --generate-only` if `~/.config/theme/sketchybar.sh` does not exist yet.
- Kitty, Tmux, and Neovim fall back cleanly to Catppuccin Mocha defaults if no theme override has been generated yet.
- When `~/.gemini/config/plugins` exists, `switch_theme` automatically creates `~/.gemini/config/plugins/dotfiles-theme/plugin.json` and `themes/dotfiles-sync.json`. Select **Dotfiles Sync** once in Antigravity under **Settings > Appearance > Preset**.

### Adding a new palette

Drop a new `<name>.json` file into `utils/.local/share/themes/palettes/` matching the structure of `catppuccin.json` or `frost.json`. It will appear automatically in the Sketchybar Apple dropdown and be accepted by `switch_theme <name>`.
