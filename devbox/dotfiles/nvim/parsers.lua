-- Usado na instalação, depois de `:Lazy! restore` e no mesmo processo:
--   nvim --headless '+Lazy! restore' -c 'luafile ~/.config/nvim/parsers.lua'
-- O LazyVim compila os parsers em segundo plano. Sair antes do fim deixaria compiladores órfãos
-- escrevendo na mesma pasta, e travas que atrasam a próxima execução em minutos.

require("lazy").load({ plugins = { "nvim-treesitter" } })
local treesitter = require("nvim-treesitter")
local desejados = LazyVim.opts("nvim-treesitter").ensure_installed

local function faltam()
  local instalados = {}
  for _, nome in ipairs(treesitter.get_installed("parsers")) do
    instalados[nome] = true
  end
  return vim.tbl_filter(function(nome)
    return not instalados[nome]
  end, desejados)
end

-- install() espera pelo que já está em andamento. As novas tentativas cobrem falhas de download.
for _ = 1, 3 do
  if #faltam() == 0 then
    vim.cmd("qa!")
  end
  pcall(function()
    treesitter.install(faltam(), { summary = true }):wait(300000)
  end)
end

if #faltam() == 0 then
  vim.cmd("qa!")
end
io.stderr:write("parsers que faltaram: " .. table.concat(faltam(), " ") .. "\n")
vim.cmd("cq!")
