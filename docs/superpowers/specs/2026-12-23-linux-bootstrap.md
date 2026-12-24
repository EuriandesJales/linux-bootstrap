# linux-bootstrap — Plano do projeto

23 de dez. de 2026 · @Euriandes

O `linux-bootstrap` passa a ter um menu para preparar o computador por seções e um `devbox.sh`, que leva o terminal de trabalho para containers, VMs e WSL. Status: **para aprovação**; nenhum código foi alterado.

## Fluxo de uso

```
No computador pessoal
  bootstrap.sh (menu) → seção Devbox
    → instala Podman e Distrobox
    → cria um container Debian ou Alpine
    → roda devbox.sh dentro dele

Numa máquina qualquer, no trabalho
  container ou VM Debian/Alpine, ou WSL com Ubuntu
    → baixa e roda devbox.sh
    → trabalha
    → sh devbox.sh --uninstall
```

O segundo caminho é o do dia a dia e vence em caso de conflito. O `devbox.sh` não depende do menu nem do Distrobox.

|  | Menu (`bootstrap.sh`) | Devbox (`devbox.sh`) |
| --- | --- | --- |
| Onde roda | openSUSE, Arch/CachyOS, Pop!\_OS/Ubuntu | Container ou VM Debian/Alpine, WSL com Ubuntu |
| O que instala | Aplicativos gráficos, jogos, virtualização, programação | Terminal de desenvolvimento |
| Usuário | Comum, com `sudo` | Root, ou comum com `sudo` |

## Regras para os dois

- **Idempotência:** cada passo confere o estado antes de agir. Rodar de novo não duplica pacote, linha de configuração, container nem download.
- **Log:** um arquivo por execução em `~/.local/state/linux-bootstrap/` ou `~/.local/state/devbox/`, com o resumo do que falhou. Nada de log em `/tmp`.
- **Falhas:** um item que falha não derruba os outros; o código de saída final é diferente de zero.
- **Sem perguntas quando pedido:** `--yes` confirma tudo, `--dry-run` só mostra o que faria.
- **Segurança:** download com checksum conferido; nenhum segredo no repositório público.
- **Idioma:** mensagens, README e comentários em português.

## Menu e seções

O menu usa `whiptail`: marca com espaço, confirma com Enter, e cancelar não muda nada.

```
linux-bootstrap · openSUSE Tumbleweed
[x] Sistema base
[ ] Programação
[ ] Aplicativos gráficos
[ ] Jogos
[ ] Virtualização
[ ] Devbox
```

| Seção | Conteúdo proposto |
| --- | --- |
| Sistema base | git, curl, wget, compiladores, Flatpak/Flathub, zsh, tmux, micro, alacritty, fastfetch |
| Programação | VS Code, Wireshark, Docker e Compose |
| Aplicativos gráficos | Chrome, Telegram, Discord, Spotify, VLC, ZapZap, Flatseal |
| Jogos | Steam, Heroic, Lutris, ProtonUp-Qt, Hydra, Wine, winetricks, bibliotecas 32 bits |
| Virtualização | KVM/QEMU, libvirt, virt-manager, VirtualBox, imagens prontas |
| Devbox | Podman, Distrobox, container e `devbox.sh` |

Sem tela, `bootstrap.sh --secoes=base,virtualizacao --yes` faz o mesmo. O `whiptail` vem do pacote `newt` no openSUSE e `libnewt` no Arch; o script o instala se faltar.

Docker não coloca o usuário no grupo `docker` por padrão, porque isso equivale a root. A flag `--docker-group` liga.

### Seção Devbox

1. Instala Podman e Distrobox, se faltarem.
2. Pergunta a base: Debian ou Alpine.
3. Cria o container com **pasta pessoal própria**, para não mexer no `.zshrc` do computador.
4. Roda o `devbox.sh` dentro dele. Se o container já existe, só atualiza.

## Virtualização

KVM/QEMU é o principal, por ser mais leve no Linux. O VirtualBox fica instalado para as atividades da escola.

- **Convivência:** com [VirtualBox 7.2.2+ e kernel 6.16+](https://computingforgeeks.com/install-virtualbox-on-ubuntu-linux/), o KVM não precisa ser descarregado. No 7.1 há conflito.
- **Boot:** o script confere as versões e avisa; não altera `kvm.enable_virt_at_load`. Esse ajuste [travava o VirtualBox 7.2.10](https://www.altusintel.com/public-yyr5w0/), corrigido no 7.2.12.
- **Kernel:** a trava do openSUSE (não atualizar o kernel junto com o VirtualBox) vale só quando houver GPU NVIDIA.

**Imagens prontas.** Começa com o Kali para QEMU, que vem como [`.7z` com um disco `.qcow2`](https://www.kali.org/docs/virtualization/import-premade-qemu/). Outras entram numa lista com nome, versão, URL e SHA256.

1. Conferir o espaço livre (o download do Kali tem cerca de 3,6 GB; o disco extraído é maior).
2. Baixar com `wget -c`, que retoma downloads interrompidos.
3. Conferir o SHA256 antes de extrair.
4. Extrair e criar a VM no libvirt; se ela já existe, pular.
5. Lembrar de trocar a senha padrão `kali`/`kali`.

## Devbox

O [design do devbox](https://claude.ai/artifact/T63nNrMh5pEtJXJUgVxBnu) continua valendo para o kit, o desinstalador, o manifesto e os testes. Este plano altera os pontos abaixo, e prevalece onde houver diferença.

| Ponto | No design | Neste plano |
| --- | --- | --- |
| Repositório | Projeto público `devbox` separado | Dentro do `linux-bootstrap` |
| Entrada | `install.sh` | `devbox.sh` na raiz, em `sh` POSIX |
| Alvos | Alpine, Debian, Ubuntu e WSL, em VM, servidor ou container | Container ou VM Debian/Alpine, e WSL com Ubuntu |
| `uv` na limpeza | Faltava na lista “nunca remover” | Nunca é removido |
| Testes | Chamam `bash` num Alpine que não o tem | Chamam `sh devbox.sh` |
| Ordem | Editor (tarefa 8) antes das ferramentas (9) | 9 antes da 8 |

O `--uninstall` remove só o que o devbox instalou, nunca o que já estava na máquina, restaura os arquivos de configuração anteriores e mantém Python, `uv`, git, curl e ssh.

Para baixar e rodar numa máquina qualquer:

```
wget -qO- https://raw.githubusercontent.com/EuriandesJales/linux-bootstrap/main/devbox.sh | sh -s -- --yes
```

O `devbox.sh` baixado sozinho instala o `git`, clona o repositório e chama `devbox/`. Em imagem sem `wget` nem `curl` (Debian slim), instale um deles antes.

## Estrutura do repositório

```
bootstrap.sh      menu do computador pessoal
devbox.sh         entrada do devbox (sh POSIX)
lib/              log, falhas, sudo (parte do menu)
secoes/           uma por item do menu
distros/          opensuse.sh, arch.sh, ubuntu.sh
devbox/           bin, lib, modules, dotfiles, pins
imagens/          lista de imagens de VM
tests/
docs/
legado/           scripts antigos, até a troca terminar
```

| Hoje | Destino proposto |
| --- | --- |
| `post-install-opensuse.sh` | Base para `secoes/` e `distros/opensuse.sh` |
| `01-host-workstation.sh` | Reaproveitar KVM, snapshot, Wireshark e Flatpak; depois `legado/` |
| `arch/post-install.sh`, `post-install-popos.sh` | `distros/`, com as correções abaixo; depois `legado/` |
| `dev-setup-*.sh` | Programas gráficos vão para Programação, o terminal já está no devbox; depois `legado/` |
| `install-rice-opensuse.sh`, `dotfiles/i3conf` | `extras/`, sem mudança |
| `dotfiles/zshrc` (vazio), `WIP/` | Apagar |
| Dois planos de devbox na raiz | O de implementação vai para `docs/`; o de Distrobox sai |
| `README.md` | Reescrever para os dois fluxos |

Dos scripts `dev-setup-*`, ficam de fora: LunarVim, pyenv, PostgreSQL, Metasploit e fontes.

## Problemas a não levar adiante

Conferidos no [repositório](https://github.com/EuriandesJales/linux-bootstrap), commit `b9f03f4`; o 404 do Hydra vem da versão anterior deste documento.

| Gravidade | Script | Problema | Correção |
| --- | --- | --- | --- |
| Alta | Arch | `uv tool install tdlr`: nome trocado, pode instalar um pacote desconhecido | Usar `tldr` |
| Alta | Arch | `uv` baixado de `uv.link` | `https://astral.sh/uv/install.sh` |
| Alta | Arch | Usuário só entra no grupo `docker` se o grupo não existir | Conferir o usuário (só com `--docker-group`) |
| Alta | Arch | `newgrp docker` abre outro shell e trava o script | Remover; pedir novo login |
| Alta | Arch, Pop | Link do AppImage do Hydra retorna 404 | Trocar o formato (ver decisões) |
| Alta | Host openSUSE | O Hydra vem de `dl.flatpark.org`, mas só `dl.flathub.org` é permitido: a instalação é sempre recusada no padrão | Decidir a origem do Hydra |
| Média | Arch | `pacman -Sy` sem `-u` deixa atualização parcial | `pacman -Syu` |
| Média | Arch | Só `linux-headers`, mesmo com kernel CachyOS | Header conforme o kernel em uso |
| Média | Arch, Pop | Um pacote ausente aborta tudo | Contar falhas e seguir |
| Média | Pop | Diz aceitar Debian, mas usa o Docker do Ubuntu | Seção do computador só para Ubuntu/Pop!\_OS |
| Baixa | Pop | Resumo anuncia AppImageLauncher desativado | Remover |

## Ordem de trabalho

O devbox vem primeiro, porque é o que você usa no trabalho.

- [ ] **1. Limpeza:** criar `legado/` e `docs/`, apagar o que está vazio. Pronto quando os scripts antigos ainda rodam.
- [ ] **2. Devbox:** tarefas do design, com os ajustes acima. Pronto quando instala e desinstala em Debian, Alpine e WSL.
- [ ] **3. Menu no openSUSE:** `lib/`, seções e seção Devbox. Pronto quando rodar duas vezes não muda nada.
- [ ] **4. Virtualização:** KVM, VirtualBox e imagem do Kali. Pronto quando uma VM de cada liga.
- [ ] **5. Arch e Pop!\_OS/Ubuntu.** Pronto quando cada um passa numa VM limpa.
- [ ] **6. Fechamento:** `shellcheck`, README e remoção de `legado/`.

## Caminhos escolhidos

| Questão | Opções consideradas | Escolha e motivo |
| --- | --- | --- |
| Onde fica o devbox | Submódulo; arquivo único; pasta com `devbox.sh` | Pasta: um clone comum já traz tudo, e o código segue dividido |
| Devbox no openSUSE/Arch | Container; portar o devbox; esconder a opção | Container Debian/Alpine |
| Desinstalador | Manter; retirar | Manter, para máquinas que continuam em uso |
| Menu | `whiptail`; menu só em Bash; `gum` | `whiptail` (proposta): leve e funciona por SSH |

## Para você revisar

Estas são propostas minhas, ainda não discutidas.

- [ ] Conteúdo de cada seção do menu e o que fica de fora dos `dev-setup-*`.
- [ ] Destino de cada arquivo atual, inclusive `extras/` para o rice.
- [ ] Grupo `docker` desligado por padrão.
- [ ] Sem AppImage em nenhuma distro; Steam e VLC por Flatpak.
- [ ] Hydra: RPM com hash no openSUSE, AUR no Arch (após conferir o PKGBUILD), pacote oficial no Ubuntu, se houver.
- [ ] Só Kali na primeira lista de imagens.
