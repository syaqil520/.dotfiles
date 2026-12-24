#!/bin/sh
# Remember the previous Rex session separately for each Rex client.
set -eu

client=${REX_LAST_CLIENT:-}
case $client in
  client:*) case ${client#client:} in *[!a-zA-Z0-9-]* | '') exit 1 ;; esac ;;
  *) exit 1 ;;
esac
state_dir=${XDG_STATE_HOME:-"$HOME/.local/state"}/rex
state_file=$state_dir/last-session-${client#client:}

case ${1:-} in
  read)
    [ -f "$state_file" ] && IFS= read -r session < "$state_file" && printf '%s\n' "$session"
    ;;
  record)
    session=${2:-}
    case $session in
      session:*) case ${session#session:} in *[!a-zA-Z0-9-]* | '') exit 1 ;; esac ;;
      *) exit 1 ;;
    esac
    umask 077
    mkdir -p "$state_dir"
    temp_file=$(mktemp "$state_file.XXXXXXXX")
    trap 'rm -f "$temp_file"' EXIT HUP INT TERM
    printf '%s\n' "$session" > "$temp_file"
    mv -f "$temp_file" "$state_file"
    trap - EXIT HUP INT TERM
    ;;
  *) exit 1 ;;
esac
