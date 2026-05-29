if vim.g.loaded_awstoolkitwrapper == 1 then
  return
end

vim.g.loaded_awstoolkitwrapper = 1

require("awstoolkitwrapper").setup()
