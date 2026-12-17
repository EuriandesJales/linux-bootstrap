# dev-box portátil — Plano do projeto

*Rascunho para validação. Nenhum código será gerado antes do seu aval.*

## 1. Objetivo

Transformar o `dev-setup-opensuse.sh` (que hoje altera o sistema inteiro: zypper, systemd, Docker, shell padrão, grupos) em um **ambiente de desenvolvimento descartável e portátil**, dentro de um container **Distrobox + Podman rootless**.

O resultado esperado:

- Em qualquer máquina com `podman` e `distrobox`, um único comando recria o mesmo ambiente.
- O host fica limpo: nada de `zypper install`, `usermod`, `systemctl enable` ou edição de `/etc` fora do container.
- Dá para **destruir e recriar** o ambiente sem perder código nem configurações.
- Dá para **levar o ambiente** para outra máquina (por registry ou por arquivo `.tar`).

## 2. O que o script atual faz (resumo da análise)

O script tem 12 módulos. Para o dev-box, cada um cai em uma de três categorias:

| Módulo do script | Destino no dev-box | Observação |
| --- | --- | --- |
| 1. Deps do sistema (devel\_basis, gcc, cmake, git, neovim, python3…) | **Dentro da imagem** | Núcleo do projeto |
| 2. Apps gráficos via Flatpak (VS Code, Wireshark, Flatseal) | **Fica no host** (fora do escopo) | Container não deve instalar GUI; VS Code conecta no container (ver §6) |
| 3. Rust via rustup | **Dentro da imagem** | Ver decisão D5 |
| 4. Ferramentas Python via uv (ruff, black, mypy, poetry, ipython, httpie) | **Dentro da imagem** | `uv tool install` continua válido |
| 5. LunarVim | **Reavaliar** | Instalador fixado no Neovim 0.9; Tumbleweed traz versão bem mais nova (D7) |
| 6. Docker + systemd + grupo docker | **Removido** | Substituído por Podman (D4) |
| 7. nmap, PostgreSQL, Metasploit | **Parcial** | nmap entra na imagem; PostgreSQL e Metasploit viram containers sob demanda (D6) |
| 8. Fontes MesloLGS NF | **Fica no host** | Fonte é do emulador de terminal, não do container |
| 9–10. Plugins Zsh, Powerlevel10k, .zshrc | **Dentro da imagem + dotfiles versionados** | Plugins na imagem, `.zshrc` no repositório |
| 11. Zsh como shell padrão (`usermod`) | **Removido** | Substituído por configuração do container (shell de entrada) |
| 0. Verificações (root, os-release, sudo keepalive) | **Simplificado** | Passa a validar apenas podman/distrobox no host |

Problemas do script atual que o novo projeto resolve por construção: execução não idempotente em sistema vivo, dependência de sudo, grupo `docker` equivalente a root, instalação via `curl | sh` sem versão fixa, e acoplamento a uma única distro.

## 3. Arquitetura proposta

Três camadas, cada uma com um papel claro:

**Camada 1 — Imagem (reprodutível, versionada).** Um `Containerfile` baseado em openSUSE Tumbleweed com todos os pacotes de sistema, compiladores, Rust, uv, pyenv, Neovim, plugins Zsh e ferramentas CLI. Construída com `podman build`, publicada em registry (ex.: ghcr.io) ou exportada como arquivo.

**Camada 2 — Container Distrobox (efêmero).** Criado a partir da imagem via `distrobox assemble` com um `distrobox.ini` declarativo. Pode ser apagado a qualquer momento.

**Camada 3 — Dados persistentes (portáteis).** Um diretório de HOME dedicado ao dev-box (ver D2) e a pasta de projetos. Só isso precisa de backup.

```
Host (qualquer distro com podman + distrobox)
 └─ distrobox "devbox"  ←  imagem ghcr.io/<você>/devbox:<tag>
      ├─ /usr, /opt   → vem da imagem (descartável)
      ├─ $HOME        → bind-mount de ~/.local/share/devbox/home (persistente)
      └─ ~/projects   → bind-mount do host (persistente)
```

## 4. Estrutura do repositório

```
devbox/
├── README.md
├── Makefile                 # atalhos: build, create, enter, export, import…
├── bin/
│   └── devbox               # CLI wrapper (bash) com subcomandos
├── image/
│   ├── Containerfile        # imagem principal
│   ├── packages/
│   │   ├── base.txt         # git, curl, make, gcc, cmake…
│   │   ├── shell.txt        # zsh, tmux, fzf, ripgrep, fd, bat, eza, zoxide…
│   │   ├── dev.txt          # neovim, luarocks, python3, libs -devel…
│   │   └── security.txt     # nmap, netcat (perfil opcional)
│   └── scripts/
│       ├── install-rust.sh  # rustup com versão/canal fixado
│       ├── install-uv-tools.sh
│       └── install-zsh-plugins.sh
├── dotfiles/
│   ├── zshrc
│   ├── tmux.conf
│   └── nvim/                # config do editor (ver D7)
├── distrobox.ini            # definição declarativa do container
├── scripts/
│   ├── host-check.sh        # valida podman/distrobox/subuid no host
│   ├── export.sh / import.sh
│   └── smoke-test.sh        # valida a imagem (gcc, rustc, uv, nvim…)
└── .github/workflows/
    └── build.yml            # build + smoke test + push (opcional)
```

## 5. A CLI `devbox`

Um wrapper fino para evitar decorar comandos do podman/distrobox:

| Comando | Ação |
| --- | --- |
| `devbox doctor` | Verifica podman, distrobox, subuid/subgid, espaço em disco |
| `devbox build [--profile …]` | Constrói a imagem localmente |
| `devbox pull` | Baixa a imagem publicada |
| `devbox create` | Cria o container via `distrobox assemble` |
| `devbox enter` | Entra no container (Zsh) |
| `devbox update` | Atualiza o ambiente (reconstrói a imagem e recria o container; dados permanecem) |
| `devbox export <arquivo>` | Gera `.tar.zst` com a imagem e, opcionalmente, o HOME |
| `devbox import <arquivo>` | Restaura em outra máquina |
| `devbox destroy` | Remove o container (nunca o HOME, a menos que `--purge`) |

## 6. Decisões que preciso que você valide

Cada item traz minha **sugestão padrão**. Se concordar com todas, basta dizer "aprovado".

**D1 — Imagem base.** Opções: `opensuse/tumbleweed` pura; imagem oficial `registry.opensuse.org/opensuse/distrobox` (já traz o necessário para o Distrobox); ou outra distro (Fedora, Ubuntu LTS, Arch). *Sugestão:* manter openSUSE para preservar os nomes de pacote do seu script, usando a imagem oficial do Distrobox se existir na versão atual (confirmo na implementação). Tumbleweed é rolling, então a imagem precisa de **tag por data** (`devbox:2026-11-29`) para ser reprodutível.

**D2 — HOME isolado ou compartilhado.** Por padrão o Distrobox compartilha seu `$HOME` real com o container, o que mistura dotfiles, caches e `~/.cargo` com o host. Com `--home`, o container usa um HOME próprio. *Sugestão:* **HOME isolado** (`~/.local/share/devbox/home`) com a pasta de projetos montada à parte. É o que torna o ambiente realmente portátil e evita conflito com a configuração do host.

**D3 — Onde ficam as toolchains (Rust, uv, pyenv).** Na imagem, são reprodutíveis, mas atualizar exige rebuild. No HOME, atualizam livremente com `rustup update`, mas dependem do volume. *Sugestão:* **rustc/cargo/uv instalados na imagem** com versões fixadas, e o HOME guarda só o que é mutável (`~/.cargo/registry`, caches, targets extras, pyenv versions).

**D4 — Docker.** Docker dentro de um container rootless é complicado e o grupo `docker` equivale a root no host. *Sugestão:* **remover Docker** e usar Podman. Dentro do dev-box, `podman`/`docker` ficam disponíveis via `distrobox-host-exec` (usa o Podman do host) ou via socket do host. Alias `docker=podman` e `docker-compose` por `podman-compose`.

**D5 — Perfis de imagem.** Em vez de uma imagem gigante, oferecer perfis: `base` (compiladores, shell, git), `+rust`, `+python`, `+security` (nmap, netcat). *Sugestão:* **build único com ARG `PROFILES`**, padrão `base,rust,python`. Segurança é opt-in.

**D6 — PostgreSQL e Metasploit.** Serviços com systemd não combinam com o container de dev. *Sugestão:* **PostgreSQL e Metasploit como containers sob demanda** (`devbox svc postgres up`, wrapper `msfconsole` via Podman, como o seu script já faz). Nada de `systemctl` dentro do dev-box. Wireshark continua como Flatpak no host.

**D7 — Editor.** O LunarVim da sua versão do script está fixado em Neovim 0.9 e já gera aviso no Tumbleweed. *Sugestão:* **trocar por LazyVim ou kickstart.nvim**, versionando a config em `dotfiles/nvim/`, ou fixar Neovim 0.9 na imagem se preferir manter LunarVim. Qual você quer?

**D8 — Integração com VS Code (host).** O Flatpak do VS Code não enxerga o container. *Sugestão:* documentar duas rotas: (a) extensão **Dev Containers** apontando para o container Podman; (b) abrir o terminal do VS Code com `flatpak-spawn --host distrobox enter devbox`. Fica como documentação, não como código.

**D9 — Distribuição da imagem.** Opções: registry público/privado (ghcr.io), arquivo `.tar.zst` transportável, ou apenas build local a partir do repositório. *Sugestão:* suportar **as três**, com o registry como caminho principal e o arquivo para uso offline.

**D10 — Idioma e logging.** O script atual usa mensagens em português com cores e log em `/tmp`. *Sugestão:* manter **português** na CLI e nos comentários, reaproveitando suas funções `log/info/warn/erro` no `bin/devbox`.

## 7. Fases de implementação

**Fase 1 — Núcleo.** `Containerfile` com pacotes base, shell e dev; `distrobox.ini`; `devbox create/enter/destroy`. Critério: entrar no container e compilar um programa C/C++ e um projeto Rust.

**Fase 2 — Toolchains e shell.** rustup, uv e ferramentas Python, pyenv, plugins Zsh, Powerlevel10k, dotfiles. Critério: `smoke-test.sh` passa e o prompt renderiza corretamente.

**Fase 3 — Portabilidade.** `export/import`, build com tag por data, workflow de CI opcional. Critério: restaurar em uma segunda máquina (ou VM) e obter ambiente idêntico.

**Fase 4 — Extras.** Perfil de segurança, serviços sob demanda (PostgreSQL, Metasploit), documentação de integração com VS Code.

## 8. Riscos e pontos de atenção

- **Rolling release:** reconstruir a imagem em datas diferentes pode quebrar pacotes. Mitigação: tag por data e manter a última imagem boa exportada.
- **Rootless + ferramentas de rede:** nmap com varredura SYN e captura de pacotes precisam de capacidades que o container rootless não tem por padrão. Mitigação: documentar `--cap-add` ou rodar essas ferramentas no host.
- **Ferramentas de segurança ofensiva:** manter Metasploit isolado em container próprio e fora do perfil padrão.
- **`curl | sh` na build:** rustup, uv e instaladores externos serão baixados com versão fixa e verificação de checksum sempre que o projeto upstream oferecer.
- **Compatibilidade de pacotes:** parte da lista usa alternativas de nome (`a|b`). Na imagem, os nomes serão fixados e validados no build, falhando cedo se algum sumir.
- **Tamanho da imagem:** com todos os perfis, deve passar de 2 GB. Os perfis e o cache de camadas ajudam.

## 9. Requisitos do host

- Podman 4.x ou superior, rootless, com `/etc/subuid` e `/etc/subgid` configurados.
- Distrobox 1.7 ou superior.
- Cerca de 10 GB livres para imagem, caches e HOME.
- Linux (qualquer distro). WSL2 deve funcionar; macOS não é alvo.

## 10. Fora do escopo

Instalar apps gráficos dentro do container, alterar o sistema host, gerenciar systemd dentro do dev-box, e suporte a outras arquiteturas além de x86\_64 (pode ser adicionado depois).

## 11. O que preciso de você

1. **Aprovação geral** ou ajustes nas decisões **D1 a D10**.
2. Nome final do projeto e da CLI (sugestão: `devbox`).
3. Registry onde pretende publicar a imagem (ou "só local por enquanto").
4. Se há ferramentas ou linguagens que faltam na lista atual (Go, Node, Java, C#…).

Com o aval, começo pela **Fase 1** e entrego cada fase para você testar antes de seguir.
