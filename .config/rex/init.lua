-- Match the tmux Ctrl+X shortcuts for splits, tabs, renaming, and pane zoom.
rex.bind("ctrl+x>shift+\\", "pane.split.right")
rex.bind("ctrl+x>-", "pane.split.down")
rex.bind("ctrl+x>c", "client.tab.new")
rex.bind("ctrl+x>n", "client.tab.next")
rex.bind("ctrl+x>p", "client.tab.previous")
rex.bind("ctrl+x>ctrl+n", "client.tab.next")
rex.bind("ctrl+x>ctrl+p", "client.tab.previous")
rex.bind("ctrl+x>,", "client.tab.rename")
rex.bind("ctrl+x>shift+4", "session.rename")
rex.bind("ctrl+x>m", "pane.zoom")
rex.bind("ctrl+x>=", "pane.balance")
rex.bind("ctrl+x>x", "pane.close")
rex.bind("ctrl+x>[", "pane.copy_mode.enter")

-- Close the focused macOS window, not a Rex tab or session.
rex.bind("cmd+shift+w", "client.window.close")

-- Prefix + arrows rearranges panes; prefix + H/J/K/L changes focus.
rex.bind("ctrl+x>left", "pane.move.left")
rex.bind("ctrl+x>down", "pane.move.down")
rex.bind("ctrl+x>up", "pane.move.up")
rex.bind("ctrl+x>right", "pane.move.right")

-- Prefix + < / > moves the active tab one place left / right.
local function reorder_tab(direction)
  return function(ctx)
    if not ctx.session_id then return end
    local view = assert(rex.session.view{})
    local windows = view.windows or {}
    for i, window in ipairs(windows) do
      if window.window_id == view.active_window_id then
        local target = direction == "left" and i - 1 or i + 1
        if target < 1 or target > #windows then return end
        local before = direction == "left" and windows[target].window_id
          or (windows[target + 1] and windows[target + 1].window_id)
        assert(rex.call("session.move_window", {
          session_id = ctx.session_id,
          window_id = window.window_id,
          before_window_id = before,
        }))
        return
      end
    end
  end
end

rex.action{ name = "tab_reorder_left", title = "Move Tab Left", run = reorder_tab("left") }
rex.action{ name = "tab_reorder_right", title = "Move Tab Right", run = reorder_tab("right") }
rex.bind("ctrl+x>shift+,", "tab_reorder_left")
rex.bind("ctrl+x>shift+.", "tab_reorder_right")

rex.bind("ctrl+x>h", "pane.focus.left")
rex.bind("ctrl+x>j", "pane.focus.down")
rex.bind("ctrl+x>k", "pane.focus.up")
rex.bind("ctrl+x>l", "pane.focus.right")

local home = os.getenv("HOME")
local config_home = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")
local rex_bin = os.getenv("REX_BIN_DIR")
  or (home .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS")

local function terminal_cwd(ctx)
  if not ctx.block_id then return end
  local ok, process = pcall(rex.block.call, "com.superlogical.terminal", "process", { block_id = ctx.block_id })
  local cwd = ok and process and process.foreground and process.foreground.cwd
  if cwd then return cwd end

  local pwd_ok, result = pcall(rex.block.call, "com.superlogical.terminal", "pwd", { block_id = ctx.block_id })
  local uri = pwd_ok and result and result.pwd
  local path = uri and uri:match("^file://[^/]*(/.*)$")
  return path and path:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
end

rex.action{
  name = "toggle_lazygit",
  title = "Toggle LazyGit",
  category = "Tools",
  run = function(ctx)
    local view = assert(rex.session.view{})
    local window_id = view.active_window_id
    for _, window in ipairs(view.windows) do
      if window.window_id == window_id then
        for _, layer in ipairs(window.layers) do
          if layer.kind == "floating" then
            for _, block in ipairs(layer.blocks) do
              if block.label == "LazyGit" then
                local restore = layer.state == "minimized"
                assert(rex.session.set_layer_state{
                  layer_id = layer.layer_id,
                  state = restore and "normal" or "minimized",
                  focus = restore,
                })
                return
              end
            end
          end
        end
      end
    end

    local cwd = assert(terminal_cwd(ctx), "Focus a terminal pane before opening LazyGit")
    assert(rex.session.new_layer{
      window_id = window_id,
      idempotency_key = "lazygit:" .. window_id .. ":" .. view.revision,
      bounds = { 0.025, 0.05, 0.95, 0.9 },
      focus = true,
      layout = rex.layout.block{
        label = "LazyGit",
        flavor = "com.superlogical.terminal.shell",
        options = {
          command = { "lazygit" },
          cwd = cwd,
          path_prepend = { "/opt/homebrew/bin", "/usr/local/bin" },
        },
      },
    })
  end,
}
-- Cmd+G toggles the LazyGit popup without quitting it.
rex.bind("cmd+g", "toggle_lazygit")

rex.action{
  name = "agent_pick",
  title = "Agent Picker",
  category = "Tools",
  run = function(ctx)
    local view = assert(rex.session.view{})
    local window_id = view.active_window_id
    for _, window in ipairs(view.windows) do
      if window.window_id == window_id then
        for _, layer in ipairs(window.layers) do
          if layer.kind == "floating" then
            for _, block in ipairs(layer.blocks) do
              if block.label == "Agent Picker" then
                assert(rex.session.close_layer{ layer_id = layer.layer_id })
                return
              end
            end
          end
        end
      end
    end
    assert(rex.session.new_layer{
      window_id = window_id,
      idempotency_key = "agent-picker:" .. window_id .. ":" .. view.revision,
      bounds = { 0.06, 0.11, 0.88, 0.78 },
      focus = true,
      layout = rex.layout.block{
        label = "Agent Picker",
        flavor = "com.superlogical.terminal.shell",
        options = {
          command = { "python3", config_home .. "/rex/agent-picker.py", "pick" },
          cwd = home,
          path_prepend = { rex_bin, "/opt/homebrew/bin", "/usr/local/bin" },
          env = {
            AGENT_PICKER_ORIGIN_SESSION = view.session_id,
            AGENT_PICKER_REX_CLIENT = ctx.client_id or "",
          },
        },
      },
    })
  end,
}
rex.bind("cmd+shift+a", "agent_pick")

local function last_session_state(ctx, command, session_id)
  if not ctx.client_id then return nil end
  local argv = { "/bin/sh", config_home .. "/rex/last-session.sh", command }
  if session_id then argv[#argv + 1] = session_id end
  local result, err = rex.exec(argv, {
    env = { REX_LAST_CLIENT = ctx.client_id },
    timeout = 2,
  })
  if not result or not result.ok then
    if command == "read" then return nil end -- No previous session yet.
    error((result and result.stderr ~= "" and result.stderr) or err or "Could not save last Rex session", 0)
  end
  return result.stdout:match("^([^\n]+)")
end

local function sesh_exec(ctx, cwd, ...)
  local argv = { ... }
  local result, err = rex.exec({ "/opt/homebrew/bin/sesh", ... }, {
    cwd = cwd,
    env = {
      HOME = home,
      XDG_CONFIG_HOME = config_home,
      PATH = rex_bin .. ":/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin",
      REX_BLOCK = ctx.block_id or "rex",
      SESH_REX_CLIENT = ctx.client_id or "",
    },
    timeout = 10,
  })
  if not result or not result.ok then
    local stderr = result and result.stderr
    error(stderr and stderr ~= "" and stderr or err or "sesh failed", 0)
  end
  if (argv[1] == "connect" or argv[1] == "mkdir") and ctx.session_id then
    local view = assert(rex.session.view{})
    if argv[3] ~= view.label then
      last_session_state(ctx, "record", ctx.session_id)
    end
  end
  return result.stdout
end

rex.action{
  name = "sesh_pick",
  title = "Sesh Picker",
  category = "Sessions",
  run = function(ctx)
    local view = assert(rex.session.view{})
    local window_id = view.active_window_id
    for _, window in ipairs(view.windows) do
      if window.window_id == window_id then
        for _, layer in ipairs(window.layers) do
          if layer.kind == "floating" then
            for _, block in ipairs(layer.blocks) do
              if block.label == "Sesh Picker" then
                assert(rex.session.close_layer{ layer_id = layer.layer_id })
                return
              end
            end
          end
        end
      end
    end

    local cwd = terminal_cwd(ctx)
    assert(rex.session.new_layer{
      window_id = window_id,
      -- Coalesce rapid presses that saw the same layout before the popup opened.
      idempotency_key = "sesh-picker:" .. window_id .. ":" .. view.revision,
      bounds = { 0.1, 0.15, 0.8, 0.7 },
      focus = true,
      layout = rex.layout.block{
        label = "Sesh Picker",
        flavor = "com.superlogical.terminal.shell",
        options = {
          command = { "/bin/sh", config_home .. "/rex/sesh-picker.sh" },
          cwd = cwd or home,
          path_prepend = { "/opt/homebrew/bin", "/usr/local/bin" },
          env = {
            SESH_REX_ORIGIN_BLOCK = ctx.block_id or "",
            SESH_REX_ORIGIN_SESSION = view.label or "",
            SESH_REX_ORIGIN_SESSION_ID = ctx.session_id or "",
            REX_LAST_CLIENT = ctx.client_id or "",
          },
        },
      },
    })
  end,
}
rex.bind("cmd+k", "sesh_pick")

local native_sesh_pick = dofile(config_home .. "/rex/sesh-native.lua")
rex.action{
  name = "sesh_pick_native",
  title = "Sesh Picker (Native)",
  category = "Sessions",
  run = function(ctx)
    native_sesh_pick(ctx, terminal_cwd(ctx) or home, sesh_exec)
  end,
}
rex.bind("cmd+shift+k", "sesh_pick_native")

rex.action{
  name = "sesh_last",
  title = "Switch to Last Session",
  category = "Sessions",
  run = function(ctx)
    if not ctx.session_id or not ctx.client_id then return end
    local sessions = assert(rex.call("session.list", {})).sessions or {}
    local has_other_session = false
    for _, session in ipairs(sessions) do
      if session.session_id ~= ctx.session_id then
        has_other_session = true
        break
      end
    end
    if not has_other_session then return end

    local previous = last_session_state(ctx, "read")
    if previous and previous ~= ctx.session_id then
      for _, session in ipairs(sessions) do
        if session.session_id == previous then
          last_session_state(ctx, "record", ctx.session_id)
          rex.client.queue("session.select", { session_id = previous })
          return
        end
      end
    end
    -- Keep the existing first-press behavior until a picker switch has been recorded.
    sesh_exec(ctx, nil, "last")
    last_session_state(ctx, "record", ctx.session_id)
  end,
}
rex.bind("cmd+l", "sesh_last")

-- Let Neovim or nested tmux handle navigation before Rex does.
local function navigate(direction)
  return function(ctx)
    if not ctx.session_id then
      return false
    end

    local process = rex.block.call("com.superlogical.terminal", "process", {})
    local foreground = process and process.foreground
    local name = foreground and foreground.name
    if name == "nvim" or name == "tmux" then
      return false
    end

    rex.session.focus_direction{ direction = direction, wrap = false }
    return true
  end
end

rex.bind("ctrl+h", navigate("left"))
rex.bind("ctrl+j", navigate("down"))
rex.bind("ctrl+k", navigate("up"))
rex.bind("ctrl+l", navigate("right"))

rex.action{
  name = "focus_unless_zoomed",
  title = "Focus Neighbor Unless Pane Is Zoomed",
  args = { direction = "string" },
  run = function(ctx, args)
    local view = assert(rex.session.view{})
    for _, window in ipairs(view.windows) do
      if window.window_id == view.active_window_id and window.focused_block_id == ctx.block_id then
        if window.zoomed_block_id ~= ctx.block_id and window.tiled_zoomed_block_id ~= ctx.block_id then
          assert(rex.session.focus_direction{ direction = args.direction, wrap = false })
        end
        return
      end
    end
  end,
}
