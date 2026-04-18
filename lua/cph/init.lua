local M = {}

function M.setup(opts)
  local config = require("cph.config")
  config.setup(opts)

  local ok, err = pcall(require("cph.server").start)
  if not ok then
    vim.notify("CPH: Failed to start server: " .. tostring(err), vim.log.levels.WARN)
  end

  vim.keymap.set("n", "<leader>ct", function()
    M.run_tests()
  end, { desc = "CPH: Run test cases" })

  vim.keymap.set("n", "<leader>cs", function()
    M.show_last_results()
  end, { desc = "CPH: Show last results" })

  vim.api.nvim_create_user_command("CPHRun", function()
    M.run_tests()
  end, { desc = "Run CPH test cases" })

  vim.api.nvim_create_user_command("CPHShow", function()
    M.show_last_results()
  end, { desc = "Show last CPH results" })

  vim.api.nvim_create_user_command("CPHStop", function()
    M.stop()
  end, { desc = "Stop CPH server" })

  vim.api.nvim_create_user_command("CPHStart", function()
    require("cph.server").start()
  end, { desc = "Start CPH server" })

  vim.api.nvim_create_user_command("CPHHelp", function()
    require("cph.ui").show_help()
  end, { desc = "Show CPH usage guide" })

  vim.api.nvim_create_user_command("CPHNewcase", function()
    require("cph.ui")._add_test()
  end, { desc = "Create a new test case" })
end

function M.run_tests()
  local src_path = vim.fn.expand("%:p")
  if src_path == "" then
    require("cph.utils").notify("No file open", vim.log.levels.WARN)
    return
  end

  require("cph.utils").notify("Running tests...", vim.log.levels.INFO)

  require("cph.executor").run_all_tests(src_path, function(results, problem_name, compile_error)
    if compile_error then
      require("cph.ui").show_error("Compilation failed:\n" .. compile_error)
      return
    end

    if not results then
      require("cph.utils").notify(
        "No test cases found. Use Competitive Companion to fetch a problem.",
        vim.log.levels.WARN
      )
      return
    end

    if #results == 0 then
      require("cph.utils").notify("No test cases in .prob file.", vim.log.levels.WARN)
      return
    end

    require("cph.ui").show_results(results, problem_name or src_path, src_path)
  end)
end

function M.show_last_results()
  local ui = require("cph.ui")
  if ui.is_open() then
    ui.close()
    return
  end
  ui.show_last()
end

function M.stop()
  require("cph.server").stop()
  require("cph.ui").close()
end

return M
