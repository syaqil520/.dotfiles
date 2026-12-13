return {
  "Mirsmog/real-icons.nvim",
  build = ":RealIcons install",
  opts = {
    -- real-icons does not auto-detect Rex's Kitty graphics support yet.
    backend = vim.env.TERM_PROGRAM == "rex" and "kitty" or "auto",
    integrations = {
      nvim_tree = true,
      snacks_picker = true,
      oil = true,
    },
  },
}
