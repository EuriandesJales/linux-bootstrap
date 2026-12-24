-- Ajustes do devbox sobre o LazyVim.
-- Para os seus plugins, crie outro arquivo nesta pasta: ele não é alterado na reinstalação.

-- O devbox instala estes servidores fora do Mason, com versões travadas. Assim funcionam
-- também no Alpine. O Mason continua disponível para instalar outros com :Mason.
local servidores = {
  "ansiblels",
  "bashls",
  "docker_compose_language_service",
  "dockerls",
  "jsonls",
  "pyright",
  "ruff",
  "terraformls",
  "yamlls",
}

-- O Copilot só entra em ação depois do login (:Copilot auth, e reabrir o Neovim).
local function copilot_com_login()
  local pasta = (vim.env.XDG_CONFIG_HOME or vim.fn.expand("~/.config")) .. "/github-copilot/"
  for _, arquivo in ipairs({ "auth.db", "apps.json", "hosts.json" }) do
    if vim.uv.fs_stat(pasta .. arquivo) then
      return true
    end
  end
  return false
end

return {
  {
    "zbirenbaum/copilot.lua",
    build = false, -- o padrão abre o login durante a instalação
    event = function(_, eventos)
      return copilot_com_login() and eventos or {}
    end,
    opts = {
      server = { type = "nodejs" }, -- o servidor binário não reconhece a libc do Alpine
    },
  },
  {
    "saghen/blink.cmp",
    optional = true,
    opts = function(_, opts)
      if not copilot_com_login() then
        opts.sources.default = vim.tbl_filter(function(fonte)
          return fonte ~= "copilot"
        end, opts.sources.default or {})
      end
    end,
  },
  {
    "mason-org/mason.nvim",
    opts = function(_, opts)
      opts.ensure_installed = {}
    end,
  },
  {
    "neovim/nvim-lspconfig",
    opts = function(_, opts)
      for _, nome in ipairs(servidores) do
        opts.servers[nome] = opts.servers[nome] or {}
        opts.servers[nome].mason = false
      end
      -- Só servem para editar Lua; instale pelo :Mason se precisar.
      opts.servers.lua_ls = { enabled = false }
      opts.servers.stylua = { enabled = false }
    end,
  },
  {
    "mfussenegger/nvim-lint",
    optional = true,
    opts = function(_, opts)
      opts.linters_by_ft.dockerfile = nil -- pede o hadolint, que não é instalado
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = {
      ensure_installed = {
        "bash",
        "hcl",
        "json",
        "lua",
        "markdown",
        "powershell",
        "python",
        "terraform",
        "yaml",
      },
    },
  },
}
