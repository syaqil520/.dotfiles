--!strict
local wm = omniwm

-- Keep the number shortcuts in settings.luau; these are extra aliases.
local workspaceAliases = { Q = 7, W = 8, E = 9, R = 10 }
for key, workspace in pairs(workspaceAliases) do
    wm.keymap.set("Option+" .. key, wm.cmd.switchWorkspace(workspace))
    wm.keymap.set("Option+Shift+" .. key, wm.cmd.moveToWorkspace(workspace))
end

wm.keymap.set("Option+Return", wm.act.launch({ "/usr/bin/open", "-n", "/Applications/Ghostty.app" }), { label = "Open Ghostty" })
wm.keymap.set("Option+T", wm.act.launch({ "/bin/sh", "-c", [[
    if /usr/bin/pgrep -x Rex >/dev/null; then
        exec '/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex' do client.window.new
    fi
    exec /usr/bin/open -a /Applications/Rex.app
]] }), { label = "Open new Rex window" })
wm.keymap.set("Option+F", wm.act.launch({ "/usr/bin/open", "-n", "/Applications/Firefox.app" }))

-- Move without changing group membership. Niri can reorder a stack vertically;
-- Dwindle swaps the whole tile (including any windows grouped in it).
wm.keymap.set("Option+Shift+H", wm.cmd.moveColumn("left"))
wm.keymap.set("Option+Shift+L", wm.cmd.moveColumn("right"))
wm.keymap.set("Option+Shift+J", function(ctx)
    if ctx.layout == "dwindle" then
        wm.dispatch(wm.cmd.moveColumn("down"))
    elseif ctx.layout == "niri" then
        wm.dispatch(wm.cmd.moveWindowDown())
    end
end, { label = "Move down without grouping" })
wm.keymap.set("Option+Shift+K", function(ctx)
    if ctx.layout == "dwindle" then
        wm.dispatch(wm.cmd.moveColumn("up"))
    elseif ctx.layout == "niri" then
        wm.dispatch(wm.cmd.moveWindowUp())
    end
end, { label = "Move up without grouping" })

-- Explicit grouping: Dwindle's Move Window groups/ungroups; Niri uses Consume/Expel.
local directions: { [string]: "left" | "down" | "up" | "right" } = {
    H = "left", J = "down", K = "up", L = "right",
}
for key, direction in pairs(directions) do
    wm.keymap.set("Control+Option+Shift+" .. key, function(ctx)
        if ctx.layout == "dwindle" then
            wm.dispatch(wm.cmd.move(direction))
        elseif ctx.layout == "niri" then
            if direction == "left" then
                wm.dispatch(wm.cmd.consumeOrExpelWindowLeft())
            elseif direction == "right" then
                wm.dispatch(wm.cmd.consumeOrExpelWindowRight())
            end
        end
    end, { label = "Group or ungroup " .. direction })
end

local function focusDirectional(ctx: ConfigContext, direction: "left" | "down" | "up" | "right", floatingOnly: boolean)
    local windows = ctx.workspaceWindows or {}
    local focused: ConfigWindowRow? = nil
    for _, window in ipairs(windows) do
        if window.id == ctx.windowId then
            focused = window
            break
        end
    end
    if not floatingOnly and (not focused or not focused.floating) then
        wm.dispatch(wm.cmd.focus(direction))
        return
    end

    local origin = if focused then focused.frame else nil
    if not origin then
        return
    end

    local x = origin.x + origin.width / 2
    local y = origin.y + origin.height / 2
    local horizontal = direction == "left" or direction == "right"
    local sign = if direction == "left" or direction == "up" then -1 else 1
    local bestId: string? = nil
    local bestScore = math.huge
    for _, window in ipairs(windows) do
        local frame = window.frame
        if window.id == ctx.windowId or not frame or not window.floating or window.minimized
            or window.visible == false or window.appHidden or window.hiddenReason then
            continue
        end
        local dx = frame.x + frame.width / 2 - x
        local dy = frame.y + frame.height / 2 - y
        local forward = sign * (if horizontal then dx else dy)
        if forward > 0 then
            local lateral = if horizontal then dy else dx
            -- Prefer windows aligned with the direction of travel.
            local score = forward * forward + 4 * lateral * lateral
            if score < bestScore then
                bestId = window.id
                bestScore = score
            end
        end
    end
    if bestId then
        wm.dispatch("window", "focus", bestId)
    end
end

for key, direction in pairs(directions) do
    wm.keymap.set("Option+" .. key, function(ctx)
        focusDirectional(ctx, direction, false)
    end, { reads = { "workspaceWindows", "frames" }, label = "Focus window " .. direction })
    wm.keymap.set("Control+Option+" .. key, function(ctx)
        focusDirectional(ctx, direction, true)
    end, { reads = { "workspaceWindows", "frames" }, label = "Focus floating window " .. direction })
end

-- Size and center selected floating windows once, when they open.
local openingWidth, openingHeight = 850, 600
local xcodeBundleId = "com.apple.dt.Xcode"
wm.on("window.open", function(event)
    for _, window in ipairs(event.windows or {}) do
        if window.id ~= event.id then
            continue
        end
        if not window.floating or window.fullscreen or window.minimized then
            return
        end
        -- Only Xcode's File > Open picker gets this size, not Settings or Welcome.
        if event.bundleId == xcodeBundleId and window.title ~= "Open" then
            return
        end
        for _, monitor in ipairs(event.monitors or {}) do
            local visible = monitor.visibleFrame
            if monitor.id == window.monitor and visible then
                -- Xcode's Open panel enforces a wider minimum on this build.
                local preferredWidth = if event.bundleId == xcodeBundleId then 870 else openingWidth
                local width = math.min(preferredWidth, visible.width)
                local height = math.min(openingHeight, visible.height)
                wm.dispatch("window", "set-floating-frame", window.id, {
                    x = math.floor(visible.x + (visible.width - width) / 2),
                    y = math.floor(visible.y + (visible.height - height) / 2),
                    width = width,
                    height = height,
                })
                return
            end
        end
        return
    end
end, {
    reads = { "windows", "monitors", "frames" },
    filter = { bundleId = { "com.apple.finder", "com.apple.Preview", "com.apple.keychainaccess", xcodeBundleId } },
})

local function resizeFocused(ctx: ConfigContext, grow: boolean)
    for _, window in ipairs(ctx.workspaceWindows or {}) do
        if window.id ~= ctx.windowId then
            continue
        end
        if window.fullscreen or window.minimized then
            return
        end
        if window.floating then
            local frame = window.frame
            if not frame then
                return
            end
            local step = if grow then 50 else -50
            local width = math.max(math.min(frame.width, 160), frame.width + step)
            local height = math.max(math.min(frame.height, 100), frame.height + step)
            if grow then
                for _, monitor in ipairs(ctx.monitors or {}) do
                    local visible = monitor.visibleFrame
                    if monitor.id == window.monitor and visible then
                        width = math.min(width, math.max(frame.width, visible.width))
                        height = math.min(height, math.max(frame.height, visible.height))
                        break
                    end
                end
            end
            if width ~= frame.width or height ~= frame.height then
                wm.dispatch("window", "set-floating-frame", window.id, { width = width, height = height })
            end
        elseif ctx.layout == "dwindle" then
            wm.dispatch(wm.cmd.resizeFocused(if grow then "grow" else "shrink"))
        elseif ctx.layout == "niri" then
            -- Match the 5 percentage-point Niri resize step in settings.luau.
            wm.dispatch("window", "set-window-secondary-span", window.id, if grow then "+5%" else "-5%")
        end
        return
    end
end

wm.keymap.set("Option+Shift+Minus", function(ctx)
    resizeFocused(ctx, false)
end, { reads = { "workspaceWindows", "monitors", "frames" }, label = "Shrink focused window" })
wm.keymap.set("Option+Shift+Equal", function(ctx)
    resizeFocused(ctx, true)
end, { reads = { "workspaceWindows", "monitors", "frames" }, label = "Grow focused window" })
