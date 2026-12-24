#!/usr/bin/env bash

# ==============================================================================
#  PÓS-INSTALAÇÃO — openSUSE Tumbleweed
#  Autor original: Euriandes Jales
#  Descrição: Instala e configura o ambiente (jogos, mídia, virtualização,
#             Docker, Python) após uma instalação limpa do openSUSE Tumbleweed.
#
#  EXECUÇÃO:
#    chmod +x post-install-opensuse.sh && ./post-install-opensuse.sh
#
#  OPÇÕES:
#    --sim              Não pede confirmação inicial
#    --permitir-kernel  Deixa o VirtualBox atualizar o kernel junto (veja abaixo)
#    -h, --help         Ajuda
#
#  POLÍTICA DE PACOTES:
#    • Flatpak → todo aplicativo gráfico disponível no Flathub (--user)
#    • zypper  → CLI, serviços, kernel/módulos e o que precisa falar com o host
#    • NUNCA AppImage (nem FUSE, nem AppImageLauncher)
#
#  ATENÇÃO: Não execute como root! O script pede sudo quando necessário.
#  Recomendado antes: sudo zypper dup && reboot
# ==============================================================================
# versão 1.0 (openSUSE)

# Sem `set -e`: um item que falha não derruba o resto. Os erros são contados e
# listados no sumário final (diferente do original, que abortava no 1º erro).
set -uo pipefail

# ── Cores para output ──────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # Sem cor (reset)

LOG_FILE="/tmp/post_install_opensuse_$(date +%Y%m%d_%H%M%S).log"
readonly LOG_FILE
readonly FLATHUB_URL="https://dl.flathub.org/repo/flathub.flatpakrepo"
readonly HYDRA_API="https://api.github.com/repos/hydralauncher/hydra/releases/latest"

FALHAS=0
ITENS_FALHOS=()
SUDO_KEEPALIVE_PID=""
ASSUMIR_SIM=false
PERMITIR_KERNEL=false

# ── Funções de log (também gravam em arquivo, sem códigos de cor) ──────────────
_log_raw() {
    echo "[$(date '+%H:%M:%S')] [$1] $2" | sed 's/\x1b\[[0-9;]*m//g' >> "$LOG_FILE"
}
log()       { echo -e "${GREEN}[✔ INFO]${NC}  $1";  _log_raw "INFO " "$1"; }
warn()      { echo -e "${YELLOW}[⚠ AVISO]${NC} $1"; _log_raw "AVISO" "$1"; }
erro()      { echo -e "${RED}[✘ ERRO]${NC}  $1" >&2; _log_raw "ERRO " "$1"; }
abortar()   { erro "$1"; exit 1; }
titulo()    { echo -e "\n${BOLD}${BLUE}══════════════════════════════════════════${NC}"; \
              echo -e "${BOLD}${BLUE}  ► $1${NC}"; \
              echo -e "${BOLD}${BLUE}══════════════════════════════════════════${NC}"; \
              _log_raw "====" "$1"; }
subtitulo() { echo -e "\n${CYAN}  ┌─ $1${NC}"; _log_raw "----" "$1"; }

# Registra uma falha para o sumário final
falhou() {
    FALHAS=$(( FALHAS + 1 ))
    ITENS_FALHOS+=("$1")
}

# ==============================================================================
#  PACOTES
#  Itens "a|b" = nomes alternativos; usa o primeiro que existir nos repositórios.
# ==============================================================================

# ── Ferramentas base de build e download ───────────────────────────────────────
# (o pattern devel_basis, instalado à parte, equivale ao base-devel do Arch)
dependencias_base=(
    "git"           # Clonar repositórios e projetos
    "curl"          # Download via URL; usado por instaladores e scripts
    "wget"          # Download de arquivos grandes
    "gcc"           # Compilador C
    "gcc-c++"       # Compilador C++
    "make"          # Build system
)

# ── Suporte a 32 bits (Wine nativo, jogos legados) ─────────────────────────────
# No openSUSE não existe "multilib" para habilitar: os pacotes -32bit já estão
# no repositório principal. Opcionais, porque o pacote `wine` já traz o que precisa.
dependencias_jogos_32bits=(
    "glibc-32bit"          # Biblioteca C GNU em 32 bits
    "libgcc_s1-32bit"      # Runtime GCC 32 bits
    "libpulse0-32bit"      # PulseAudio/PipeWire-pulse 32 bits — som de jogos antigos
    "libopenal1-32bit"     # OpenAL 32 bits — áudio 3D
    "libvulkan1-32bit"     # Loader Vulkan 32 bits — DXVK (DirectX via Proton/Wine)
)

# ── Removido em relação ao original ────────────────────────────────────────────
#   fuse2 / fuse3          → só existiam para rodar AppImages
#   appimagelauncher       → idem
#   linux-headers          → o VirtualBox do openSUSE usa módulo pronto (KMP)

# ── Pacotes obrigatórios (zypper) ──────────────────────────────────────────────
pacotes_zypper=(
    # ── Desenvolvimento ─────────────────────────────────────────────────────
    "python3"           # Python 3
    "python3-pip"       # pip
    "docker"            # Containerização
    "docker-compose"    # Docker multi-container (v2)
    # ── Shell e terminal ────────────────────────────────────────────────────
    "zsh"               # Shell avançado
    "tmux"              # Multiplexador de terminal
    # ── Utilitários ─────────────────────────────────────────────────────────
    "flatpak"           # Suporte a Flatpak
    # ── Jogos ───────────────────────────────────────────────────────────────
    "wine"              # Camada de compatibilidade Windows (nativo, por escolha — veja abaixo)
)

# ── Pacotes opcionais (zypper): ausência vira só um aviso ──────────────────────
pacotes_zypper_opcionais=(
    "alacritty"             # Terminal acelerado por GPU
    "micro-editor|micro"    # Editor de terminal com atalhos familiares (Ctrl+S, Ctrl+C)
    "fastfetch"             # Informações do sistema
    "docker-buildx"         # Builds avançados do Docker
    "winetricks"            # DLLs/runtimes Windows para o Wine
)

# ── Por que estes NÃO vão para Flatpak (apesar da regra "Flatpak primeiro") ────
#   alacritty   → emulador de terminal; em sandbox o shell não enxerga as
#                 ferramentas do host (docker, rustup, git...), inutilizando-o
#   virtualbox  → precisa de módulos de kernel; não funciona em sandbox
#   wine        → o Flathub só tem runtimes do Wine, não o programa de uso direto
#                 (Lutris/Heroic/Steam em Flatpak já trazem o próprio Wine/Proton)
#   docker/zsh/tmux/micro/fastfetch/python → ferramentas de sistema e CLI

# ── VirtualBox (módulo de kernel pronto, não precisa compilar) ─────────────────
pacotes_virtualbox=(
    "virtualbox"
    "virtualbox-kmp-default"
)

# ==============================================================================
#  PACOTES FLATPAK — Flathub (escopo --user)
#  Formato: "ID|Nome". Cada ID é verificado no Flathub antes de instalar.
# ==============================================================================
pacotes_flatpak=(
    # ── Navegação ────────────────────────────────────────────────────────────
    "com.google.Chrome|Google Chrome"

    # ── Comunicação ──────────────────────────────────────────────────────────
    "org.telegram.desktop|Telegram Desktop"
    "com.discordapp.Discord|Discord"

    # ── Multimídia / Streaming ───────────────────────────────────────────────
    "com.spotify.Client|Spotify"
    "org.videolan.VLC|VLC"                       # era pacman; no Flatpak já vem com codecs

    # ── Desenvolvimento ──────────────────────────────────────────────────────
    # "com.visualstudio.code|Visual Studio Code" # comentado como no original; o
                                                 # dev-setup-opensuse.sh já instala

    # ── Jogos e compatibilidade ──────────────────────────────────────────────
    "com.valvesoftware.Steam|Steam"              # era pacman (exigia multilib)
    "com.heroicgameslauncher.hgl|Heroic Games Launcher"  # era AUR
    "net.lutris.Lutris|Lutris"
    "net.davidotek.pupgui2|ProtonUp-Qt"

    # ── Gerenciamento de permissões ──────────────────────────────────────────
    "com.github.tchx84.Flatseal|Flatseal"
)

# ==============================================================================
#  FUNÇÕES AUXILIARES
# ==============================================================================

cmd_existe() { command -v "$1" &>/dev/null; }

# zypper não interativo: em conflito ele responde "não" e falha, em vez de
# aceitar troca de fornecedor ou remoção de pacote sem você ver.
zypper_install() {
    sudo zypper --non-interactive install --auto-agree-with-licenses "$@" 2>>"$LOG_FILE"
}

# zypper info retorna 104 quando o pacote não existe nos repositórios
pkg_disponivel() {
    sudo zypper --non-interactive --quiet info "$1" &>/dev/null
}

# Instala o primeiro candidato disponível de "a|b|c".
# Retorno: 0 = instalado | 1 = falhou | 2 = nenhum candidato existe
zypper_install_alt() {
    local spec="$1" cand escolhido=""
    local -a candidatos
    IFS='|' read -ra candidatos <<< "$spec"
    for cand in "${candidatos[@]}"; do
        if pkg_disponivel "$cand"; then escolhido="$cand"; break; fi
    done
    [[ -z "$escolhido" ]] && return 2

    if zypper_install "$escolhido"; then
        log "  $escolhido"
        return 0
    fi
    erro "  Falha ao instalar: $escolhido (veja $LOG_FILE)"
    return 1
}

# Instala um grupo. $1 = nome | $2 = "sim" (obrigatório) ou "nao" (opcional)
_instalar_grupo() {
    local nome_grupo="$1" obrigatorio="$2" spec rc
    shift 2
    subtitulo "Instalando: $nome_grupo"
    for spec in "$@"; do
        zypper_install_alt "$spec"; rc=$?
        case "$rc" in
            0) ;;
            2)
                if [[ "$obrigatorio" == "sim" ]]; then
                    erro "  Não encontrado nos repositórios: $spec"; falhou "$spec"
                else
                    warn "  Opcional não encontrado (ignorado): $spec"
                fi
                ;;
            *) [[ "$obrigatorio" == "sim" ]] && falhou "$spec" ;;
        esac
    done
    return 0
}

# Mantém o sudo vivo durante a execução (o script é longo)
_iniciar_sudo_keepalive() {
    sudo -v || abortar "sudo é necessário para continuar."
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

# ==============================================================================
#  VERIFICAÇÕES INICIAIS
# ==============================================================================
verificar_sistema() {
    [[ "$EUID" -eq 0 ]] && abortar "Não execute este script como root. Use seu usuário normal (com sudo configurado)."
    cmd_existe zypper || abortar "zypper não encontrado. Este script é exclusivo para openSUSE."

    local os_id="" os_nome=""
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        os_id=$(. /etc/os-release && echo "${ID:-}")
        # shellcheck disable=SC1091
        os_nome=$(. /etc/os-release && echo "${PRETTY_NAME:-desconhecido}")
    fi
    case "$os_id" in
        opensuse-tumbleweed|opensuse-slowroll) log "Sistema: $os_nome" ;;
        opensuse*) warn "Detectado: $os_nome. O script foi pensado para Tumbleweed; nomes de pacotes podem diferir." ;;
        *) abortar "Sistema não reconhecido como openSUSE ($os_nome)." ;;
    esac

    _iniciar_sudo_keepalive
    log "Log gravado em: $LOG_FILE"

    info_atualizacao
}

info_atualizacao() {
    warn "Tumbleweed deve ser atualizado em bloco (sudo zypper dup) antes de instalar"
    warn "pacotes novos. Se não fez isso hoje, cancele agora, atualize e reinicie."
    sudo zypper --non-interactive refresh 2>>"$LOG_FILE" \
        || warn "Falha ao atualizar metadados dos repositórios. Prosseguindo..."
}

# ==============================================================================
#  DEPENDÊNCIAS E PACOTES (zypper)
# ==============================================================================
instalar_dependencias() {
    titulo "Instalando Dependências do Sistema"

    subtitulo "Pattern de desenvolvimento (devel_basis)"
    if zypper_install -t pattern devel_basis; then
        log "  pattern devel_basis"
    else
        erro "  Falha ao instalar o pattern devel_basis"; falhou "pattern devel_basis"
    fi

    _instalar_grupo "Base (git, curl, wget, compiladores)"      sim "${dependencias_base[@]}"
    _instalar_grupo "Bibliotecas 32 bits (Wine/jogos legados)"  nao "${dependencias_jogos_32bits[@]}"
}

instalar_pacotes_zypper() {
    titulo "Instalando Pacotes via zypper"
    _instalar_grupo "Pacotes principais"  sim "${pacotes_zypper[@]}"
    _instalar_grupo "Pacotes opcionais"   nao "${pacotes_zypper_opcionais[@]}"
}

# ── VirtualBox ─────────────────────────────────────────────────────────────────
# Cuidado: o módulo de kernel (KMP) exige uma versão específica do kernel. Se o
# seu kernel estiver defasado, o zypper pode querer ATUALIZÁ-LO junto. Com a
# GTX 1050 dependendo do driver NVIDIA 580, isso é um risco: por isso o script
# faz uma simulação (--dry-run) e só segue se o kernel não estiver no plano.
instalar_virtualbox() {
    titulo "Instalando VirtualBox"

    if ! $PERMITIR_KERNEL; then
        local plano
        plano=$(sudo zypper --non-interactive install --dry-run "${pacotes_virtualbox[@]}" 2>>"$LOG_FILE" || true)
        if grep -qE '(^|[[:space:]])kernel-(default|longterm|stable)([[:space:]]|$)' <<< "$plano"; then
            warn "A instalação do VirtualBox também atualizaria o KERNEL."
            warn "Pulando por segurança (driver NVIDIA 580 + GTX 1050). Faça:"
            warn "  1) sudo zypper dup  2) reinicie e confirme o vídeo  3) rode de novo"
            warn "     (ou use --permitir-kernel se souber o que está fazendo)."
            return 0
        fi
    fi

    local spec rc
    for spec in "${pacotes_virtualbox[@]}"; do
        zypper_install_alt "$spec"; rc=$?
        if [[ "$rc" -ne 0 ]]; then
            erro "  VirtualBox: não foi possível instalar $spec"; falhou "$spec"
        fi
    done
}

# ==============================================================================
#  FLATPAK (Flathub, escopo --user)
# ==============================================================================
instalar_flatpak() {
    titulo "Instalando Pacotes Flatpak (Flathub)"

    if ! cmd_existe flatpak; then
        erro "flatpak não está instalado. Pulando esta etapa."; falhou "flatpak"
        return 1
    fi

    if flatpak remotes --user --columns=name 2>/dev/null | grep -qx "flathub"; then
        log "Flathub já configurado (--user). Pulando."
    elif flatpak remote-add --user --if-not-exists flathub "$FLATHUB_URL" 2>>"$LOG_FILE"; then
        log "Flathub adicionado (--user)."
    else
        erro "Falha ao adicionar o Flathub."; falhou "remoto flathub"
        return 1
    fi

    local entrada id nome
    for entrada in "${pacotes_flatpak[@]}"; do
        id="${entrada%%|*}"
        nome="${entrada#*|}"

        if flatpak info --user "$id" &>/dev/null; then
            log "  $nome já instalado. Pulando."
            continue
        fi

        # Confirma que o ID existe antes: um ID errado não derruba os outros
        if ! flatpak remote-info --user flathub "$id" &>/dev/null; then
            erro "  $nome ($id) não encontrado no Flathub."; falhou "$nome (Flatpak)"
            continue
        fi

        if flatpak install --user -y --noninteractive flathub "$id" 2>>"$LOG_FILE"; then
            log "  $nome ($id)"
        else
            erro "  Falha ao instalar: $nome ($id)"; falhou "$nome (Flatpak)"
        fi
    done

    _flatpak_nvidia_gl
}

# Os Flatpaks usam uma cópia do driver NVIDIA dentro do sandbox, que precisa ter
# EXATAMENTE a mesma versão do driver do host. Sem ela, os jogos caem para
# renderização por software. Rode `flatpak update` depois de cada update do driver.
_flatpak_nvidia_gl() {
    cmd_existe nvidia-smi || { log "Sem driver NVIDIA proprietário detectado. Pulando extensão GL."; return 0; }

    local ver ext
    ver=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null | head -1 | tr -d '[:space:]')
    [[ -z "$ver" ]] && { warn "Não consegui ler a versão do driver NVIDIA."; return 0; }

    ext="nvidia-${ver//./-}"
    log "Driver NVIDIA do host: $ver → extensão Flatpak: $ext"

    if flatpak install --user -y --noninteractive flathub \
        "org.freedesktop.Platform.GL.${ext}" "org.freedesktop.Platform.GL32.${ext}" 2>>"$LOG_FILE"; then
        log "Extensões NVIDIA (GL e GL32) instaladas."
    else
        warn "Extensão ${ext} indisponível no Flathub para essa versão exata."
        warn "Os jogos em Flatpak podem rodar sem aceleração. Veja: flatpak search nvidia"
    fi
}

# ==============================================================================
#  HYDRA LAUNCHER — RPM oficial (substitui o AppImage do original)
#  Não encontrei o Hydra no Flathub, e AppImage está fora de questão. O projeto
#  publica um .rpm nas releases; baixamos, conferimos o hash e instalamos.
#  O RPM não é assinado, então o script mostra o SHA-256 e só instala se o hash
#  bater com o publicado pelo GitHub — ou se você confirmar manualmente.
# ==============================================================================
instalar_hydra_rpm() {
    titulo "Instalando Hydra Launcher (RPM oficial)"

    if rpm -q hydralauncher &>/dev/null; then
        log "Hydra já instalado. Pulando."
        return 0
    fi

    if ! cmd_existe python3; then
        warn "python3 ausente; não dá para ler a API do GitHub. Pulando o Hydra."
        falhou "Hydra"; return 1
    fi

    local meta url digest
    meta=$(curl -fsSL "$HYDRA_API" 2>>"$LOG_FILE" | python3 -c '
import json, sys
d = json.load(sys.stdin)
for a in d.get("assets", []):
    if a.get("name", "").endswith(".rpm"):
        print(a["browser_download_url"])
        print(a.get("digest") or "")
        break
' 2>>"$LOG_FILE") || meta=""

    url=$(sed -n '1p' <<< "$meta")
    digest=$(sed -n '2p' <<< "$meta")

    if [[ -z "$url" ]]; then
        warn "Não achei um .rpm na última release do Hydra. Pulando."
        warn "Veja: https://github.com/hydralauncher/hydra/releases"
        falhou "Hydra"; return 1
    fi

    local tmpdir arquivo calculado
    tmpdir=$(mktemp -d)
    arquivo="$tmpdir/$(basename "$url")"

    log "Baixando: $url"
    if ! curl -fL --progress-bar -o "$arquivo" "$url"; then
        erro "Falha no download do Hydra."; rm -rf "$tmpdir"; falhou "Hydra"; return 1
    fi

    calculado=$(sha256sum "$arquivo" | cut -d' ' -f1)
    log "SHA-256 do arquivo: $calculado"

    if [[ "$digest" == sha256:* ]]; then
        if [[ "${digest#sha256:}" != "$calculado" ]]; then
            erro "O hash NÃO bate com o publicado pelo GitHub. Instalação cancelada."
            rm -rf "$tmpdir"; falhou "Hydra (hash divergente)"; return 1
        fi
        log "Hash confere com o publicado no GitHub."
    else
        warn "O GitHub não publicou hash para este arquivo; não dá para verificar."
        local resp=""
        read -rp "  Instalar mesmo assim? [s/N] " resp || true
        if [[ ! "$resp" =~ ^[Ss]$ ]]; then
            warn "Hydra não instalado."; rm -rf "$tmpdir"; return 0
        fi
    fi

    if sudo zypper --non-interactive install --allow-unsigned-rpm --auto-agree-with-licenses "$arquivo" 2>>"$LOG_FILE"; then
        log "Hydra instalado via RPM."
        warn "Se o Hydra reclamar do 'chrome-sandbox', é a política de permissões (setuid)"
        warn "do openSUSE; me avise antes de usar --no-sandbox."
    else
        erro "Falha ao instalar o RPM do Hydra."; falhou "Hydra"
    fi
    rm -rf "$tmpdir"
}

# ==============================================================================
#  UV E FERRAMENTAS PYTHON
# ==============================================================================
instalando_uv_tools() {
    titulo "Instalando uv (gerenciador de ambientes Python)"

    export PATH="$HOME/.local/bin:$PATH"

    if ! cmd_existe uv; then
        # URL oficial da Astral. O original usava uv.link; prefiro o domínio oficial
        # para um instalador executado direto no shell.
        curl -LsSf https://astral.sh/uv/install.sh | sh 2>>"$LOG_FILE"
    fi

    if ! cmd_existe uv; then
        erro "uv não está disponível após a instalação."; falhou "uv"
        return 1
    fi
    log "uv: $(uv --version)"

    # ── Configurando PATH do uv ──────────────────────────────────────────────
    local LINE='export PATH="$HOME/.local/bin:$PATH"'
    if ! grep -qxF "$LINE" "$HOME/.zshrc" 2>/dev/null; then
        echo "$LINE" >> "$HOME/.zshrc"
        log "Path '~/.local/bin' adicionado ao .zshrc para persistência."
    fi

    # ── Ferramentas Python via uv ────────────────────────────────────────────
    # ipython: shell interativo avançado.
    # tldr: o original pedia "tdlr" (parece erro de digitação do nome "tldr");
    #       instalar um nome desconhecido do PyPI é risco de typosquatting.
    local tool
    for tool in ipython tldr; do
        if uv tool install "$tool" 2>>"$LOG_FILE"; then
            log "  $tool"
        else
            erro "  Falha ao instalar: $tool"; falhou "uv tool $tool"
        fi
    done
}

# ==============================================================================
#  CONFIGURAÇÕES PÓS-INSTALAÇÃO
# ==============================================================================
configuracoes_pos_install() {
    titulo "Configurações Finais"

    # ── VirtualBox ───────────────────────────────────────────────────────────
    if getent group vboxusers &>/dev/null; then
        if id -nG "$USER" | grep -qw vboxusers; then
            log "Usuário já está no grupo vboxusers."
        else
            sudo usermod -aG vboxusers "$USER"
            warn "Usuário adicionado ao grupo vboxusers. Faça logout e login para efetivar."
        fi
        sudo modprobe vboxdrv 2>/dev/null && log "Módulo vboxdrv carregado." \
            || warn "Não foi possível carregar vboxdrv. Reinicie o sistema."
    else
        warn "Grupo vboxusers não existe (VirtualBox não instalado?). Pulando."
    fi

    # ── Docker ───────────────────────────────────────────────────────────────
    if getent group docker &>/dev/null; then
        log "Grupo 'docker' já existe."
    else
        sudo groupadd docker && log "Grupo 'docker' criado."
    fi

    # O original só adicionava o usuário quando o grupo ainda NÃO existia, mas o
    # pacote já cria o grupo — então o usuário nunca entrava. Aqui sempre confere.
    if id -nG "$USER" | grep -qw docker; then
        log "Usuário já está no grupo docker."
    else
        sudo usermod -aG docker "$USER"
        warn "Usuário adicionado ao grupo docker. Faça logout/login para usar sem sudo."
        warn "Quem está no grupo docker tem, na prática, acesso root à máquina."
        # `newgrp docker` do original foi removido: ele abre um shell novo e trava o script.
    fi

    if systemctl is-enabled docker &>/dev/null; then
        log "Docker já está habilitado para iniciar com o sistema."
    else
        if sudo systemctl enable --now docker.service 2>>"$LOG_FILE"; then
            log "Docker habilitado e iniciado."
        else
            erro "Falha ao habilitar o docker.service."; falhou "docker.service"
        fi
    fi

    log "Configurações aplicadas."
}

# ==============================================================================
#  ARGUMENTOS
# ==============================================================================
uso() {
    cat << EOF
Uso: $0 [opções]

Opções:
  --sim              Não pede confirmação inicial
  --permitir-kernel  Permite que a instalação do VirtualBox atualize o kernel
  -h, --help         Mostra esta ajuda
EOF
}

parse_args() {
    local arg
    for arg in "$@"; do
        case "$arg" in
            --sim)             ASSUMIR_SIM=true ;;
            --permitir-kernel) PERMITIR_KERNEL=true ;;
            -h|--help)         uso; exit 0 ;;
            *)                 echo "Opção desconhecida: $arg" >&2; uso >&2; exit 1 ;;
        esac
    done
}

# ==============================================================================
#  EXECUÇÃO PRINCIPAL
# ==============================================================================
main() {
    parse_args "$@"
    trap _encerrar_sudo_keepalive EXIT
    echo "post-install-opensuse.sh — $(date)" > "$LOG_FILE"

    titulo "PÓS-INSTALAÇÃO — openSUSE Tumbleweed"

    local n_deps=$(( ${#dependencias_base[@]} + ${#dependencias_jogos_32bits[@]} ))
    local n_zypper=$(( ${#pacotes_zypper[@]} + ${#pacotes_zypper_opcionais[@]} + ${#pacotes_virtualbox[@]} ))

    echo ""
    echo -e "  ${BOLD}Resumo da instalação:${NC}"
    echo -e "  📦 zypper       → ${n_zypper} pacotes"
    echo -e "  🔧 dependências → ${n_deps} pacotes"
    echo -e "  📦 Flatpak      → ${#pacotes_flatpak[@]} aplicativos"
    echo -e "  🐉 Hydra        → 1 (RPM oficial, com verificação de hash)"
    echo -e "  🖼  AppImages    → 0 (nenhum, por política)"
    echo ""

    if ! $ASSUMIR_SIM; then
        local resposta=""
        read -rp "  Deseja iniciar a instalação? [s/N] " resposta
        echo ""
        [[ "$resposta" =~ ^[Ss]$ ]] || { echo "  Instalação cancelada."; exit 0; }
    fi

    # ── Ordem de execução ─────────────────────────────────────────────────────
    verificar_sistema             # 0. Pré-requisitos e metadados
    instalar_dependencias         # 1. Base e libs 32 bits (sem multilib no openSUSE)
    instalar_pacotes_zypper       # 2. Pacotes nativos (inclui o pacote flatpak)
    instalar_virtualbox           # 3. VirtualBox (com checagem de kernel)
    instalar_flatpak              # 4. Aplicativos do Flathub + extensão NVIDIA
    instalar_hydra_rpm            # 5. Hydra (RPM oficial)
    configuracoes_pos_install     # 6. Grupos e serviços
    instalando_uv_tools           # 7. uv e ferramentas Python

    # ── Sumário final ─────────────────────────────────────────────────────────
    titulo "✅ Instalação Concluída!"
    echo ""
    if [[ "$FALHAS" -gt 0 ]]; then
        echo -e "  ${RED}${BOLD}$FALHAS item(ns) com falha:${NC}"
        local item
        for item in "${ITENS_FALHOS[@]}"; do echo -e "    ${RED}✘${NC} $item"; done
        echo -e "  Detalhes em: ${BOLD}$LOG_FILE${NC}"
        echo ""
    fi

    echo -e "  ${GREEN}Observações importantes:${NC}"
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}Reinicie o sistema${NC} (módulos do VirtualBox, grupos docker/vboxusers, Flatpaks no menu)"
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}Steam (Flatpak)${NC}: ele só enxerga ~/.var/app/com.valvesoftware.Steam por padrão."
    echo -e "    Para usar o HD dos jogos, libere a pasta no Flatseal (Filesystem → Other files)."
    echo -e "    Depois: Steam → Configurações → Steam Play → Habilitar para todos os títulos."
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}Driver NVIDIA${NC}: depois de CADA update do driver, rode ${BOLD}flatpak update${NC} para"
    echo -e "    manter a extensão GL dos Flatpaks na mesma versão do host."
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}Wine${NC}: configure com 'winecfg' para ajustar versão do Windows e drives"
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}Zsh${NC}: para definir como shell padrão: chsh -s \$(which zsh)"
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}Docker${NC}: grupo configurado e serviço habilitado (faça logout/login)."
    echo ""
    echo -e "  ${YELLOW}►${NC} ${BOLD}uv${NC}: ferramentas (ipython, tldr) em 'uv tool list'; rode com 'uvx <ferramenta>'."
    echo ""

    [[ "$FALHAS" -eq 0 ]]
}

# Só executa main quando rodado diretamente (permite `source` para testes)
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
