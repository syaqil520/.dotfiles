# macOS dotfiles

From this checkout (preferably `~/dotfiles`, which some Sesh shortcuts reference), run:

```sh
./setup_macos.sh --dry-run  # Optional: show packages and preview links if Stow is installed
./setup_macos.sh
```

If Apple Command Line Tools are missing, run `xcode-select --install`, finish the installer, and rerun setup. Run setup as your normal user; Homebrew or app installers may ask for your password.

The script installs Homebrew if needed, installs the CLI tools, desktop apps and Nerd Font in [`Brewfile`](Brewfile), and uses GNU Stow to link the dotfiles into `$HOME`. It also installs the runtimes in [`.config/mise/config.toml`](.config/mise/config.toml) and tmux Plugin Manager. It can be rerun without requesting upgrades to installed Homebrew packages. For apps you manage yourself, you can skip their casks (for example, `HOMEBREW_BUNDLE_CASK_SKIP=kitty ./setup_macos.sh`).

Stow stops when it encounters an existing file it can't link, such as a local `~/.zshrc`. Back up the conflicting files shown in its output and rerun. Fresh links exclude machine-local files such as GitHub CLI's `hosts.yml` and Karabiner's automatic backups. Keep this checkout in place: the links point into it.

## After setup

- **ZenNotes:** Setup copies [custom preferences](.config/zennotes/config.defaults.toml) to `~/.config/zennotes/config.toml` only if no config exists. ZenNotes manages the live file; Stow still links the custom `nvchad-onedark` theme. If you still use the old config symlink, save its contents and replace the link with a regular file. If the link is already broken after pulling, recover the old file from Git or remove the broken link and rerun setup to use the seed.

- Open a new Zsh terminal for Zinit to download shell plugins. Run `p10k configure` if you want a local Powerlevel10k prompt config. Shared aliases and functions live in [`.config/zsh/`](.config/zsh/). For machine-specific overrides, create `~/.config/zsh/local.zsh` (or `$XDG_CONFIG_HOME/zsh/local.zsh` when set). It loads last and is excluded from Git and Stow.
- Open tmux and press `Ctrl-x`, then `Shift-i` to install its plugins. Open Neovim to install its plugins, then run `:MasonToolsInstall` for language servers and other editor tools.
- Run `gh auth login`, then `gh extension install dlvhdr/gh-dash` if you use `gh dash`. Sign in to Claude Code or OpenCode if you use them.
- Open AeroSpace, Karabiner-Elements, and Docker Desktop and approve any macOS permissions they need.
- Install [Rex](https://www.superlogical.com/rex/download) separately if you use it.
- **Pi:** Setup links the footer extension, a sanitized `settings.json`, and `keybindings.json` from `.config/pi/` into `~/.pi/agent/`. The settings carry the default Codex subscription model, enabled models, and package list (including `@narumitw/pi-usage` for plan limits); credentials, device IDs, sessions, and other private or machine-local state are not included. Run `/usage` in Pi for details; the custom footer keeps model, token counts, estimated cost, context usage, and path on the first line; Codex 5h/weekly usage appears as compact bars with reset countdowns on the second line, with MCP status at the right. Setup copies `.config/pi/agent/pi-usage.defaults.json` to Pi's local `pi-usage.json` only if it does not exist (rather than linking it, because the package may save account-specific settings there). Existing Pi files are left untouched, so back them up/remove them before setup if you want the dotfiles versions installed. Pi shortcuts: `Tab` cycles models, `Alt+/` completes paths/commands, `Alt+M` opens the model picker, `Shift+Tab` still cycles thinking, and `Shift+Enter` inserts a new line. After changing the footer, usage display, or keybindings, run `/reload` in Pi.
- Set up what you need for development: Xcode and its SDKs for iOS, the Android SDK from Android Studio, and your project’s Ruby version via `rbenv`. The Firefox `browser/user.js` is not linked automatically; copy it into the Firefox profile where you want to apply it.

## Coding agents in tmux

- **Live agent picker (`Ctrl+x a`, or `Cmd+Shift+A` in Ghostty):** Find Pi, Claude Code, Codex, OpenCode, and Cursor CLI across tmux sessions, with blocked agents first. Each row shows the agent, state, pane location, and any reported request or activity. The preview adds the working directory, Git branch, and recent terminal output. `Enter` jumps to that exact pane; `Esc` closes the popup. It only opens when you ask for it.
- **Filter or refresh:** `Ctrl+a` all, `Ctrl+b` blocked, `Ctrl+w` working, `Ctrl+d` done, `Ctrl+l` idle, `Ctrl+e` errors, `Ctrl+u` unknown, `Ctrl+r` refresh. Type to search within the current filter. Status details come from tmux's OSC 7501 support and the CLI's reports. Without a report, detected agents show as unknown, except for recognized Claude permission prompts.
- **Reply without jumping (`Ctrl+o`):** Review the blocked prompt. Recognized Claude permission menus offer **Allow once**, **Deny**, and **Cancel prompt**, never persistent grants. For other agents reporting a blocked state, send a navigation key to move the selection; the review stays open and shows the updated prompt. Choose **Send Enter** to submit or **Send Escape** to send Esc to the agent. **Back** sends nothing. For free-text answers or prompts the picker can't identify, jump to the pane.
- **Quick agent view in Sesh:** `Ctrl+x K`, then `Ctrl+e`, still lists agent panes without opening the dedicated picker.
- **Resume after a reboot:** After reattaching to tmux, open the Sesh picker from a pane in the project directory and press `Ctrl+r`. Select Pi, Claude Code, OpenCode, Codex, or Cursor (`agent`), then choose the saved conversation. Resume opens a new tmux window and uses the CLI's own stored history; it does not restart agents automatically or replace restored panes. Only installed CLIs on the tmux server's `PATH` are listed. OpenCode's history picker requires `jq` (included in the Brewfile).
