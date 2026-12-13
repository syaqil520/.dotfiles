# macOS dotfiles

From this checkout (preferably `~/dotfiles`, which some Sesh shortcuts reference), run:

```sh
./setup_macos.sh --dry-run  # Optional: show packages and preview links if Stow is installed
./setup_macos.sh
```

If Apple Command Line Tools are missing, run `xcode-select --install`, finish the installer, and rerun setup. Run setup as your normal user; Homebrew or app installers may ask for your password.

The script installs Homebrew if needed, installs the CLI tools, desktop apps and Nerd Font in [`Brewfile`](Brewfile), and uses GNU Stow to link the dotfiles into `$HOME`. It also installs the runtimes in [`.config/mise/config.toml`](.config/mise/config.toml), tmux Plugin Manager, and the AeroSpace Swipe login agent. It can be rerun without requesting upgrades to installed Homebrew packages. For apps you manage yourself, you can skip their casks (for example, `HOMEBREW_BUNDLE_CASK_SKIP=kitty ./setup_macos.sh`).

Stow stops when it encounters an existing file it can't link, such as a local `~/.zshrc`. Back up the conflicting files shown in its output and rerun. Fresh links exclude machine-local files such as GitHub CLI's `hosts.yml` and Karabiner's automatic backups. Keep this checkout in place: the links point into it.

## After setup

- Open a new Zsh terminal for Zinit to download shell plugins. Run `p10k configure` if you want a local Powerlevel10k prompt config.
- Open tmux and press `Ctrl-x`, then `Shift-i` to install its plugins. Open Neovim to install its plugins, then run `:MasonToolsInstall` for language servers and other editor tools.
- Run `gh auth login`, then `gh extension install dlvhdr/gh-dash` if you use `gh dash`. Sign in to Claude Code or OpenCode if you use them.
- Open AeroSpace, Karabiner-Elements, and Docker Desktop and approve any macOS permissions they need. AeroSpace Swipe also needs Accessibility access.
- Install [Rex](https://www.superlogical.com/rex/download) separately if you use it.
- Set up what you need for development: Xcode and its SDKs for iOS, the Android SDK from Android Studio, and your project’s Ruby version via `rbenv`. The Firefox `browser/user.js` is not linked automatically; copy it into the Firefox profile where you want to apply it.
