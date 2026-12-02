return {
  {
    "github/copilot.vim",
    cmd = "Copilot",
    init = function()
      -- Start disabled so loading on demand never auto-enables unexpectedly.
      vim.g.copilot_enabled = false

      -- Registered in init so <leader>cd won't lazy-load copilot.vim when it isn't running.
      vim.keymap.set("n", "<leader>cd", function()
        if vim.fn.exists(":Copilot") == 0 then
          vim.notify("Copilot is not running", vim.log.levels.INFO)
          return
        end

        vim.cmd("silent Copilot disable")
        vim.cmd("if !empty(copilot#RunningClient()) | call copilot#RunningClient().Close() | endif")
        vim.notify("Copilot stopped", vim.log.levels.INFO)
      end, { desc = "[C]opilot disable/stop" })
    end,
    keys = {
      {
        "<leader>cc",
        function()
          vim.cmd("silent Copilot enable")
          vim.notify("Copilot enabled", vim.log.levels.INFO)
        end,
        desc = "[C]opilot enable",
      },
    },
  },
}
