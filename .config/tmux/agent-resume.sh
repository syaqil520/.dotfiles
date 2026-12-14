#!/bin/sh

resume_opencode() {
  if ! command -v jq >/dev/null; then
    printf 'Install jq to browse OpenCode conversations (brew install jq).\n' >&2
    return 1
  fi

  history=$(opencode session list --format json) || return 1
  rows=$(printf '%s\n' "$history" | jq -r '
    .[] | select(.id | strings | test("^ses_[A-Za-z0-9_-]+$"))
    | [.id, ((.title // .id) | gsub("[[:cntrl:]]"; " "))] | join("\t")
  ') || return 1
  if [ -z "$rows" ]; then
    printf 'No saved OpenCode conversations in this project.\n' >&2
    return 1
  fi

  id=$(printf '%s\n' "$rows" | fzf --no-multi --no-sort --layout=reverse \
    --delimiter '\t' --with-nth 2.. --accept-nth 1 \
    --prompt 'OpenCode history › ' --header 'Enter resumes the selected conversation') || case $? in
    1|130) return 0 ;; # No match or cancelled.
    *) return 1 ;;
  esac
  [ -n "$id" ] || return 0
  opencode --session "$id"
}

resume() {
  cd -- "$2" || return 1
  case $1 in
    pi) pi --resume ;;
    claude) claude --resume ;;
    opencode) resume_opencode ;;
    codex) codex resume ;;
    agent|cursor-agent)
      if command -v agent >/dev/null; then
        agent ls
      else
        cursor-agent ls
      fi
      ;;
    *) printf 'Unsupported agent: %s\n' "$1" >&2; return 1 ;;
  esac
}

resume "$1" "$2" || {
  status=$?
  printf '\nResume did not complete. Press Enter to close this window. ' >&2
  IFS= read -r _ || :
  exit "$status"
}
