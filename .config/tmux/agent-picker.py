#!/usr/bin/env python3
"""On-demand tmux agent picker. Never infer a reply from a status report alone."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time
from typing import NamedTuple, Optional
import unicodedata


SCRIPT = Path(__file__).resolve()
AGENTS = {
    "pi": ("󰐫", "Pi"), "claude": ("󰚩", "Claude"),
    "codex": ("󰘦", "Codex"), "opencode": ("󰆍", "OpenCode"),
    "cursor-agent": ("󰆉", "Cursor"),
}
STATES = {
    "blocked": ("?", "e7c787", "b"), "error": ("!", "e06c75", "e"),
    "done": ("✓", "98c379", "d"), "working": ("●", "61afef", "w"),
    "idle": ("○", "abb2bf", "l"), "unknown": ("·", "81a1c1", "u"),
}
TARGET = re.compile(r"\$\d+:@\d+\.%\d+")
TARGET_FORMAT = "#{session_id}:#{window_id}.#{pane_id}"
PANE_FIELDS = (
    "pane_dead", "pane_in_mode", "pane_input_off", "pane_pid", "pane_current_command",
    "pane_program_name", "pane_program_state", "session_name", "window_name",
    "window_index", "pane_index", "pane_current_path", "pane_program_message",
)
FIELD_SEPARATOR = "\x1f"
# Keep display text on one record even if a window name or directory contains a newline.
LIST_FORMAT = FIELD_SEPARATOR.join((TARGET_FORMAT, *(
    f"#{{s/[\r\n{FIELD_SEPARATOR}]/ /:{field}}}" for field in PANE_FIELDS
)))


def output(*args):
    result = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                            encoding="utf-8", errors="replace")
    return result.stdout if result.returncode == 0 else None


def text(value):
    return "".join(c for c in value if c == "\n" or unicodedata.category(c) not in {"Cc", "Cf"})


def line(value):
    return " ".join(text(value.replace("\t", " ")).split())


def detect(pid, command):
    return (output("sh", str(SCRIPT.with_name("agent-tab.sh")), "--name", pid, command) or "").strip()


def detect_batch(commands):
    if not commands:
        return {}
    snapshot = subprocess.run(
        ["sh", str(SCRIPT.with_name("agent-tab.sh")), "--batch"],
        input="".join(f"{pid}\t{command}\n" for pid, command in commands.items()),
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, encoding="utf-8", errors="replace",
    )
    if snapshot.returncode != 0:
        return {}
    return dict(row.split("\t", 1) for row in snapshot.stdout.splitlines() if "\t" in row)


def capture(target, history=0):
    return output("tmux", "capture-pane", "-pJ", "-t", target, "-S", str(-history))


class Permission(NamedTuple):
    summary: str
    selected: int
    deny: int


def claude_permission(screen):
    """Match only Claude's visible Yes/No permission menu, not scrollback.

    The number of options varies. Never select a persistent grant or auto mode.
    """
    lines = screen.rstrip().splitlines()
    if not lines or not re.fullmatch(r"Esc to cancel(?:\s+·\s+.*)?", lines[-1].strip()):
        return None
    questions = {"Do you want to proceed?", "Do you want to make this edit?", "Do you want to create this file?"}
    start = next((i for i in range(len(lines) - 2, -1, -1) if lines[i].strip() in questions), None)
    if start is None:
        return None
    options = []
    for item in lines[start + 1:-1]:
        match = re.fullmatch(r"\s*(❯\s*)?([1-9])\. (.+?)\s*", item)
        if match:
            options.append((bool(match[1]), int(match[2]), match[3]))
        elif item.strip() and (not options or not options[-1][2].startswith("Yes,")):
            return None  # Allow wrapped descriptions only on the intermediate grants.
    if len(options) < 2 or [option[1] for option in options] != list(range(1, len(options) + 1)):
        return None
    if options[0][2] != "Yes" or options[-1][2] != "No":
        return None
    if any(not label.startswith("Yes,") for _, _, label in options[1:-1]):
        return None
    selected = [n for active, n, _ in options if active]
    if len(selected) != 1:
        return None
    context = [s.strip() for s in lines[max(0, start - 10):start] if re.search(r"\w", s)]
    return Permission(context[-1] if context else lines[start].strip(), selected[0], options[-1][1])


class Pane(NamedTuple):
    app: str
    state: str
    message: str
    location: str
    cwd: str
    pid: str
    command: str
    accepts_input: bool
    screen: Optional[str]
    permission: Optional[Permission]


def pane_info(target, *, review=False):
    if not TARGET.fullmatch(target):
        return None
    fmt = "\n".join(f"#{{{field}}}" for field in PANE_FIELDS)
    fields = (output("tmux", "display-message", "-p", "-t", target, fmt) or "").split("\n", len(PANE_FIELDS) - 1)
    return resolve_pane(target, fields, review=review)


def resolve_pane(target, fields, *, review=False, foreground=None):
    if len(fields) != len(PANE_FIELDS):
        return None
    dead, mode, off, pid, command, app, state, session, window, wi, pi, cwd, message = fields
    if dead != "0" or not pid.isdecimal() or not wi.isdecimal() or not pi.isdecimal():
        return None
    if app not in AGENTS or review:
        if foreground is None:
            foreground = detect(pid, command)
        if review and app in AGENTS and foreground != app:
            return None
        if app and app != foreground:
            state, message = "", ""
        app = foreground
    if app not in AGENTS:
        return None
    accepts_input = mode == off == "0"
    screen = capture(target) if review or (app == "claude" and accepts_input) else None
    permission = claude_permission(screen) if app == "claude" and accepts_input and screen else None
    if permission:
        state = "blocked"
        message = message.strip()
        if permission.summary not in message:
            message = f"{message} · {permission.summary}" if message else permission.summary
    return Pane(app, state if state in STATES else "unknown", message.strip(),
                f"{session}:{wi}.{pi} {window}", cwd, pid, command, accepts_input, screen, permission)


def prompt(status):
    return f"{status.capitalize()} › "


def rgb(color):
    return ";".join(str(int(color[i:i + 2], 16)) for i in (0, 2, 4))


def shortcut_badges(columns):
    # Match the Sesh picker's OneDark key/icon/label boxes.
    gap = " " if columns >= 80 else ""

    def box(label, icon, color, key):
        caption = f"^{key.upper()}{gap}{icon}{gap}{label}"
        return f"\033[38;2;30;34;42;48;2;{rgb(color)}m{caption}\033[0m", len(caption)

    badges = [box("all", "󰀻", "61afef", "a")]
    badges.extend(box(label, *style) for label, style in STATES.items())
    badges.append(box("refresh", "󰑓", "56b6c2", "r"))
    available = max(1, columns - 2)  # Leave room for fzf's header inset.

    def width(row):
        return sum(cells for _, cells in row) + max(0, len(row) - 1)

    rows = [badges[:4], badges[4:]]
    if any(width(row) > available for row in rows):
        rows = [[]]
        for badge in badges:
            if rows[-1] and width([*rows[-1], badge]) > available:
                rows.append([])
            rows[-1].append(badge)
    lines = [" ".join(styled for styled, _ in row) for row in rows]
    actions = ["Ctrl+O · Review / reply", "Ctrl+/ · Preview"]
    action_line = "   ".join(actions)
    lines.extend([action_line] if len(action_line) <= available else actions)
    return "\n".join(lines)


def list_metadata():
    listing = output("tmux", "list-panes", "-a", "-F", LIST_FORMAT) or ""
    panes = {}
    for row in listing.split("\n"):
        target, *fields = row.split(FIELD_SEPARATOR)
        if not TARGET.fullmatch(target) or len(fields) != len(PANE_FIELDS) or fields[0] != "0":
            continue
        # Windows can be linked under multiple sessions. List each agent once.
        panes.setdefault(target.rsplit(".", 1)[-1], (target, fields))
    return panes.values()


def agent_rows(filter_prompt):
    panes = list_metadata()
    detected = detect_batch({fields[3]: fields[4] for _, fields in panes if fields[5] not in AGENTS})
    return format_rows(filter_prompt, (
        (target, resolve_pane(target, fields, foreground=detected.get(fields[3], "")))
        for target, fields in panes
    ))


def format_rows(filter_prompt, panes):
    status = next((s for s in STATES if prompt(s) == filter_prompt), None)
    entries = []
    for target, pane in panes:
        if not pane or (status and pane.state != status):
            continue
        icon, name = AGENTS[pane.app]
        glyph, color, _ = STATES[pane.state]
        badge = f"\033[38;2;{rgb(color)}m{glyph} {pane.state:<7}\033[0m"
        label = f"{icon} {name:<8} {badge}  {line(pane.location)} · {line(Path(pane.cwd).name or '/')}"
        if pane.message:
            label += f" · {line(pane.message)[:140]}"
        entries.append((list(STATES).index(pane.state), label, target))
    return "".join(f"{target}\t{label}\n" for _, label, target in sorted(entries))


def rows(filter_prompt):
    sys.stdout.write(agent_rows(filter_prompt))


def preview(target):
    pane = pane_info(target)
    show_preview(pane, lambda: capture(target, history=60))


def show_preview(pane, capture_recent, *, local=True):
    if not pane:
        print("Agent pane is no longer available. Ctrl+R refreshes the list.")
        return
    print(text(f"{AGENTS[pane.app][1]} · {pane.state} · {pane.location}"))
    if pane.message:
        print(text(f"Request / activity: {pane.message}"))
    print(text(pane.cwd))
    repo = output("git", "-C", pane.cwd, "rev-parse", "--show-toplevel") if local and pane.cwd else None
    if repo:
        branch = (output("git", "-C", pane.cwd, "symbolic-ref", "--quiet", "--short", "HEAD")
                  or output("git", "-C", pane.cwd, "rev-parse", "--short", "HEAD") or "")
        print(text(f"{Path(repo.rstrip()).name} · {branch.rstrip()}"))
    hint = " · Ctrl+O reviews replies" if pane.state == "blocked" else ""
    print(f"\nRecent output · Enter jumps{hint}\n")
    print(text("\n".join((capture_recent() or "").rstrip().splitlines()[-50:])))


def select_fzf(items, *args, env=None):
    # Ghostty sends Ctrl+X plus the shortcut key; tmux cannot handle its
    # prefix binding while a display-popup owns the input. Close at any fzf depth.
    result = subprocess.run(["fzf", "--no-multi", "--no-sort", "--layout=reverse",
                             "--bind=ctrl-x:become(printf __AGENT_POPUP_CLOSE__)", *args],
                            input=items, encoding="utf-8", stdout=subprocess.PIPE, env=env)
    selection = result.stdout.rstrip("\n") if result.returncode == 0 else ""
    if selection == "__AGENT_POPUP_CLOSE__":
        raise SystemExit(0)
    return selection


def jump(target, client):
    if TARGET.fullmatch(target):
        subprocess.run(["tmux", "switch-client", "-c", client, "-t", target], check=True)


def has_prompt(pane):
    return pane and pane.accepts_input and pane.screen and pane.state == "blocked"


def review_choice(pane):
    # Read the exact snapshot in the reply chooser; do not preview a moving target.
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8") as file:
        file.write(text("\n".join(row.rstrip() for row in pane.screen.rstrip().splitlines())))
        file.flush()
        if pane.permission:
            actions = {"Cancel prompt (Esc)": ["Escape"]}
            for label, option in (("Allow once", 1), ("Deny", pane.permission.deny)):
                delta = option - pane.permission.selected
                actions[label] = ["Up" if delta < 0 else "Down"] * abs(delta) + ["Enter"]
        else:
            # No cross-agent mapping of Yes/No. Let the user pick the precise
            # navigation key shown in the prompt (including Pi questions).
            actions = {f"Send {key}": [key] for key in ("Up", "Down", "Left", "Right", "Tab", "Space", "Enter", "Escape")}
        env = dict(os.environ, TMUX_AGENT_REVIEW=file.name)
        choice = select_fzf("\n".join(["Back (send nothing)", *actions]) + "\n",
                            "--no-input", "--prompt=Reply › ", "--preview-window=down,65%,wrap,follow",
                            "--bind=shift-up:preview-up,shift-down:preview-down",
                            '--preview=cat "$TMUX_AGENT_REVIEW"',
                            f"--header={line(pane.location)} · {line(pane.message) or 'Review the prompt below'}",
                            env=env)
    return actions.get(choice)


def send_reply(target, pane, keys):
    pane_id = target.rsplit(".", 1)[1]
    # Recheck tmux's input state at dispatch too. Neither terminal text nor
    # anything typed at fzf is ever interpreted as a command or sent as keys.
    if not re.fullmatch(r"[a-zA-Z0-9_.+/-]+", pane.command):
        return
    identity = f"#{{==:#{{pane_pid}}:#{{pane_current_command}},{pane.pid}:{pane.command}}}"
    condition = "#{&&:" + identity + ",#{==:#{pane_dead}#{pane_in_mode}#{pane_input_off},000}}"
    subprocess.run(["tmux", "if-shell", "-F", "-t", pane_id, condition,
                    f"send-keys -t {pane_id} {' '.join(keys)}"], check=True)


def refresh_prompt(target, previous, inspect_pane):
    # The TUI may redraw after send-keys returns. Wait briefly for fresh output.
    deadline = time.monotonic() + 0.4
    while True:
        pane = inspect_pane(target, review=True)
        if pane != previous or time.monotonic() >= deadline:
            return pane
        time.sleep(0.05)


def respond(target, inspect_pane=pane_info, dispatch=send_reply):
    pane = inspect_pane(target, review=True)
    if not has_prompt(pane):
        select_fzf("Back\n", "--no-input", "--header=No active blocked prompt to review. Enter jumps from the main list.")
        return
    while has_prompt(pane):
        keys = review_choice(pane)
        if not keys:
            return
        if inspect_pane(target, review=True) != pane:
            select_fzf("Back\n", "--no-input", "--header=Prompt changed. No keys sent; refresh and review it again.")
            return
        dispatch(target, pane, keys)
        if keys[-1] in {"Enter", "Escape"}:
            return
        pane = refresh_prompt(target, pane, inspect_pane)


def pick(client):
    selection = pick_target(SCRIPT, agent_rows)
    if selection:
        jump(selection, client)


def pick_target(script, load_rows):
    wrapper = '"$AGENT_PICKER_PYTHON" "$AGENT_PICKER_SCRIPT"'
    env = dict(os.environ, AGENT_PICKER_PYTHON=sys.executable, AGENT_PICKER_SCRIPT=str(script))
    header = shortcut_badges(shutil.get_terminal_size().columns)
    filters = {"a": "all", **{key: state for state, (_, _, key) in STATES.items()}}
    args = [f"--bind=ctrl-{key}:change-prompt({prompt(state)})+reload-sync({wrapper} rows '{prompt(state)}')"
            for key, state in filters.items()]
    reload = f'reload-sync({wrapper} rows "$FZF_PROMPT")'
    return select_fzf(
        load_rows(prompt("all")),
        "--ansi", "--no-border", "--delimiter=\t", "--with-nth=2..", "--accept-nth=1",
        f"--header={header}", f"--prompt={prompt('all')}",
        "--bind=tab:down,btab:up,ctrl-n:down,ctrl-p:up,shift-up:preview-up,shift-down:preview-down",
        "--bind=ctrl-/:toggle-preview",
        "--preview-window=right,55%,<97(down,45%),wrap", f"--preview={wrapper} preview {{1}}",
        f"--bind=ctrl-r:{reload}", f"--bind=ctrl-o:execute({wrapper} respond {{1}})+{reload}",
        *args, env=env,
    )


if __name__ == "__main__":
    {"pick": pick, "rows": rows, "preview": preview, "respond": respond}[sys.argv[1]](sys.argv[2])
