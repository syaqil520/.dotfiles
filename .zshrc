# Enable Powerlevel10k instant prompt. Should stay close to the top of ~/.zshrc.
# Initialization code that may require console input (password prompts, [y/n]
# confirmations, etc.) must go above this block; everything else may go below.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8

# Keep the first occurrence of each entry when starting nested shells.
typeset -U path PATH

if [[ -x /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi

# Standalone tool installs (Homebrew tools are already on PATH).
export PATH="$HOME/.local/bin:$PATH"
[[ ! -d "$HOME/.opencode/bin" ]] || export PATH="$HOME/.opencode/bin:$PATH"

# Set up Zinit, but keep the shell usable if the install fails.
ZINIT_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/zinit/zinit.git"
if [[ ! -r "$ZINIT_HOME/zinit.zsh" ]] && (( $+commands[git] )); then
  mkdir -p -- "${ZINIT_HOME:h}" && git clone https://github.com/zdharma-continuum/zinit.git "$ZINIT_HOME"
fi

if [[ -r "$ZINIT_HOME/zinit.zsh" ]] && source "$ZINIT_HOME/zinit.zsh"; then
  zinit ice depth=1
  zinit light romkatv/powerlevel10k
  zinit snippet OMZP::git
  unalias gst gco 2>/dev/null
  zinit snippet OMZP::sudo
  zinit cdclear -q # Prefer the native Git completion over the snippet's.
fi

# Load completions before adding completion widgets.
autoload -Uz compinit && compinit
(( $+functions[zinit] )) && zinit cdreplay -q

# Use Emacs-style line editing.
bindkey -e

# History
HISTSIZE=5000
HISTFILE=~/.zsh_history
SAVEHIST=$HISTSIZE
HISTDUP=erase
setopt appendhistory
setopt sharehistory
setopt hist_ignore_space
setopt hist_ignore_all_dups
setopt hist_save_no_dups
setopt hist_ignore_dups
setopt hist_find_no_dups

# FZF Completion styling
zstyle ':completion:*' matcher-list 'm:{a-z}={A-Za-z}'
zstyle ':completion:*' list-colors "${(s.:.)LS_COLORS}"
zstyle ':completion:*' menu no
zstyle ':fzf-tab:complete:(cd|__zoxide_z):*' fzf-preview 'if (( $+commands[eza] )); then eza --color=always -- "$realpath"; else command ls -l -- "$realpath"; fi'
zstyle ':completion:*:git-checkout:*' sort false
zstyle ':fzf-tab:*' use-fzf-default-opts yes
export FZF_DEFAULT_OPTS=" \
  --color=bg+:#353b45,bg:#1e222a,spinner:#DE8C92,hl:#e06c75 \
  --color=fg:#abb2bf,header:#e06c75,info:#c678dd,pointer:#DE8C92 \
  --color=marker:#61afef,fg+:#abb2bf,prompt:#c678dd,hl+:#e06c75 \
  --color=selected-bg:#42464e \
  --color=border:#353b45,label:#abb2bf \
  --border"

# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# Shell integrations are optional on fresh installs.
if (( $+commands[zoxide] )); then
  eval "$(zoxide init --cmd cd zsh)"
fi
if (( $+commands[fzf] )); then
  eval "$(fzf --zsh)"
fi
if (( $+commands[rbenv] )); then
  eval "$(rbenv init - --no-rehash zsh)"
fi
if (( $+commands[mise] )); then
  eval "$(mise activate zsh)"
fi

if (( $+functions[zinit] )); then
  # Load after fzf so Tab uses fzf-tab without losing fzf's Ctrl+R/Ctrl+T.
  if (( $+commands[fzf] )); then
    zinit light Aloxaf/fzf-tab
  fi
  zinit light zsh-users/zsh-autosuggestions
  zinit light zsh-users/zsh-syntax-highlighting
fi

# Default editor and optional Android SDK.
export EDITOR=nvim
export VISUAL=nvim

if [[ -d "${ANDROID_HOME:-$HOME/Library/Android/sdk}" ]]; then
  export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
  [[ ! -d "$ANDROID_HOME/emulator" ]] || path+=("$ANDROID_HOME/emulator")
  [[ ! -d "$ANDROID_HOME/platform-tools" ]] || path+=("$ANDROID_HOME/platform-tools")
fi

# Shared shortcuts are linked here by Stow.
[[ ! -r "$HOME/.config/zsh/aliases.zsh" ]] || source "$HOME/.config/zsh/aliases.zsh"
[[ ! -r "$HOME/.config/zsh/functions.zsh" ]] || source "$HOME/.config/zsh/functions.zsh"

# Machine-local overrides run last and are not managed by Stow.
if [[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/local.zsh" ]]; then
  source "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/local.zsh"
fi
