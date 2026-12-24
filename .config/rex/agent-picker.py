#!/usr/bin/env python3
"""Rex pane discovery and navigation for the shared fzf agent picker."""

from concurrent.futures import ThreadPoolExecutor
from importlib.util import module_from_spec, spec_from_file_location
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import NamedTuple


SCRIPT = Path(__file__).resolve()
# The tmux entry point still works on its own; share its picker UI and review flow.
spec = spec_from_file_location("agent_picker_ui", SCRIPT.parent.parent / "tmux" / "agent-picker.py")
ui = module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(ui)

TARGET = re.compile(r"(session:[0-9a-f-]{36})/(block:[0-9a-f-]{36})")
KEYS = {"Up", "Down", "Left", "Right", "Tab", "Space", "Enter", "Escape"}
PRIORITY = {state: index for index, state in enumerate(ui.STATES)}


def rex(*args):
    return subprocess.run(["rex", "--autostart=false", "--timeout", "2s", *args],
                          capture_output=True, text=True, encoding="utf-8", errors="replace")


def rex_json(*args):
    result = rex(*args)
    return json.loads(result.stdout) if result.returncode == 0 else {}


class Block(NamedTuple):
    session: str
    block: str
    window: str
    layer: str
    minimized: bool
    host: str
    location: str

    @property
    def target(self):
        return f"{self.session}/{self.block}"

    def terminal(self, method):
        return rex_json("block", "call", "-s", self.session, "-b", self.block, method)

    def capture(self):
        result = rex("capture", "-s", self.session, "-b", self.block)
        return result.stdout if result.returncode == 0 else None


def blocks(session):
    view = rex_json("api", "call", "-s", session, "session.view", "{}")
    for wi, window in enumerate(view.get("windows") or [], 1):
        for layer in window.get("layers") or []:
            for pi, block in enumerate(layer.get("blocks") or [], 1):
                if block.get("creator_name") != "com.superlogical.terminal":
                    continue
                yield Block(session, block["block_id"], window["window_id"], layer["layer_id"],
                            layer.get("state") == "minimized", block.get("host_id"),
                            f"{view['label']}:{wi}.{pi} {window.get('label') or ''}".rstrip())


def find_block(target):
    match = TARGET.fullmatch(target)
    if match:
        session, block = match.groups()
        return next((entry for entry in blocks(session) if entry.block == block), None)
    return None


def agent_name(value):
    name = re.sub(r"\.(js|mjs|cjs|exe)$", "", Path(value).name)
    alias = {"pi-coding-agent": "pi", "agent": "cursor-agent"}
    if "/pi-coding-agent/" in value:
        return "pi"
    if "/@anthropic-ai/claude-code/" in value:
        return "claude"
    if "/cursor-agent/versions/" in value:
        return "cursor-agent"
    return alias.get(name, name)


def resolve(block, *, review=False):
    foreground = block.terminal("process").get("foreground") or {}
    names = (agent_name(foreground[key]) for key in ("script", "argv0", "invoked_path", "name")
             if foreground.get(key))
    app = next((name for name in names if name in ui.AGENTS), None)
    if not app:
        return None
    owner = {key: foreground[key] for key in ("pid", "name")}
    records = [record for record in block.terminal("program_status").get("records", [])
               if record.get("owner") == owner
               and agent_name(record.get("effective_app") or record.get("app") or "") == app]
    # Prefer the newest activity within the most urgent state, including child tasks.
    records.sort(key=lambda record: record.get("updated_at", ""), reverse=True)
    status = min(records, key=lambda record: PRIORITY.get(record["state"], PRIORITY["unknown"]), default={})
    state = status.get("state", "unknown")
    message = (status.get("msg") or status.get("title") or "").strip()
    screen = permission = None
    # Never use scrollback to infer a prompt or offer keys for an auth request.
    accepts_input = not any(record.get("state") == "blocked" and record.get("kind") == "auth"
                            for record in records)
    if accepts_input and (app == "claude" or (review and state == "blocked")):
        rows = block.terminal("size").get("rows", 0)
        output = block.capture() if rows else None
        screen = "\n".join(output.splitlines()[-rows:]).rstrip() if output else None
        if screen and app == "claude":
            permission = ui.claude_permission(screen)
            if permission:
                state = "blocked"
                if permission.summary not in message:
                    message = f"{message} · {permission.summary}" if message else permission.summary
    return ui.Pane(app, state if state in ui.STATES else "unknown", message, block.location,
                   foreground.get("cwd", ""), str(owner["pid"]), owner["name"], accepts_input,
                   screen if review else None, permission)


def agent_rows(filter_prompt):
    sessions = rex_json("ls", "--json").get("sessions") or []
    with ThreadPoolExecutor(max_workers=8) as pool:
        entries = [block for session in pool.map(blocks_for_session, sessions) for block in session]
        return ui.format_rows(filter_prompt, zip((block.target for block in entries), pool.map(resolve, entries)))


def blocks_for_session(item):
    return list(blocks(item["session_id"]))


def pane_info(target, *, review=False):
    block = find_block(target)
    return resolve(block, review=review) if block else None


def preview(target):
    block = find_block(target)
    if not block:
        ui.show_preview(None, lambda: None)
        return
    local_host = rex_json("api", "call", "server.status", "{}").get("host_id")
    ui.show_preview(resolve(block), block.capture, local=bool(local_host and block.host == local_host))


def send_reply(target, pane, keys):
    match = TARGET.fullmatch(target)
    if not match or not keys or not all(key in KEYS for key in keys):
        return
    session, block = match.groups()
    foreground = rex_json("block", "call", "-s", session, "-b", block, "process").get("foreground") or {}
    if (str(foreground.get("pid")), foreground.get("name")) != (pane.pid, pane.command):
        return
    result = rex("send-key", "-s", session, "-b", block, *(key.lower() for key in keys))
    if result.returncode:
        show_error(result.stderr or "Rex could not send the reviewed keys.")


def respond(target):
    ui.respond(target, pane_info, send_reply)


def show_error(message):
    ui.select_fzf("Back\n", "--no-input", f"--header={ui.line(message)}")


def pick(_):
    selected = ui.pick_target(SCRIPT, agent_rows)
    if not selected:
        return
    block = find_block(selected)
    if not block or not resolve(block):
        show_error("Agent pane is no longer available. Reopen the picker to refresh.")
        return
    if block.minimized:
        args = json.dumps({"layer_id": block.layer, "state": "normal", "focus": True})
        result = rex("api", "call", "-s", block.session, "session.set_layer_state", args)
    else:
        result = rex("focus", "-s", block.session, block.block)
    if not result.returncode and block.session != os.getenv("AGENT_PICKER_ORIGIN_SESSION"):
        client = os.getenv("AGENT_PICKER_REX_CLIENT")
        options = ("-C", client) if client else ()
        result = rex(*options, "do", "session.select", f"session_id={block.session}", f"window_id={block.window}")
    if result.returncode:
        show_error(result.stderr or "Rex could not focus the selected agent.")


if __name__ == "__main__":
    commands = {"pick": pick, "preview": preview, "respond": respond,
                "rows": lambda value: sys.stdout.write(agent_rows(value))}
    commands[sys.argv[1]](sys.argv[2] if len(sys.argv) > 2 else "")
