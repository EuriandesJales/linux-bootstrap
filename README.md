# linux-bootstrap

Scripts para preparar computadores e levar o terminal de trabalho para containers, VMs e WSL.

- **`devbox`** (pronto): instala uma IDE de terminal em Alpine, Debian e Ubuntu, e sabe se desinstalar.
- **Menu do computador pessoal** (em construção): vai substituir os scripts de `legado/`. O plano está em
  [`docs/superpowers/specs/2026-12-23-linux-bootstrap.md`](docs/superpowers/specs/2026-12-23-linux-bootstrap.md).

## devbox

Num container, VM ou WSL, em x86_64:

```bash
wget -qO- https://raw.githubusercontent.com/EuriandesJales/linux-bootstrap/main/devbox.sh | sh -s -- --yes
```

Imagens Debian e Ubuntu mínimas não trazem `wget`. Nelas, antes:

```bash
apt-get update && apt-get install -y wget ca-certificates
```

Prefere ler antes de rodar? Clone e use o arquivo local:

```bash
git clone https://github.com/EuriandesJales/linux-bootstrap && cd linux-bootstrap && sh devbox.sh --dry-run
```

Rode como o seu usuário, não com `sudo`: o script pede `sudo` só para instalar pacotes. Depois, abra com
`zsh`. Para usar as ferramentas no bash, carregue `. ~/.devbox/env.sh`.

### O que instala

| Grupo | Ferramentas |
| --- | --- |
| Base | git, curl, wget, ssh, Python, ripgrep, fd, fzf, tmux, htop, btop, compilador C, uv |
| Shell | zsh com sugestões, cores e busca no histórico; prompt starship; configuração do tmux |
| Desenvolvimento | Node, Rust, shellcheck, shfmt, Terraform, Ansible, ansible-lint, ruff, tldr |
| Editor | Neovim com LazyVim e servidores de shell, Python, YAML, JSON, Docker, Terraform e Ansible |

Tudo ocupa cerca de 2 GB em disco, dos quais 800 MB são do Rust. Node, Rust, Terraform, ruff e outras
que você já tenha são aproveitadas. O shell de login não muda, a não ser com `--set-default-shell`.

Os downloads diretos têm versão fixa e checksum conferido, em
[`devbox/pins/versions.env`](devbox/pins/versions.env). O Rust é o estável do dia, e os pacotes da distro
são os dela. Se algo falhar, o resto continua, o resumo diz o
que faltou e o comando pode ser repetido. O log de cada execução fica em `~/.local/state/devbox/`.

### Opções

| Opção | Efeito |
| --- | --- |
| `--yes`, `--no-confirm` | Não faz perguntas. Só a desinstalação pede confirmação |
| `--dry-run` | Mostra o que faria, sem mudar nada |
| `--with-nmap` | Instala também nmap e arp-scan |
| `--with-byobu` | Instala também byobu |
| `--with-pwsh` | Instala também PowerShell e PSScriptAnalyzer |
| `--with-ai` | Instala também o Antigravity CLI (`agy`) |
| `--set-default-shell` | Torna o zsh o shell de login |
| `--nerd-font` | Usa ícones no prompt. O terminal precisa de uma [Nerd Font](https://www.nerdfonts.com) |
| `--uninstall` | Remove o que o devbox instalou |
| `--keep ITEM` | Com `--uninstall`, preserva um item. Pode repetir. A lista está em `--help` |
| `--help` | Mostra a ajuda |

### Suas configurações

`.zshrc`, `.tmux.conf`, `starship.toml` e `~/.config/nvim` que já existiam viram cópias
`*.devbox-bak.<data>`, devolvidas na desinstalação. Para personalizar sem conflito, use
`~/.zshrc.local`, `~/.tmux.local.conf` e arquivos novos em `~/.config/nvim/lua/plugins/`. Os extras
escolhidos em `:LazyExtras` e os plugins atualizados com `:Lazy update` são mantidos ao reinstalar.

O que você instala com `cargo install` fica em `~/.cargo`, e com `npm install -g`, em `~/.local`. Nenhum
dos dois é apagado na desinstalação, mas eles podem parar de funcionar sem o Node ou o Rust do devbox.

### Conferir um arquivo

```bash
devbox check script.sh
```

Escolhe o verificador pelo tipo: shell, Python, playbook Ansible, Terraform ou PowerShell. Termina com 0
quando não há problemas.

### Desinstalar

```bash
devbox --uninstall
```

Remove só o que o devbox instalou e devolve suas configurações e o shell de login. Arquivos de
configuração que você editou, rascunhos e arquivos não salvos do Neovim são guardados como
`*.devbox-editado.<data>`. O histórico do Neovim (desfazer, arquivos recentes) é apagado. Ficam na máquina:

- git, curl, ssh, Python, uv, bash e os certificados;
- pacotes de que algo instalado por você passou a depender;
- os logs, em `~/.local/state/devbox/`.

### Limites

- Só x86_64. No Alpine, precisa de Neovim 0.12 ou mais novo nos repositórios.
- **Copilot:** fica desligado até você entrar com `:Copilot auth` e reabrir o Neovim.
- **`agy`:** não funciona no Alpine, pede login na primeira execução e é o único download sem checksum,
  porque o instalador oficial não publica um. O devbox remove o programa, não as configurações dele.
- **Servidores de linguagem extras:** instale pelo `:Mason`. No Alpine, alguns não funcionam.

## Pastas

| Pasta | Conteúdo |
| --- | --- |
| `devbox.sh`, `devbox/` | Instalador da IDE de terminal |
| `legado/` | Scripts antigos de pós-instalação (openSUSE, Arch/CachyOS, Pop!\_OS), até a troca terminar |
| `extras/` | Personalização do desktop: rice do openSUSE e configuração do i3 |
| `tests/` | Testes automáticos |
| `docs/` | Design, planos e o [roteiro de teste no WSL](docs/teste-wsl.md) |

Os scripts de `legado/`, sobretudo os de Arch e Pop!\_OS, têm problemas conhecidos, listados em
"Problemas a não levar adiante" no plano acima. Leia antes de rodar.

## Testes

Unitários, em segundos:

```bash
bash tests/run-unit.sh
```

Integração, num container limpo (Docker ou Podman):

```bash
bash tests/run-in-container.sh debian:stable-slim tests/integration/roundtrip_test.sh
```
