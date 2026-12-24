# macOS dotfiles

## Install

Clone this repo to `~/dotfiles` (some Sesh entries use that path), then run:

```sh
./setup_macos.sh --dry-run  # Optional: list packages and preview Stow links
./setup_macos.sh
```

If prompted, run `xcode-select --install` and finish the Apple installer before rerunning setup. Run setup as your regular user, not with `sudo`.

The script installs Homebrew if needed, installs packages from [`Brewfile`](Brewfile), links dotfiles with GNU Stow, installs the tools in [`.config/mise/config.toml`](.config/mise/config.toml), and installs tmux Plugin Manager (TPM). If Stow reports a conflict, back up and move the conflicting file before retrying. Keep this checkout in place: installed symlinks point to it.

## Tools and setup

| Tool | Setup needed |
| --- | --- |
| **Zsh, Zinit, Powerlevel10k** | Open a new Zsh shell to install plugins. Run `p10k configure` if you want to customize the prompt. Put machine-specific overrides in `${XDG_CONFIG_HOME:-$HOME/.config}/zsh/local.zsh`; it is not tracked or linked by Stow. |
| **tmux, TPM, Sesh, LazyGit** | In tmux, press `Ctrl+x`, then `Shift+i` to install plugins. Review [Sesh paths](.config/sesh/sesh.toml) for directories specific to your machine. |
| **Neovim, Mason** | Install Neovim separately (`brew install neovim`), open it to install plugins, then run `:MasonToolsInstall`. |
| **mise, rbenv** | Setup installs the shared mise tools. Install any project-specific Ruby version with `rbenv install <version>`. |
| **GitHub CLI, gh-dash** | Run `gh auth login`. If you use gh-dash, also run `gh extension install dlvhdr/gh-dash`. |
| **Pi, Claude Code, OpenCode** | Install Pi separately if needed, and sign in to the agents you use. Setup links Pi defaults without overwriting existing config files. |
| **Ghostty, Kitty, Rex** | Ghostty and Kitty are in the Brewfile. Install [Rex](https://www.superlogical.com/rex/download) separately if you use it. |
| **AeroSpace, OmniWM, Karabiner-Elements, Docker Desktop** | Install OmniWM separately if you use it. Open the apps you use and grant any macOS permissions they request. |
| **Xcode, Android Studio** | Install Xcode and the Apple SDKs you need for iOS. Use Android Studio’s SDK Manager to install the Android SDK. |
| **ZenNotes, Firefox** | Setup seeds ZenNotes preferences if no config exists. To use the Firefox defaults, copy [`browser/user.js`](browser/user.js) into your Firefox profile. |
