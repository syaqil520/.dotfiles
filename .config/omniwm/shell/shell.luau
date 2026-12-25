return {
    profiles = {
        default = {
            center = {
                "workspaces",
                "scratchpads",
            },
            leading = {
                "apple-menu",
                "app-menu",
            },
            trailing = {
                "omniwm",
                "hidden-bar",
                "media",
                "bluetooth",
                "wifi",
                "volume",
                "battery-details",
                "control-center",
                "notifications",
                "clock",
            },
            workspaceBar = {
                fullWidth = true,
                showFloatingWindows = true,
                hideInNativeFullscreen = true,
                systemStatsButton = true,
                position = "overlappingMenuBar",
                windowLevel = "floating",
            },
            widgets = {
                workspaces = {
                    compact = false,
                    indicator = "pills",
                    occupiedBackground = false,
                    showColumnGroups = false,
                    hideInactiveIcons = false,
                },
                notifications = {
                    native = false,
                },
                ["battery-details"] = {
                    percent = "inside",
                },
                clock = {
                    icon = false,
                },
            },
            priority = {
                "app-menu",
                "workspaces",
                "scratchpads",
                "hidden-bar",
                "apple-menu",
                "clock",
                "control-center",
                "omniwm",
                "battery-details",
                "wifi",
                "volume",
                "notifications",
                "media",
                "bluetooth",
                "system-stats",
                "active-window",
            },
            hiddenBar = {
                enabled = true,
            },
        },
    },
}
