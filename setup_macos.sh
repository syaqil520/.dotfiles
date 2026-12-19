#!/bin/bash
set -euo pipefail

repo_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
brewfile="$repo_dir/Brewfile"

usage() {
  printf 'Usage: %s [--dry-run]\n' "${0##*/}"
  printf 'Install the macOS toolset and link dotfiles into your home directory.\n'
  printf '  --dry-run  Print the Brewfile and preview links if Stow is available.\n'
}

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

log() {
  printf '\n==> %s\n' "$*"
}

stow_dotfiles() {
  stow --dir="$repo_dir" --target="$HOME" --no-folding "$@" --stow .
}

link_pi_file() {
  local source="$1" target="$2"
  mkdir -p "${target%/*}"
  if [[ -L "$target" && "$(readlink "$target")" == "$source" ]]; then
    return
  fi
  if [[ -e "$target" || -L "$target" ]]; then
    printf 'Leaving existing Pi file untouched: %s\n' "$target"
    return
  fi
  ln -s "$source" "$target"
  printf 'Linked Pi config: %s\n' "$target"
}

link_pi_config() {
  link_pi_file "$repo_dir/.config/pi/extensions/arnative-footer.ts" "$HOME/.pi/agent/extensions/arnative-footer.ts"
  link_pi_file "$repo_dir/.config/pi/agent/settings.json" "$HOME/.pi/agent/settings.json"
  link_pi_file "$repo_dir/.config/pi/agent/keybindings.json" "$HOME/.pi/agent/keybindings.json"
  # Keep package-managed settings local: the extension may add account-specific values.
  if [[ ! -e "$HOME/.pi/agent/pi-usage.json" ]]; then
    cp "$repo_dir/.config/pi/agent/pi-usage.defaults.json" "$HOME/.pi/agent/pi-usage.json"
  fi
}

seed_zennotes_config() {
  local target="$HOME/.config/zennotes/config.toml"
  if [[ -e "$target" || -L "$target" ]]; then
    return
  fi
  mkdir -p "${target%/*}"
  cp -n "$repo_dir/.config/zennotes/config.defaults.toml" "$target"
}

check_links() {
  stow_dotfiles --simulate --verbose || fail \
    'Stow could not link the dotfiles. Review its output, back up any conflicting files, and rerun.'
}

# Make standalone tools and both standard Homebrew locations discoverable.
export PATH="$HOME/.local/bin:$PATH"
for brew_path in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if ! command -v brew >/dev/null && [[ -x "$brew_path" ]]; then
    export PATH="${brew_path%/*}:$PATH"
  fi
done

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  --dry-run)
    [[ $# -eq 1 ]] || fail 'Use --help for usage.'
    log 'Homebrew packages'
    cat "$brewfile"
    log 'Other steps: seed missing ZenNotes config, install mise runtimes and TPM'
    if command -v stow >/dev/null; then
      log "Preview links into $HOME"
      check_links
    else
      printf 'Stow is not installed; link preview skipped.\n'
    fi
    exit 0
    ;;
  '') [[ $# -eq 0 ]] || fail 'Use --help for usage.' ;;
  *) fail "Unknown option: $1 (see --help)" ;;
esac

[[ "$(uname -s)" == Darwin ]] || fail 'This script only supports macOS.'
[[ $EUID -ne 0 ]] || fail 'Run as your regular user, not with sudo.'
if ! xcode-select -p >/dev/null 2>&1; then
  fail 'Run xcode-select --install, finish the Apple installer, then rerun this script.'
fi

if ! command -v brew >/dev/null; then
  log 'Install Homebrew'
  brew_installer="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  /bin/bash -c "$brew_installer"
  if [[ "$(uname -m)" == arm64 ]]; then
    export PATH="/opt/homebrew/bin:$PATH"
  else
    export PATH="/usr/local/bin:$PATH"
  fi
fi
brew_env="$(brew shellenv)"
eval "$brew_env"

# Detect dotfile conflicts before installing the rest of the package list.
if ! command -v stow >/dev/null; then
  brew install stow
fi
log "Check dotfile links into $HOME"
check_links

# Don't replace standalone versions or apps already present on this Mac.
export HOMEBREW_BUNDLE_BREW_SKIP="${HOMEBREW_BUNDLE_BREW_SKIP:-}"
export HOMEBREW_BUNDLE_CASK_SKIP="${HOMEBREW_BUNDLE_CASK_SKIP:-}"
if command -v mise >/dev/null; then HOMEBREW_BUNDLE_BREW_SKIP+=' mise'; fi
if command -v opencode >/dev/null || [[ -x "$HOME/.opencode/bin/opencode" ]]; then
  HOMEBREW_BUNDLE_BREW_SKIP+=' opencode'
fi
if command -v claude >/dev/null; then HOMEBREW_BUNDLE_CASK_SKIP+=' claude-code'; fi
if [[ -d /Applications/Docker.app ]]; then HOMEBREW_BUNDLE_CASK_SKIP+=' docker-desktop'; fi
if [[ -d '/Applications/IntelliJ IDEA CE.app' || -d '/Applications/IntelliJ IDEA.app' ]]; then
  HOMEBREW_BUNDLE_CASK_SKIP+=' intellij-idea'
fi

log 'Install Homebrew packages'
brew bundle install --file="$brewfile" --no-upgrade

log 'Link dotfiles'
stow_dotfiles
link_pi_config
seed_zennotes_config

log 'Install runtimes and tools from .config/mise/config.toml'
MISE_GLOBAL_CONFIG_FILE="$repo_dir/.config/mise/config.toml" mise --cd "$HOME" install

log 'Install tmux Plugin Manager'
tpm_dir="$HOME/.tmux/plugins/tpm"
if [[ ! -f "$tpm_dir/tpm" ]]; then
  git clone https://github.com/tmux-plugins/tpm.git "$tpm_dir"
fi


log 'Setup complete. See README.md for first-launch steps and permissions.'
