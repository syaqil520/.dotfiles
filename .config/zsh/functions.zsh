# Pick a Sesh session interactively.
sp() {
  local session
  session=$(sesh list -t -c | fzf --height 40% --reverse --border-label ' sesh ' --border --prompt '⚡  ') || return 0
  [[ -n "$session" ]] || return 0
  sesh connect -- "$session"
}
