# devbox — Design

> Exportado de https://claude.ai/artifact/T63nNrMh5pEtJXJUgVxBnu. Só o design: as seções pessoais e o plano antigo ficaram de fora.
> Onde houver diferença, valem `2026-12-23-linux-bootstrap.md` e a tabela "Correções ao spec" do plano `../plans/2026-12-23-devbox.md`.

### Metas

1. **Um comando, sem perguntas.** Ex.: `curl -fsSL <url>/install.sh | sh -s -- --yes` (alias `--no-confirm`). Também funciona com `git clone` e `sh install.sh --yes`.
2. **Alvos:** Alpine, Debian, Ubuntu e WSL (Debian/Ubuntu), somente x86\_64; VM, servidor, container ou Distrobox, sempre com internet. Só versões ainda mantidas (Ubuntu LTS).
3. **Como root**, sem assumir `sudo`. Usuário comum só com `sudo`, senão aborta com mensagem clara. Detecta `apk` ou `apt`.
4. **Kit obrigatório** (verificar na implementação o que cada distro oferece):
   - Editor único: LazyVim sobre Neovim (autocomplete, erros em tempo real via LSP, treesitter, indentação, buffers, painéis, abas, terminal embutido). Extra do Copilot incluído, inerte até o login.
   - Shell: zsh, autosuggestions, syntax-highlighting, history-substring-search, completions e tema legível sem Nerd Font.
   - tmux e htop (btop se existir).
   - git, curl, wget, ssh (cliente), python, uv, tldr, ripgrep, fd, fzf.
   - Rust (rustup), Node (Copilot e servidores de linguagem), shellcheck, shfmt, ruff, ansible-core, ansible-lint, Terraform.
5. **Opcionais por flag:** nmap e arp-scan (`--with-nmap`), byobu (`--with-byobu`), PowerShell (`--with-pwsh`), Antigravity `agy` (`--with-ai`).
6. **Desinstalador** (`--uninstall`) que remove só o que o devbox instalou.
7. **Bônus:** `devbox check <arquivo>`, análise estática por extensão (shellcheck, ruff, ansible-lint, terraform validate, PSScriptAnalyzer quando houver `pwsh`). Segundo nível opcional: review por IA com o `agy`.

### Não-metas

- Windows puro (sem WSL), macOS e outras arquiteturas.
- Podman, Docker ou Distrobox como base do projeto (são só lugares onde rodar o instalador).
- O lab do dono (VMs, docker compose, n8n): é outro projeto.
- Instalar aplicativos gráficos ou configurar Git, SSH e credenciais do usuário.

### Anti-metas (fracasso mesmo funcionando)

- O desinstalador apagar algo que **já existia** na máquina.
- Gravar no repositório público qualquer segredo: chave SSH, token, login do Copilot ou do `agy`.
- Tocar nos arquivos e projetos do usuário.
- Falhar em silêncio: o instalador diz claramente o que não conseguiu instalar.

### Restrições técnicas

- O primeiro passo é em `sh` POSIX (o Alpine não tem bash): instala `bash`, `curl` e `git` e só então continua. Em imagem sem `curl` nem `wget`, a documentação traz uma linha extra.
- O Neovim oficial exige glibc ≥ 2.31 e não há build musl oficial. No Alpine usa `apk`. Em Debian e Ubuntu o repositório é antigo, então usa o tarball oficial com versão fixa. Todo download é verificado por checksum.
- O Mason baixa binários para glibc. No Alpine parte pode falhar e precisa de alternativa.
- `pip` global é bloqueado (PEP 668): usar `uv` (venv ou `uv pip`).
- `pwsh` é grande, por isso é opcional. Vem do tarball oficial, sem adicionar o repositório da Microsoft.
- README, mensagens do instalador e comentários em **português**.

### Abordagens consideradas

| Abordagem | Situação | Motivo |
| --- | --- | --- |
| A) Instalador multi-distro + dotfiles | Escolhida | Funciona em VM, WSL, servidor e container. Custo: versões diferem entre distros e cada máquina leva minutos |
| B) Kit portátil em `~/.devbox` só com binários | Descartada | zsh e Neovim não existem como binário universal, e o dono sempre tem root |
| C) Imagem de container | Descartada | Só serve onde há Podman ou Docker |

### Decisões do dono

- Abordagem A, sem Podman no projeto, repositório público `devbox`, em português.
- Editor único LazyVim com configuração versionada. Sem Neovim puro e sem LunarVim.
- tmux obrigatório; byobu e nmap opcionais; htop.
- `pwsh` opcional; sem ele, `.ps1` tem só coloração.
- Copilot aceito; `agy` e `devbox check` são bônus.
- Na limpeza **saem** tmux, byobu, zsh e plugins, LazyVim e Neovim, htop, btop, Rust e tldr. **Ficam** python e pacotes do `uv`, git, curl e ssh.

### Decisões propostas (o dono pode vetar)

- `uv` fica após a limpeza, para os projetos recriarem o ambiente.
- Também saem Node, nmap, ansible, Terraform, `pwsh`, `agy`, shellcheck, shfmt e ruff. `--keep <item>` preserva um item.
- Ansible é o `ansible-core`; Terraform é o binário oficial (OpenTofu é troca simples); ruff entra porque o `devbox check` precisa dele.
- O shell de login **não muda**, salvo com `--set-default-shell` (revertido ao desinstalar).
- Tema: starship sem Nerd Font por padrão; `--nerd-font` liga os ícones.
- Nenhum alias para `grep`, `find` ou `cat`; `ls` e `ll` usam eza só se existir.
- `.zshrc`, `~/.config/nvim` e `.tmux.conf` existentes ganham backup e são restaurados na desinstalação.
- Manifesto em `~/.devbox` registra cada pacote e pasta adicionados. Nunca remove o que já existia; nunca `autoremove`.
- `--uninstall` sem `--yes` pede confirmação.
- `DEVBOX_MODULES` escolhe módulos (usada nos testes).
- Login do Copilot e do `agy` é manual, por máquina.

### Critério de sucesso

Em um container limpo de Alpine, Debian e Ubuntu: um comando instala o kit, `nvim` abre com autocomplete e erros, `zsh` carrega com autosugestões e tema, e `--uninstall` devolve a máquina ao estado anterior, mantendo python, uv, git, curl e ssh.

