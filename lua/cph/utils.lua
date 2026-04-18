local M = {}

local ext_lang = {
  [".cpp"] = "cpp",
  [".cc"] = "cpp",
  [".cxx"] = "cpp",
  [".c"] = "cpp",
  [".py"] = "python",
  [".java"] = "java",
  [".rs"] = "rust",
}

function M.get_language(file_path)
  local ext = file_path:match("(%.%w+)$")
  if not ext then return nil end
  return ext_lang[ext:lower()]
end

function M.get_binary_path(src_path, lang)
  if lang == "python" then
    return src_path
  end
  return src_path:gsub("%.%w+$", ".bin")
end

function M.normalize_output(str)
  if not str then return "" end
  str = str:gsub("\r\n", "\n")
  str = str:gsub("\n+", "\n")
  str = str:match("^%s*(.-)%s*$") or ""
  return str
end

function M.compare_outputs(expected, actual)
  local e = M.normalize_output(expected or "")
  local a = M.normalize_output(actual or "")
  return e == a
end

function M.get_prob_dir(src_path)
  local dir = vim.fn.fnamemodify(src_path, ":h")
  return dir .. "/.cph"
end

function M.get_prob_path(src_path)
  local prob_dir = M.get_prob_dir(src_path)
  local basename = vim.fn.fnamemodify(src_path, ":t:r")
  local pattern = prob_dir .. "/." .. basename .. "*.prob"

  local files = vim.fn.glob(pattern, false, true)
  if files and #files > 0 then
    return files[1]
  end

  local exact = prob_dir .. "/." .. basename .. ".prob"
  if vim.fn.filereadable(exact) == 1 then
    return exact
  end

  return nil
end

function M.ensure_dir(path)
  if vim.fn.isdirectory(path) == 0 then
    vim.fn.mkdir(path, "p")
  end
end

function M.notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "CPH" })
end

function M.sanitize_filename(name)
  if not name then return "problem" end
  name = name:gsub("[^%w%._%-]", "_")
  name = name:gsub("_+", "_")
  name = name:gsub("^_", "")
  name = name:gsub("_$", "")
  if name == "" then name = "problem" end
  return name
end

function M.get_java_classname(src_path)
  local basename = vim.fn.fnamemodify(src_path, ":t:r")
  return basename
end

return M
