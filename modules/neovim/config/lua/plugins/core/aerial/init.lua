-- plugin for having a treeview of the symbols in the current file
return {
  "stevearc/aerial.nvim",
  config = function()
    require("pack").load("nvim-tree/nvim-web-devicons")

    local opts = {
      disable_max_lines = 50000,
      disable_max_size = 10 * 1024 * 1024,
      layout = {
        default_direction = "prefer_left",
        width = 0.2,
      },
      filter_kind = {
        ["_"] = { "Class", "Module", "Constructor", "Enum",
          "Function", "Interface", "Method", "Struct" },
        kdl = false,
      },
      show_guides = true,
      open_automatic = true,
      highlight_on_hover = true,
      autojump = true,
      backends = {
        ["cpp"] = { "lsp", "treesitter" },
        ["dockerfile"] = { "dockerfile" },
      },
    }

    local auto_open_enabled = true

    opts.open_automatic = function(bufnr)
      local win_width = vim.api.nvim_win_get_width(0)
      local is_full_width = win_width >= vim.o.columns - 2
      return auto_open_enabled
          and is_full_width
          and not require("aerial.util").is_ignored_buf(bufnr)
    end

    package.preload["aerial.backends.dockerfile"] = function()
      return require("plugins.core.aerial.backends.dockerfile")
    end

    require("aerial").setup(opts)

    vim.keymap.set("n", "]s", "<cmd>AerialNext<CR>", { desc = "Next symbol" })
    vim.keymap.set("n", "[s", "<cmd>AerialPrev<CR>", { desc = "Previous symbol" })

    vim.keymap.set("n", "<leader>o", function()
      require("telescope").extensions.aerial.aerial({
        default_selection_index = 1,
      })
    end, { silent = true, desc = "Find symbols" })

    vim.keymap.set("n", "<leader>a", function()
      local aerial = require("aerial")
      if aerial.is_open() then
        auto_open_enabled = false
        aerial.close_all()
      else
        auto_open_enabled = true
        aerial.open({ focus = false })
      end
    end, { silent = true, desc = "Toggle aerial with auto-open" })
  end
}
