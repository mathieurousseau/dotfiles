return {
  {
    'akinsho/flutter-tools.nvim',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'stevearc/dressing.nvim',
    },
    init = function()
      -- Registered in init so <leader>fq won't lazy-load flutter-tools when it isn't running.
      vim.keymap.set('n', '<leader>fq', function()
        local clients = vim.lsp.get_clients({ name = 'dartls' })
        if #clients == 0 then
          vim.notify('Flutter/Dart LSP is not running', vim.log.levels.INFO)
          return
        end
        for _, client in ipairs(clients) do
          client:stop()
        end
        vim.notify('Flutter/Dart LSP stopped', vim.log.levels.INFO)
      end, { desc = '[F]lutter stop LSP' })
    end,
    config = function()
      -- flutter-tools wraps `lsp.settings` inside `dart = { ... }` for dartls,
      -- so provide the flat settings table here.
      require('flutter-tools').setup({
        lsp = {
          settings = {
            lineLength = 120,
          },
        },
      })
    end,
    keys = {
      {
        '<leader>fs',
        function()
          local attached = false
          for _, buf in ipairs(vim.api.nvim_list_bufs()) do
            if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == 'dart' then
              vim.api.nvim_exec_autocmds('FileType', { buffer = buf, modeline = false })
              attached = true
            end
          end
          if attached then
            vim.notify('Flutter/Dart LSP started', vim.log.levels.INFO)
          else
            vim.notify('Flutter tools loaded (open a .dart file to attach LSP)', vim.log.levels.INFO)
          end
        end,
        desc = '[F]lutter start LSP',
      },
      { "<leader>fr", "<Cmd>FlutterReload <CR>",          desc = "[F]utter reload" },
      { "<leader>fR", "<Cmd>FlutterRestart <CR>",         desc = "[F]utter Restart" },
      { "<leader>fa", "<Cmd>FlutterAttach <CR>",          desc = "[F]utter Attach" },
      { "<leader>fp", "<Cmd>FlutterCopyProfilerUrl <CR>", desc = "[F]utter Profiler URL" },
      { "<leader>fc", "<Cmd>FlutterLogClear <CR>",        desc = "[F]utter Clear Logs" },
      { "<leader>fl", "<Cmd>FlutterLogToggle <CR>",       desc = "[F]utter Logs" },
    }
  }
}
