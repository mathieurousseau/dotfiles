-- Width stages cycled by <c-g>: default (cli.win.split.width) -> 100% -> 30%.
local STAGE_DEFAULT, STAGE_FULL, STAGE_SMALL = 1, 2, 3
local sidekick_stage = STAGE_DEFAULT

local DEFAULT_OLLAMA_CONTEXT_TOKENS = 64 * 1024
local opencode_process = vim.regex([[\v^(\S*/)?opencode(\s|$)]])

local function is_opencode_strata(proc)
  return proc.env and proc.env.SIDEKICK_OPENCODE_STRATA == "1"
end

local function model_context_tokens(model)
  if model:match(":cloud$") then
    return nil
  end

  local ctx_k = tonumber(model:match("[:%-](%d+)[kK]$") or model:match("-(%d+)[kK]:"))
  if ctx_k and ctx_k > 0 then
    return ctx_k * 1024
  end

  return DEFAULT_OLLAMA_CONTEXT_TOKENS
end

local function format_context_tokens(tokens)
  if tokens % 1024 == 0 then
    return ("%dk context"):format(tokens / 1024)
  end
  return ("%d context"):format(tokens)
end

local function list_ollama_models()
  local lines = vim.fn.systemlist({ "ollama", "list" })
  if vim.v.shell_error ~= 0 then
    return nil, table.concat(lines, "\n")
  end

  local models = {}
  for index, line in ipairs(lines) do
    local model = line:match("^(%S+)")
    if index > 1 and model then
      models[#models + 1] = {
        name = model,
        context_tokens = model_context_tokens(model),
      }
    end
  end

  return models
end

local function configure_opencode_ollama_context()
  local opencode = require("sidekick.config").cli.tools.opencode
  local models = list_ollama_models()
  local ollama_models = {}

  for _, model in ipairs(models or {}) do
    if model.context_tokens then
      ollama_models[model.name] = {
        limit = { context = model.context_tokens },
      }
    end
  end

  opencode.env = vim.deepcopy(opencode.env or {})
  if next(ollama_models) ~= nil then
    -- OpenCode's background service ignores OPENCODE_CONFIG_CONTENT, so use
    -- --standalone to apply per-model Ollama context overrides.
    opencode.cmd = { "opencode", "--standalone" }
    opencode.env.OPENCODE_CONFIG_CONTENT = vim.json.encode({
      providers = {
        ollama = {
          models = ollama_models,
        },
      },
    })
  else
    opencode.cmd = nil
    opencode.env.OPENCODE_CONFIG_CONTENT = nil
  end
end

local function toggle_opencode()
  if #require("sidekick.cli.state").get({ name = "opencode", attached = true }) == 0 then
    configure_opencode_ollama_context()
  end
  require("sidekick.cli").toggle({ name = "opencode", focus = true })
end

local function select_claude_model()
  local cli = require("sidekick.cli")

  -- Once a session exists, keep <leader>ac useful as a regular toggle. Exit
  -- that Claude session before using the picker to start a different model.
  if #require("sidekick.cli.state").get({ name = "claude", attached = true }) > 0 then
    cli.toggle({ name = "claude", focus = true })
    return
  end

  local models, err = list_ollama_models()
  if not models then
    vim.notify("Could not list Ollama models:\n" .. err, vim.log.levels.ERROR)
    return
  end

  if #models == 0 then
    vim.notify("Ollama has no installed models", vim.log.levels.WARN)
    return
  end

  vim.ui.select(models, {
    prompt = "Claude model: ",
    format_item = function(model)
      if not model.context_tokens then
        return model.name
      end
      return ("%s (%s)"):format(model.name, format_context_tokens(model.context_tokens))
    end,
  }, function(model)
    if not model then
      return
    end

    local claude = require("sidekick.config").cli.tools.claude
    claude.cmd = {
      "ollama",
      "launch",
      "claude",
      "--model",
      model.name,
    }
    claude.env = vim.deepcopy(claude.env or {})
    claude.env.CLAUDE_CODE_MAX_CONTEXT_TOKENS = model.context_tokens and tostring(model.context_tokens) or nil
    cli.toggle({ name = "claude", focus = true })
  end)
end

local function select_sidekick_cli()
  require("sidekick.cli").select({
    focus = true,
    cb = function(state)
      if not state then
        return
      end

      if state.tool.name == "claude" and not state.attached then
        select_claude_model()
        return
      end

      if state.tool.name == "opencode" and not state.session then
        configure_opencode_ollama_context()
      end

      require("sidekick.cli.state").attach(state, { show = true, focus = true })
    end,
  })
end

local function toggle_or_select_sidekick_cli()
  local attached = require("sidekick.cli.state").get({ attached = true, terminal = true })
  if #attached == 0 then
    select_sidekick_cli()
  else
    require("sidekick.cli").toggle()
  end
end

local function sidekick_terminal()
  for _, state in ipairs(require("sidekick.cli.state").get({ attached = true, terminal = true })) do
    if state.terminal then
      return state.terminal
    end
  end
end

local function set_sidekick_width(win, stage)
  if stage == STAGE_FULL then
    vim.api.nvim_win_call(win, function()
      vim.cmd("vertical resize 999")
    end)
  elseif stage == STAGE_SMALL then
    vim.api.nvim_win_set_width(win, math.floor(vim.o.columns * 0.3))
  else
    -- Same fraction-or-columns rule the plugin applies in `open_win`.
    local width = require("sidekick.config").cli.win.split.width
    vim.api.nvim_win_set_width(win, width <= 1 and math.floor(vim.o.columns * width) or width)
  end
end

local function cycle_sidekick_width()
  -- Sample before showing: State.with reopens a hidden pane, so checking
  -- afterwards can no longer tell whether this press was an open or a resize.
  local terminal = sidekick_terminal()
  local was_open = terminal ~= nil and terminal:is_open()

  -- State.with defers to after attach/show, unlike cli.show which returns
  -- before the window exists.
  require("sidekick.cli.state").with(function(state)
    local term = state.terminal
    if not term or not term:is_open() or require("sidekick.config").cli.win.layout == "float" then
      return
    end

    if not was_open then
      sidekick_stage = STAGE_DEFAULT -- just opened at split.width; nothing to resize
      return
    end

    sidekick_stage = sidekick_stage % STAGE_SMALL + 1
    set_sidekick_width(term.win, sidekick_stage)
  end, { attach = true, show = true, focus = true })
end

return {
  "folke/sidekick.nvim",
  init = function()
    local group = vim.api.nvim_create_augroup("custom_sidekick_shift_enter", { clear = true })

    vim.api.nvim_create_autocmd("FileType", {
      group = group,
      pattern = "sidekick_terminal",
      callback = function(args)
        vim.schedule(function()
          if not vim.api.nvim_buf_is_valid(args.buf) then
            return
          end

          local tool = vim.b[args.buf].sidekick_cli
          if type(tool) ~= "table" then
            return
          end

          -- Codex wants a literal newline. Grok recommends Alt+Enter as the
          -- reliable newline fallback inside tmux. Claude expects the kitty
          -- keyboard protocol encoding for Shift+Enter.
          local seq = tool.name == "codex" and "\n"
              or tool.name == "grok" and "\x1b\r"
              or "\x1b[13;2u"

          vim.keymap.set("t", "<S-CR>", function()
            local job = vim.b[args.buf].terminal_job_id
            if job then
              vim.api.nvim_chan_send(job, seq)
            end
          end, { buffer = args.buf, desc = "Sidekick newline" })
        end)
      end,
    })

    -- tmux 3.8 sends CSI 14t on attach/resize; libvterm never replies, leaving
    -- tmux holding every lone <Esc> for 500ms. Reply CSI 4;0;0t once per size change.
    vim.api.nvim_set_decoration_provider(vim.api.nvim_create_namespace("custom_sidekick_tmux_esc_fix"), {
      on_win = function(_, win, buf)
        local tool = vim.b[buf].sidekick_cli
        local job = tool and vim.b[buf].terminal_job_id
        if not job or type(tool) ~= "table" or type(tool.cmd) ~= "table" or tool.cmd[1] ~= "tmux" then
          return
        end
        local size = vim.api.nvim_win_get_width(win) .. "x" .. vim.api.nvim_win_get_height(win)
        if vim.b[buf]._tmux_size == size then
          return
        end
        local gen = (vim.b[buf]._tmux_gen or 0) + 1
        vim.b[buf]._tmux_size, vim.b[buf]._tmux_gen = size, gen
        vim.defer_fn(function()
          if vim.api.nvim_buf_is_valid(buf) and vim.b[buf]._tmux_gen == gen then
            pcall(vim.api.nvim_chan_send, job, "\x1b[4;0;0t")
          end
        end, 100)
      end,
    })
  end,
  opts = {
    -- add any options here
    cli = {
      win = {
        -- <= 1 is treated as a fraction of `vim.o.columns`, so 0.5 == 50%.
        split = { width = 0.5 },
        -- keys = {
        --   nav_down = false,
        -- },
      },
      mux = {
        backend = "tmux",
        enabled = true,
      },
      prompts = {
        -- Claude Code slash command; sidekick inserts without submitting, so
        -- this lands in the input for you to send.
        pr_review = "/responding-to-pr-comments",
      },
      tools = {
        claude = {
          native_scroll = true,
        },
        opencode = {
          -- Use OpenCode's model picker for configured providers, including llama.cpp.
          is_proc = function(_, proc)
            return opencode_process:match_str(proc.cmd) ~= nil and not is_opencode_strata(proc)
          end,
        },
        ["oc-ollama"] = {
          -- Ollama preloads the selected model and passes its allocated context to OpenCode.
          cmd = { "ollama", "launch", "opencode" },
          is_proc = [[\v^(\S*/)?ollama launch opencode(\s|$)]],
          native_scroll = true,
          env = { OPENCODE_THEME = "system" },
          keys = { prompt = { "<a-p>", "prompt" } },
        },
        ["oc-strata"] = {
          cmd = { "python3", vim.fn.stdpath("config") .. "/scripts/opencode-strata.py" },
          is_proc = function(_, proc)
            return opencode_process:match_str(proc.cmd) ~= nil and is_opencode_strata(proc)
          end,
          native_scroll = true,
          env = { OPENCODE_THEME = "system" },
          keys = { prompt = { "<a-p>", "prompt" } },
        },
        codex = {
          native_scroll = true,
        },
        grok = {
          native_scroll = true,
        },
        antigravity = {
          cmd = { "agy" }, native_scroll = true
        },

      },
    },
  },
  keys = {
    {
      "<tab>",
      function()
        -- if there is a next edit, jump to it, otherwise apply it if any
        if not require("sidekick").nes_jump_or_apply() then
          return "<Tab>" -- fallback to normal tab
        end
      end,
      expr = true,
      desc = "Goto/Apply Next Edit Suggestion",
    },
    {
      "<c-,>",
      toggle_or_select_sidekick_cli,
      desc = "Sidekick Toggle",
      mode = { "n", "t", "i", "x" },
    },
    {
      "<c-g>",
      cycle_sidekick_width,
      desc = "Sidekick Cycle Width (default/50%/100%)",
      mode = { "n", "t" },
    },
    {
      "<leader>aa",
      function() require("sidekick.nes").update() end,
      desc = "Sidekick next NES",
    },
    {
      "<leader>as",
      select_sidekick_cli,
      -- Or to select only installed tools:
      -- require("sidekick.cli").select({ filter = { installed = true } })
      desc = "Select CLI",
    },
    {
      "<leader>ad",
      function() require("sidekick.cli").close() end,
      desc = "Detach a CLI Session",
    },
    {
      "<leader>at",
      function() require("sidekick.cli").send({ msg = "{this}" }) end,
      mode = { "x", "n" },
      desc = "Send This",
    },
    {
      "<leader>af",
      function() require("sidekick.cli").send({ msg = "{file}" }) end,
      desc = "Send File",
    },
    {
      "<leader>av",
      function() require("sidekick.cli").send({ msg = "{selection}" }) end,
      mode = { "x" },
      desc = "Send Visual Selection",
    },
    {
      "<leader>ap",
      function() require("sidekick.cli").prompt() end,
      mode = { "n", "x" },
      desc = "Sidekick Select Prompt",
    },
    -- Example of a keybinding to open Claude directly
    {
      "<leader>ac",
      select_claude_model,
      desc = "Sidekick Select/Toggle Claude",
    },
    {
      "<leader>ao",
      toggle_opencode,
      desc = "Sidekick Select/Toggle OpenCode",
    },
    {
      "<leader>ar",
      function() require("sidekick.cli").toggle({ name = "oc-strata", focus = true }) end,
      desc = "Sidekick Toggle OpenCode with Strata",
    },
  },
}
