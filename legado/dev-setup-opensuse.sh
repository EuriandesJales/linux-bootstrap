#!/usr/bin/env bash
# ==============================================================================
# dev-setup-opensuse.sh — Ambiente de Desenvolvimento para openSUSE Tumbleweed
# ==============================================================================
# Versão: 1.0.0
# Origem: adaptado de dev-setup-cachyos.sh (pacman/yay → zypper/Flatpak)
#
# DESCRIÇÃO:
#   Script modular que automatiza a instalação e configuração de um ambiente
#   de desenvolvimento completo no openSUSE Tumbleweed.
#
# POLÍTICA DE PACOTES (nesta ordem de preferência):
#   • Flatpak → TODO aplicativo gráfico disponível no Flathub
#               (VS Code, Wireshark, Flatseal), instalado em escopo --user
#   • zypper  → ferramentas de sistema, CLI, compiladores, libs, serviços
#               (Flatpak não faz sentido para Docker, compiladores, shells...)
#   • uv      → TODAS as ferramentas Python (conformidade PEP 668)
#   • rustup  → toolchain Rust (installer oficial)
#   • NUNCA AppImage, Snap ou binários soltos sem verificação.
#
# USO:
#   chmod +x dev-setup-opensuse.sh
#   ./dev-setup-opensuse.sh [--sem-lunarvim] [--sem-metasploit]
#
# RECOMENDADO ANTES DE RODAR (Tumbleweed é rolling):
#   sudo zypper dup && reboot
#
# AVISO: Não execute como root. O script usa sudo internamente quando necessário.
# ==============================================================================

# ──────────────────────────────────────────────────────────────────────────────
# CONFIGURAÇÃO DE SEGURANÇA DO BASH
# ──────────────────────────────────────────────────────────────────────────────
# Não usamos `set -e` global porque queremos que módulos falhem de forma isolada.
# `set -u` faz variáveis não inicializadas causarem erro imediato.
# `set -o pipefail` captura falhas dentro de pipes (ex: cmd1 | cmd2).
set -uo pipefail

# ──────────────────────────────────────────────────────────────────────────────
# CONSTANTES E CONFIGURAÇÃO GLOBAL
# ──────────────────────────────────────────────────────────────────────────────
readonly SCRIPT_VERSION="1.0.0"
LOG_FILE="/tmp/dev_setup_opensuse_$(date +%Y%m%d_%H%M%S).log"
readonly LOG_FILE
readonly PLUGIN_DIR="$HOME/.zsh/plugins"
readonly FONT_DIR="$HOME/.local/share/fonts/MesloLGS"
readonly FLATHUB_URL="https://dl.flathub.org/repo/flathub.flatpakrepo"
readonly MSF_IMAGE="metasploitframework/metasploit-framework"

# Contador global de falhas — permite continuar e reportar no final
FALHAS=0
MODULOS_OK=()
MODULOS_FALHOS=()
SUDO_KEEPALIVE_PID=""

# Opções de linha de comando
INSTALAR_LUNARVIM=true
INSTALAR_METASPLOIT=true

# ──────────────────────────────────────────────────────────────────────────────
# SISTEMA DE CORES (compatível com terminais que suportam ANSI)
# ──────────────────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m' # No Color / Reset

# ──────────────────────────────────────────────────────────────────────────────
# SISTEMA DE LOGGING
# Grava em stdout (com cores) E em arquivo de log (sem escape codes ANSI)
# ──────────────────────────────────────────────────────────────────────────────

# Remove códigos de escape ANSI para o arquivo de log ficar legível
_strip_ansi() {
    sed 's/\x1b\[[0-9;]*m//g'
}

# Função base de log — todas as outras dependem desta
_log_raw() {
    local nivel="$1"
    local msg="$2"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] [${nivel}] ${msg}" | _strip_ansi >> "$LOG_FILE"
}

log() {
    local msg="$1"
    echo -e "${GREEN}[✔ OK]${NC}    $msg"
    _log_raw "OK   " "$msg"
}

info() {
    local msg="$1"
    echo -e "${CYAN}[ℹ INFO]${NC}  $msg"
    _log_raw "INFO " "$msg"
}

warn() {
    local msg="$1"
    echo -e "${YELLOW}[⚠ AVISO]${NC} $msg"
    _log_raw "AVISO" "$msg"
}

erro() {
    local msg="$1"
    echo -e "${RED}[✘ ERRO]${NC}  $msg" >&2
    _log_raw "ERRO " "$msg"
    # Não fazemos exit aqui para permitir que o caller decida
}

titulo() {
    local msg="$1"
    echo -e "\n${BOLD}${BLUE}══════════════════════════════════════════════════${NC}"
    echo -e "${BOLD}${BLUE}  ► $msg${NC}"
    echo -e "${BOLD}${BLUE}══════════════════════════════════════════════════${NC}"
    _log_raw "====" "MÓDULO: $msg"
}

subtitulo() {
    local msg="$1"
    echo -e "\n${CYAN}  ┌─ $msg${NC}"
    _log_raw "----" "  $msg"
}

# ──────────────────────────────────────────────────────────────────────────────
# UTILITÁRIOS
# ──────────────────────────────────────────────────────────────────────────────

# Verifica se um comando está disponível no PATH
cmd_existe() {
    command -v "$1" &>/dev/null
}

# Instalação via zypper, não interativa e idempotente (pacote já instalado = ok).
# Em conflito de dependências, o modo --non-interactive responde "não" e falha,
# em vez de aceitar trocas de fornecedor ou remoções sem você ver.
zypper_install() {
    sudo zypper --non-interactive install --auto-agree-with-licenses "$@" 2>>"$LOG_FILE"
}

# Verifica se um pacote existe nos repositórios (zypper info → exit 104 se não existe)
pkg_disponivel() {
    sudo zypper --non-interactive --quiet info "$1" &>/dev/null
}

# Instala o primeiro candidato disponível de uma lista "a|b|c".
# Útil porque alguns pacotes mudam de nome entre versões do openSUSE.
# Retorno: 0 = instalado | 1 = falhou ao instalar | 2 = nenhum candidato existe
zypper_install_alt() {
    local spec="$1"
    local -a candidatos
    local escolhido="" cand

    IFS='|' read -ra candidatos <<< "$spec"
    for cand in "${candidatos[@]}"; do
        if pkg_disponivel "$cand"; then
            escolhido="$cand"
            break
        fi
    done

    [[ -z "$escolhido" ]] && return 2

    if zypper_install "$escolhido"; then
        log "  $escolhido"
        return 0
    fi

    erro "  Falha ao instalar: $escolhido (veja $LOG_FILE)"
    return 1
}

# Instala um grupo de pacotes (cada item pode ser "a|b" com alternativas).
#   $1 = nome do grupo | $2 = "sim" se obrigatório, "nao" se opcional
# Pacote ausente em grupo opcional vira só aviso. Retorna 1 se algo obrigatório falhou.
_instalar_grupo() {
    local nome_grupo="$1"
    local obrigatorio="$2"
    shift 2
    local spec rc falhou=0

    subtitulo "Instalando: $nome_grupo"
    for spec in "$@"; do
        zypper_install_alt "$spec"
        rc=$?
        case "$rc" in
            0) ;;
            2)
                if [[ "$obrigatorio" == "sim" ]]; then
                    erro "  Não encontrado nos repositórios: $spec"
                    falhou=1
                else
                    warn "  Opcional não encontrado nos repositórios (ignorado): $spec"
                fi
                ;;
            *)
                if [[ "$obrigatorio" == "sim" ]]; then
                    falhou=1
                fi
                ;;
        esac
    done
    return "$falhou"
}

# Registra resultado de um módulo para o relatório final
_registrar_resultado() {
    local nome="$1"
    local exit_code="$2"
    if [[ "$exit_code" -eq 0 ]]; then
        MODULOS_OK+=("$nome")
    else
        MODULOS_FALHOS+=("$nome")
        (( FALHAS++ )) || true
    fi
}

# Mantém o timestamp do sudo vivo durante a execução (o script é longo)
_iniciar_sudo_keepalive() {
    sudo -v || { erro "sudo é necessário para continuar."; exit 1; }
    (
        while true; do
            sudo -n true 2>/dev/null
            sleep 50
            kill -0 "$$" 2>/dev/null || exit 0
        done
    ) &
    SUDO_KEEPALIVE_PID=$!
}

_encerrar_sudo_keepalive() {
    [[ -n "$SUDO_KEEPALIVE_PID" ]] && kill "$SUDO_KEEPALIVE_PID" 2>/dev/null
    return 0
}

# ──────────────────────────────────────────────────────────────────────────────
# PACOTES (listas — itens "a|b" = alternativas de nome, usa a primeira existente)
# ──────────────────────────────────────────────────────────────────────────────

readonly -a PKGS_BASE=(
    "git"                           # VCS — obrigatório para clonar plugins e repositórios
    "curl"                          # Transferências HTTP — usado por instaladores
    "wget"                          # Downloader alternativo
    "unzip"                         # Extração de .zip
    "tar"                           # Extração de tarballs
    "7zip|p7zip-full|p7zip"         # Extração de .7z (o nome mudou entre versões)
    "make"                          # Build system
    "gcc"                           # Compilador C (equivale ao gcc do base-devel)
    "gcc-c++"                       # Compilador C++
    "pkgconf-pkg-config|pkg-config" # Localiza libs instaladas para o compilador
    "cmake"                         # Build system multiplataforma
)

readonly -a PKGS_SHELL=(
    "zsh"                           # Shell principal do ambiente
    "tmux"                          # Multiplexador de terminal
    "fontconfig"                    # Gerenciamento de fontes (fc-cache)
    "fzf"                           # Fuzzy finder
    "ripgrep"                       # Busca de texto ultrarrápida
    "fd|fd-find"                    # Localizador de arquivos moderno
    "zoxide"                        # Navegação inteligente de diretórios
    "bat"                           # Cat com syntax highlighting
    "eza"                           # ls moderno com ícones e cores
)

# Opcionais: se algum não existir nos repositórios, só avisa e segue
readonly -a PKGS_SHELL_OPCIONAIS=(
    "byobu"                         # Wrapper do tmux com atalhos mais intuitivos
    "fastfetch"                     # Informações do sistema (substituto do neofetch)
    "ranger"                        # Gerenciador de arquivos TUI
    "tealdeer|tldr"                 # Resumos práticos de comandos
    "etckeeper"                     # Versionamento do /etc
    "figlet"                        # Texto ASCII para banners
    "lolcat"                        # Cores aleatórias (divertido)
)

readonly -a PKGS_DEV=(
    "luarocks"                      # Gerenciador de pacotes Lua (plugins Neovim)
    "neovim"                        # Editor modal — base para LunarVim
)

readonly -a PKGS_DEV_OPCIONAIS=(
    "distrobox"                     # Ambientes de dev fechados (usa Docker por baixo)
    "npm-default|npm22|npm"         # Node/npm — o instalador do LunarVim usa
)

readonly -a PKGS_RUST_DEPS=(
    # rustc e cargo NÃO são instalados via zypper — usamos rustup.
    # Aqui entram só as libs nativas (-devel) que crates Rust costumam exigir.
    "libopenssl-devel"              # openssl-sys
    "libgit2-devel"                 # git2-rs
    "zlib-devel"                    # libz-sys
)

readonly -a PKGS_PYTHON_SYSTEM=(
    "python3"                       # Interpretador Python 3 base
    "python3-pip"                   # pip — bootstrap
)

# Dependências para o pyenv compilar versões do Python
readonly -a PKGS_PYENV_BUILD=(
    "libbz2-devel"
    "readline-devel"
    "sqlite3-devel"
    "libffi-devel"
    "xz-devel"
    "ncurses-devel"
    "tk-devel"
)

readonly -a PKGS_DOCKER=(
    "docker"                        # Engine do Docker (daemon + CLI)
    "docker-compose"                # Orquestração via YAML (v2)
)

readonly -a PKGS_DOCKER_OPCIONAIS=(
    "docker-buildx"                 # Builds avançados
)

readonly -a PKGS_SEGURANCA=(
    "nmap"                          # Scanner de rede e auditoria de portas (inclui ncat)
)

readonly -a PKGS_SEGURANCA_OPCIONAIS=(
    "netcat-openbsd|netcat"         # Ferramenta clássica de rede (nc)
)

readonly -a PKGS_POSTGRES=(
    "postgresql"                    # Meta-pacote da versão padrão
    "postgresql-server"             # Servidor
)

# Aplicativos gráficos: TODOS via Flatpak (Flathub), formato "ID|Nome".
# Para adicionar mais, procure o ID em https://flathub.org
readonly -a FLATPAK_APPS=(
    "com.visualstudio.code|Visual Studio Code"
    "org.wireshark.Wireshark|Wireshark"
    "com.github.tchx84.Flatseal|Flatseal (permissões dos Flatpaks)"
    # "com.google.Chrome|Google Chrome"
)

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 0: VERIFICAÇÕES PRÉ-REQUISITO
# ──────────────────────────────────────────────────────────────────────────────
verificar_sistema() {
    titulo "Verificações de Sistema"

    if [[ "$EUID" -eq 0 ]]; then
        erro "Não execute este script como root. Use seu usuário normal."
        exit 1
    fi

    if ! cmd_existe zypper; then
        erro "zypper não encontrado. Este script é exclusivo para openSUSE."
        exit 1
    fi

    # Confirma a distribuição pelo /etc/os-release
    local os_id="" os_nome=""
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        os_id=$(. /etc/os-release && echo "${ID:-}")
        # shellcheck disable=SC1091
        os_nome=$(. /etc/os-release && echo "${PRETTY_NAME:-desconhecido}")
    fi

    case "$os_id" in
        opensuse-tumbleweed|opensuse-slowroll)
            log "Sistema: $os_nome"
            ;;
        opensuse-leap|opensuse*)
            warn "Detectado: $os_nome. O script foi pensado para Tumbleweed."
            warn "Alguns pacotes podem ter nomes ou versões diferentes no Leap."
            ;;
        *)
            erro "Sistema não reconhecido como openSUSE ($os_nome)."
            exit 1
            ;;
    esac

    if ! ping -c 1 -W 3 download.opensuse.org &>/dev/null; then
        warn "Sem conectividade com download.opensuse.org. Verifique sua rede."
        warn "Continuando mesmo assim (repositórios em cache podem funcionar)..."
    fi

    log "Kernel: $(uname -srm)"
    log "Usuário: $USER (UID: $EUID)"
    log "Log gravado em: ${BOLD}$LOG_FILE${NC}"

    _iniciar_sudo_keepalive

    # No Tumbleweed o sistema deve ser atualizado em bloco com `zypper dup`.
    # Instalar pacotes sobre um sistema muito defasado pode gerar conflitos.
    warn "Tumbleweed: se não rodou 'sudo zypper dup' recentemente, considere"
    warn "cancelar (Ctrl+C), atualizar, reiniciar e rodar este script de novo."

    info "Atualizando metadados dos repositórios..."
    sudo zypper --non-interactive refresh 2>>"$LOG_FILE" \
        || warn "Falha ao atualizar metadados. Prosseguindo..."
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 1: DEPENDÊNCIAS DO SISTEMA (via zypper)
# ──────────────────────────────────────────────────────────────────────────────

# pyenv: usa o pacote se existir; senão, instalação oficial por git clone
_instalar_pyenv() {
    if cmd_existe pyenv || [[ -d "$HOME/.pyenv" ]]; then
        info "pyenv já presente."
        return 0
    fi

    if pkg_disponivel "pyenv" && zypper_install "pyenv"; then
        log "  pyenv (zypper)"
        return 0
    fi

    info "pyenv não está nos repositórios. Clonando o repositório oficial..."
    if git clone --depth=1 https://github.com/pyenv/pyenv.git "$HOME/.pyenv" 2>>"$LOG_FILE"; then
        log "  pyenv (git → ~/.pyenv)"
        return 0
    fi

    erro "  Falha ao instalar pyenv."
    return 1
}

install_sys_deps() {
    titulo "Módulo 1: Dependências do Sistema (zypper)"
    local modulo_ok=true

    subtitulo "Pattern de desenvolvimento (devel_basis)"
    # Equivale ao meta-pacote base-devel do Arch
    if zypper_install -t pattern devel_basis; then
        log "  pattern devel_basis"
    else
        erro "  Falha ao instalar o pattern devel_basis"
        modulo_ok=false
    fi

    _instalar_grupo "Ferramentas Base"              sim "${PKGS_BASE[@]}"            || modulo_ok=false
    _instalar_grupo "Shell e Terminal"              sim "${PKGS_SHELL[@]}"           || modulo_ok=false
    _instalar_grupo "Shell e Terminal (opcionais)"  nao "${PKGS_SHELL_OPCIONAIS[@]}"
    _instalar_grupo "Desenvolvimento"               sim "${PKGS_DEV[@]}"             || modulo_ok=false
    _instalar_grupo "Desenvolvimento (opcionais)"   nao "${PKGS_DEV_OPCIONAIS[@]}"
    _instalar_grupo "Dependências Rust Nativas"     sim "${PKGS_RUST_DEPS[@]}"       || modulo_ok=false
    _instalar_grupo "Python (sistema)"              sim "${PKGS_PYTHON_SYSTEM[@]}"   || modulo_ok=false
    _instalar_grupo "Dependências de build do pyenv" nao "${PKGS_PYENV_BUILD[@]}"

    subtitulo "Instalando: pyenv"
    _instalar_pyenv || modulo_ok=false

    if $modulo_ok; then
        log "Dependências de sistema instaladas com sucesso."
        _registrar_resultado "Dependências do Sistema" 0
    else
        warn "Algumas dependências falharam. Verifique o log: $LOG_FILE"
        _registrar_resultado "Dependências do Sistema" 1
    fi
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 2: APLICATIVOS GRÁFICOS (via Flatpak / Flathub)
# Escopo --user: não exige root e fica isolado em ~/.local/share/flatpak.
# Nenhum AppImage é usado em lugar nenhum deste script.
# ──────────────────────────────────────────────────────────────────────────────
setup_flatpak_apps() {
    titulo "Módulo 2: Aplicativos gráficos (Flatpak)"
    local modulo_ok=true

    if ! cmd_existe flatpak; then
        subtitulo "Instalando o Flatpak"
        if ! zypper_install_alt "flatpak"; then
            erro "Não foi possível instalar o flatpak."
            _registrar_resultado "Aplicativos Flatpak" 1
            return
        fi
    else
        info "flatpak já instalado: $(flatpak --version)"
    fi

    subtitulo "Configurando o remoto Flathub (--user)"
    if flatpak remotes --user --columns=name 2>/dev/null | grep -qx "flathub"; then
        info "Remoto flathub já configurado."
    elif flatpak remote-add --user --if-not-exists flathub "$FLATHUB_URL" 2>>"$LOG_FILE"; then
        log "Remoto flathub adicionado."
    else
        erro "Falha ao adicionar o remoto flathub."
        _registrar_resultado "Aplicativos Flatpak" 1
        return
    fi

    subtitulo "Instalando aplicativos do Flathub"
    local entrada id nome
    for entrada in "${FLATPAK_APPS[@]}"; do
        id="${entrada%%|*}"
        nome="${entrada#*|}"

        # Confirma que o app existe no Flathub antes de tentar instalar
        if ! flatpak remote-info --user flathub "$id" &>/dev/null; then
            erro "  $nome ($id) não encontrado no Flathub."
            modulo_ok=false
            continue
        fi

        if flatpak install --user -y --noninteractive flathub "$id" 2>>"$LOG_FILE"; then
            log "  $nome ($id) [Flatpak]"
        else
            erro "  Falha ao instalar: $nome ($id)"
            modulo_ok=false
        fi
    done

    warn "Os Flatpaks rodam em sandbox: o terminal do VS Code NÃO enxerga docker,"
    warn "rustup etc. do host. Use Dev Containers ou 'flatpak-spawn --host'."
    warn "Ajuste permissões de cada app no Flatseal."

    $modulo_ok && _registrar_resultado "Aplicativos Flatpak" 0 || _registrar_resultado "Aplicativos Flatpak" 1
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 3: RUST (via rustup)
# rustup permite `rustup update`, múltiplas toolchains e targets de cross-compile.
# ──────────────────────────────────────────────────────────────────────────────
setup_rust() {
    titulo "Módulo 3: Rust Toolchain (rustup)"

    if cmd_existe rustup; then
        info "rustup já instalado. Atualizando toolchain stable..."
        rustup update stable 2>>"$LOG_FILE"
        log "Rust atualizado: $(rustc --version)"
        _registrar_resultado "Rust Toolchain" 0
        return
    fi

    info "Instalando rustup (installer oficial)..."
    # --profile minimal: só rustc, cargo, rust-std. clippy/rustfmt vêm abaixo.
    if curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \
        | sh -s -- -y --profile minimal --quiet 2>>"$LOG_FILE"; then

        # Carrega o ambiente Rust na sessão atual sem exigir logout
        # shellcheck source=/dev/null
        source "$HOME/.cargo/env"

        rustup component add clippy rustfmt 2>>"$LOG_FILE"
        log "Rust instalado: $(rustc --version)"
        log "Cargo instalado: $(cargo --version)"
        _registrar_resultado "Rust Toolchain" 0
    else
        erro "Falha ao instalar Rust via rustup."
        _registrar_resultado "Rust Toolchain" 1
    fi
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 4: FERRAMENTAS PYTHON (via uv)
# `uv tool install` cria um ambiente isolado por ferramenta (como o pipx),
# sem precisar de --break-system-packages.
# ──────────────────────────────────────────────────────────────────────────────

readonly -a PYTHON_TOOLS=(
    ipython   # REPL avançado
    ruff      # Linter e formatter ultrarrápido
    black     # Formatter padrão de mercado
    mypy      # Type checker estático
    httpie    # Cliente HTTP amigável para terminal
    poetry    # Gerenciador de dependências e build
)

_instalar_uv() {
    info "Instalando uv (gerenciador de pacotes Python da Astral)..."
    if curl -LsSf https://astral.sh/uv/install.sh | sh 2>>"$LOG_FILE"; then
        export PATH="$HOME/.local/bin:$PATH"
        log "uv instalado: $(uv --version)"
    else
        erro "Falha ao instalar uv."
        return 1
    fi
}

setup_python_tools() {
    titulo "Módulo 4: Ferramentas Python (uv)"

    export PATH="$HOME/.local/bin:$PATH"

    if ! cmd_existe uv; then
        _instalar_uv || { _registrar_resultado "Ferramentas Python" 1; return; }
    else
        info "uv já instalado: $(uv --version)"
    fi

    local modulo_ok=true
    subtitulo "Instalando ferramentas Python via 'uv tool install'"

    local tool
    for tool in "${PYTHON_TOOLS[@]}"; do
        info "  Instalando: $tool"
        if uv tool install "$tool" 2>>"$LOG_FILE"; then
            log "  $tool"
        else
            erro "  Falha ao instalar tool Python: $tool"
            modulo_ok=false
        fi
    done

    $modulo_ok && _registrar_resultado "Ferramentas Python" 0 || _registrar_resultado "Ferramentas Python" 1
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 5: LUNARVIM (opcional: --sem-lunarvim)
# ATENÇÃO: o branch release-1.3/neovim-0.9 foi feito para o Neovim 0.9.
# O Tumbleweed traz um Neovim bem mais novo, então podem aparecer erros de
# plugin/API. O instalador só mexe em ~/.config/lvim e ~/.local/share/lunarvim.
# ──────────────────────────────────────────────────────────────────────────────
instalar_lunarvim() {
    titulo "Módulo 5: LunarVim"

    if ! $INSTALAR_LUNARVIM; then
        info "LunarVim ignorado (--sem-lunarvim)."
        return
    fi

    if cmd_existe lvim; then
        warn "LunarVim já instalado. Pulando."
        _registrar_resultado "LunarVim" 0
        return
    fi

    local nvim_ver major minor
    nvim_ver=$(nvim --version 2>/dev/null | head -1 | grep -oE '[0-9]+\.[0-9]+' | head -1)
    if [[ -n "$nvim_ver" ]]; then
        major="${nvim_ver%%.*}"
        minor="${nvim_ver#*.}"
        if (( major > 0 || minor > 9 )); then
            warn "Neovim $nvim_ver instalado; este LunarVim foi feito para 0.9."
            warn "Se der problema, rode o script com --sem-lunarvim e use outra config."
        fi
    fi

    log "Iniciando instalador oficial (contornando PEP 668)..."

    # Exportada só para esta instalação (processos filhos do bash a enxergam)
    export PIP_BREAK_SYSTEM_PACKAGES=1

    if LV_BRANCH='release-1.3/neovim-0.9' \
        bash <(curl -s https://raw.githubusercontent.com/LunarVim/LunarVim/release-1.3/neovim-0.9/utils/installer/install.sh) --yes; then
        _registrar_resultado "LunarVim" 0
    else
        erro "O instalador do LunarVim retornou erro."
        _registrar_resultado "LunarVim" 1
    fi

    unset PIP_BREAK_SYSTEM_PACKAGES
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 6: DOCKER
# Instalação + serviço + grupo. Sem o grupo docker, todo comando exige sudo.
# ──────────────────────────────────────────────────────────────────────────────
setup_docker() {
    titulo "Módulo 6: Docker"
    local modulo_ok=true

    _instalar_grupo "Pacotes Docker"              sim "${PKGS_DOCKER[@]}"           || modulo_ok=false
    _instalar_grupo "Pacotes Docker (opcionais)"  nao "${PKGS_DOCKER_OPCIONAIS[@]}"

    subtitulo "Habilitando serviço Docker via systemd"
    if sudo systemctl enable --now docker.service 2>>"$LOG_FILE"; then
        log "docker.service habilitado e iniciado."
    else
        erro "Falha ao habilitar docker.service."
        modulo_ok=false
    fi

    subtitulo "Adicionando $USER ao grupo 'docker'"
    # Garante que o grupo existe (o pacote normalmente já o cria)
    sudo groupadd -f docker 2>>"$LOG_FILE"
    if sudo usermod -aG docker "$USER" 2>>"$LOG_FILE"; then
        log "Usuário '$USER' adicionado ao grupo 'docker'."
        warn "Faça logout/login (ou execute: newgrp docker) para ativar."
        warn "Lembre: quem está no grupo docker tem, na prática, acesso root."
    else
        erro "Falha ao adicionar $USER ao grupo docker."
        modulo_ok=false
    fi

    $modulo_ok && _registrar_resultado "Docker" 0 || _registrar_resultado "Docker" 1
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 7: SEGURANÇA — nmap, PostgreSQL e Metasploit
# O Wireshark (GUI) vem do Flatpak no Módulo 2.
# Metasploit: usa o pacote nativo se existir nos repositórios; caso contrário,
# roda em container Docker (isolado) com um wrapper `msfconsole` em ~/.local/bin.
# ──────────────────────────────────────────────────────────────────────────────
_instalar_metasploit() {
    if ! $INSTALAR_METASPLOIT; then
        info "Metasploit ignorado (--sem-metasploit)."
        return 0
    fi

    if pkg_disponivel "metasploit-framework"; then
        info "Pacote nativo do Metasploit encontrado."
        if zypper_install "metasploit-framework"; then
            log "  metasploit-framework (zypper)"
            if cmd_existe msfdb; then
                msfdb init 2>>"$LOG_FILE" \
                    && log "msfdb inicializado." \
                    || warn "msfdb init retornou erro. Pode já estar inicializado."
            fi
            return 0
        fi
        erro "  Falha ao instalar metasploit-framework."
        return 1
    fi

    info "Metasploit não está nos repositórios do openSUSE. Usando container Docker."
    if ! cmd_existe docker; then
        erro "Docker indisponível; não é possível usar o Metasploit via container."
        return 1
    fi

    # `sudo docker`: o grupo docker ainda não vale nesta sessão
    if ! sudo docker pull "$MSF_IMAGE" 2>>"$LOG_FILE"; then
        erro "Falha ao baixar a imagem $MSF_IMAGE."
        return 1
    fi
    log "  imagem $MSF_IMAGE"

    mkdir -p "$HOME/.local/bin" "$HOME/.msf4"
    local wrapper="$HOME/.local/bin/msfconsole"
    cat > "$wrapper" << 'WRAPPER_EOF'
#!/usr/bin/env bash
# Wrapper gerado por dev-setup-opensuse.sh — Metasploit em container Docker.
# Dados persistem em ~/.msf4. Para receber conexões reversas, acrescente
# portas, ex.: -p 4444:4444 (ou --network host, com isolamento menor).
exec docker run --rm -it \
    -v "${HOME}/.msf4:/home/msf/.msf4" \
    metasploitframework/metasploit-framework ./msfconsole "$@"
WRAPPER_EOF
    chmod +x "$wrapper"
    log "  wrapper criado: $wrapper"
    return 0
}

configure_services() {
    titulo "Módulo 7: Segurança (nmap, PostgreSQL, Metasploit)"
    local modulo_ok=true

    _instalar_grupo "Ferramentas de segurança"             sim "${PKGS_SEGURANCA[@]}"           || modulo_ok=false
    _instalar_grupo "Ferramentas de segurança (opcionais)" nao "${PKGS_SEGURANCA_OPCIONAIS[@]}"
    _instalar_grupo "PostgreSQL"                           sim "${PKGS_POSTGRES[@]}"            || modulo_ok=false

    subtitulo "Habilitando serviço PostgreSQL"
    # No openSUSE o próprio script do serviço cria o cluster na primeira
    # inicialização, então não é preciso rodar initdb manualmente.
    if sudo systemctl enable --now postgresql.service 2>>"$LOG_FILE"; then
        if systemctl is-active --quiet postgresql.service; then
            log "postgresql.service habilitado e ativo."
        else
            warn "postgresql.service iniciou mas não está ativo. Veja: journalctl -u postgresql"
            modulo_ok=false
        fi
    else
        erro "Falha ao habilitar postgresql.service."
        modulo_ok=false
    fi

    subtitulo "Metasploit"
    _instalar_metasploit || modulo_ok=false

    $modulo_ok && _registrar_resultado "Segurança (nmap/PostgreSQL/Metasploit)" 0 \
               || _registrar_resultado "Segurança (nmap/PostgreSQL/Metasploit)" 1
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 8: NERD FONTS (MesloLGS NF)
# Necessária para renderizar ícones no Powerlevel10k, LunarVim e eza.
# ──────────────────────────────────────────────────────────────────────────────
instalar_fontes() {
    titulo "Módulo 8: Nerd Fonts — MesloLGS NF"

    mkdir -p "$FONT_DIR"

    local BASE_URL="https://github.com/romkatv/powerlevel10k-media/raw/master"
    # Os nomes dos arquivos têm espaços — usamos URL encoding (%20)
    local -a FONTS=(
        "MesloLGS%20NF%20Regular.ttf"
        "MesloLGS%20NF%20Bold.ttf"
        "MesloLGS%20NF%20Italic.ttf"
        "MesloLGS%20NF%20Bold%20Italic.ttf"
    )

    local modulo_ok=true
    local fonte_encoded nome_arquivo
    for fonte_encoded in "${FONTS[@]}"; do
        nome_arquivo="${fonte_encoded//%20/ }"

        if [[ -f "$FONT_DIR/$nome_arquivo" ]]; then
            info "  Já existe: $nome_arquivo"
            continue
        fi

        info "  Baixando: $nome_arquivo"
        if wget -q -O "$FONT_DIR/$nome_arquivo" "$BASE_URL/$fonte_encoded" 2>>"$LOG_FILE"; then
            log "  $nome_arquivo"
        else
            erro "  Falha ao baixar: $nome_arquivo"
            rm -f "$FONT_DIR/$nome_arquivo"
            modulo_ok=false
        fi
    done

    info "Atualizando cache de fontes (fc-cache)..."
    fc-cache -f &>>"$LOG_FILE"
    log "Cache de fontes atualizado."

    $modulo_ok && _registrar_resultado "Nerd Fonts" 0 || _registrar_resultado "Nerd Fonts" 1
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 9: ZSH — PLUGINS E POWERLEVEL10K
# ──────────────────────────────────────────────────────────────────────────────
instalar_plugins_zsh() {
    titulo "Módulo 9: Plugins Zsh + Powerlevel10k"

    mkdir -p "$PLUGIN_DIR"

    declare -A PLUGINS=(
        ["zsh-autosuggestions"]="https://github.com/zsh-users/zsh-autosuggestions"
        ["zsh-syntax-highlighting"]="https://github.com/zsh-users/zsh-syntax-highlighting"
        ["zsh-completions"]="https://github.com/zsh-users/zsh-completions"
        ["zsh-history-substring-search"]="https://github.com/zsh-users/zsh-history-substring-search"
        ["gitstatus"]="https://github.com/romkatv/gitstatus.git"
        ["powerlevel10k"]="https://github.com/romkatv/powerlevel10k.git"
    )

    local modulo_ok=true
    local nome url dest
    for nome in "${!PLUGINS[@]}"; do
        url="${PLUGINS[$nome]}"
        dest="$PLUGIN_DIR/$nome"

        if [[ -d "$dest" ]]; then
            info "  Atualizando: $nome"
            if git -C "$dest" pull --quiet 2>>"$LOG_FILE"; then
                log "  $nome (atualizado)"
            else
                warn "  Falha ao atualizar $nome. Usando versão atual."
            fi
        else
            info "  Clonando: $nome"
            if git clone --depth=1 "$url" "$dest" 2>>"$LOG_FILE"; then
                log "  $nome"
            else
                erro "  Falha ao clonar: $nome"
                modulo_ok=false
            fi
        fi
    done

    $modulo_ok && _registrar_resultado "Plugins Zsh" 0 || _registrar_resultado "Plugins Zsh" 1
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 10: CONFIGURAÇÃO DO .ZSHRC
# Se já existir um .zshrc, faz backup antes de substituir.
# ──────────────────────────────────────────────────────────────────────────────
configurar_zshrc() {
    titulo "Módulo 10: Configuração do .zshrc"

    local ZSHRC="$HOME/.zshrc"

    if [[ -f "$ZSHRC" ]]; then
        local backup
        backup="${ZSHRC}.bak.$(date +%Y%m%d_%H%M%S)"
        cp "$ZSHRC" "$backup"
        info "Backup do .zshrc existente criado em: $backup"
    fi

    info "Gerando .zshrc..."

    cat > "$ZSHRC" << 'ZSHRC_EOF'
# ==============================================================================
# .zshrc — Gerado por dev-setup-opensuse.sh
# ==============================================================================

# ── Powerlevel10k: instant prompt (deve ser o PRIMEIRO bloco do .zshrc)
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
    source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# ── Diretório de plugins
PLUGIN_DIR="$HOME/.zsh/plugins"

# ── Powerlevel10k (tema)
source "$PLUGIN_DIR/powerlevel10k/powerlevel10k.zsh-theme"

# ── Completions (deve ser carregado antes de compinit)
fpath+=("$PLUGIN_DIR/zsh-completions/src")
autoload -Uz compinit && compinit

# ── Plugins de UX
source "$PLUGIN_DIR/zsh-autosuggestions/zsh-autosuggestions.zsh"
source "$PLUGIN_DIR/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
source "$PLUGIN_DIR/zsh-history-substring-search/zsh-history-substring-search.zsh"

# ── Keybindings para history-substring-search (setas ↑↓)
bindkey '^[[A' history-substring-search-up
bindkey '^[[B' history-substring-search-down

# ── Configurações do histórico
HISTFILE="$HOME/.zsh_history"
HISTSIZE=50000
SAVEHIST=50000
setopt SHARE_HISTORY          # Compartilha histórico entre terminais
setopt HIST_IGNORE_DUPS       # Não salva duplicatas consecutivas
setopt HIST_IGNORE_SPACE      # Não salva comandos que começam com espaço

# ── PATH — Rust, uv, wrappers locais (msfconsole etc.)
export PATH="$HOME/.cargo/bin:$HOME/.local/bin:$PATH"

# ── Rust: carrega o ambiente se rustup estiver instalado
[[ -f "$HOME/.cargo/env" ]] && source "$HOME/.cargo/env"

# ── pyenv
if [[ -d "$HOME/.pyenv" ]] || command -v pyenv &>/dev/null; then
    export PYENV_ROOT="$HOME/.pyenv"
    [[ -d "$PYENV_ROOT/bin" ]] && export PATH="$PYENV_ROOT/bin:$PATH"
    command -v pyenv &>/dev/null && eval "$(pyenv init --path)" && eval "$(pyenv init -)"
fi

# ── zoxide (substituto inteligente do cd)
command -v zoxide &>/dev/null && eval "$(zoxide init zsh)"

# ── fzf (fzf >= 0.48 gera os bindings sozinho; fallback para arquivos antigos)
if command -v fzf &>/dev/null; then
    if fzf --zsh &>/dev/null; then
        source <(fzf --zsh)
    else
        for f in /usr/share/fzf/shell/key-bindings.zsh /usr/share/fzf/key-bindings.zsh \
                 /usr/share/fzf/shell/completion.zsh /usr/share/fzf/completion.zsh; do
            [[ -f "$f" ]] && source "$f"
        done
    fi
fi

# ── Aliases úteis
alias ls='eza --icons'
alias ll='eza -lh --icons --git'
alias la='eza -lha --icons --git'
alias cat='bat --style=plain'
alias grep='rg'
alias find='fd'
alias vim='nvim'
alias vi='nvim'

# ── Powerlevel10k: configuração pessoal (gerada por `p10k configure`)
[[ -f "$HOME/.p10k.zsh" ]] && source "$HOME/.p10k.zsh"

ZSHRC_EOF

    log ".zshrc gerado em $ZSHRC"
    _registrar_resultado "Configuração Zsh" 0
}

# ──────────────────────────────────────────────────────────────────────────────
# MÓDULO 11: ZSH COMO SHELL PADRÃO
# ──────────────────────────────────────────────────────────────────────────────
definir_zsh_padrao() {
    titulo "Módulo 11: Shell Padrão"

    local ZSH_PATH
    ZSH_PATH=$(command -v zsh || true)

    if [[ -z "$ZSH_PATH" ]]; then
        erro "zsh não encontrado. Instale primeiro (Módulo 1)."
        _registrar_resultado "Shell Padrão" 1
        return
    fi

    if ! grep -qxF "$ZSH_PATH" /etc/shells; then
        echo "$ZSH_PATH" | sudo tee -a /etc/shells > /dev/null
        log "Adicionado $ZSH_PATH a /etc/shells"
    fi

    if [[ "$SHELL" != "$ZSH_PATH" ]]; then
        # usermod via sudo evita o prompt de senha do chsh
        if sudo usermod -s "$ZSH_PATH" "$USER" 2>>"$LOG_FILE"; then
            log "Shell padrão alterado para: $ZSH_PATH"
            warn "Faça logout/login para que o novo shell entre em vigor."
            _registrar_resultado "Shell Padrão" 0
        else
            erro "Falha ao alterar o shell padrão."
            _registrar_resultado "Shell Padrão" 1
        fi
    else
        info "Zsh já é o shell padrão ($SHELL). Nenhuma alteração necessária."
        _registrar_resultado "Shell Padrão" 0
    fi
}

# ──────────────────────────────────────────────────────────────────────────────
# RELATÓRIO FINAL
# ──────────────────────────────────────────────────────────────────────────────
relatorio_final() {
    echo ""
    echo -e "${BOLD}${BLUE}══════════════════════════════════════════════════${NC}"
    echo -e "${BOLD}${BLUE}  ► Relatório Final — dev-setup-opensuse.sh ${SCRIPT_VERSION}${NC}"
    echo -e "${BOLD}${BLUE}══════════════════════════════════════════════════${NC}"
    echo ""

    if [[ ${#MODULOS_OK[@]} -gt 0 ]]; then
        echo -e "${GREEN}  Módulos concluídos com sucesso:${NC}"
        local m
        for m in "${MODULOS_OK[@]}"; do
            echo -e "    ${GREEN}✔${NC} $m"
        done
    fi

    echo ""

    if [[ ${#MODULOS_FALHOS[@]} -gt 0 ]]; then
        echo -e "${RED}  Módulos com falhas:${NC}"
        local mf
        for mf in "${MODULOS_FALHOS[@]}"; do
            echo -e "    ${RED}✘${NC} $mf"
        done
        echo ""
        echo -e "  ${DIM}Detalhes em: ${BOLD}$LOG_FILE${NC}"
    fi

    echo ""
    echo -e "${YELLOW}  Próximos passos obrigatórios:${NC}"
    echo -e "  1. Faça logout e login (grupo docker, novo shell, PATH e ícones dos Flatpaks)"
    echo -e "  2. Configure o tema Powerlevel10k:  ${BOLD}p10k configure${NC}"
    echo -e "  3. Configure a fonte do emulador para: ${BOLD}MesloLGS NF${NC}"
    echo -e "  4. Valide o Docker:                 ${BOLD}docker run hello-world${NC}"
    echo -e "  5. Valide o Metasploit:             ${BOLD}msfconsole -x 'db_status; exit'${NC}"
    echo -e "  6. Inicie o LunarVim:               ${BOLD}lvim${NC}"
    echo -e "  7. Abra o Flatseal e revise as permissões do VS Code e do Wireshark"
    echo ""
    echo -e "  ${DIM}Log completo: $LOG_FILE${NC}"

    if [[ "$FALHAS" -gt 0 ]]; then
        echo ""
        echo -e "${RED}  ${BOLD}$FALHAS módulo(s) com falhas.${NC} Revise o log antes de prosseguir."
        echo ""
        return 1
    else
        echo ""
        echo -e "${GREEN}  ${BOLD}Setup concluído sem falhas. Ambiente pronto!${NC}"
        echo ""
    fi
}

# ──────────────────────────────────────────────────────────────────────────────
# ARGUMENTOS
# ──────────────────────────────────────────────────────────────────────────────
uso() {
    cat << EOF
Uso: $0 [opções]

Opções:
  --sem-lunarvim     Não instala o LunarVim
  --sem-metasploit   Não instala o Metasploit
  -h, --help         Mostra esta ajuda
EOF
}

parse_args() {
    local arg
    for arg in "$@"; do
        case "$arg" in
            --sem-lunarvim)   INSTALAR_LUNARVIM=false ;;
            --sem-metasploit) INSTALAR_METASPLOIT=false ;;
            -h|--help)        uso; exit 0 ;;
            *)                echo "Opção desconhecida: $arg" >&2; uso >&2; exit 1 ;;
        esac
    done
}

# ──────────────────────────────────────────────────────────────────────────────
# MAIN — Ponto de entrada
# Ordem importa: base antes de ferramentas que dependem dela; Docker antes do
# Metasploit (que usa container quando não há pacote nativo).
# ──────────────────────────────────────────────────────────────────────────────
main() {
    parse_args "$@"
    trap _encerrar_sudo_keepalive EXIT

    {
        echo "======================================================"
        echo "  dev-setup-opensuse.sh v${SCRIPT_VERSION}"
        echo "  Iniciado em: $(date)"
        echo "  Usuário: $USER | Sistema: $(uname -srm)"
        echo "======================================================"
    } > "$LOG_FILE"

    echo ""
    echo -e "${BOLD}${MAGENTA}"
    echo "  ██████╗ ███████╗██╗   ██╗    ███████╗███████╗████████╗██╗   ██╗██████╗ "
    echo "  ██╔══██╗██╔════╝██║   ██║    ██╔════╝██╔════╝╚══██╔══╝██║   ██║██╔══██╗"
    echo "  ██║  ██║█████╗  ██║   ██║    ███████╗█████╗     ██║   ██║   ██║██████╔╝"
    echo "  ██║  ██║██╔══╝  ╚██╗ ██╔╝    ╚════██║██╔══╝     ██║   ██║   ██║██╔═══╝ "
    echo "  ██████╔╝███████╗ ╚████╔╝     ███████║███████╗   ██║   ╚██████╔╝██║     "
    echo "  ╚═════╝ ╚══════╝  ╚═══╝      ╚══════╝╚══════╝   ╚═╝    ╚═════╝ ╚═╝     "
    echo -e "${NC}"
    echo -e "  ${DIM}openSUSE Tumbleweed — zypper + Flatpak (sem AppImage) v${SCRIPT_VERSION}${NC}"
    echo -e "  ${DIM}Log: $LOG_FILE${NC}"
    echo ""

    verificar_sistema      # Pré-requisitos — falha fatal se não passar
    install_sys_deps       # zypper: ferramentas base
    setup_flatpak_apps     # Flatpak: VS Code, Wireshark, Flatseal
    setup_rust             # rustup: toolchain Rust
    setup_python_tools     # uv: ferramentas Python isoladas
    instalar_lunarvim      # LunarVim (opcional)
    setup_docker           # Docker + systemd + grupo
    configure_services     # nmap + PostgreSQL + Metasploit
    instalar_fontes        # MesloLGS NF para Powerlevel10k
    instalar_plugins_zsh   # Plugins Zsh + Powerlevel10k
    configurar_zshrc       # Gera .zshrc funcional
    definir_zsh_padrao     # Zsh como shell padrão

    relatorio_final
}

# Só executa main quando rodado diretamente (permite `source` para testes)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
