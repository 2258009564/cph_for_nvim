local M = {}
local server = nil
local clients = {}

local function get_config()
  return require("cph.config").config
end

local function extract_filename_from_url(url)
  if not url then return nil end

  -- Codeforces: /problemset/problem/954/G or /contest/1234/problem/A
  local cf_ps = url:match("/problemset/problem/(%d+)/(%a+)$")
  if cf_ps then
    return url:match("/problemset/problem/(%d+)/(%a+)")
  end

  local cf_contest = url:match("/contest/(%d+)/problem/(%a+)")
  if cf_contest then
    return cf_contest
  end

  -- AtCoder: /contests/abc123/tasks/abc123_a
  local atcoder = url:match("/contests/([%w_]+)/tasks/([%w_]+)")
  if atcoder then
    return atcoder
  end

  -- Kattis: open.kattis.com/problems/problemname
  local kattis = url:match("/problems/([%w_-]+)")
  if kattis then
    return kattis
  end

  return nil
end

local function determine_source_path(problem)
  local config = get_config()
  local utils = require("cph.utils")

  local lang_ext = ".cpp"
  if problem.language then
    local lang_map = { cpp = ".cpp", python = ".py", java = ".java", rust = ".rs" }
    lang_ext = lang_map[problem.language] or ".cpp"
  end

  local base_name = extract_filename_from_url(problem.url)
  if not base_name then
    base_name = utils.sanitize_filename(problem.name)
  end

  local filename = base_name .. lang_ext
  local cwd = vim.fn.getcwd()
  return cwd .. "/" .. filename
end

local function create_source_file(src_path)
  local utils = require("cph.utils")
  local config = get_config()
  local lang = utils.get_language(src_path)

  if vim.fn.filereadable(src_path) == 1 then
    return
  end

  local template = ""
  if lang and config.template[lang] then
    template = config.template[lang]
  end

  local dir = vim.fn.fnamemodify(src_path, ":h")
  utils.ensure_dir(dir)
  vim.fn.writefile(vim.split(template, "\n"), src_path)
end

function M.handle_request(raw_data)
  local utils = require("cph.utils")

  if not raw_data:find("^POST") then
    return '{"error":"method not allowed"}', 405
  end

  local body_start = raw_data:find("\r\n\r\n")
  if not body_start then
    utils.notify("Invalid HTTP request: no body separator", vim.log.levels.ERROR)
    return '{"error":"invalid request"}', 400
  end

  local body = raw_data:sub(body_start + 4)

  local ok, problem = pcall(vim.json.decode, body)
  if not ok or not problem then
    utils.notify("Failed to parse problem JSON", vim.log.levels.ERROR)
    return '{"error":"invalid json"}', 400
  end

  local src_path = determine_source_path(problem)

  create_source_file(src_path)

  require("cph.parser").save_prob(problem, src_path)

  utils.notify(
    string.format("Received problem: %s (%d tests)", problem.name or "Unknown", #(problem.tests or {})),
    vim.log.levels.INFO
  )

  local config = get_config()
  if config.auto_open then
    vim.schedule(function()
      vim.cmd("edit " .. vim.fn.fnameescape(src_path))
    end)
  end

  return '{}', 200
end

function M.start(cfg)
  if server then M.stop() end

  local config = cfg or get_config()
  local uv = vim.uv or vim.loop
  local utils = require("cph.utils")

  server = uv.new_tcp()
  if not server then
    utils.notify("Failed to create TCP socket", vim.log.levels.ERROR)
    return
  end

  local ok, err = pcall(function()
    server:bind(config.host, config.port)
  end)
  if not ok then
    utils.notify("Failed to bind server: " .. tostring(err), vim.log.levels.ERROR)
    server = nil
    return
  end

  server:listen(128, function(listen_err)
    if listen_err then
      utils.notify("Server listen error: " .. tostring(listen_err), vim.log.levels.ERROR)
      return
    end

    local client = uv.new_tcp()
    server:accept(client)

    if not client then return end

    local data = ""
    local content_length = nil

    client:read_start(function(read_err, chunk)
      if read_err then
        client:close()
        clients[client] = nil
        return
      end

      if chunk then
        data = data .. chunk

        if not content_length then
          local cl = data:match("[Cc]ontent%-[Ll]ength:%s*(%d+)")
          if cl then content_length = tonumber(cl) end
        end

        if content_length then
          local body_start = data:find("\r\n\r\n")
          if body_start then
            local body = data:sub(body_start + 4)
            if #body >= content_length then
              client:read_stop()
              local request_data = data
              vim.schedule(function()
                local response_body, status_code = M.handle_request(request_data)
                local reason = status_code == 200 and "OK"
                  or status_code == 400 and "Bad Request"
                  or status_code == 405 and "Method Not Allowed"
                  or "Unknown"
                local response = "HTTP/1.1 " .. status_code .. " " .. reason .. "\r\n"
                  .. "Content-Type: application/json\r\n"
                  .. "Content-Length: " .. #response_body .. "\r\n"
                  .. "Connection: close\r\n"
                  .. "Access-Control-Allow-Origin: *\r\n"
                  .. "\r\n"
                  .. response_body
                client:write(response, function()
                  client:close()
                  clients[client] = nil
                end)
              end)
            end
          end
        end
      else
        -- Connection closed by client before we read enough
        client:close()
        clients[client] = nil
      end
    end)

    clients[client] = true
  end)

  utils.notify(
    string.format("CPH server listening on %s:%d", config.host, config.port),
    vim.log.levels.INFO
  )
end

function M.stop()
  local uv = vim.uv or vim.loop

  for client, _ in pairs(clients) do
    if not client:is_closing() then
      client:close()
    end
  end
  clients = {}

  if server and not server:is_closing() then
    server:close()
  end
  server = nil

  local ok, utils = pcall(require, "cph.utils")
  if ok then
    utils.notify("CPH server stopped", vim.log.levels.INFO)
  end
end

function M.is_running()
  return server ~= nil and not server:is_closing()
end

return M
