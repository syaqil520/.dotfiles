return {
    profiles = {
        default = {
            center = {
                "workspaces",
                "scratchpads",
            },
            leading = {},
            trailing = {
            },
            workspaceBar = {
                fullWidth = false,
                showFloatingWindows = true,
                hideInNativeFullscreen = true,
                systemStatsButton = true,
                position = "overlappingMenuBar",
            },
            widgets = {
                workspaces = {
                    compact = false,
                    indicator = "pills",
                    occupiedBackground = false,
                    showColumnGroups = false,
                },
                notifications = {
                    native = false,
                },
                ["battery-details"] = {
                    percent = "inside",
                },
            },
            priority = {
                "workspaces",
                "scratchpads",
                "hidden-bar",
                "app-menu",
                "apple-menu",
                "clock",
                "control-center",
                "omniwm",
                "battery-details",
                "wifi",
                "volume",
                "notifications",
                "system-stats",
                "media",
                "active-window",
            },
            hiddenBar = {
                enabled = true,
            },
        },
    },
}
