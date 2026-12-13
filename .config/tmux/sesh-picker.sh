#!/bin/sh

resolve_path() {
  case $1 in
    /*) printf '%s\n' "$1" ;;
    '~') printf '%s\n' "$HOME" ;;
    '~/'*) printf '%s\n' "$HOME/${1#\~/}" ;;
    *) printf '%s\n' "$HOME/$1" ;;
  esac
}

path_rows() {
  case $1 in
    '~') printf '~/\t~/\n'; return ;;
    */*) prefix=${1%/*}/; leaf=${1##*/} ;;
    *) prefix=; leaf=$1 ;;
  esac
  parent=$(resolve_path "$prefix")
  for entry in "${parent%/}/$leaf"*/; do
    [ -d "$entry" ] || continue
    name=${entry%/}
    name=${name##*/}
    case $name in .|..) continue ;; esac
    printf '%s%s/\t%s/\n' "$prefix" "$name" "$name"
  done
}

agent_rows() {
  # Use a non-whitespace separator so read preserves empty status fields.
  sep=$(printf '\037')
  detector=${0%/*}/agent-tab.sh
  tmux list-panes -a -F "#{pane_dead}${sep}#{session_id}:#{window_id}.#{pane_id}${sep}#{pane_program_name}${sep}#{pane_program_state}${sep}#{pane_pid}${sep}#{pane_current_command}${sep}#{session_name}:#{window_index}.#{pane_index} #{window_name}" |
    while IFS="$sep" read -r dead target app state pid command location; do
      [ "$dead" = 0 ] || continue
      if [ -z "$app" ]; then
        app=$(sh "$detector" --name "$pid" "$command")
        [ -n "$app" ] || continue
        state=unknown
      fi
      printf 'agent\t%s\t%s / %s · %s\n' "$target" "$location" "$app" "${state:-unknown}"
    done
}

case ${1:-} in
  path-rows) path_rows "$2"; exit 0 ;;
  agents) agent_rows; exit $? ;;
esac

# Keep the row type and raw target separate from the displayed label.
SESH_FZF_FORMAT=$(printf '{source}\t{session}\t{name}')
SESH_FZF_PATH_FORMAT=$(printf 'path\t{}\t{}')
SESH_TMUX_PICKER_SCRIPT=$0
export SESH_FZF_FORMAT SESH_FZF_PATH_FORMAT SESH_TMUX_PICKER_SCRIPT

shortcut_badges() {
  size=$(stty size 2>/dev/null </dev/tty) || size=
  gap=' '
  # On narrow popups, use the icon itself to separate the key and label.
  [ "${size##* }" -ge 78 ] 2>/dev/null || gap=
  # Key, icon, label, and OneDark accent background for each badge.
  set -- '^A' '󰀻' all     '97;175;239' \
         '^T' '' tmux    '86;182;194' \
         '^G' '' configs '198;120;221' \
         '^D' '󰆴' kill    '224;108;117' \
         '^F' '' find    '231;198;135' \
         '^O' '' other   '222;140;146' \
         '^E' '󰚩' agents  '209;154;102'
  while [ "$#" -gt 0 ]; do
    printf '\033[38;2;30;34;42;48;2;%sm%s%s%s%s%s\033[0m ' \
      "$4" "$1" "$gap" "$2" "$gap" "$3"
    shift 4
  done
}

pick_session() {
  sesh list --icons --format "$SESH_FZF_FORMAT" | fzf --layout=reverse --no-border \
    --no-sort --ansi --prompt '⚡  ' \
    --delimiter '\t' --with-nth 3.. --accept-nth 1,2 \
    --header "$(shortcut_badges)" \
    --bind 'tab:down,btab:up' \
    --bind 'ctrl-o:become(printf "prompt-path\t\n")' \
    --bind 'ctrl-a:change-prompt(⚡  )+reload(sesh list --icons --format "$SESH_FZF_FORMAT")' \
    --bind 'ctrl-t:change-prompt(🪟  )+reload(sesh list -t --icons --format "$SESH_FZF_FORMAT")' \
    --bind 'ctrl-g:change-prompt(⚙️  )+reload(sesh list -c --icons --format "$SESH_FZF_FORMAT")' \
    --bind 'ctrl-f:change-prompt(🔎  )+reload(fd -H -d 2 -t d -E .Trash --format "$SESH_FZF_PATH_FORMAT" . "$HOME")' \
    --bind 'ctrl-e:change-prompt(🤖  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" agents)' \
    --bind 'ctrl-d:execute-silent(if [ {1} = tmux ] || [ {1} = running ]; then tmux kill-session -t ={2}; fi)+change-prompt(⚡  )+reload(sesh list --icons --format "$SESH_FZF_FORMAT")' \
    --preview-window 'right,55%,<97(down,40%)' \
    --preview 'if [ {1} = agent ]; then printf "%s\n\nEnter focuses this pane.\n" {3..}; else sesh preview -- {2}; fi'
}

browse_paths() {
  # Tab completes the highlighted directory; Enter uses the text as typed.
  path_rows "$1" | fzf --disabled --no-sort --layout=reverse --info=hidden \
    --preview-window=hidden --delimiter '\t' --with-nth 2.. \
    --query="$1" --prompt 'Path › ' --header-first --header "$2" \
    --bind 'change:reload(sh "$SESH_TMUX_PICKER_SCRIPT" path-rows {q})' \
    --bind 'tab:transform-query(printf "%s" {s1})' \
    --bind 'enter:become(printf "%s\n" {q})'
}

confirm_path() {
  printf 'Cancel\nCreate directory and open session\n' |
    fzf --no-input --no-sort --layout=reverse --info=hidden --preview-window=hidden \
      --header "Create this directory?
$1" --bind 'tab:down,btab:up'
}

open_path() {
  query=
  help='Paths start in ~   ↑↓ Select   Tab Complete   Enter Use path   Esc Back'
  header=$help
  while :; do
    query=$(browse_paths "$query" "$header") || case $? in
      130) return 2 ;; # Esc returns to the session picker.
      *) return 1 ;;
    esac
    header=$help
    [ -n "$query" ] || continue
    path=$(resolve_path "$query")
    if [ -d "$path" ]; then
      sesh connect -- "$path" || return 1
      return 0
    fi
    if [ -e "${path%/}" ] || [ -L "${path%/}" ]; then
      header="$help
Not a directory: $path"
      continue
    fi
    choice=$(confirm_path "$path") || case $? in
      130) continue ;;
      *) return 1 ;;
    esac
    if [ "$choice" = 'Create directory and open session' ]; then
      sesh mkdir -- "$path" || return 1
      return 0
    fi
  done
}

tab=$(printf '\t')
while :; do
  selection=$(pick_session) || case $? in
    1|130) exit 0 ;; # No match or cancelled.
    *) break ;;
  esac
  [ -n "$selection" ] || exit 0
  source=${selection%%"$tab"*}
  target=${selection#*"$tab"}
  case $source in
    agent) tmux switch-client -t "$target" && exit 0; break ;;
    prompt-path) ;;
    *) sesh connect -- "$target" && exit 0; break ;;
  esac
  open_path
  case $? in
    0) exit 0 ;;
    2) continue ;;
    *) break ;;
  esac
done

# Leave connection errors visible before tmux closes the popup.
printf '\nPress Enter to close the picker. ' >&2
IFS= read -r _ || :
