-- Native counterpart to the floating Sesh picker. Rex owns the palette styling.
local home = os.getenv("HOME")
local max_items = 2000
local sources = {
  tmux = "running", running = "running", rex = "running",
  config = "saved", zoxide = "zoxide",
}
local filters = {
  { id = "running", title = "Running Sessions", icon = "terminal" },
  { id = "saved", title = "Saved Sessions", icon = "gear" },
  { id = "zoxide", title = "Zoxide History", icon = "clock" },
}
local labels = { running = "Running", saved = "Saved", zoxide = "Zoxide" }
local icons = { running = "terminal", saved = "gear", zoxide = "folder" }

local function short_path(path)
  if path == home then return "~" end
  if path and path:sub(1, #home + 1) == home .. "/" then
    return "~" .. path:sub(#home + 1)
  end
  return path
end

local function resolve_path(scope, text)
  if text == "~" then return home end
  if text:sub(1, 2) == "~/" then return home .. text:sub(2) end
  if text:sub(1, 1) == "/" then return text end
  return scope:gsub("/$", "") .. "/" .. text
end

local function pick(opts)
  local answer, reason, detail = rex.ui.pick(opts)
  if answer == nil and reason ~= "cancelled" then
    error("Sesh picker: " .. tostring(detail or reason), 0)
  end
  return answer
end

local function exec(argv)
  local result, err = rex.exec(argv, { timeout = 10 })
  if not result or not result.ok then
    local stderr = result and result.stderr
    error(stderr and stderr ~= "" and stderr or err or "Sesh picker command failed", 0)
  end
  return result.stdout
end

local function open_path(ctx, cwd, sesh_exec, path)
  local kind = exec({ "/bin/sh", "-c", [[
if [ -d "$1" ]; then printf directory
elif [ -e "${1%/}" ] || [ -L "${1%/}" ]; then printf file
else printf missing
fi
]], "sh", path })
  if kind == "directory" then
    sesh_exec(ctx, cwd, "connect", "--", path)
    return true
  end
  if kind == "file" then error("Not a directory: " .. path, 0) end
  if pick{
    title = "Create directory?",
    items = {
      { id = "cancel", title = "Cancel" },
      { id = "create", title = "Create Directory and Open Session", subtitle = short_path(path), icon = "plus" },
    },
  } == "create" then
    sesh_exec(ctx, cwd, "mkdir", "--", path)
    return true
  end
  return false
end

local function find_directory(ctx, cwd, sesh_exec)
  local history = { home }
  while true do
    local scope = history[#history]
    local items = {
      { id = "open", title = "Open This Folder", subtitle = short_path(scope), icon = "terminal" },
      { id = "back", title = #history > 1 and "Back to Parent Search" or "Back to Sessions" },
    }
    local paths = {}
    local output = exec({ "/opt/homebrew/bin/fd", "-H", "-d", "2", "-t", "d", "-E", ".Trash",
      "--base-directory", scope, "--max-results", tostring(max_items - #items), "--format", "{}", "--print0", "." })
    for relative in output:gmatch("[^%z]+") do
      local id = "folder:" .. #items
      paths[id] = resolve_path(scope, relative)
      items[#items + 1] = { id = id, title = relative, icon = "folder", detail = "Browse" }
    end
    local choice = pick{
      title = "Find · " .. short_path(scope),
      placeholder = "Fuzzy-search folders or type a path to open or create",
      items = items,
      allow_other = true,
    }
    if choice == nil then return "cancel" end
    if choice == "open" then
      sesh_exec(ctx, cwd, "connect", "--", scope)
      return "done"
    elseif choice == "back" then
      if #history == 1 then return "back" end
      history[#history] = nil
    elseif type(choice) == "table" then
      if choice.text and choice.text ~= "" and open_path(ctx, cwd, sesh_exec, resolve_path(scope, choice.text)) then
        return "done"
      end
    elseif paths[choice] then
      history[#history + 1] = paths[choice]
    end
  end
end

local function session_rows(sessions, mode)
  local items, targets, seen = {}, {}, {}
  if not mode then
    for _, filter in ipairs(filters) do items[#items + 1] = filter end
    items[#items + 1] = { id = "find", title = "Find or Create Directory", icon = "folder", detail = "Browse" }
  else
    items[1] = { id = "back", title = "Back to All Sessions" }
  end
  for _, session in ipairs(sessions) do
    if #items == max_items then break end
    local source = sources[session.Src]
    local name = session.Name
    if name and name ~= "" and not seen[name] and (not mode or mode == source) then
      seen[name] = true
      local id = "session:" .. #items
      targets[id] = name
      items[#items + 1] = {
        id = id,
        title = name,
        subtitle = session.Path ~= name and session.Path ~= "" and short_path(session.Path) or nil,
        icon = icons[source] or "tag",
        detail = labels[source] or session.Src,
      }
    end
  end
  return items, targets
end

return function(ctx, cwd, sesh_exec)
  local sessions = assert(rex.json.decode(sesh_exec(ctx, cwd, "list", "--json", "--no-cache")))
  local mode
  while true do
    local items, targets = session_rows(sessions, mode)
    local choice = pick{
      title = mode and "Sesh · " .. labels[mode] or "Sesh · All Sessions",
      placeholder = "Filter sessions or enter an existing path",
      items = items,
      allow_other = true,
    }
    if choice == nil then return end
    if choice == "back" then
      mode = nil
    elseif choice == "find" then
      if find_directory(ctx, cwd, sesh_exec) ~= "back" then return end
    elseif type(choice) == "table" then
      if choice.text and choice.text ~= "" then
        sesh_exec(ctx, cwd, "connect", "--", choice.text)
        return
      end
    elseif targets[choice] then
      sesh_exec(ctx, cwd, "connect", "--", targets[choice])
      return
    elseif labels[choice] then
      mode = choice
    end
  end
end
