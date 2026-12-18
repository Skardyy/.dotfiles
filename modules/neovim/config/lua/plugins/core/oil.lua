-- buffer like file explorer
return {
  {
    "refractalize/oil-git-status.nvim",
    lazy = true,
    config = function()
      require("oil-git-status").setup()
    end,
  },
  {
    "stevearc/oil.nvim",
    config = function()
      require("pack").load("nvim-tree/nvim-web-devicons")

      local permission_hlgroups = {
        ["-"] = "NonText",
        ["r"] = "DiagnosticSignWarn",
        ["w"] = "DiagnosticSignError",
        ["x"] = "DiagnosticSignOk",
      }

      local oil = require("oil")
      oil.setup({
        default_file_explorer = true,
        columns = {
          {
            "permissions",
            highlight = function(permission_str)
              local hls = {}
              for i = 1, #permission_str do
                local char = permission_str:sub(i, i)
                table.insert(hls, { permission_hlgroups[char], i - 1, i })
              end
              return hls
            end,
          },
          { "size",  highlight = "Special", align = "right" },
          { "mtime", highlight = "Number" },
          {
            "icon",
            add_padding = false,
          },
        },
        win_options = {
          signcolumn = "yes:2",
        },
        view_options = {
          show_hidden = true,
        },
        confirmation = {
          border = "rounded",
        },
        cleanup_delay_ms = 0,
        keymaps = {
          ["l"] = "actions.select",
          ["<BS>"] = "actions.preview",
          ["h"] = "actions.parent",
          ["<CR>"] = function() oil.open(vim.fn.getcwd()) end,
        },
      })

      local function open_oil_cwd()
        if oil.get_current_dir() then
          oil.close()
        else
          oil.open()
          require("aerial").close()
        end
      end
      vim.keymap.set("n", "<leader>e", open_oil_cwd, { desc = "Open oil" })
    end,
  },
}
