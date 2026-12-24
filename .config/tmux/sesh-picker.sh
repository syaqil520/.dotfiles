#!/bin/sh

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
    '~') printf '~/\t~/\n'; return ;;
    */*) prefix=${1%/*}/; leaf=${1##*/} ;;
    *) prefix=; leaf=$1 ;;
  esac
  parent=$(resolve_path "$prefix")
  [ -d "$parent" ] || return 0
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

agent_preview() {
  # The picker target is session:window.pane. Use the exact pane ID.
  pane=${1##*.}
  cwd=$(tmux display-message -p -t "$pane" '#{pane_current_path}' 2>/dev/null)
  if [ -z "$cwd" ]; then
    printf 'Pane is no longer available.\n'
    return
  fi

  printf '%s\n' "$cwd"
  if repo=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null); then
    branch=$(git -C "$cwd" symbolic-ref --quiet --short HEAD 2>/dev/null) ||
      branch=$(git -C "$cwd" rev-parse --short HEAD 2>/dev/null)
    printf '%s · %s\n' "${repo##*/}" "$branch"
  fi
  printf '\nRecent output (Enter focuses this pane)\n\n'
  # No -e: do not include terminal escape sequences. Drop trailing blank
  # screen rows before taking the tail so short output isn't pushed away.
  tmux capture-pane -p -J -S -60 -t "$pane" 2>/dev/null |
    awk '{ lines[NR] = $0 } NF { last = NR } END { for (i = (last > 40 ? last - 39 : 1); i <= last; i++) print lines[i] }'
}

session_rows() {
  tab=$(printf '\t')
  # Preserve Sesh's order, filtering, and labels. Replace running names with
  # tmux IDs before they reach fzf, so names like $0 cannot target another session.
  {
    tmux list-sessions -F "#{session_id}${tab}#{session_name}"
    sesh list --no-cache --icons --format "{source}${tab}{session}${tab}{name}" "$@"
  } | awk -F "$tab" -v OFS="$tab" '
    $1 ~ /^\$[0-9]+$/ { ids[substr($0, length($1) + 2)] = $1; next }
    $1 == "tmux" || $1 == "running" {
      if ($2 in ids) print $1, ids[$2], substr($0, length($1) + length($2) + 3)
      next
    }
    { print }
  '
}

case ${1:-} in
  find-preview) sesh preview -- "$(resolve_path "$3" "$2")"; exit $? ;;
  path-rows) path_rows "$2"; exit 0 ;;
  session-rows) shift; session_rows "$@"; exit $? ;;
  agents) agent_rows; exit $? ;;
  agent-preview) agent_preview "$2" | LC_ALL=C tr -d '\000-\010\013-\037\177'; exit $? ;;
esac

# Ghostty sends Ctrl+X then the shortcut key for Cmd+K/A/G. A tmux
# display-popup receives those bytes itself, so tmux's prefix bindings cannot
# close it. Treat Ctrl+X as a close request in every fzf screen.
fzf() {
  result=$(command fzf --bind 'ctrl-x:become(printf __SESH_POPUP_CLOSE__)' "$@")
  status=$?
  [ "$status" -eq 0 ] || return "$status"
  [ "$result" = '__SESH_POPUP_CLOSE__' ] && return 4
  printf '%s\n' "$result"
}

# Keep the row type and target separate from the displayed label.
SESH_TMUX_PICKER_SCRIPT=$0
export SESH_TMUX_PICKER_SCRIPT

shortcut_badges() {
  size=$(stty size 2>/dev/null </dev/tty) || size=
  columns=${size##* }
  [ "${columns:-0}" -gt 2 ] 2>/dev/null || columns=80
  available=$((columns - 2))
  # Key, icon, label, and OneDark accent background for each badge.
  set -- '^A' '󰀻' all     '97;175;239' \
         '^T' '' tmux    '86;182;194' \
         '^G' '' saved   '198;120;221' \
         '^Z' '󰉋' zoxide  '152;195;121' \
         '^D' '󰆴' kill    '224;108;117' \
         '^F' '' find    '231;198;135' \
         '^O' '' other   '222;140;146' \
         '^/' '󰈈' preview '171;178;191' \
         '^E' '󰚩' agents  '209;154;102' \
         '^R' '󰑙' resume  '152;195;121'
  used=0
  while [ "$#" -gt 0 ]; do
    width=$((${#1} + ${#3} + 3)) # Two spaces and a single-cell icon.
    if [ "$used" -gt 0 ]; then
      if [ "$((used + 1 + width))" -gt "$available" ]; then
        printf '\n'
        used=0
      else
        printf ' '
        used=$((used + 1))
      fi
    fi
    printf '\033[38;2;30;34;42;48;2;%sm%s %s %s\033[0m' "$4" "$1" "$2" "$3"
    used=$((used + width))
    shift 4
  done
}

pick_session() {
  session_rows | fzf --layout=reverse --no-border \
    --no-multi --no-sort --ansi --with-shell '/bin/sh -c' --prompt '⚡  ' \
    --delimiter '\t' --with-nth 3.. --accept-nth 1,2 \
    --header "$(shortcut_badges)" \
    --bind 'tab:down,btab:up,ctrl-n:down,ctrl-p:up' \
    --bind 'ctrl-o:become(printf "prompt-path\t\n")' \
    --bind 'ctrl-/:toggle-preview' \
    --bind 'ctrl-a:change-prompt(⚡  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" session-rows)' \
    --bind 'ctrl-t:change-prompt(🪟  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" session-rows -t)' \
    --bind 'ctrl-g:change-prompt(⚙️  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" session-rows -c)' \
    --bind 'ctrl-z:change-prompt(📁  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" session-rows -z)' \
    --bind 'ctrl-f:become(printf "find-path\t\n")' \
    --bind 'ctrl-e:change-prompt(🤖  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" agents)' \
    --bind 'ctrl-r:become(printf "resume\t\n")' \
    --bind 'ctrl-d:execute-silent(case {1} in tmux|running) tmux kill-session -t {2} || tmux display-message "Session is no longer available";; esac)+change-prompt(⚡  )+reload(sh "$SESH_TMUX_PICKER_SCRIPT" session-rows)' \
    --preview-window 'right,55%,<97(down,40%)' \
    --preview 'case {1} in agent) sh "$SESH_TMUX_PICKER_SCRIPT" agent-preview {2};; tmux|running) tmux capture-pane -ep -t {2}: 2>/dev/null || printf "Session is no longer available.\n";; *) sesh preview -- {s2};; esac'
}

open_resume() {
  choices=$(
    for app in pi claude opencode codex; do
      command -v "$app" >/dev/null && printf '%s\n' "$app"
    done
    if command -v agent >/dev/null || command -v cursor-agent >/dev/null; then
      printf '%s\n' agent
    fi
  )
  if [ -z "$choices" ]; then
    printf 'No supported agent CLI found on PATH (Pi, Claude Code, OpenCode, Codex, Cursor).\n' >&2
    return 1
  fi

  app=$(printf '%s\n' "$choices" | fzf --no-multi --no-sort --layout=reverse \
    --prompt 'Resume › ' --header "Choose an agent to browse saved conversations in $PWD") || case $? in
      4) return 4 ;;
      *) return 2 ;;
    esac
  # A new window leaves the restored shell and any running agents untouched.
  tmux new-window -n "$app resume" -c "$PWD" /bin/sh "${0%/*}/agent-resume.sh" "$app" "$PWD"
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

open_directory() {
  if [ -d "$1" ]; then
    sesh connect -- "$1" || return 1
    return 0
  fi
  if [ -e "${1%/}" ] || [ -L "${1%/}" ]; then
    return 3
  fi
  choice=$(confirm_path "$1") || case $? in
    4) return 4 ;;
    130) return 2 ;;
    *) return 1 ;;
  esac
  [ "$choice" = 'Create directory and open session' ] || return 2
  sesh mkdir -- "$1" || return 1
}

open_path() {
  query=
  help='Paths start in ~   ↑↓ Select   Tab Complete   Enter Use path   Esc Back'
  header=$help
  while :; do
    query=$(browse_paths "$query" "$header") || case $? in
      4) return 4 ;;
      130) return 2 ;; # Esc returns to the session picker.
      *) return 1 ;;
    esac
    header=$help
    [ -n "$query" ] || continue
    path=$(resolve_path "$query")
    open_directory "$path" && return 0
    case $? in
      2) continue ;;
      3) header="$help
Not a directory: $path" ;;
      4) return 4 ;;
      *) return 1 ;;
    esac
  done
}

browse_find() {
  fd -H -d 2 -t d -E .Trash --base-directory "$1" --format '{}' . |
    SESH_TMUX_FIND_ROOT=$1 fzf --layout=reverse --no-multi --no-sort --ansi \
      --with-shell '/bin/sh -c' --query="$2" --prompt '🔎  ' --header "$3" \
      --bind 'enter:accept-or-print-query,ctrl-n:down,ctrl-p:up' \
      --bind 'ctrl-o:become(printf "%s\n" {q})' \
      --bind 'tab:become(printf "down\n%s\n" {})' \
      --bind 'shift-tab:become(printf "up\n.")' \
      --bind 'ctrl-/:toggle-preview' \
      --preview-window 'right,55%,<97(down,40%)' \
      --preview 'sh "$SESH_TMUX_PICKER_SCRIPT" find-preview "$SESH_TMUX_FIND_ROOT" {}'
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
      4) return 4 ;;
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
      4) return 4 ;;
      *) return 1 ;;
    esac
  done
}

tab=$(printf '\t')
while :; do
  selection=$(pick_session) || case $? in
    1|4|130) exit 0 ;; # No match, shortcut toggle, or cancelled.
    *) break ;;
  esac
  [ -n "$selection" ] || exit 0
  source=${selection%%"$tab"*}
  target=${selection#*"$tab"}
  case $source in
    tmux|running) tmux switch-client -t "$target:" && exit 0; break ;;
    agent) tmux switch-client -t "$target" && exit 0; break ;;
    resume) open_resume ;;
    prompt-path) open_path ;;
    find-path) find_path ;;
    *) sesh connect -- "$target" && exit 0; break ;;
  esac
  case $? in
    0|4) exit 0 ;;
    2) continue ;;
    *) break ;;
  esac
done

# Leave connection errors visible before tmux closes the popup.
printf '\nPress Enter to close the picker. ' >&2
IFS= read -r _ || :
