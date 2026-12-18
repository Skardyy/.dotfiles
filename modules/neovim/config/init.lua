require("options")
require("keybinds")
require("autocommands")

vim.loader.enable()
require("pack").load_files({
  -- core
  "plugins.core.colorscheme",
  "plugins.core.completions",
  "plugins.core.formatting",
  "plugins.core.lint",
  "plugins.core.lsp-config",
  "plugins.core.mason",
  "plugins.core.oil",
  "plugins.core.snips",
  "plugins.core.statusline",
  "plugins.core.telescope",
  "plugins.core.treesitter",
  "plugins.core.aerial",

  -- sugar
  "plugins.sugar.autopairs",
  "plugins.sugar.closetag",
  "plugins.sugar.colorize",
  "plugins.sugar.compile-time",
  "plugins.sugar.markdown",

  -- git
  "plugins.git.diffview",
  "plugins.git.gitsigns",
})
