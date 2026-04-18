vim.api.nvim_create_autocmd("VimLeavePre", {
  callback = function()
    local ok, cph = pcall(require, "cph")
    if ok and cph.stop then
      cph.stop()
    end
  end,
  desc = "Stop CPH server on Neovim exit",
})
