#!/bin/sh
# Label an agent running in this pane's foreground process group, not a
# background job or an agent running in another pane. No hooks or pane capture.
set -eu

name_only=0
if [ "${1:-}" = --name ]; then
  name_only=1
  shift
fi

pane_pid=${1:-}
command=${2:-}
auto_rename=${3:-0}
case $pane_pid in ''|*[!0-9]*) exit 0 ;; esac

agent=$(LC_ALL=C ps -ww -axo pid=,pgid=,tpgid=,args= | LC_ALL=C awk -v pane="$pane_pid" '
  function basename(arg) { sub(/^.*\//, "", arg); return arg }
  function identity(arg) {
    arg = basename(arg)
    sub(/\.(js|mjs|cjs|exe)$/, "", arg)
    if (arg == "pi-coding-agent") return "pi"
    if (arg ~ /^(pi|claude|codex|opencode)$/) return arg
    return ""
  }
  {
    if ($1 == pane) foreground = $3
    if ($2 <= 0 || $2 != $3) next
    name = identity($4)
    if (!name && basename($4) ~ /^(node|bun|deno)$/) {
      for (i = 5; i <= NF; i++) {
        if ($i ~ /^(-e|-p|--eval|--print)$/) break
        if ($i ~ /^(-r|--require|--import|--loader)$/) { i++; continue }
        if ($i ~ /^-/ || (i == 5 && $i == "run")) continue
        name = identity($i)
        # Some npm launchers use a generic filename like cli.js.
        if (!name && $i ~ /\/@(earendil-works|mariozechner)\/pi-coding-agent\/.*\.(js|mjs|cjs)$/) name = "pi"
        if (!name && $i ~ /\/@anthropic-ai\/claude-code\/.*\.(js|mjs|cjs)$/) name = "claude"
        break
      }
    }
    if (name && (!($2 in found) || $1 == $2)) found[$2] = name
  }
  END { if (foreground > 0 && foreground in found) print found[foreground] }
')

# Native binaries already expose their names to tmux; also works if ps fails.
case ${agent:-$command} in
  pi)       icon='󰐫'; name=pi ;;
  claude)   icon='󰚩'; name=claude ;;
  codex)    icon='󰘦'; name=codex ;;
  opencode) icon='󰆍'; name=opencode ;;
  *)        [ "$name_only" = 0 ] || exit 0; icon=''; name=$command ;;
esac

if [ "$name_only" = 1 ]; then
  printf '%s\n' "$name"
  exit 0
fi

printf '%s ' "$icon"
if [ "$auto_rename" = 1 ]; then printf '%s' "$name"; fi
printf '\n'
