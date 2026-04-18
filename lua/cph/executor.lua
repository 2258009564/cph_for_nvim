local M = {}

M._last_results = nil

local function get_config()
  return require("cph.config").config
end

function M.compile(src_path, callback)
  local utils = require("cph.utils")
  local config = get_config()
  local lang = utils.get_language(src_path)

  if not lang then
    callback(false, nil, "Unsupported file type: " .. src_path)
    return
  end

  local compile_cmd = config.compile_cmd[lang]
  if not compile_cmd or #compile_cmd == 0 then
    callback(true, src_path)
    return
  end

  local bin_path = utils.get_binary_path(src_path, lang)

  local cmd = {}
  for _, v in ipairs(compile_cmd) do
    table.insert(cmd, v)
  end

  if lang == "java" then
    table.insert(cmd, src_path)
  else
    table.insert(cmd, "-o")
    table.insert(cmd, bin_path)
    table.insert(cmd, src_path)
  end

  vim.system(cmd, { text = true }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        callback(false, nil, result.stderr or "Compilation failed with no output")
      else
        if lang == "java" then
          callback(true, src_path)
        else
          callback(true, bin_path)
        end
      end
    end)
  end)
end

function M.run_single_test(exec_cmd, input, timeout, callback)
  local start_time = vim.uv.hrtime()
  vim.system(exec_cmd, {
    stdin = input,
    text = true,
    timeout = timeout,
  }, function(result)
    local elapsed_ms = (vim.uv.hrtime() - start_time) / 1e6
    local timed_out = false
    if result.code == 124 or result.signal ~= 0 then
      timed_out = true
    end

    vim.schedule(function()
      callback({
        stdout = result.stdout or "",
        stderr = result.stderr or "",
        code = result.code or -1,
        timed_out = timed_out,
        time_ms = elapsed_ms,
      })
    end)
  end)
end

function M.run_all_tests(src_path, callback)
  local utils = require("cph.utils")
  local config = get_config()
  local parser = require("cph.parser")

  local problem = parser.load_prob(src_path)
  if not problem then
    callback(nil, nil, nil)
    return
  end

  local lang = utils.get_language(src_path)

  M.compile(src_path, function(compile_ok, bin_path, compile_stderr)
    if not compile_ok then
      callback(nil, problem.name, compile_stderr)
      return
    end

    local tests = problem.tests or {}
    if #tests == 0 then
      callback({}, problem.name, nil)
      return
    end

    local results = {}

    local function run_next(idx)
      if idx > #tests then
        M._last_results = results
        M._last_problem_name = problem.name
        callback(results, problem.name, nil)
        return
      end

      local test = tests[idx]
      local exec_cmd

      if lang == "java" then
        local class_name = utils.get_java_classname(src_path)
        exec_cmd = config.run_cmd[lang](bin_path, class_name)
      else
        exec_cmd = config.run_cmd[lang](bin_path or src_path)
      end

      M.run_single_test(exec_cmd, test.input, config.timeout, function(result)
        local passed = not result.timed_out
          and result.code == 0
          and utils.compare_outputs(test.output, result.stdout)

        results[idx] = {
          id = idx,
          input = test.input,
          expected = test.output,
          actual = result.stdout,
          pass = passed,
          stderr = result.stderr,
          timed_out = result.timed_out,
          exit_code = result.code,
          time_ms = result.time_ms,
        }

        run_next(idx + 1)
      end)
    end

    run_next(1)
  end)
end

return M
