local M = {}
local utils = require("cph.utils")

function M.save_prob(problem, src_path)
  local prob_dir = utils.get_prob_dir(src_path)
  utils.ensure_dir(prob_dir)

  local basename = vim.fn.fnamemodify(src_path, ":t:r")
  local prob_filename = "." .. basename .. ".prob"
  local prob_path = prob_dir .. "/" .. prob_filename

  problem.srcPath = src_path

  local json_str = vim.json.encode(problem)
  local lines = vim.split(json_str, "\n")
  vim.fn.writefile(lines, prob_path)

  return prob_path
end

function M.load_prob(src_path)
  local prob_path = utils.get_prob_path(src_path)
  if not prob_path then
    return nil
  end

  local content = vim.fn.readfile(prob_path)
  if not content or #content == 0 then
    return nil
  end

  local ok, decoded = pcall(vim.json.decode, table.concat(content, "\n"))
  if not ok or not decoded then
    utils.notify("Failed to parse .prob file: " .. prob_path, vim.log.levels.ERROR)
    return nil
  end

  return decoded
end

function M.append_test(src_path, input, expected)
  local problem = M.load_prob(src_path)
  if not problem then
    problem = {
      name = vim.fn.fnamemodify(src_path, ":t"),
      group = "Custom",
      url = "",
      interactive = false,
      memoryLimit = 256,
      timeLimit = 1000,
      tests = {},
    }
  end

  table.insert(problem.tests, {
    input = input,
    output = expected,
  })

  return M.save_prob(problem, src_path)
end

function M.update_test(src_path, test_idx, input, expected)
  local problem = M.load_prob(src_path)
  if not problem or not problem.tests or test_idx < 1 or test_idx > #problem.tests then
    return nil
  end

  if input ~= nil then
    problem.tests[test_idx].input = input
  end
  if expected ~= nil then
    problem.tests[test_idx].output = expected
  end

  return M.save_prob(problem, src_path)
end

function M.delete_test(src_path, test_idx)
  local problem = M.load_prob(src_path)
  if not problem or not problem.tests or test_idx < 1 or test_idx > #problem.tests then
    return nil
  end

  table.remove(problem.tests, test_idx)
  return M.save_prob(problem, src_path)
end

function M.find_all_probs(src_path)
  local prob_dir = utils.get_prob_dir(src_path)
  if vim.fn.isdirectory(prob_dir) == 0 then
    return {}
  end

  local prob_files = vim.fn.glob(prob_dir .. "/*.prob", false, true)
  local results = {}

  for _, path in ipairs(prob_files) do
    local content = vim.fn.readfile(path)
    if content and #content > 0 then
      local ok, decoded = pcall(vim.json.decode, table.concat(content, "\n"))
      if ok and decoded then
        table.insert(results, { path = path, data = decoded })
      end
    end
  end

  return results
end

return M
