local options = {
  base46 = {
    theme = "onedark",
    hl_add = {
      DiagnosticUnderlineError = { undercurl = true, sp = "red" },
      DiagnosticUnderlineWarn = { undercurl = true, sp = "yellow" },
      DiagnosticUnderlineInfo = { undercurl = true, sp = "nord_blue" },
      DiagnosticUnderlineHint = { undercurl = true, sp = "green" },

      -- Snacks
      SnacksPicker = { bg = "darker_black" },
      SnacksPickerPrompt = { fg = "red", bg = "darker_black" },
      SnacksPickerInput = { bg = "darker_black" },
      SnacksPickerPreview = { bg = "darker_black" },
      SnacksPickerTitle = { fg = "black2", bg = "yellow", bold = true },
      SnacksPickerInputTitle = { fg = "black", bg = "red", bold = true },
      SnacksPickerPreviewTitle = { fg = "black", bg = "green", bold = true },
      SnacksPickerListTitle = { fg = "black", bg = "black", bold = true },
      -- SnacksInputNormal = { fg = "blue", bg = "darker_black" },
      -- Borderless
      SnacksPickerBorder = { fg = "line", bg = "darker_black" },
      SnacksPickerInputBorder = { fg = "line", bg = "darker_black" },
      SnacksPickerListBorder = { fg = "line", bg = "darker_black" },
      SnacksPickerBoxBorder = { fg = "line", bg = "darker_black" },
      SnacksPickerPreviewBorder = { fg = "line", bg = "darker_black" },
      SnacksInputBorder = { fg = "line", bg = "darker_black" },

      -- number
      CursorLineNr = { fg = "yellow" },
      LineNr = { fg = "light_grey" },

      -- RenderMarkdown
      RenderMarkdownChecked = { fg = "green" },
      RenderMarkdownTodo = { fg = "yellow" },
      RenderMarkdownBullet = { fg = "yellow" },
      RenderMarkdownInfo = { fg = "blue" },
    },
    hl_override = {
      TbBufOn = {
        fg = "#61afef",
      },
      -- NvimTreeCursorLine = {
      --   bg = "one_bg2",
      -- },
    },
    integrations = {
      "render-markdown",
      "lsp",
      "trouble",
      "mason",
      "notify",
      "whichkey",
      "blink",
      "tiny-inline-diagnostic",
      "devicons",
      "nvimtree",
    },
    changed_themes = {},
    transparency = false,
    theme_toggle = {},
  },

  ui = {
    cmp = {
      icons_left = false, -- only for non-atom styles!
      lspkind_text = true,
      style = "default", -- default/flat_light/flat_dark/atom/atom_colored
      format_colors = {
        tailwind = false, -- will work for css lsp too
        icon = "󱓻",
      },
    },

    telescope = { enabled = false, style = "borderless" }, -- borderless / bordered
    statusline = {
      enabled = true,
      theme = "default", -- default/vscode/vscode_colored/minimal
      -- default/round/block/arrow separators work only for default statusline theme
      -- round and block will work for minimal theme only
      separator_style = "default",
      order = nil,
      modules = nil,
    },

    -- lazyload it when there are 1+ buffers
    tabufline = {
      enabled = true,
      lazyload = false,
      order = { "treeOffset", "buffers", "tabs" },
      modules = nil,
    },
  },

  nvdash = { enabled = false },
  term = { enabled = false },
  lsp = { signature = false },
  cheatsheet = { enabled = false },
  mason = { pkgs = {} },
  colorify = {
    enabled = true,
    mode = "virtual", -- fg, bg, virtual
    virt_text = "󱓻 ",
    highlight = { hex = true, lspvars = true },
  },
}

local status, chadrc = pcall(require, "chadrc")
return vim.tbl_deep_extend("force", options, status and chadrc or {})
