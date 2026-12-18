return {
  {
    "folke/lazydev.nvim",
    lazy = true,
    config = function()
      require("lazydev").setup({})
    end,
  },
  {
    "neovim/nvim-lspconfig",
    lazy = true,
    config = function()
      local capabilities = require("blink.cmp").get_lsp_capabilities()
      local registry = require("mason-registry")

      for _, tools in pairs(vim.g.lang_maps) do
        local lsp = tools.lsp
        if not lsp then
          goto continue
        end

        local conf = vim.tbl_deep_extend("force", {
          capabilities = capabilities,
        }, lsp.config or {})

        if lsp.global then
          vim.lsp.config(lsp.name, conf)
          vim.lsp.enable(lsp.name)
        else
          local ok, pkg = pcall(registry.get_package, lsp.name)
          if ok then
            if pkg:is_installed() and pkg.spec.neovim then
              local name = pkg.spec.neovim.lspconfig
              vim.lsp.config(name, conf)
              vim.lsp.enable(name)
            end
          else
            print(string.format("[LSP] Mason package not found: %s", lsp.name))
          end
        end

        ::continue::
      end

      local signs = {
        Error = "",
        Warn = "",
        Hint = "",
        Info = ""
      }
      for type, icon in pairs(signs) do
        local hl = "DiagnosticSign" .. type
        vim.fn.sign_define(hl, { text = icon, texthl = hl, numhl = hl })
      end
      vim.diagnostic.config({
        virtual_text = {
          prefix = "●",
          spacing = 2,
        },
        signs = false,
        underline = true,
        update_in_insert = false,
        severity_sort = true,
        float = {
          border = "rounded",
          header = "",
        },
      })

      vim.keymap.set("n", "K", function()
        vim.lsp.buf.hover({ border = "rounded" })
      end, {})
      vim.keymap.set("n", "gd", vim.lsp.buf.definition, { desc = "Goto definition" })
      vim.keymap.set("n", "gr", vim.lsp.buf.references, { desc = "Goto references" })
      vim.keymap.set("n", "<leader>la", vim.lsp.buf.code_action, { desc = "Code action" })
      vim.keymap.set("n", "<leader>ld", vim.diagnostic.open_float, { desc = "Hover diagnostics" })
      vim.keymap.set("n", "<leader>lr", vim.lsp.buf.rename, { desc = "LSP rename" })
      vim.keymap.set("n", "<leader>lq", function()
        vim.diagnostic.setqflist({ open = false })
        vim.notify(#vim.fn.getqflist() .. " diagnostics found", vim.log.levels.INFO)
      end, { silent = true, desc = "Quick lsp fix" })
    end,
  }
}
