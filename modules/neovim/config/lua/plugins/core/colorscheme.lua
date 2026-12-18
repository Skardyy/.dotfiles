return {
  "Skardyy/makurai-nvim",
  -- dir = "~/Desktop/makurai-nvim", -- for  testing
  config = function()
    if not vim.g.neovide then
      require "makurai".setup({
        transparent = true,
      })
    end
    vim.cmd.colorscheme("makurai_autumn")
  end,
}
