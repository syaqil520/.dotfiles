# Shared interactive aliases.
alias cls='clear'
alias v='nvim'
alias lgit='lazygit'
alias ldocker='lazydocker'
alias lsql='lazysql'
alias mkdir='mkdir -p'

if (( $+commands[eza] )); then
  alias l='eza -lh --icons=auto'
  alias ls='eza -1 --icons=auto'
  alias la='eza -1a --icons=auto'
  alias ll='eza -lha --icons=auto --sort=name --group-directories-first'
  alias ld='eza -lhD --icons=auto'
  alias lt='eza --icons=auto --tree'
fi

alias ..='cd ..'
alias ...='cd ../..'
alias .3='cd ../../..'
alias .4='cd ../../../..'
alias .5='cd ../../../../..'
