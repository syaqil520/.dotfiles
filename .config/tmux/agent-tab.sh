#!/bin/sh
# Label an agent running in this pane's foreground process group, not a
# background job or an agent running in another pane. No hooks or pane capture.
set -eu

mode=label
case ${1:-} in
  --name) mode=name; shift ;;
  --batch) mode=batch; shift ;; # Read PID<TAB>command, return PID<TAB>agent.
esac

pane_pid=${1:-}
command=${2:-}
auto_rename=${3:-0}
tab=$(printf '\t')

scan_agents() {
  {
    if [ "$mode" = batch ]; then
      while IFS="$tab" read -r pid cmd; do
        case $pid in ''|*[!0-9]*) continue ;; esac
        printf 'pane\t%s\t%s\n' "$pid" "$cmd"
      done
    else
      printf 'pane\t%s\t%s\n' "$pane_pid" "$command"
    fi
    LC_ALL=C ps -ww -axo pid=,pgid=,tpgid=,args=
  } | LC_ALL=C awk '
  function basename(arg) { sub(/^.*\//, "", arg); return arg }
  function identity(arg) {
    arg = basename(arg)
    sub(/\.(js|mjs|cjs|exe)$/, "", arg)
    if (arg == "pi-coding-agent") return "pi"
    if (arg == "agent") return "cursor-agent"
    if (arg ~ /^(pi|claude|codex|opencode|cursor-agent)$/) return arg
    return ""
  }
  /^pane\t/ {
    split($0, input, "\t")
    commands[input[2]] = input[3]
    next
  }
  {
    if ($1 in commands) foreground[$1] = $3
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
        # The official agent/cursor-agent launchers can exec a bundled Node.
        if (!name && $i ~ /\/cursor-agent\/versions\/[^\/]+\/index\.js$/) name = "cursor-agent"
        break
      }
    }
    if (name && (!($2 in found) || $1 == $2)) found[$2] = name
  }
  END {
    for (pid in commands) {
      pgid = foreground[pid]
      name = pgid > 0 ? found[pgid] : ""
      # Native commands already expose their names to tmux, even if ps fails.
      if (!name) name = identity(commands[pid])
      if (name) printf "%s\t%s\n", pid, name
    }
  }'
}

if [ "$mode" = batch ]; then
  scan_agents
  exit 0
fi
case $pane_pid in ''|*[!0-9]*) exit 0 ;; esac
match=$(scan_agents)
app=${match#*"$tab"}

if [ "$mode" = name ]; then
  [ -z "$app" ] || printf '%s\n' "$app"
  exit 0
fi

case $app in
  pi)       icon='󰐫'; name=pi ;;
  claude)   icon='󰚩'; name=claude ;;
  codex)    icon='󰘦'; name=codex ;;
  opencode) icon='󰆍'; name=opencode ;;
  cursor-agent) icon='󰆉'; name=cursor ;;
  *)        icon=''; name=$command ;;
esac

printf '%s ' "$icon"
if [ "$auto_rename" = 1 ]; then printf '%s' "$name"; fi
printf '\n'
