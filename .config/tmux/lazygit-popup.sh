#!/bin/sh
# A separate server keeps the popup out of the main tmux and Sesh session lists.
# Its only session exits when LazyGit does. Detaching leaves the process running.
server=${TMUX%*,*}
socket=lazygit-${server##*,}-${1#@}
config=${0%/*}/lazygit-popup.conf
unset TMUX TMUX_PANE
exec tmux -L "$socket" -f "$config" new-session -A -s lazygit -c "$PWD" lazygit
