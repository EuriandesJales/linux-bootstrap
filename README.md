<img src="docs/imagens/banner.webp" alt="KitMagoLinux" width="100%">

![Bash](https://img.shields.io/badge/Bash-211A3D?style=flat-square&logo=gnubash&logoColor=4EAA25)
[![Testes](https://img.shields.io/github/actions/workflow/status/EuriandesJales/KitMagoLinux/test.yml?style=flat-square&label=Testes&labelColor=211A3D)](https://github.com/EuriandesJales/KitMagoLinux/actions/workflows/test.yml)
[![Licença MIT](https://img.shields.io/badge/Licença-MIT-A78BFA?style=flat-square&labelColor=211A3D)](LICENSE)

# KitMagoLinux

Scripts para preparar computadores e levar o terminal de trabalho para containers, VMs e WSL.

**Versão 1.0**, em fase de testes. O escopo está fechado: daqui em diante, só correções.

- **`devbox`** (pronto): instala uma IDE de terminal em Alpine, Debian e Ubuntu, e sabe se desinstalar.
- **`bootstrap.sh`**: menu que prepara o computador depois da instalação, em openSUSE,
  Ubuntu/Pop!\_OS 24.04 ou mais novo e Arch/CachyOS.

## Menu do computador

```bash
wget -qO- https://github.com/EuriandesJales/KitMagoLinux/archive/main.tar.gz | tar xz
cd KitMagoLinux-main && ./bootstrap.sh
```

Se faltar o `wget`, como no Arch, troque `wget -qO-` por `curl -L`. Quem já tem o git pode clonar o repositório.

Espaço marca, Tab muda de botão e Enter confirma. Primeiro você escolhe as seções, depois o que quer de
cada uma. A confirmação final separa o que será instalado do que já está pronto. Nada é instalado antes
dela, a não ser o `whiptail`, que desenha o menu.

| Seção | O que instala |
| --- | --- |
| `base` | git, curl, wget, compiladores, Flatpak com Flathub, zsh, tmux, micro, Alacritty, fastfetch, uv, tldr e ipython |
| `video` | Driver da NVIDIA, se houver uma placa dela, e codecs de vídeo e áudio |
| `programacao` | VS Code, GitHub CLI, Wireshark com captura de rede sem root e Docker com Compose |
| `aplicativos` | Chrome, Brave, Telegram, Discord, ZapZap, Spotify, VLC, OBS Studio, LibreOffice, Obsidian, Transmission e Flatseal |
| `jogos` | Steam, permissão para os controles, Heroic, Lutris, ProtonUp-Qt, bibliotecas de 32 bits, Wine, winetricks e Hydra (menos no openSUSE) |
| `kvm` | QEMU, libvirt, virt-manager, UEFI, TPM, rede padrão e grupo `libvirt` |
| `virtualbox` | VirtualBox, módulo do kernel e grupo `vboxusers` |
| `kali` | Máquina virtual do Kali: baixa 4 GB e pede 30 GB livres. Precisa da seção `kvm` |
| `devbox` | Podman, Distrobox e um container com o devbox, com pasta pessoal própria |

Rode com o seu usuário, sem `sudo`. Se algo falhar, o resto continua e o resumo diz o que faltou; rodar de
novo tenta só isso. O log fica em `~/.local/state/KitMagoLinux/`.

| Opção | Efeito |
| --- | --- |
| `--secoes=base,kvm` | Instala essas seções sem abrir o menu |
| `--yes` | Não pede confirmação. Só vale com `--secoes` |
| `--dry-run` | Mostra o que faria, sem mudar nada |
| `--sem-snapshot` | Não cria um snapshot do sistema antes de instalar |
| `--docker-group` | Põe você no grupo `docker`, o que equivale a dar acesso de root |
| `--permitir-kernel` | Deixa o VirtualBox trocar o kernel mesmo com driver da NVIDIA |
| `--base-devbox=alpine` | Base do container do devbox: `debian` (padrão) ou `alpine` |
| `--help` | Mostra a ajuda |

Antes e depois:

- **Arch e CachyOS:** o sistema inteiro é atualizado antes (`pacman -Syu`).
- **openSUSE Tumbleweed:** atualize com `sudo zypper dup` e reinicie antes, se faz tempo que não atualiza.
- **Snapshot:** se o snapper ou o Timeshift já estiver configurado, um snapshot do sistema é criado antes de
  instalar. Se ele falhar, nada é instalado. Sem essas ferramentas, o script avisa e segue. No openSUSE, ele
  vale pela instalação inteira: o snapper não cria mais dois a cada pacote, que encheriam a partição de boot.
- **Grupos `libvirt`, `wireshark`, `vboxusers` e `docker`:** só valem depois de sair da sessão e entrar de novo.
- **VirtualBox e módulo do kernel:** podem precisar de reinício ou, com Secure Boot, do registro da chave.
- **Controles na Steam:** depois de instalar, feche a Steam pelo menu dela, abra de novo e reconecte o controle.
- **VM do Kali:** usuário e senha são `kali`. Troque a senha com `passwd`.

O que os testes automáticos não alcançam está em [`docs/teste-menu.md`](docs/teste-menu.md). Os scripts
antigos ficam em `legado/` até esse roteiro passar.

### Driver da NVIDIA

O menu lê o modelo da placa e instala o driver que a própria distribuição indica para ele. Um driver que
já existe não é tocado.

| Distribuição | De onde vem a escolha |
| --- | --- |
| openSUSE | Lista de placas de cada driver, no repositório da NVIDIA |
| Ubuntu | `ubuntu-drivers`, só com módulos já assinados |
| Pop!\_OS | Lista de placas de cada driver, no repositório do Pop!\_OS |
| Arch | Série GTX 16 em diante. Para as anteriores, o driver só existe no AUR, e o menu não instala |
| CachyOS | `chwd`, a ferramenta dele |

Se não houver um driver atual para a placa, ou se o módulo não ficar pronto para o kernel, o computador
continua com o driver livre (nouveau). Depois de instalar, reinicie e rode `flatpak update`. No openSUSE com
Secure Boot, uma tela azul aparece ao reiniciar: escolha Enroll MOK, Continue e Yes, e digite a senha do root.

### Repositórios de fora da distribuição

São acrescentados só quando você marca o item que precisa deles. Os três últimos só são aceitos com a chave
fixada em [`lib/versoes.env`](lib/versoes.env).

| Repositório | Para | Onde |
| --- | --- | --- |
| Flathub | Aplicativos em Flatpak, só na sua conta | Todas |
| Microsoft | VS Code. O do Flathub não enxerga git, Node e Docker do computador, e só é usado no Arch | openSUSE e Ubuntu |
| NVIDIA | Driver | openSUSE |
| Packman Essentials | Codecs | openSUSE |

### Desfazer

O snapshot traz de volta os pacotes e o `/etc`. Flatpaks, uv, containers e máquinas virtuais ficam fora
dele e saem à parte. Os comandos com mais de uma opção estão na ordem openSUSE, Ubuntu e Arch.

| O que | Como desfazer |
| --- | --- |
| Tudo o que o snapshot alcança | `sudo snapper rollback N` e reinicie. `N` aparece no resumo e em `sudo snapper list`. Com o Timeshift: `sudo timeshift --restore` |
| Um pacote | `sudo zypper remove --clean-deps NOME`, `sudo apt purge --autoremove NOME` ou `sudo pacman -Rns NOME` |
| Um aplicativo em Flatpak | `flatpak uninstall --user --delete-data ID`. Os IDs estão em `flatpak list --user --app` |
| tldr e ipython | `uv tool uninstall tldr ipython` |
| uv | `rm -r ~/.local/bin/uv ~/.local/bin/uvx ~/.local/share/uv ~/.cache/uv` |
| Um grupo | `sudo gpasswd -d "$USER" libvirt`. O mesmo vale para `wireshark`, `vboxusers` e `docker` |
| Docker ligado com o sistema | `sudo systemctl disable --now docker.service docker.socket` |
| VM do Kali | Com ela desligada, `sudo virsh undefine kali` e `sudo sh -c 'rm /var/lib/libvirt/images/kali-*.qcow2'` |
| Container do devbox | `distrobox rm --force devbox-debian` e `rm -rf ~/.local/share/devbox-debian`, que apaga também o que você guardou nele |
| Codecs do openSUSE | `sudo zypper removerepo packman` e `sudo zypper dup --allow-vendor-change` |
| Repositório do VS Code | `sudo zypper removerepo vscode` ou `sudo rm /etc/apt/sources.list.d/vscode.sources` |
| Repositório da NVIDIA no openSUSE | Depois de tirar o driver, `sudo zypper removerepo nvidia` |
| Flathub | Depois de tirar os aplicativos dele, `flatpak remote-delete --user flathub` |
| Repositório `multilib` do Arch | O arquivo anterior está em `/etc/pacman.conf.antes-do-KitMagoLinux` |

**Sem vídeo depois do driver da NVIDIA?** Ctrl+Alt+F3 abre um terminal de texto. Entre com o seu usuário, rode
o comando da sua distribuição e reinicie com `sudo reboot`:

```bash
sudo zypper remove $(rpm -qa --qf '%{NAME} ' 'nvidia-*' 'libnvidia-*')   # openSUSE
sudo apt purge 'nvidia-*' 'libnvidia-*' 'linux-modules-nvidia-*'         # Ubuntu e Pop!_OS
sudo pacman -Rns $(pacman -Qq | grep '^nvidia')                          # Arch
```

No openSUSE, o menu que aparece ao ligar o computador também tem uma entrada para cada snapshot. Ligue por um
anterior e confirme com `sudo snapper rollback`.

## devbox

Num container, VM ou WSL, em x86_64:

```bash
wget -qO- https://raw.githubusercontent.com/EuriandesJales/KitMagoLinux/main/devbox.sh | sh -s -- --yes
```

Imagens Debian e Ubuntu mínimas não trazem `wget`. Nelas, antes:

```bash
apt-get update && apt-get install -y wget ca-certificates
```

Prefere ler antes de rodar? Clone e use o arquivo local:

```bash
git clone https://github.com/EuriandesJales/KitMagoLinux && cd KitMagoLinux && sh devbox.sh --dry-run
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
| `extras/` | Personalização do desktop: [rice do openSUSE](extras/README.md), papel de parede e configuração do i3 |
| `tests/` | Testes automáticos |
| `docs/` | Design, planos e o [roteiro de teste no WSL](docs/teste-wsl.md) |

Os scripts de `legado/`, sobretudo os de Arch e Pop!\_OS, têm problemas conhecidos, listados em
"Problemas a não levar adiante" no plano acima. Leia antes de rodar.

## Licença

[MIT](LICENSE). As configurações do Neovim em `devbox/dotfiles/nvim` partem do
[LazyVim Starter](https://github.com/LazyVim/starter), com licença
[Apache 2.0](devbox/dotfiles/nvim/LICENSE-LazyVim).

## Testes

Unitários, em segundos:

```bash
bash tests/run-unit.sh
```

Integração, num container limpo (Docker ou Podman):

```bash
bash tests/run-in-container.sh debian:stable-slim tests/integration/roundtrip_test.sh
```
