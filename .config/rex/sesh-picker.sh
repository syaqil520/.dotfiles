#!/bin/sh

tab=$(printf '\t')

running_preview() {
  # In the current session, capture the pane behind the picker, not fzf itself.
  target=$1
  set -- --session="$target" --format=vt --trim
  if [ "$target" = "${SESH_REX_ORIGIN_SESSION:-}" ] && [ -n "${SESH_REX_ORIGIN_BLOCK:-}" ]; then
    set -- "$@" -b "$SESH_REX_ORIGIN_BLOCK"
  fi
  REX_BLOCK= rex --timeout 2s capture "$@" 2>/dev/null || sesh preview -- "$target"
}

resolve_path() {
  case $1 in
  /*) printf '%s\n' "$1" ;;
  '~') printf '%s\n' "$HOME" ;;
  '~/'*) printf '%s\n' "$HOME/${1#\~/}" ;;
  *)
    base=${2:-$HOME}
    printf '%s/%s\n' "${base%/}" "$1"
    ;;
  esac
}

path_rows() {
  case $1 in
  '~')
    printf '~/\t~/\n'
    return
    ;;
  */*)
    prefix=${1%/*}/
    leaf=${1##*/}
    ;;
  *)
    prefix=
    leaf=$1
    ;;
  esac
  parent=$(resolve_path "$prefix")
  [ -d "$parent" ] || return 0

  # Only scan the typed parent directory, and keep the user's path spelling.
  for entry in "${parent%/}/$leaf"*/; do
    [ -d "$entry" ] || continue
    name=${entry%/}
    name=${name##*/}
    case $name in . | ..) continue ;; esac
    printf '%s%s/\t%s/\n' "$prefix" "$name" "$name"
  done
}

case ${1:-} in
running-preview)
  running_preview "$2"
  exit $?
  ;;
session-rows)
  shift
  sesh list --no-cache --icons --format "$SESH_FZF_FORMAT" "$@"
  exit $?
  ;;
path-rows)
  path_rows "${2:-}"
  exit $?
  ;;
find-preview)
  sesh preview -- "$(resolve_path "$3" "$2")"
  exit $?
  ;;
esac

# Restore focus before Rex removes the popup and picks its own fallback pane.
restore_focus() {
  if [ -n "${SESH_REX_ORIGIN_BLOCK:-}" ]; then
    rex focus "$SESH_REX_ORIGIN_BLOCK" >/dev/null 2>&1 || :
  fi
}
trap restore_focus EXIT

connect_session() {
  sesh connect -- "$1" || return $?
  if [ "$1" != "${SESH_REX_ORIGIN_SESSION:-}" ] && [ -n "${SESH_REX_ORIGIN_SESSION_ID:-}" ]; then
    sh "$HOME/.config/rex/last-session.sh" record "$SESH_REX_ORIGIN_SESSION_ID"
  fi
}

browse_paths() {
  # Tab takes a directory from the list; Enter always takes the typed path.
  path_rows "$1" |
    fzf --disabled --no-sort --layout=reverse --info=hidden --preview-window=hidden \
      --delimiter '\t' --with-nth 2.. --query="$1" --prompt 'Path › ' \
      --header-first --header "$2" \
      --bind 'change:reload(sh "$REX_SESH_PICKER_SCRIPT" path-rows {q})' \
      --bind 'tab:transform-query(printf "%s" {s1})' \
      --bind 'enter:become(printf "%s\n" {q})'
}

confirm_path() {
  printf 'Cancel\nCreate directory and open session\n' |
    fzf --no-input --no-sort --layout=reverse --info=hidden --preview-window=hidden \
      --header "Create this directory?
$1" --bind 'tab:down,btab:up'
}

open_directory() {
  if [ -d "$1" ]; then
    connect_session "$1" || return 1
    return 0
  fi
  if [ -e "${1%/}" ] || [ -L "${1%/}" ]; then
    return 3
  fi
  choice=$(confirm_path "$1") || case $? in
    130) return 2 ;;
    *) return 1 ;;
  esac
  [ "$choice" = 'Create directory and open session' ] || return 2
  sesh mkdir -- "$1" || return 1
  if [ -n "${SESH_REX_ORIGIN_SESSION_ID:-}" ]; then
    sh "$HOME/.config/rex/last-session.sh" record "$SESH_REX_ORIGIN_SESSION_ID"
  fi
}

open_path() {
  query=
  path_help='Paths start in ~   ↑↓ Select   Tab Complete   Enter Use path   Esc Back'
  path_header=$path_help
  while :; do
    query=$(browse_paths "$query" "$path_header") || case $? in
    130) return 2 ;;
    *) return 1 ;;
    esac
    path_header=$path_help
    [ -n "$query" ] || continue
    path=$(resolve_path "$query")
    open_directory "$path" && return 0
    case $? in
      2) continue ;;
      3) path_header="$path_help
Not a directory: $path" ;;
      *) return 1 ;;
    esac
  done
}

browse_find() {
  fd -H -d 2 -t d -E .Trash --base-directory "$1" --format '{}' . |
    REX_SESH_FIND_ROOT=$1 fzf --layout=reverse --no-multi --no-sort --ansi \
      --with-shell '/bin/sh -c' --query="$2" --prompt ' 🔎  ' --header "$3" \
      --bind 'enter:accept-or-print-query' \
      --bind 'ctrl-o:become(printf "%s\n" {q})' \
      --bind 'tab:become(printf "down\n%s\n" {})' \
      --bind 'shift-tab:become(printf "up\n.")' \
      --bind 'ctrl-/:toggle-preview' \
      --preview-window 'right,55%,<97(down,40%)' \
      --preview 'sh "$REX_SESH_PICKER_SCRIPT" find-preview "$REX_SESH_FIND_ROOT" {}'
}

find_path() {
  scope=$HOME
  query=
  notice=
  newline='
'
  while :; do
    selected=$(browse_find "$scope" "$query" "Find in $scope
Tab Browse folder   Shift+Tab Up   Enter Open or create   Ctrl+O Use typed path   Esc Back$notice") || case $? in
      1|130) return 2 ;;
      *) return 1 ;;
    esac
    notice=
    case $selected in
      "down$newline"*)
        folder=$(resolve_path "${selected#*"$newline"}" "$scope")
        if [ -d "$folder" ]; then
          scope=$folder
          query=
        else
          notice="$newline${folder##*/} is no longer available."
        fi
        continue ;;
      "up$newline"*)
        if [ "$scope" != "$HOME" ]; then
          scope=${scope%/*}
          scope=${scope:-/}
        fi
        query=
        continue ;;
    esac
    [ -n "$selected" ] || continue
    query=$selected
    path=$(resolve_path "$query" "$scope")
    open_directory "$path" && return 0
    case $? in
      2) continue ;;
      3) notice="${newline}Not a directory: $path" ;;
      *) return 1 ;;
    esac
  done
}

# Keep the source and target separate from the icon-decorated label. This lets
# Ctrl+D act on running sessions only, and lets previews/connect use raw names.
SESH_FZF_FORMAT=$(printf '{source}\t{session}\t{name}')
REX_SESH_PICKER_SCRIPT=$0
export SESH_FZF_FORMAT REX_SESH_PICKER_SCRIPT

shortcut_badges() {
  size=$(stty size 2>/dev/null </dev/tty) || size=
  # Wrap on narrow popups instead of squeezing the icons against their labels.
  narrow=0
  [ "${size##* }" -ge 80 ] 2>/dev/null || narrow=1
  # Match the tmux picker's OneDark badges, with a Rex-specific running label.
  set -- '^A' '󰀻' all     '97;175;239' \
         '^T' '' rex     '86;182;194' \
         '^G' '' saved   '198;120;221' \
         '^D' '󰆴' kill    '224;108;117' \
         '^F' '' find    '231;198;135' \
         '^O' '' other   '222;140;146' \
         '^/' '󰈈' preview '171;178;191'
  while [ "$#" -gt 0 ]; do
    printf '\033[38;2;30;34;42;48;2;%sm%s %s %s\033[0m ' "$4" "$1" "$2" "$3"
    shift 4
    if [ "$narrow" -eq 1 ] && [ "$#" -eq 12 ]; then
      printf '\n'
    fi
  done
}

pick_session() {
  sh "$REX_SESH_PICKER_SCRIPT" session-rows |
    fzf --layout=reverse --no-border \
      --no-multi --no-sort --ansi --with-shell '/bin/sh -c' --prompt ' ⚡  ' \
      --delimiter '\t' --with-nth 3.. --accept-nth 1,2 \
      --header "$(shortcut_badges)" \
      --bind 'tab:down,btab:up,ctrl-n:down,ctrl-p:up' \
      --bind 'ctrl-o:become(printf "prompt-path\t\n")' \
      --bind 'ctrl-a:change-prompt( ⚡  )+reload(sh "$REX_SESH_PICKER_SCRIPT" session-rows)' \
      --bind 'ctrl-t:change-prompt( 🪟  )+reload(sh "$REX_SESH_PICKER_SCRIPT" session-rows -t)' \
      --bind 'ctrl-g:change-prompt( ⚙️  )+reload(sh "$REX_SESH_PICKER_SCRIPT" session-rows -c)' \
      --bind 'ctrl-z:change-prompt( 📁  )+reload(sh "$REX_SESH_PICKER_SCRIPT" session-rows -z)' \
      --bind 'ctrl-f:become(printf "find-path\t\n")' \
      --bind 'ctrl-/:toggle-preview' \
      --bind 'ctrl-d:execute-silent(case {1} in tmux|rex|running) sesh kill -- {s2};; esac)+change-prompt( ⚡  )+reload(sh "$REX_SESH_PICKER_SCRIPT" session-rows)' \
      --preview-window 'right,55%,<97(down,40%)' \
      --preview 'case {1} in tmux|rex|running) sh "$REX_SESH_PICKER_SCRIPT" running-preview {s2};; *) sesh preview -- {s2};; esac'
}

while :; do
  selection=$(pick_session) || case $? in
  1 | 130) exit 0 ;; # No match or cancelled.
  *) exit 1 ;;
  esac
  [ -n "$selection" ] || exit 0
  source=${selection%%"$tab"*}
  target=${selection#*"$tab"}
  case $source in
    prompt-path) open_path ;;
    find-path) find_path ;;
    *) connect_session "$target" && exit 0; break ;;
  esac
  case $? in
    0) exit 0 ;;
    2) continue ;; # Esc goes back to the session list.
    *) break ;;
  esac
done

# Keep Rex's floating terminal open so the error can be read.
printf '\nPress Enter to close the picker. ' >&2
IFS= read -r _ || :
