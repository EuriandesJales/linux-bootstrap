# devbox — Plano de Implementação

Data: 2026-12-01 · Salvar no repositório como `docs/superpowers/plans/2026-12-01-devbox.md`

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Um comando instala a IDE de terminal do dono (LazyVim, zsh, tmux e ferramentas) em Alpine, Debian e Ubuntu, e `--uninstall` remove as ferramentas de desenvolvimento.

**Architecture:** `install.sh` (POSIX sh) garante bash, curl e git e entrega para `bin/devbox` (bash). Ele carrega `lib/` (funções pequenas e testáveis) e `modules/` (um por grupo de ferramentas). O manifesto `~/.devbox/manifest` registra tudo que o devbox adicionou, e o desinstalador remove só isso.

**Tech Stack:** POSIX sh, bash, harness de testes próprio (`tests/lib/assert.sh`), containers `alpine:latest`, `debian:stable-slim` e `ubuntu:24.04` nos testes de integração (docker ou podman, só como ferramenta de teste), GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-01-devbox-design.md` (exportar em Markdown do doc https://claude.ai/artifact/LKMzsjqDaLekJQZdSJJbGb)

## Global Constraints

- Um comando, sem perguntas na instalação: `--yes`, alias `--no-confirm`.
- Primeiro passo em `sh` POSIX (o Alpine não tem bash): `install.sh` instala `bash`, `curl` e `git` e só então continua.
- Roda como root sem assumir `sudo`; usuário comum só com `sudo`, senão aborta com mensagem clara.
- Alvos: Alpine, Debian, Ubuntu (inclui WSL); somente x86\_64.
- Neovim: em glibc, tarball oficial com versão fixa e checksum (glibc ≥ 2.31); no Alpine, `apk`. Todo download é verificado por checksum.
- `pip` global é bloqueado: Python de projeto via `uv`.
- Português em README, mensagens do instalador e comentários.
- Manifesto em `~/.devbox`. Nunca remover o que já existia. Nunca `autoremove`.
- O shell de login não muda, salvo `--set-default-shell` (revertido ao desinstalar).
- Tema: starship sem Nerd Font por padrão (`--nerd-font` liga os ícones). Nenhum alias para `grep`, `find` ou `cat`.
- Ficam após `--uninstall`: python, uv, git, curl, ssh. Saem: tmux, byobu, zsh e plugins, LazyVim e Neovim, htop, btop, Rust, tldr, Node, nmap, ansible, Terraform, shellcheck, shfmt, ruff, pwsh, agy. `--keep <item>` preserva um item.
- Nenhum segredo no repositório. Login do Copilot e do `agy` é manual, por máquina.

**Decisões do plano (fora do spec):** `ruff` entra com as ferramentas de dev porque `devbox check` precisa dele; `pwsh` vem do tarball oficial (sem repositório extra); flags `--with-nmap`, `--with-byobu`, `--nerd-font`; `--uninstall` pede confirmação quando não há `--yes`; variável `DEVBOX_MODULES` escolhe módulos (usada nos testes).

## Review Focus

1. Segunda execução: o devbox não faz backup do próprio `.zshrc` por cima do original (Tarefas 4, 6 e 7).
2. `curl | sh` consome o stdin e `HOME` pode estar vazio: nenhum comando lê stdin, o apt nunca pergunta, `HOME` é resolvido pelo passwd (Tarefas 3 e 5).
3. Download corrompido ou checksum errado: o módulo aborta sem deixar diretório pela metade, os outros seguem, o exit final é ≠ 0 (Tarefas 4 e 9).
4. Desinstalar sem manifesto ou com manifesto corrompido: não remove nada, explica, exit ≠ 0 (Tarefa 10).
5. Pacote ausente no repositório da distro (byobu, tldr, arp-scan no Alpine): aviso e segue; o exit é ≠ 0 só se faltou algo obrigatório (Tarefas 3 e 6).

## Estrutura de arquivos

```
install.sh                 bootstrap POSIX sh
bin/devbox                 CLI: install, uninstall, check
lib/   log.sh args.sh distro.sh version.sh manifest.sh pkg.sh pkgmap.sh backup.sh download.sh uninstall.sh check.sh
modules/   base.sh shell.sh devtools.sh editor.sh optional.sh
dotfiles/  zshrc tmux.conf env.sh nvim/
pins/versions.env          versões, checksums e tags fixados
tests/  lib/assert.sh run-unit.sh run-in-container.sh unit/ integration/ fixtures/
README.md  .github/workflows/test.yml
```

Ordem dos módulos em `bin/devbox`: `base shell devtools editor optional` (o editor vem depois do Node, que o Mason e o Copilot exigem).

## Tarefas

### Tarefa 1: Esqueleto, log e argumentos

**Files:** Create `lib/log.sh`, `lib/args.sh`, `tests/lib/assert.sh` (POSIX sh), `tests/run-unit.sh`, `tests/unit/args_test.sh`

**Interfaces:**

- Produces: `log|info|warn|erro|titulo MSG` (`erro` vai para stderr); `usage`; `parse_args "$@"` define `DEVBOX_ACTION` (`install|uninstall|check`), `OPT_YES`, `OPT_KEEP` (itens separados por espaço), `OPT_WITH_NMAP|OPT_WITH_BYOBU|OPT_WITH_PWSH|OPT_WITH_AI|OPT_SET_DEFAULT_SHELL|OPT_NERD_FONT` (0 ou 1), `OPT_FILE`. Retorna 64 em opção inválida. Harness: `assert_eq ESPERADO ATUAL`, `assert_contains TEXTO TRECHO`, `assert_status N CMD...`, `assert_file CAMINHO`, `assert_no_file CAMINHO`.

* [ ] **Step 1: Escrever os testes em `tests/unit/args_test.sh`**
  - `test_default_action_is_install`: `parse_args` sem argumentos → `DEVBOX_ACTION=install`, `OPT_YES=0`.
  - `test_yes_and_alias`: `--yes` e `--no-confirm` → `OPT_YES=1`.
  - `test_uninstall_with_keep`: `--uninstall --keep node --keep nmap` → `DEVBOX_ACTION=uninstall`, `OPT_KEEP='node nmap'`.
  - `test_with_flags`: `--with-pwsh --with-ai` → `OPT_WITH_PWSH=1`, `OPT_WITH_AI=1`, `OPT_WITH_NMAP=0`.
  - `test_check_takes_file`: `check x.sh` → `DEVBOX_ACTION=check`, `OPT_FILE=x.sh`.
  - `test_unknown_flag_returns_64`: `--xyz` → status 64 e stderr com `Opção desconhecida: --xyz`.
  - `test_keep_unknown_item_returns_64`: `--keep banana` → status 64 e stderr lista os itens válidos: `node nmap ansible terraform pwsh agy shellcheck shfmt ruff rust tmux byobu zsh nvim htop tldr`.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA (`lib/args.sh` não existe).
* [ ] **Step 3: Implementar** `parse_args`, `usage` (texto em português, começa com `Uso:`) e as funções de log; `run-unit.sh` descobre `tests/unit/*_test.sh`, roda cada `test_*` em subshell, imprime PASS/FAIL por nome e sai com 1 se algo falhar.
* [ ] **Step 4: Rodar e ver passar:** `bash tests/run-unit.sh` → todos PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: esqueleto, log e parser de argumentos'`

### Tarefa 2: Detecção de ambiente e versões

**Files:** Create `lib/distro.sh`, `lib/version.sh`, `tests/fixtures/os-release.{alpine,debian,ubuntu,fedora}`, `tests/unit/distro_test.sh`

**Interfaces:**

- Produces: `detect_family` (imprime `apk` ou `apt`; lê `$OS_RELEASE_FILE`, padrão `/etc/os-release`); `libc_from_ldd_output TEXTO` (imprime `musl` ou `glibc`); `detect_libc`; `detect_privilege` (imprime `root`, `sudo` ou `none`; usa `$DEVBOX_EUID`, padrão `id -u`); `run_priv CMD...`; `require_x86_64 [ARQ]`; `version_ge ATUAL MINIMA`.

* [ ] **Step 1: Escrever os testes**
  - `test_detect_family`: fixtures alpine → `apk`; debian e ubuntu → `apt`; fedora → status 1 e stderr `distribuição não suportada`.
  - `test_libc_from_ldd_output`: `musl libc (x86_64)` → `musl`; `ldd (Debian GLIBC 2.36-9) 2.36` → `glibc`.
  - `test_detect_privilege`: euid 0 → `root` mesmo sem `sudo`; euid 1000 com `sudo` no PATH → `sudo`; euid 1000 sem `sudo` → `none`.
  - `test_run_priv_aborts_without_privilege`: privilégio `none` → status 77 e mensagem `precisa de root ou sudo`.
  - `test_require_x86_64`: `aarch64` → status 1 e mensagem `somente x86_64`; `x86_64` → 0.
  - `test_version_ge`: `0.11.6 0.10` → 0; `0.9.5 0.10` → 1; `18.0.0 18` → 0; `2.31 2.27` → 0.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA (`lib/distro.sh` não existe).
* [ ] **Step 3: Implementar** as funções acima; `version_ge` compara campo a campo numericamente, sem `sort -V` (o busybox pode não ter).
* [ ] **Step 4: Rodar e ver passar:** `bash tests/run-unit.sh` → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: detecção de distro, privilégio e versões'`

### Tarefa 3: Manifesto e camada de pacotes

**Files:** Create `lib/manifest.sh`, `lib/pkgmap.sh`, `lib/pkg.sh`, `tests/unit/manifest_test.sh`, `tests/unit/pkg_test.sh`

**Interfaces:**

- Consumes: `detect_family`, `run_priv`, `warn`.
- Produces: `devbox_home` (imprime `${DEVBOX_HOME:-<home>/.devbox}`; se `HOME` estiver vazio, usa o diretório do passwd); `manifest_add|manifest_has|manifest_remove KIND VALOR` e `manifest_list KIND` (KIND em `pkg dir file backup shell`; arquivo `$(devbox_home)/manifest`, linhas `KIND`, TAB, `VALOR`, sem duplicatas); `pkg_name LOGICO` (imprime um ou mais nomes da distro; status 1 se não existe); `pkg_installed NOME`; `pkg_install LOGICO...` (falha → status 1); `pkg_install_optional LOGICO...` (aviso, status 0, acumula em `MISSING_OPTIONAL`); `pkg_remove NOME...`. As funções internas `pm_installed`, `pm_install`, `pm_remove` podem ser sobrescritas nos testes.
- Nomes lógicos: `git curl wget unzip ssh python ripgrep fd fzf tmux htop btop zsh tldr nmap arp-scan byobu nodejs npm shellcheck shfmt neovim compiler`.

* [ ] **Step 1: Escrever os testes**
  - `test_manifest_add_is_idempotent`: adicionar o mesmo par duas vezes deixa uma linha.
  - `test_devbox_home_without_HOME`: com `env -u HOME`, `devbox_home` = `<home do passwd>/.devbox`.
  - `test_pkg_install_records_only_new`: com `git` já instalado, `pkg_install git curl` chama `pm_install` só com `curl` e o manifesto tem `pkg curl`, sem `git`.
  - `test_pkg_name`: apt → `fd-find`, `openssh-client`, `python3`; apk → `fd`, `openssh-client`, `python3`; `compiler` → `gcc make` (apt) e `build-base` (apk).
  - `test_pkg_install_optional_missing_warns`: nome inexistente → status 0, aviso com o nome, nome em `MISSING_OPTIONAL`.
  - `test_pkg_remove_never_autoremove`: com `apt-get` falso que grava os argumentos, a chamada contém `remove -y` e não contém `autoremove` nem `purge`.
  - `test_apt_noninteractive`: `pm_install` no apt exporta `DEBIAN_FRONTEND=noninteractive` e passa `-y`.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA.
* [ ] **Step 3: Implementar** as funções; ao registrar, `pkg_install` consulta `pkg_installed` antes de instalar e só grava no manifesto o que estava ausente.
* [ ] **Step 4: Rodar e ver passar:** `bash tests/run-unit.sh` → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: manifesto e camada de pacotes'`

### Tarefa 4: Backup de dotfiles e download verificado

**Files:** Create `lib/backup.sh`, `lib/download.sh`, `tests/unit/backup_test.sh`, `tests/unit/download_test.sh`

**Interfaces:**

- Consumes: `manifest_add`, `manifest_list`.
- Produces: `write_managed ORIGEM DESTINO` (copia com a primeira linha `# devbox:managed`); `backup_if_exists CAMINHO` (move para `CAMINHO.devbox-bak.<timestamp>` e grava `backup CAMINHO|BACKUP`; não faz nada se o arquivo já tem a marca `# devbox:managed`); `restore_backups`; `fetch_verified URL SHA256 DESTINO` (baixa para `DESTINO.part`, confere com `sha256sum`, move; em falha remove o `.part` e retorna 1).

* [ ] **Step 1: Escrever os testes**
  - `test_backup_moves_original_and_records`: arquivo `ORIGINAL` vira backup e o manifesto ganha `backup`.
  - `test_backup_skips_devbox_managed_file`: arquivo com a marca não gera segundo backup, e o backup original continua único.
  - `test_restore_backups_restores_original_content`: após `write_managed`, `restore_backups` devolve `ORIGINAL`.
  - `test_fetch_verified_ok`: URL `file://` com checksum correto → status 0 e arquivo no destino.
  - `test_fetch_verified_mismatch_leaves_nothing`: checksum errado → status 1, sem destino e sem `.part`.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA.
* [ ] **Step 3: Implementar** as quatro funções; o download usa `curl -fsSL`, sem ler stdin.
* [ ] **Step 4: Rodar e ver passar:** `bash tests/run-unit.sh` → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: backup de dotfiles e download verificado'`

### Tarefa 5: Bootstrap `install.sh` e runner de containers

**Files:** Create `install.sh`, `bin/devbox` (por enquanto só carrega `lib/args.sh` e imprime `usage` em `--help`), `tests/run-in-container.sh`, `tests/integration/bootstrap_test.sh`

**Interfaces:**

- Produces: `install.sh [flags]`, com a constante `DEVBOX_REPO_URL` no topo (valor: URL do repositório público; o dono informa ao criá-lo) e a variável `DEVBOX_SRC` (se definida, usa esse diretório em vez de clonar). Chama `bash "$DEVBOX_SRC/bin/devbox" "$@"`. Runner: `tests/run-in-container.sh IMAGEM SCRIPT` detecta `docker` ou `podman` (`CONTAINER_CLI` sobrepõe), monta o repo em `/src` somente leitura e executa `SCRIPT` com `sh`. Scripts de integração são POSIX sh.

* [ ] **Step 1: Escrever `tests/integration/bootstrap_test.sh`** (rodado em `alpine:latest`, `debian:stable-slim` e `ubuntu:24.04`)
  - `test_bootstrap_installs_bash_curl_git`: `DEVBOX_SRC=/src sh /src/install.sh --help` → status 0, saída contém `Uso:`, e depois `command -v bash curl git` encontra os três.
  - `test_pipe_stdin_does_not_hang`: `cat /src/install.sh | DEVBOX_SRC=/src sh -s -- --help` → status 0 em até 60 s.
  - `test_home_unset`: `env -u HOME DEVBOX_SRC=/src sh /src/install.sh --help` → status 0.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-in-container.sh alpine:latest tests/integration/bootstrap_test.sh` → FALHA (`install.sh` não existe).
* [ ] **Step 3: Implementar** `install.sh`: detecta `apk` ou `apt-get`, instala `bash curl git` (no apt: `apt-get update` e `DEBIAN_FRONTEND=noninteractive`, sempre com `</dev/null`), usa `sudo` só se não for root, e faz o clone raso de `DEVBOX_REPO_URL` para `$(devbox_home)/src` quando `DEVBOX_SRC` não existe.
* [ ] **Step 4: Rodar e ver passar:** o mesmo comando nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: bootstrap install.sh e runner de containers'`

### Tarefa 6: Módulo base, uv e fluxo principal

**Files:** Create `modules/base.sh`, `pins/versions.env`; Modify `bin/devbox`; Test `tests/unit/pins_test.sh`, `tests/unit/main_test.sh`, `tests/integration/base_test.sh`

**Interfaces:**

- Consumes: `pkg_install`, `pkg_install_optional`, `fetch_verified`, `manifest_add`, `detect_libc`.
- Produces: `module_base_install`; em `bin/devbox`, `run_install` roda os módulos de `DEVBOX_MODULES` (padrão `base shell devtools editor optional`), acumula falhas em `MODULE_FAILURES`, imprime um `Resumo` (ok, falhos, opcionais ausentes) e sai com 1 só se um módulo obrigatório falhou. `pins/versions.env` define `UV_VERSION`, `UV_SHA256_X86_64_MUSL`, `NVIM_VERSION`, `NVIM_SHA256_X86_64`, `NVIM_MIN`, `STARSHIP_VERSION`, `STARSHIP_SHA256`, `RUSTUP_INIT_SHA256_GLIBC`, `RUSTUP_INIT_SHA256_MUSL`, `NODE_MIN`, `TERRAFORM_VERSION`, `TERRAFORM_SHA256`, `PWSH_VERSION`, `PWSH_SHA256_LINUX_X64`, `PWSH_SHA256_LINUX_MUSL_X64` e as tags dos quatro plugins do zsh (`ZSH_AUTOSUGGESTIONS_TAG` etc.), com os valores estáveis vigentes no dia da implementação.

* [ ] **Step 1: Escrever os testes**
  - `test_pins_have_valid_checksums` (unit): todo `*_SHA256*` casa `^[0-9a-f]{64}$` e todo `*_VERSION` e `*_TAG` é não vazio.
  - `test_required_failure_sets_exit_1` (unit): módulo falso que retorna 1 → `run_install` sai com 1 e o resumo o lista.
  - `test_optional_missing_does_not_fail` (unit): só `MISSING_OPTIONAL` preenchido → exit 0 e o resumo lista os nomes.
  - `test_base_tools_present` (integração, 3 imagens, `DEVBOX_MODULES=base bash /src/bin/devbox --yes`): `command -v git curl wget ssh python3 uv rg fd fzf tmux htop gcc` encontra todos, `uv --version` roda e `fd --version` roda (no Debian e no Ubuntu exige o link `fd` para `fdfind`, registrado no manifesto como `file`).
  - `test_install_twice_is_idempotent` (integração): rodar duas vezes mantém o mesmo número de linhas no manifesto.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` e `bash tests/run-in-container.sh alpine:latest tests/integration/base_test.sh` → FALHA.
* [ ] **Step 3: Implementar** `module_base_install` (o `uv` é o binário estático musl em `~/.local/bin/uv`, em qualquer distro; `tldr` entra por `pkg_install_optional`) e `run_install` em `bin/devbox`.
* [ ] **Step 4: Rodar e ver passar:** os mesmos comandos nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: módulo base, uv e fluxo principal'`

### Tarefa 7: Módulo do shell (zsh, plugins, starship, tmux)

**Files:** Create `modules/shell.sh`, `dotfiles/zshrc`, `dotfiles/tmux.conf`, `dotfiles/env.sh`; Test `tests/integration/shell_test.sh`

**Interfaces:**

- Consumes: `pkg_install`, `backup_if_exists`, `write_managed`, `fetch_verified`, `manifest_add`, `OPT_SET_DEFAULT_SHELL`, `OPT_NERD_FONT`.
- Produces: `module_shell_install`; `~/.devbox/env.sh` (põe `~/.devbox/bin` e `~/.local/bin` no PATH; o `zshrc` o carrega, usuários de bash o carregam com `. ~/.devbox/env.sh`). Plugins em `~/.devbox/zsh/plugins` (clone raso pela tag pinada), starship estático musl em `~/.devbox/bin/starship`, `~/.config/starship.toml` vindo de `starship preset no-nerd-font` (preset padrão com `--nerd-font`). `--set-default-shell` grava `shell VALOR_ORIGINAL` no manifesto; no Alpine instala `shadow` para ter `usermod`.

* [ ] **Step 1: Escrever os testes** (3 imagens, `DEVBOX_MODULES='base shell'`)
  - `test_zsh_loads_with_plugins`: `zsh -ic 'echo $ZSH_VERSION'` → status 0 sem erro em stderr; `zsh -ic 'whence -w _zsh_autosuggest_start'` contém `function`.
  - `test_no_aliases_for_grep_find_cat`: `zsh -ic 'alias grep find cat'` → status ≠ 0.
  - `test_login_shell_unchanged`: o shell do root no passwd é o mesmo antes e depois; com `--set-default-shell` muda e o manifesto guarda o original.
  - `test_second_run_keeps_original_zshrc_backup`: com `~/.zshrc` contendo `ORIGINAL`, instalar duas vezes e rodar `restore_backups` devolve `ORIGINAL`.
  - `test_tmux_conf_valid`: `tmux -f ~/.tmux.conf start-server ';' kill-server` → status 0.
  - `test_default_prompt_is_ascii_safe`: `~/.config/starship.toml` não contém os bytes 0xEE nem 0xEF (área privada dos ícones Nerd Font).
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-in-container.sh alpine:latest tests/integration/shell_test.sh` → FALHA.
* [ ] **Step 3: Implementar** o módulo; o `zshrc` carrega autosuggestions, syntax-highlighting (por último), history-substring-search e completions, `starship init zsh`, e nenhum alias que substitua comandos padrão (`ls` e `ll` com `eza` só se existir).
* [ ] **Step 4: Rodar e ver passar:** o mesmo comando nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: módulo do shell com zsh, plugins, starship e tmux'`

### Tarefa 8: Módulo do editor (Neovim + LazyVim)

**Files:** Create `modules/editor.sh`, `dotfiles/nvim/` (starter do LazyVim com `lazyvim.json` e `lua/plugins/devbox.lua`), `tests/fixtures/bad.sh`, `tests/unit/editor_test.sh`, `tests/integration/editor_test.sh`

**Interfaces:**

- Consumes: `fetch_verified`, `pkg_install`, `backup_if_exists`, `detect_libc`, `version_ge`, `NVIM_VERSION`, `NVIM_MIN`.
- Produces: `nvim_version_ok TEXTO_DA_VERSAO MINIMA`; `module_editor_install`. Em glibc: tarball oficial em `~/.devbox/opt/nvim` com link `~/.devbox/bin/nvim`. No Alpine: `pkg_install neovim` e falha clara se `nvim_version_ok` recusar. Também `pkg_install compiler` (o treesitter precisa). Entradas `dir` no manifesto: `~/.config/nvim`, `~/.local/share/nvim`, `~/.local/state/nvim`, `~/.cache/nvim`, `~/.devbox/opt/nvim`.
- A configuração habilita os extras de Python, JSON, YAML, Terraform, Ansible, Docker e Copilot (o implementador confirma os nomes exatos no `:LazyExtras` da versão pinada), parsers treesitter `bash python yaml json terraform hcl powershell lua markdown` e, no Mason, `bash-language-server shellcheck shfmt ruff terraform-ls yaml-language-server`.

* [ ] **Step 1: Escrever os testes**
  - `test_nvim_version_ok` (unit): `'NVIM v0.11.6' 0.10` → 0; `'NVIM v0.9.5' 0.10` → 1.
  - `test_lazy_sync_succeeds` (integração, `DEVBOX_MODULES='base shell devtools editor'`): `nvim --headless '+Lazy! sync' +qa` → status 0 e existe `~/.local/share/nvim/lazy/LazyVim`.
  - `test_lsp_diagnostics_on_bad_sh`: com `bad.sh` (`#!/bin/sh`, `for f in $(ls); do echo $f; done`), `nvim --headless tests/fixtures/bad.sh -c 'sleep 10' -c 'lua io.write(#vim.diagnostic.get(0))' -c qa` imprime um número maior que 0.
  - `test_existing_nvim_config_backed_up`: um `~/.config/nvim/ORIGINAL` preexistente aparece no backup, e uma segunda execução não sobrescreve esse backup.
  - `test_powershell_highlight_parser`: `nvim --headless -c 'lua io.write(tostring(pcall(vim.treesitter.language.add, "powershell")))' -c qa` imprime `true`.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` e o teste de integração em `alpine:latest` → FALHA.
* [ ] **Step 3: Implementar** `nvim_version_ok` (usa `version_ge`) e o módulo. Se `test_lsp_diagnostics_on_bad_sh` falhar só no Alpine, registrar em `docs/alpine-lsp.md` e instalar `bash-language-server` por `npm` no prefixo `~/.devbox/npm`, apontando o LazyVim para esse binário.
* [ ] **Step 4: Rodar e ver passar:** nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: módulo do editor com Neovim e LazyVim'`

### Tarefa 9: Módulo de ferramentas de dev

**Files:** Create `modules/devtools.sh`, `tests/integration/devtools_test.sh`

**Interfaces:**

- Consumes: `fetch_verified`, `pkg_install`, `manifest_add`, `version_ge`, `NODE_MIN`, `TERRAFORM_*`, `RUSTUP_INIT_SHA256_*`.
- Produces: `module_devtools_install`. Rust via `rustup-init` verificado (`RUSTUP_HOME` e `CARGO_HOME` em `~/.devbox/rust`, `--profile minimal --no-modify-path -y`). Node por `pkg_install nodejs npm`; se a versão for menor que `NODE_MIN`, tarball oficial em `~/.devbox/opt/node`. `shellcheck` e `shfmt` por pacote. `ansible-core`, `ansible-lint` e `ruff` por `uv tool install` com `UV_TOOL_DIR=~/.devbox/uv-tools` e `UV_TOOL_BIN_DIR=~/.devbox/bin`. Terraform: zip oficial verificado, `unzip` por pacote. Tudo que cria é registrado no manifesto.

* [ ] **Step 1: Escrever os testes** (3 imagens, `DEVBOX_MODULES='base shell devtools'`, depois `. ~/.devbox/env.sh`)
  - `test_devtools_present`: `rustc --version`, `cargo --version`, `shellcheck --version`, `shfmt --version`, `ansible --version`, `ansible-lint --version`, `ruff --version` e `terraform version` retornam 0; `node --version` satisfaz `version_ge` com `NODE_MIN`.
  - `test_terraform_checksum_mismatch_leaves_no_binary`: com `TERRAFORM_SHA256` corrompido, o módulo falha, `~/.devbox/bin/terraform` não existe, as outras ferramentas existem e `devbox` sai com 1.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-in-container.sh alpine:latest tests/integration/devtools_test.sh` → FALHA.
* [ ] **Step 3: Implementar** o módulo; falha em uma ferramenta não impede as seguintes e entra em `MODULE_FAILURES`.
* [ ] **Step 4: Rodar e ver passar:** nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: módulo de ferramentas de desenvolvimento'`

### Tarefa 10: Desinstalador

**Files:** Create `lib/uninstall.sh`; Modify `bin/devbox`; Test `tests/unit/uninstall_test.sh`, `tests/integration/roundtrip_test.sh`

**Interfaces:**

- Consumes: `manifest_list`, `manifest_remove`, `pkg_remove`, `pkg_name`, `restore_backups`, `OPT_KEEP`, `OPT_YES`.
- Produces: `item_of KIND VALOR` (imprime o item de `--keep` a que uma entrada pertence, ou vazio); `run_uninstall`. Regras: sem manifesto, ou com linha inválida, aborta com status 1 e `manifesto não encontrado` ou `manifesto inválido`, sem remover nada. Pacotes de `python git curl ssh` nunca são removidos. Entradas `pkg`, `dir` e `file` saem, exceto as de itens em `OPT_KEEP`. `backup` é restaurado, `shell` volta ao valor original. Sem `--yes`, pede confirmação e aborta com status 1 se o stdin estiver fechado. Com `--keep`, sobra em `~/.devbox` só o que pertence aos itens preservados.

* [ ] **Step 1: Escrever os testes**
  - `test_uninstall_removes_only_manifest_pkgs` (unit): manifesto com `pkg tmux`, `pkg git`, `pkg curl` → `pkg_remove` recebe só `tmux`.
  - `test_keep_flag_preserves_item`: com `OPT_KEEP='node'`, `pkg nodejs` e `dir ~/.devbox/opt/node` ficam; o resto sai.
  - `test_item_of`: `pkg nodejs` → `node`; `dir <home>/.devbox/opt/node` → `node`; `pkg nmap` → `nmap`; `pkg tmux` → `tmux`.
  - `test_missing_manifest_aborts_without_removing` e `test_corrupt_manifest_aborts`: status 1, mensagens acima e nenhuma chamada a `pkg_remove`.
  - `test_uninstall_never_touches_unlisted_paths`: `~/projetos/x` e `~/.zsh_history` continuam.
  - `test_uninstall_without_yes_aborts_on_closed_stdin`: sem `--yes` e com `</dev/null` → status 1 e nada removido.
  - `test_roundtrip_restores_machine` (integração, 3 imagens, lento): antes, criar `~/.zshrc` com `ORIGINAL` e listar os pacotes; rodar `bash /src/bin/devbox --yes` completo e depois `--uninstall --yes`. Verificar: todo pacote pré-existente continua instalado; `command -v zsh tmux htop nvim node rustc shellcheck terraform ansible` não encontra nada; `command -v python3 uv git curl ssh` encontra tudo; `~/.zshrc` volta a `ORIGINAL`; `~/.config/nvim` e `~/.devbox/bin` não existem. Em outra rodada, `--uninstall --keep node` deixa `node --version` funcionando.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA.
* [ ] **Step 3: Implementar** `item_of` (tabela por substring do valor) e `run_uninstall`; a restauração do shell usa `usermod -s` e, na falta dele, `chsh -s`, com aviso se nenhum existir.
* [ ] **Step 4: Rodar e ver passar:** unit e o roundtrip nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: desinstalador com manifesto e --keep'`

### Tarefa 11: Módulos opcionais

**Files:** Create `modules/optional.sh`, `tests/integration/optional_test.sh`

**Interfaces:**

- Consumes: `OPT_WITH_NMAP`, `OPT_WITH_BYOBU`, `OPT_WITH_PWSH`, `OPT_WITH_AI`, `pkg_install`, `pkg_install_optional`, `fetch_verified`, `PWSH_*`.
- Produces: `module_optional_install`. `--with-nmap`: `nmap` (obrigatório) e `arp-scan` (opcional). `--with-byobu`: `byobu` (opcional). `--with-pwsh`: tarball oficial (`linux-x64` em glibc, `linux-musl-x64` no Alpine) em `~/.devbox/opt/pwsh` com link `~/.devbox/bin/pwsh`, mais as bibliotecas de runtime que a documentação do PowerShell pede para a distro, e o módulo PSScriptAnalyzer em `~/.devbox/pwsh-modules`. `--with-ai`: instala o `agy` pelo método da documentação oficial, sem login; falha vira aviso.

* [ ] **Step 1: Escrever os testes** (3 imagens)
  - `test_defaults_install_no_optionals`: após o fluxo padrão, `command -v nmap pwsh agy byobu` não encontra nada.
  - `test_with_nmap`: `--with-nmap` → `nmap --version` retorna 0.
  - `test_with_pwsh`: `--with-pwsh` → `pwsh -NoProfile -Command '$PSVersionTable.PSVersion.Major'` imprime um número.
  - `test_with_ai`: `--with-ai` → `command -v agy` encontra; se o método oficial não existir para a distro, o teste imprime `SKIP` e o motivo.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-in-container.sh alpine:latest tests/integration/optional_test.sh` → FALHA.
* [ ] **Step 3: Implementar** o módulo; cada opcional é independente e a falha de um não interrompe os outros.
* [ ] **Step 4: Rodar e ver passar:** nas três imagens → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: módulos opcionais nmap, byobu, pwsh e agy'`

### Tarefa 12: `devbox check` (bônus)

**Files:** Create `lib/check.sh`, `tests/fixtures/{good.sh,bad.py,play.yml,main.tf,bad.ps1}`, `tests/unit/check_test.sh`; Modify `bin/devbox`

**Interfaces:**

- Consumes: `OPT_FILE`, as ferramentas da Tarefa 9.
- Produces: `check_tool_for ARQUIVO` (imprime `shellcheck`, `ruff`, `ansible-lint`, `terraform` ou `psscriptanalyzer`; status 2 se a extensão não é suportada); `run_check ARQUIVO` com exit 0 sem problemas, 1 com problemas, 2 extensão não suportada, 3 ferramenta ausente. Regras: `.sh`, `.bash` ou shebang sh/bash → shellcheck; `.py` → `ruff check`; `.yml` ou `.yaml` que contém `hosts:` → ansible-lint; `.tf` → `terraform fmt -check` e `terraform validate` depois de `init -backend=false`; `.ps1` → PSScriptAnalyzer.

* [ ] **Step 1: Escrever os testes**
  - `test_check_tool_for`: tabela arquivo → ferramenta para os cinco tipos e `notes.txt` → status 2.
  - `test_run_check_bad_sh_fails`: `bad.sh` → status 1 e saída com `SC2086`; `good.sh` → status 0.
  - `test_unsupported_extension_status_2`.
  - `test_ps1_without_pwsh_status_3`: sem `pwsh` no PATH → status 3 e mensagem `use --with-pwsh`.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA.
* [ ] **Step 3: Implementar** as duas funções e a rota `check` em `bin/devbox`.
* [ ] **Step 4: Rodar e ver passar:** `bash tests/run-unit.sh` → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'feat: devbox check'`

### Tarefa 13: README, verificação de segredos e CI

**Files:** Create `README.md`, `.github/workflows/test.yml`, `tests/unit/readme_test.sh`, `tests/unit/secrets_test.sh`

**Interfaces:**

- Consumes: `usage` (Tarefa 1).
- Produces: README em português com o comando único, flags, distros suportadas, como desinstalar, limites conhecidos (Mason no Alpine, `pwsh` opcional), segurança (`curl | sh` e a alternativa de clonar e ler antes) e login manual do Copilot e do `agy`. O workflow roda os testes unitários e os de integração nas três imagens a cada push e PR.

* [ ] **Step 1: Escrever os testes**
  - `test_readme_documents_every_flag`: toda flag impressa por `usage` aparece no `README.md`.
  - `test_repo_has_no_secrets`: nenhum arquivo versionado contém `BEGIN OPENSSH PRIVATE KEY`, `ghp_`, `ghu_` nem `AKIA`.
* [ ] **Step 2: Rodar e ver falhar:** `bash tests/run-unit.sh` → FALHA (README ausente).
* [ ] **Step 3: Implementar** o README e o workflow.
* [ ] **Step 4: Rodar e ver passar:** `bash tests/run-unit.sh` → PASS.
* [ ] **Step 5: Commit:** `git add . && git commit -m 'docs: README, verificação de segredos e CI'`
