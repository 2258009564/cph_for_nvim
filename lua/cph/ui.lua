local M = {}

local utils = require("cph.utils")

M._state = {
  buf = nil,
  win = nil,
  results = nil,
  problem_name = "",
  src_path = "",
  expanded = {},
  cursor_idx = 1,
  src_buf = nil,
  src_win = nil,
  running = false,
  _error = nil,
}
M._test_lines = {}
M._render_meta = {}
M._ns = nil

local function get_config()
  return require("cph.config").config
end

--------------------------------------------------------------------------------
-- Highlights
--------------------------------------------------------------------------------
local function define_highlights()
  local groups = {
    CphPass     = { fg = "#50fa7b", bold = true },
    CphFail     = { fg = "#ff5555", bold = true },
    CphWarn     = { fg = "#f1fa8c", bold = true },
    CphHeader   = { fg = "#8be9fd", bold = true },
    CphAllPass  = { fg = "#50fa7b", bold = true },
    CphAnyFail  = { fg = "#ff5555", bold = true },
    CphInput    = { fg = "#bd93f9" },
    CphExpected = { fg = "#50fa7b" },
    CphActual   = { fg = "#ff79c6" },
    CphLabel    = { fg = "#8be9fd", bold = true },
    CphValue    = { fg = "#f8f8f2" },
    CphDiffAdd  = { fg = "#50fa7b" },
    CphDiffDel  = { fg = "#ff5555" },
    CphSep      = { fg = "#44475a" },
    CphBorder   = { fg = "#6272a4" },
    CphIcon     = { fg = "#f8f8f2" },
    CphHelp     = { fg = "#6272a4" },
    CphKey      = { fg = "#bd93f9", bold = true },
    CphSelected = { bg = "#44475a" },
    CphExpanded = { bold = true },
  }
  for name, opts in pairs(groups) do
    vim.api.nvim_set_hl(0, name, opts)
  end
  M._ns = vim.api.nvim_create_namespace("cph_tui")
end

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------
local function truncate_lines(text, max_lines)
  if not text or text == "" then
    return { "" }
  end
  local lines = vim.split(text, "\n")
  local out = {}
  for _, l in ipairs(lines) do
    if l ~= "" then
      table.insert(out, l)
    end
  end
  if #out == 0 then
    return { "" }
  end
  if #out > max_lines then
    local truncated = { unpack(out, 1, max_lines) }
    table.insert(truncated, "... (" .. (#out - max_lines) .. " more lines)")
    return truncated
  end
  return out
end

local function format_ms(ms)
  if not ms then return "?" end
  if ms >= 10000 then
    return string.format("%.0fms", ms)
  elseif ms >= 1000 then
    return string.format("%.1fms", ms)
  else
    return string.format("%.0fms", ms)
  end
end

local SEP_H = "\u{2500}"  -- ─
local SEP_V = "\u{2502}"  -- │
local DOT   = "\u{00B7}"  -- ·
local ICON_R = "\u{25B8}"  -- ▸ collapsed
local ICON_D = "\u{25BE}"  -- ▾ expanded
local CHECK  = "\u{2713}"  -- ✓
local CROSS  = "\u{2717}"  -- ✗
local TIMER  = "\u{23F1}"  -- ⏱

--------------------------------------------------------------------------------
-- Render
--------------------------------------------------------------------------------
local function render()
  local state = M._state
  local results = state.results
  if not results then return end

  local cfg = get_config()
  local max_detail = cfg.ui.max_detail_lines or 20
  local win_width = 80
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    win_width = vim.api.nvim_win_get_width(state.win)
  end

  local lines = {}
  M._test_lines = {}
  M._render_meta = {}

  local total = #results
  local passed = 0
  local failed = 0
  for _, r in ipairs(results) do
    if r.pass then
      passed = passed + 1
    else
      failed = failed + 1
    end
  end

  local all_pass = (failed == 0)

  table.insert(lines, string.rep(SEP_H, win_width))
  local header_left = "  CPH " .. SEP_V .. " " .. state.problem_name
  local status_text
  if state.running then
    status_text = "... "
  elseif all_pass then
    status_text = CHECK .. " " .. passed .. "/" .. total
  else
    status_text = CROSS .. " " .. passed .. "/" .. total .. " passed"
  end
  local avail = win_width - #header_left - #status_text
  if avail < 2 then avail = 2 end
  local header_line = header_left .. string.rep(" ", avail) .. status_text
  M._render_meta.status_col = #header_left + avail
  M._render_meta.all_pass = all_pass
  table.insert(lines, header_line)

  table.insert(lines, string.rep(SEP_H, win_width))

  table.insert(lines, "")
  for i, r in ipairs(results) do
    local icon, status_label
    if r.timed_out then
      icon = TIMER
      status_label = "Time Limit Exceeded"
    elseif r.pass then
      icon = CHECK
      status_label = "Passed"
    else
      icon = CROSS
      status_label = "Wrong Answer"
    end

    local expand_icon = state.expanded[i] and ICON_D or ICON_R
    local test_line = "  " .. expand_icon .. " " .. icon .. " Test " .. i .. "  " .. status_label
    local time_str = format_ms(r.time_ms or (r.timed_out and 10000 or nil))
    local pad = win_width - #test_line - #time_str - 2
    if pad < 2 then pad = 2 end
    test_line = test_line .. string.rep(" ", pad) .. time_str

    M._test_lines[i] = #lines + 1
    table.insert(lines, test_line)

    if state.expanded[i] then
      local indent = "     "
      local label_width = 9
      local label_fmt = "%-" .. label_width .. "s"
      local sep = SEP_V

      local input_lines = truncate_lines(r.input, max_detail)
      table.insert(lines, indent .. string.format(label_fmt, "Input") .. " " .. sep .. " " .. input_lines[1])
      for j = 2, #input_lines do
        table.insert(lines, indent .. string.rep(" ", label_width) .. " " .. sep .. " " .. input_lines[j])
      end

      local exp_lines = truncate_lines(r.expected, max_detail)
      table.insert(lines, indent .. string.format(label_fmt, "Expected") .. " " .. sep .. " " .. exp_lines[1])
      for j = 2, #exp_lines do
        table.insert(lines, indent .. string.rep(" ", label_width) .. " " .. sep .. " " .. exp_lines[j])
      end

      local act_lines = truncate_lines(r.actual, max_detail)
      table.insert(lines, indent .. string.format(label_fmt, "Received") .. " " .. sep .. " " .. act_lines[1])
      for j = 2, #act_lines do
        table.insert(lines, indent .. string.rep(" ", label_width) .. " " .. sep .. " " .. act_lines[j])
      end

      if r.stderr and r.stderr ~= "" then
        local err_lines = truncate_lines(r.stderr, max_detail)
        table.insert(lines, indent .. string.format(label_fmt, "Stderr") .. " " .. sep .. " " .. err_lines[1])
        for j = 2, #err_lines do
          table.insert(lines, indent .. string.rep(" ", label_width) .. " " .. sep .. " " .. err_lines[j])
        end
      end

      if i < total then
        local dot_len = win_width - 6
        if dot_len < 4 then dot_len = 4 end
        table.insert(lines, indent .. string.rep(DOT, dot_len))
      end
    end
  end

  table.insert(lines, "")

  local help_text
  if state.running then
    help_text = "Running tests..."
  else
    help_text = "j/k move " .. DOT .. " Enter expand " .. DOT .. " r run " .. DOT .. " a all " .. DOT .. " n new " .. DOT .. " e edit " .. DOT .. " d del " .. DOT .. " q quit"
  end
  local help_len = #help_text
  local border_budget = win_width - help_len - 4
  if border_budget < 4 then border_budget = 4 end
  local left_b = math.floor(border_budget / 2)
  local right_b = border_budget - left_b
  local help_line = string.rep(SEP_H, left_b + 2) .. " " .. help_text .. " " .. string.rep(SEP_H, right_b + 2)
  M._render_meta.help_left_border = left_b + 2
  M._render_meta.help_text = help_text
  table.insert(lines, help_line)

  if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
    vim.api.nvim_buf_set_option(state.buf, "modifiable", true)
    vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
    vim.api.nvim_buf_set_option(state.buf, "modifiable", false)

    M.apply_highlights()

    if state.win and vim.api.nvim_win_is_valid(state.win) then
      local cursor_line = M._test_lines[state.cursor_idx]
      if cursor_line then
        vim.api.nvim_win_set_cursor(state.win, { cursor_line, 0 })
      end
    end
  end
end

--------------------------------------------------------------------------------
-- Apply highlights
--------------------------------------------------------------------------------
function M.apply_highlights()
  local state = M._state
  if not state.buf or not vim.api.nvim_buf_is_valid(state.buf) then return end
  if not M._ns then return end

  vim.api.nvim_buf_clear_namespace(state.buf, M._ns, 0, -1)

  local results = state.results
  if not results then return end

  local buf = state.buf
  local line_count = vim.api.nvim_buf_line_count(buf)
  local meta = M._render_meta

  if line_count >= 1 then
    vim.api.nvim_buf_set_extmark(buf, M._ns, 0, 0, {
      end_col = 0, end_row = 1, hl_group = "CphBorder", hl_eol = true,
    })
  end

  if line_count >= 2 then
    vim.api.nvim_buf_set_extmark(buf, M._ns, 1, 0, {
      end_col = 0, end_row = 2, hl_group = "CphHeader", hl_eol = true,
    })
    local status_col = meta.status_col or 60
    local status_hl = state.running and "CphWarn" or (meta.all_pass and "CphAllPass" or "CphAnyFail")
    vim.api.nvim_buf_set_extmark(buf, M._ns, 1, status_col, {
      end_col = 0, end_row = 2, hl_group = status_hl, hl_eol = true,
    })
  end

  if line_count >= 3 then
    vim.api.nvim_buf_set_extmark(buf, M._ns, 2, 0, {
      end_col = 0, end_row = 3, hl_group = "CphBorder", hl_eol = true,
    })
  end

  for i, r in ipairs(results) do
    local line_num = M._test_lines[i]
    if line_num and line_num <= line_count then
      local ln = line_num - 1

      local hl_group
      if r.timed_out then
        hl_group = "CphWarn"
      elseif r.pass then
        hl_group = "CphPass"
      else
        hl_group = "CphFail"
      end

      vim.api.nvim_buf_set_extmark(buf, M._ns, ln, 0, {
        end_col = 0, end_row = ln + 1, hl_group = hl_group, hl_eol = true,
      })

      if state.cursor_idx == i then
        vim.api.nvim_buf_set_extmark(buf, M._ns, ln, 0, {
          end_col = 0, end_row = ln + 1, hl_group = "CphSelected", hl_eol = true,
        })
      end

      if state.expanded[i] then
        local next_test_line = M._test_lines[i + 1]
        local detail_end
        if next_test_line then
          detail_end = next_test_line - 2
        else
          detail_end = line_count - 3
        end
        if detail_end < ln + 1 then detail_end = line_count - 1 end

        local is_fail = not r.pass
        local current_section = nil

        for dl = ln + 1, detail_end do
          if dl >= line_count then break end
          local line_text = vim.api.nvim_buf_get_lines(buf, dl, dl + 1, false)[1] or ""

          local new_section = nil
          if line_text:match("^%s*Input") then
            new_section = "input"
          elseif line_text:match("^%s*Expected") then
            new_section = "expected"
          elseif line_text:match("^%s*Received") then
            new_section = "received"
          elseif line_text:match("^%s*Stderr") then
            new_section = "stderr"
          end

          if line_text:match("^%s*" .. DOT) then
            vim.api.nvim_buf_set_extmark(buf, M._ns, dl, 0, {
              end_col = 0, end_row = dl + 1, hl_group = "CphBorder", hl_eol = true,
            })
          elseif new_section or current_section then
            if new_section then
              current_section = new_section
            end

            local sep_col = line_text:find(SEP_V, 1, true)
            if sep_col then
              if new_section then
                vim.api.nvim_buf_set_extmark(buf, M._ns, dl, 5, {
                  end_col = 14, hl_group = "CphLabel",
                })
              end

              vim.api.nvim_buf_set_extmark(buf, M._ns, dl, sep_col, {
                end_col = sep_col + 1, hl_group = "CphSep",
              })

              local val_hl
              if current_section == "input" then
                val_hl = "CphInput"
              elseif current_section == "expected" then
                val_hl = is_fail and "CphDiffAdd" or "CphExpected"
              elseif current_section == "received" then
                val_hl = is_fail and "CphDiffDel" or "CphActual"
              elseif current_section == "stderr" then
                val_hl = "CphFail"
              else
                val_hl = "CphValue"
              end
              vim.api.nvim_buf_set_extmark(buf, M._ns, dl, sep_col + 2, {
                end_col = 0, end_row = dl + 1, hl_group = val_hl, hl_eol = true,
              })
            end
          end
        end
      end
    end
  end

  if line_count >= 1 then
    local last_ln = line_count - 1
    vim.api.nvim_buf_set_extmark(buf, M._ns, last_ln, 0, {
      end_col = 0, end_row = line_count, hl_group = "CphBorder", hl_eol = true,
    })
    local text_start = (meta.help_left_border or 3) + 1
    local help_len = #(meta.help_text or "")
    if help_len > 0 then
      vim.api.nvim_buf_set_extmark(buf, M._ns, last_ln, text_start, {
        end_col = text_start + help_len, hl_group = "CphHelp",
      })
    end
  end
end

--------------------------------------------------------------------------------
-- Open split
--------------------------------------------------------------------------------
local function open_split()
  local state = M._state
  local cfg = get_config()

  state.src_win = vim.api.nvim_get_current_win()
  state.src_buf = vim.api.nvim_get_current_buf()

  if cfg.ui.split_position == "right" then
    local size = math.floor(vim.o.columns * cfg.ui.split_size)
    vim.cmd("belowright " .. size .. "vsplit new")
  else
    local size = math.floor(vim.o.lines * cfg.ui.split_size)
    vim.cmd("belowright " .. size .. "split new")
  end

  local buf = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()

  vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
  vim.api.nvim_set_option_value("swapfile", false, { buf = buf })

  vim.api.nvim_set_option_value("cursorcolumn", false, { win = win })
  vim.api.nvim_set_option_value("cursorline", true, { win = win })
  vim.api.nvim_set_option_value("number", false, { win = win })
  vim.api.nvim_set_option_value("relativenumber", false, { win = win })
  vim.api.nvim_set_option_value("signcolumn", "no", { win = win })
  vim.api.nvim_set_option_value("winfixheight", true, { win = win })
  vim.api.nvim_set_option_value("winfixwidth", true, { win = win })
  vim.api.nvim_set_option_value("wrap", false, { win = win })

  state.buf = buf
  state.win = win

  return buf
end

--------------------------------------------------------------------------------
-- Keymaps
--------------------------------------------------------------------------------
local function setup_keymaps(buf)
  local opts = { buffer = buf, nowait = true, silent = true }

  vim.keymap.set("n", "j", function() M._navigate(1) end, opts)
  vim.keymap.set("n", "<Down>", function() M._navigate(1) end, opts)

  vim.keymap.set("n", "k", function() M._navigate(-1) end, opts)
  vim.keymap.set("n", "<Up>", function() M._navigate(-1) end, opts)

  vim.keymap.set("n", "<CR>", function() M._toggle_expand() end, opts)
  vim.keymap.set("n", "l", function() M._toggle_expand() end, opts)

  vim.keymap.set("n", "r", function() M._rerun() end, opts)

  vim.keymap.set("n", "a", function() M._toggle_all() end, opts)

  vim.keymap.set("n", "n", function() M._add_test() end, opts)

  vim.keymap.set("n", "e", function() M._edit_test() end, opts)

  vim.keymap.set("n", "d", function() M._delete_test() end, opts)

  vim.keymap.set("n", "q", function() M.close() end, opts)
  vim.keymap.set("n", "<Esc>", function() M.close() end, opts)

  vim.keymap.set("n", "G", function()
    local total = #(M._state.results or {})
    if total > 0 then
      M._state.cursor_idx = total
      render()
    end
  end, opts)

  for n = 1, 9 do
    vim.keymap.set("n", tostring(n), function()
      local total = #(M._state.results or {})
      if n <= total then
        M._state.cursor_idx = n
        render()
      end
    end, opts)
  end
end

--------------------------------------------------------------------------------
-- Navigation
--------------------------------------------------------------------------------
function M._navigate(delta)
  local state = M._state
  local total = #(state.results or {})
  if total == 0 then return end

  state.cursor_idx = state.cursor_idx + delta
  if state.cursor_idx < 1 then state.cursor_idx = 1 end
  if state.cursor_idx > total then state.cursor_idx = total end

  local target_line = M._test_lines[state.cursor_idx]
  if target_line and state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_set_cursor(state.win, { target_line, 0 })
  end

  M.apply_highlights()
end

--------------------------------------------------------------------------------
-- Toggle expand
--------------------------------------------------------------------------------
function M._toggle_expand()
  local state = M._state
  local total = #(state.results or {})
  if total == 0 then return end
  if state.cursor_idx < 1 or state.cursor_idx > total then return end

  state.expanded[state.cursor_idx] = not state.expanded[state.cursor_idx]
  render()
end

--------------------------------------------------------------------------------
-- Toggle all
--------------------------------------------------------------------------------
function M._toggle_all()
  local state = M._state
  local results = state.results
  if not results or #results == 0 then return end

  local any_expanded = false
  for i = 1, #results do
    if state.expanded[i] then
      any_expanded = true
      break
    end
  end

  for i = 1, #results do
    state.expanded[i] = not any_expanded
  end

  render()
end

--------------------------------------------------------------------------------
-- Rerun
--------------------------------------------------------------------------------
function M._rerun()
  local state = M._state
  if state.running then return end
  if not state.src_path or state.src_path == "" then return end

  state.running = true
  render()

  local executor = require("cph.executor")
  executor.run_all_tests(state.src_path, function(results, problem_name, compile_err)
    vim.schedule(function()
      state.running = false

      if compile_err then
        state._error = compile_err
        M.show_error("Rerun failed: " .. compile_err)
        return
      end

      if not results then
        M.show_error("No results returned")
        return
      end

      state.results = results
      state.problem_name = problem_name or state.problem_name
      state.expanded = {}
      state.cursor_idx = 1

      for i, r in ipairs(results) do
        if not r.pass then
          state.expanded[i] = true
        end
      end

      render()
    end)
  end)
end

--------------------------------------------------------------------------------
-- Manual Test Input
--------------------------------------------------------------------------------

local _input_staging = { phase = nil, src_path = nil, test_idx = nil }

local function _cleanup_staging()
  _input_staging = { phase = nil, src_path = nil, test_idx = nil }
end

local function _extract_content(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local content_lines = {}
  for i, l in ipairs(lines) do
    if i > 2 then
      table.insert(content_lines, l)
    end
  end
  return table.concat(content_lines, "\n"):gsub("\n+$", "")
end

local function _cancel_input(src_path)
  _cleanup_staging()
  local executor = require("cph.executor")
  if executor._last_results then
    M.show_results(executor._last_results, executor._last_problem_name, src_path)
  end
end

local function _finalize_test(src_path, test_idx, input_text, expected_text)
  local parser = require("cph.parser")
  local mode = _input_staging.phase

  _cleanup_staging()

  if mode == "edit" then
    parser.update_test(src_path, test_idx, input_text, expected_text)
    utils.notify("Updated test " .. test_idx, vim.log.levels.INFO)
  else
    parser.append_test(src_path, input_text, expected_text)
    local pp = utils.get_prob_path(src_path)
    utils.notify("Saved to " .. tostring(pp), vim.log.levels.INFO)
  end

  M.close()
end

local function _create_scratch_buffer(name, lines)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, "cph://" .. name)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
  vim.api.nvim_set_option_value("swapfile", false, { buf = buf })
  vim.api.nvim_set_option_value("modifiable", true, { buf = buf })
  return buf
end

local function _open_scratch_split(buf)
  vim.cmd("aboveleft split")
  vim.api.nvim_win_set_buf(0, buf)
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_set_option_value("cursorcolumn", false, { win = win })
  vim.api.nvim_set_option_value("cursorline", true, { win = win })
  vim.api.nvim_set_option_value("number", false, { win = win })
  vim.api.nvim_set_option_value("relativenumber", false, { win = win })
  vim.api.nvim_set_option_value("signcolumn", "no", { win = win })
  vim.api.nvim_set_option_value("wrap", false, { win = win })
  return buf, win
end

local function _open_expected_buffer(mode, src_path, test_idx, existing_expected)
  _input_staging.phase = mode == "edit" and "edit" or "new"

  local elabel = mode == "new" and "NEW TEST - Expected" or "EDIT TEST " .. test_idx .. " - Expected"
  local elines = { "-- " .. elabel, "-- Ctrl+S confirm  Ctrl+Q cancel", "" }
  if existing_expected and existing_expected ~= "" then
    for _, line in ipairs(vim.split(existing_expected, "\n")) do
      table.insert(elines, line)
    end
  end

  local ebuf = _create_scratch_buffer(elabel, elines)
  _open_scratch_split(ebuf)

  local ens = vim.api.nvim_create_namespace("cph_expected")
  vim.api.nvim_buf_add_highlight(ebuf, ens, "CphHelp", 0, 0, -1)
  vim.api.nvim_buf_add_highlight(ebuf, ens, "CphHelp", 1, 0, -1)

  vim.keymap.set({ "n", "i" }, "<C-s>", function()
    vim.cmd("stopinsert")
    local expected_text = _extract_content(ebuf)
    vim.api.nvim_buf_delete(ebuf, { force = true })
    _finalize_test(src_path, test_idx, _input_staging._input, expected_text)
  end, { buffer = ebuf, nowait = true, silent = true })

  vim.keymap.set({ "n", "i" }, "<C-q>", function()
    vim.cmd("stopinsert")
    local saved_input = _input_staging._input
    _cleanup_staging()
    vim.api.nvim_buf_delete(ebuf, { force = true })
    _input_staging._input = saved_input
    _cancel_input(src_path)
  end, { buffer = ebuf, nowait = true, silent = true })

  vim.cmd("normal! 3G")
  vim.schedule(function()
    vim.cmd("startinsert")
  end)
end

local function _open_input_buffer(mode, src_path, test_idx, existing_input, existing_expected)
  _input_staging.phase = "input"
  _input_staging.src_path = src_path
  _input_staging.test_idx = test_idx
  _input_staging._expected = existing_expected

  M.close()

  local label = mode == "new" and "NEW TEST - Input" or "EDIT TEST " .. test_idx .. " - Input"
  local initial_lines = { "-- " .. label, "-- Ctrl+S confirm  Ctrl+Q cancel", "" }
  if existing_input and existing_input ~= "" then
    for _, line in ipairs(vim.split(existing_input, "\n")) do
      table.insert(initial_lines, line)
    end
  end

  local buf = _create_scratch_buffer(label, initial_lines)
  _open_scratch_split(buf)

  local ns = vim.api.nvim_create_namespace("cph_input")
  vim.api.nvim_buf_add_highlight(buf, ns, "CphHelp", 0, 0, -1)
  vim.api.nvim_buf_add_highlight(buf, ns, "CphHelp", 1, 0, -1)

  vim.keymap.set({ "n", "i" }, "<C-s>", function()
    vim.cmd("stopinsert")
    local input_text = _extract_content(buf)
    _input_staging._input = input_text
    vim.api.nvim_buf_delete(buf, { force = true })
    _open_expected_buffer(mode, src_path, test_idx, _input_staging._expected)
  end, { buffer = buf, nowait = true, silent = true })

  vim.keymap.set({ "n", "i" }, "<C-q>", function()
    vim.cmd("stopinsert")
    _cleanup_staging()
    vim.api.nvim_buf_delete(buf, { force = true })
    _cancel_input(src_path)
  end, { buffer = buf, nowait = true, silent = true })

  vim.cmd("normal! 3G")
  vim.schedule(function()
    vim.cmd("startinsert")
  end)
end

function M._add_test()
  local src_path = vim.fn.expand("%:p")
  if not src_path or src_path == "" then
    src_path = M._state.src_path
  end
  if not src_path or src_path == "" then
    src_path = vim.fn.getcwd() .. "/main.cpp"
  end
  _open_input_buffer("new", src_path, nil, nil, nil)
end

function M._edit_test()
  local src_path = M._state.src_path or ""
  local idx = M._state.cursor_idx
  local results = M._state.results
  if not results or not results[idx] then
    require("cph.utils").notify("No test selected", vim.log.levels.WARN)
    return
  end
  local r = results[idx]
  _open_input_buffer("edit", src_path, idx, r.input, r.expected)
end

function M._delete_test()
  local src_path = M._state.src_path or ""
  local idx = M._state.cursor_idx
  local results = M._state.results
  if not results or not results[idx] then
    return
  end
  local parser = require("cph.parser")
  parser.delete_test(src_path, idx)
  require("cph.utils").notify("Deleted test " .. idx, vim.log.levels.INFO)
end

function M.show_results(results, problem_name, src_path)
  if not results or #results == 0 then
    vim.notify("CPH: No test results to display", vim.log.levels.WARN)
    return
  end

  M.close()
  define_highlights()

  local state = M._state
  state.results = results
  state.problem_name = problem_name or ""
  state.src_path = src_path or ""
  state.expanded = {}
  state.cursor_idx = 1
  state.running = false
  state._error = nil

  for i, r in ipairs(results) do
    if not r.pass then
      state.expanded[i] = true
      state.cursor_idx = i
      break
    end
  end

  open_split()
  setup_keymaps(state.buf)
  render()
end

function M.show_error(msg)
  define_highlights()

  local width = math.floor(vim.o.columns * 0.6)
  local height = math.min(20, math.floor(vim.o.lines * 0.4))
  local col = math.floor((vim.o.columns - width) / 2)
  local row = math.floor((vim.o.lines - height) / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  local win_config = {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "double",
    title = " CPH Error ",
    title_pos = "center",
  }

  local win = vim.api.nvim_open_win(buf, true, win_config)

  vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
  vim.api.nvim_set_option_value("swapfile", false, { buf = buf })
  vim.api.nvim_set_option_value("modifiable", true, { buf = buf })

  local err_lines = vim.split(msg, "\n")
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, err_lines)
  vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

  local ns = vim.api.nvim_create_namespace("cph_error")
  for i = 0, #err_lines - 1 do
    vim.api.nvim_buf_add_highlight(buf, ns, "CphFail", i, 0, -1)
  end

  vim.keymap.set("n", "q", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end, { buffer = buf, nowait = true, silent = true })
  vim.keymap.set("n", "<Esc>", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end, { buffer = buf, nowait = true, silent = true })
end

function M.show_last()
  local executor = require("cph.executor")
  local results = executor._last_results
  local problem_name = executor._last_problem_name

  if not results then
    vim.notify("CPH: No previous results to show", vim.log.levels.WARN)
    return
  end

  M.show_results(results, problem_name, M._state.src_path)
end

function M.close()
  local state = M._state

  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
  end
  if state.buf and vim.api.nvim_buf_is_valid(state.buf) then
    vim.api.nvim_buf_delete(state.buf, { force = true })
  end

  state.win = nil
  state.buf = nil

  if state.src_win and vim.api.nvim_win_is_valid(state.src_win) then
    vim.api.nvim_set_current_win(state.src_win)
    if state.src_buf and vim.api.nvim_buf_is_valid(state.src_buf) then
      vim.api.nvim_win_set_buf(state.src_win, state.src_buf)
    end
  end

  state.src_win = nil
  state.src_buf = nil
end

function M.is_open()
  return M._state.win ~= nil and vim.api.nvim_win_is_valid(M._state.win)
end

function M.show_help()
  define_highlights()

  local SEP = string.rep(SEP_H, 46)

  local lines = {
    SEP,
    "  CPH - Competitive Programming Helper",
    SEP,
    "",
    "  快捷键",
    "    Space+c+t      运行测试用例",
    "    Space+c+s      显示上次结果",
    "",
    "  命令",
    "    :CPHRun        运行测试",
    "    :CPHShow       显示上次结果",
    "    :CPHNewcase    手动新建测试用例",
    "    :CPHHelp       本帮助",
    "    :CPHStart      启动服务器",
    "    :CPHStop       停止服务器",
    "",
    "  TUI 窗口",
    "    j/k            上下移动",
    "    Enter/l        展开/收起详情",
    "    r              重新运行",
    "    a              全部展开/收起",
    "    n/e/d          新增/编辑/删除测试",
    "    1-9            跳到指定测试",
    "    q/Esc          关闭",
    "",
    "  手动输入",
    "    Ctrl+S          确认",
    "    Ctrl+Q/Esc      取消",
    "",
    "  快速上手",
    "    1. 浏览器装 Competitive Companion 扩展",
    "    2. 打开题目页，点扩展图标获取测试数据",
    "    3. 写代码，Space+c+t 运行测试",
    "    4. 也可以按 n 手动输入测试用例",
    "",
    "  .prob 文件位置:  文件同级目录/.cph/",
    "    例: /root/1A.cpp -> /root/.cph/.1A.prob",
    SEP,
  }

  local max_len = 0
  for _, l in ipairs(lines) do
    if #l > max_len then max_len = #l end
  end

  local width = math.min(max_len + 4, math.floor(vim.o.columns * 0.9))
  local height = #lines + 2
  local col = math.floor((vim.o.columns - width) / 2)
  local row = math.floor((vim.o.lines - height) / 2)

  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = row,
    col = col,
    style = "minimal",
    border = "rounded",
    title = " CPH Help ",
    title_pos = "center",
  })

  vim.api.nvim_set_option_value("buftype", "nofile", { buf = buf })
  vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = buf })
  vim.api.nvim_set_option_value("swapfile", false, { buf = buf })

  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

  local ns = vim.api.nvim_create_namespace("cph_help")

  vim.api.nvim_buf_add_highlight(buf, ns, "CphHeader", 1, 0, -1)

  for i = 1, #lines do
    if lines[i]:match(SEP_H .. SEP_H) then
      vim.api.nvim_buf_add_highlight(buf, ns, "CphBorder", i - 1, 0, -1)
    end
  end

  local section_lines = { 5, 9, 17, 25, 29, 35 }
  for _, l in ipairs(section_lines) do
    if l <= #lines then
      vim.api.nvim_buf_add_highlight(buf, ns, "CphLabel", l - 1, 0, -1)
    end
  end

  for i, l in ipairs(lines) do
    local key = l:match("^    (%S+%S*%S*)")
    if key then
      local col_start = #("    ")
      local col_end = col_start + #key
      vim.api.nvim_buf_add_highlight(buf, ns, "CphKey", i - 1, col_start, col_end)
    end
  end

  vim.keymap.set("n", "q", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end, { buffer = buf, nowait = true, silent = true })
  vim.keymap.set("n", "<Esc>", function()
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_close(win, true)
    end
  end, { buffer = buf, nowait = true, silent = true })
end

return M
