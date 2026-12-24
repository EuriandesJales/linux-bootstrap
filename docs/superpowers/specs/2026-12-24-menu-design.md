# Menu de pós-instalação — Design

24 de dez. de 2026. Status: **aprovado**. Detalha os passos 3, 4 e 5 da "Ordem de trabalho" de
[`2026-12-23-linux-bootstrap.md`](2026-12-23-linux-bootstrap.md), que continua valendo. Onde houver
diferença, vale este documento.

## Objetivo

Depois de formatar o computador, um comando (`./bootstrap.sh`) deixa tudo pronto em openSUSE,
Ubuntu/Pop!\_OS ou Arch/CachyOS. Substitui os três scripts de pós-instalação de `legado/` e
acrescenta KVM/QEMU.

**Não são metas:** LunarVim, pyenv, PostgreSQL, Metasploit, fontes, visual do desktop (`extras/`) e
desinstalar o que o menu instalou.

**Seria um fracasso:** mudar algo depois de um cancelamento; atualizar o kernel sem avisar num
computador com NVIDIA; dar acesso de root pelo grupo `docker` sem pedido; parar tudo por causa de
um item; esconder uma falha.

## Como funciona

1. `bootstrap.sh` recusa root e distro desconhecida, e instala o `whiptail` se faltar.
2. O menu lista as seções. Espaço marca, Enter confirma, Esc cancela.
3. Cada seção marcada mostra seus itens, todos ligados, para desmarcar o que não quiser.
4. Um resumo pede a confirmação final. Até aqui, nada foi instalado além do `whiptail`.
5. Cada item confere o estado, age e confere de novo. No fim, o resumo lista o que falhou.

Sem menu: `./bootstrap.sh --secoes=base,kvm --yes`. `--dry-run` só mostra o que faria.
O código de saída é diferente de zero se algo falhou.

| Seção | Nome em `--secoes` | Itens |
| --- | --- | --- |
| Sistema base | `base` | git, curl, wget, compiladores, Flatpak/Flathub, zsh, tmux, micro, alacritty, fastfetch, uv, tldr, ipython |
| Programação | `programacao` | VS Code, Wireshark, Docker e Compose |
| Aplicativos | `aplicativos` | Chrome, Telegram, Discord, Spotify, VLC, ZapZap, Flatseal |
| Jogos | `jogos` | Steam, Heroic, Lutris, ProtonUp-Qt, Hydra, Wine, winetricks, bibliotecas 32 bits |
| KVM/QEMU | `kvm` | QEMU, libvirt, virt-manager, UEFI, TPM, rede padrão, grupo `libvirt` |
| VirtualBox | `virtualbox` | VirtualBox e módulo do kernel, grupo `vboxusers` |
| VM do Kali | `kali` | download, conferência do SHA256 e criação da VM |
| Devbox | `devbox` | Podman, Distrobox, container Debian ou Alpine e `devbox.sh` |

## Regras por item

- **KVM:** sem `vmx`/`svm` na CPU, ou sem `/dev/kvm`, avisa que a virtualização está desligada na
  BIOS e conta como falha, mas instala o resto. Aceita `libvirtd` e os daemons modulares.
- **VirtualBox com NVIDIA:** simula a instalação; se ela trocaria o kernel, pula com aviso.
  `--permitir-kernel` libera.
- **VirtualBox e KVM juntos:** avisa se o VirtualBox for anterior ao 7.2.2 ou o kernel ao 6.16.
  É o caso do Ubuntu 24.04, que traz o VirtualBox 7.0.16.
- **Docker:** só coloca o usuário no grupo `docker` com `--docker-group`.
- **Flatpak:** sempre `--user`. Com driver NVIDIA, instala a extensão GL da mesma versão.
- **Hydra:** o projeto deixou de publicar RPM (conferido em 24/12/2026: só `.deb` e AppImage). `.deb`
  oficial com SHA256 fixado no Ubuntu 24.04+; AUR com commit fixado no Arch; o item não aparece no
  openSUSE.
- **Pacote ausente na distro:** itens opcionais viram aviso, não falha. É o caso do `wine` no openSUSE
  Tumbleweed, que não está no repositório principal.
- **VM do Kali:** confere o espaço em disco, retoma download interrompido, não recria a VM e lembra
  de trocar a senha padrão.
- **Arch:** `pacman -Syu`, nunca `-Sy` sozinho; headers do kernel em uso.
- **Devbox:** o container tem pasta pessoal própria e não mexe no `.zshrc` do computador.

## Abordagens consideradas

| Opção | Ponto fraco |
| --- | --- |
| **`whiptail` (escolhida)** | Visual simples, mas é leve, vem nas três famílias e funciona por SSH |
| Menu só em Bash | Tela pior e mais código para manter |
| `gum` | Mais bonito, mas exige baixar um programa extra antes de tudo |

## Testes e limites

Em containers das três famílias: menu, seleção, instalação dos pacotes e segunda execução sem
mudanças. Serviços, rede e uma VM ligada: no próprio runner do GitHub (Ubuntu). Driver NVIDIA,
VirtualBox, aplicativos gráficos e uma VM no openSUSE e no Arch só podem ser conferidos em
computador real, com um roteiro em `docs/teste-menu.md`.

Os scripts antigos ficam em `legado/` até esse teste passar. A entrega vai em um PR próprio.

## Fica a cargo de quem implementa

Divisão de funções, textos das mensagens e nomes de pacote por distro, desde que conferidos.
