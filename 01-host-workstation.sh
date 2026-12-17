#!/usr/bin/env bash
# ==============================================================================
# 01-host-workstation.sh — Provisionamento da camada base (Host) em openSUSE
#
# Autor ........ Euriandes Jales
# Data ......... 29/11/2026
# Versão ....... 2.0.0
# Alvo ......... openSUSE Tumbleweed / Slowroll / Leap, com / em Btrfs + snapper
#
# ------------------------------------------------------------------------------
# O QUE É
# ------------------------------------------------------------------------------
# Script Bash modular e idempotente que transforma uma instalação limpa do
# openSUSE em um host "magro" e seguro: o host só orquestra; o trabalho de
# verdade roda em contêineres, VMs e sandboxes Flatpak.
#
# ------------------------------------------------------------------------------
# OBJETIVO ARQUITETURAL (camadas)
# ------------------------------------------------------------------------------
#   1. Higiene do host ........ zypper --no-recommends + snapshots Btrfs/snapper
#   2. Contêineres ............ docker, docker-compose, podman, distrobox
#                               (Python/uv, Rust, LunarVim e o laboratório Kali
#                               vivem DENTRO de contêineres, nunca no host)
#   3. Virtualização Type-1 ... libvirt + qemu-kvm + virt-manager (isolamento
#                               por hardware: binários suspeitos, labs de rede)
#   4. Plano de controle ...... alacritty, zsh, tmux, micro, git, curl, wget,
#                               wireshark (captura sem root), transmission-gtk,
#                               firejail
#   5. Desktop/Mídia/Gaming ... Flatpak (escopo --user) com Flatseal; Hydra
#                               instalado via .flatpakref e endurecido com
#                               'flatpak override'
#
# ------------------------------------------------------------------------------
# PRÉ-REQUISITOS
# ------------------------------------------------------------------------------
#   • openSUSE com zypper (NÃO funciona em MicroOS/Aeon: raiz imutável).
#   • Executar como USUÁRIO COMUM com sudo (nunca como root): grupos, Flatpak
#     --user e overrides precisam pertencer ao usuário-alvo, não ao root.
#   • Conectividade com os repositórios e com o Flathub.
#   • Recomendado: 'sudo zypper dup && reboot' antes (Tumbleweed é rolling:
#     instalar sobre um sistema defasado gera conflitos de dependência).
#   • Opcional: partição/subvolume de jogos montado em /mnt/games (ajustável
#     via GAMES_MOUNT). O Hydra só enxergará esse ponto de montagem.
#
# ------------------------------------------------------------------------------
# MODELO DE ISOLAMENTO (do mais fraco ao mais forte)
# ------------------------------------------------------------------------------
#   Flatpak (bubblewrap) .... apps gráficos de usuário, sem acesso ao $HOME
#   Contêiner (podman) ...... namespaces rootless; dev e Kali (distrobox)
#   Contêiner (docker) ...... daemon roda como root: fronteira FRACA. Por isso
#                             o usuário NÃO entra no grupo 'docker' por padrão
#                             (membro do grupo = root efetivo). Use --docker-group
#                             se aceitar o risco conscientemente.
#   VM (KVM/QEMU) ........... fronteira de hardware: o único nível adequado
#                             para executar malware ou binários não confiáveis.
#
# ------------------------------------------------------------------------------
# USO
# ------------------------------------------------------------------------------
#   ./01-host-workstation.sh [--parte=root|usuario|tudo] [--sim]
#                            [--docker-group] [--sem-snapshot]
#
#   Variáveis de ambiente opcionais:
#     GAMES_MOUNT=/mnt/games                 ponto de montagem liberado ao Hydra
#     HYDRA_FLATPAKREF_URL=<url>             origem do .flatpakref do Hydra
#     ALLOW_UNTRUSTED_FLATPAKREF=1           aceita host fora da allowlist
#
# IDEMPOTÊNCIA: toda etapa verifica o estado atual antes de agir (rpm -q,
# flatpak info, getent, systemctl is-enabled...). Reexecutar é seguro.
# ==============================================================================

# ------------------------------------------------------------------------------
# BASH STRICT MODE
#   -E : o trap ERR é herdado por funções e subshells (sem isso, falhas dentro
#        de funções passariam sem diagnóstico).
#   -e : aborta no primeiro comando com erro (evita estado parcialmente aplicado).
#   -u : variável não definida vira erro (pega typos que, com 'rm -rf "$X/"',
#        seriam catastróficos).
#   -o pipefail : uma falha no meio de um pipe não é mascarada pelo último
#        comando (ex.: 'curl | sh' falhando silenciosamente).
#   IFS=$'\n\t' : remove o espaço dos separadores de campo, evitando word
#        splitting acidental em nomes com espaços. Onde precisamos de outro
#        separador ('|'), sobrescrevemos localmente.
# ------------------------------------------------------------------------------
set -Eeuo pipefail
IFS=$'\n\t'

readonly SCRIPT_VERSION="2.0.0"

# ── Configuração (sobrescrevível por ambiente) ─────────────────────────────────
readonly GAMES_MOUNT="${GAMES_MOUNT:-/mnt/games}"
readonly FLATHUB_URL="https://dl.flathub.org/repo/flathub.flatpakrepo"
readonly HYDRA_ID="gg.hydralauncher.Hydra"
readonly HYDRA_FLATPAKREF_URL="${HYDRA_FLATPAKREF_URL:-https://dl.flatpark.org/gg.hydralauncher.Hydra.flatpakref}"
readonly ALLOW_UNTRUSTED_FLATPAKREF="${ALLOW_UNTRUSTED_FLATPAKREF:-0}"
# Allowlist de hosts para .flatpakref. Um .flatpakref pode registrar um remote e
# uma chave GPG arbitrários: confiar nele equivale a confiar no host de origem.
readonly -a FLATPAKREF_ALLOWED_HOSTS=("dl.flathub.org")

# ── Estado de execução ─────────────────────────────────────────────────────────
PARTE="tudo"
ASSUMIR_SIM=false
USAR_SNAPSHOT=true
ADD_DOCKER_GROUP=false
SUDO_KEEPALIVE_PID=""
SNAP_PRE_NUM=""
FALHAS=0
ITENS_FALHOS=()
TMPDIRS=()

# Log em diretório do usuário (700) e não em /tmp: /tmp é mundo-legível e o log
# contém nomes de pacotes/URLs; também evita ataques de symlink em /tmp.
readonly LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/host-provision"
LOG_FILE="$LOG_DIR/01-host-workstation_$(date +%Y%m%d_%H%M%S).log"
readonly LOG_FILE
readonly LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/01-host-workstation.lock"

mkdir -p "$LOG_DIR"
chmod 700 "$LOG_DIR"
: > "$LOG_FILE"

# ── Saída e log ────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

_log_raw()  { printf '[%s] [%s] %s\n' "$(date '+%H:%M:%S')" "$1" "$2" | sed 's/\x1b\[[0-9;]*m//g' >> "$LOG_FILE"; }
log()       { echo -e "${GREEN}[✔ OK]${NC}    $1";   _log_raw "OK   " "$1"; }
info()      { echo -e "${CYAN}[ℹ INFO]${NC}  $1";    _log_raw "INFO " "$1"; }
warn()      { echo -e "${YELLOW}[⚠ AVISO]${NC} $1";  _log_raw "AVISO" "$1"; }
erro()      { echo -e "${RED}[✘ ERRO]${NC}  $1" >&2; _log_raw "ERRO " "$1"; }
abortar()   { erro "$1"; exit 1; }
titulo()    { echo -e "\n${BOLD}${BLUE}══ $1 ══${NC}"; _log_raw "====" "$1"; }
subtitulo() { echo -e "${CYAN}  ┌─ $1${NC}"; _log_raw "----" "$1"; }
falhou()    { FALHAS=$(( FALHAS + 1 )); ITENS_FALHOS+=("$1"); }
cmd_existe() { command -v "$1" &>/dev/null; }

# ── Trap de erro e limpeza ─────────────────────────────────────────────────────
# ERR: diz ONDE e QUAL comando falhou (causa raiz), em vez de morrer calado.
# EXIT: sempre derruba o keepalive do sudo e apaga temporários, inclusive em
# falha ou Ctrl+C (por isso também ligado a INT/TERM).
on_error() {
    local rc=$? line="$1" cmd="$2"
    erro "Falha inesperada (rc=${rc}) na linha ${line}: ${cmd}"
    erro "Execução interrompida. Reexecute após corrigir; o script é idempotente. Log: $LOG_FILE"
}
cleanup() {
    local d
    if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true; fi
    for d in "${TMPDIRS[@]+"${TMPDIRS[@]}"}"; do rm -rf -- "$d"; done
    return 0
}
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR
trap cleanup EXIT
trap 'exit 130' INT TERM

# ==============================================================================
# DADOS: listas de pacotes
# Itens "a|b" são nomes alternativos (o nome muda entre versões/canais): usa o
# primeiro que existir nos repositórios.
#
# POR QUE a lista é tão explícita: com --no-recommends o zypper NÃO puxa as
# dependências "sugeridas" (drivers do libvirt, rede do podman, UI do wireshark).
# Em troca de um sistema base limpo, declaramos aqui só o que realmente
# queremos — nada entra "de carona".
# ==============================================================================
readonly -a PKGS_CONTAINERS=(
    "docker"                    # Engine Docker (daemon root: usar com cautela)
    "docker-compose"            # Compose v2
    "podman"                    # Runtime rootless, base do Distrobox
    "distrobox"                 # Dev/lab em contêineres integrados ao host
    "netavark"                  # Rede do Podman (sem recommends, não vem sozinho)
    "aardvark-dns"              # DNS entre contêineres do Podman
    "passt|slirp4netns"         # Rede rootless (pasta é o backend moderno)
)
readonly -a PKGS_CONTAINERS_OPT=(
    "docker-buildx"             # Builds avançados
    "fuse-overlayfs"            # Overlay rootless em kernels/FS antigos
)
readonly -a PKGS_CONTROL=(
    "alacritty"                 # Terminal por GPU
    "zsh"
    "tmux"
    "micro-editor|micro"        # Editor de terminal
    "git"
    "curl"
    "wget"
    "wireshark"                 # CLI + dumpcap (captura sem root, ver a_wireshark)
    "wireshark-ui-qt|wireshark-qt"  # GUI (separada do CLI; sem recommends não vem)
    "transmission-gtk"
    "firejail"                  # Sandbox ad hoc para binários do host
)
readonly -a PKGS_CONTROL_OPT=(
    "alacritty-terminfo"        # terminfo (evita 'unknown terminal' via SSH/sudo)
)
readonly -a PKGS_KVM=(
    "libvirt"
    "libvirt-daemon-driver-qemu"    # driver QEMU/KVM (sem recommends, é opt-in)
    "libvirt-daemon-config-network" # define a rede NAT 'default'
    "qemu-kvm|qemu"
    "virt-manager"
    "dnsmasq"                       # DHCP/DNS da rede NAT do libvirt
)
readonly -a PKGS_KVM_OPT=(
    "libvirt-daemon-config-nwfilter" # filtros de rede das VMs
    "qemu-tools"                     # qemu-img etc.
    "qemu-ovmf-x86_64|ovmf"          # UEFI para as VMs
    "swtpm"                          # TPM virtual
    "qemu-hw-usb-host"               # passthrough USB
    "qemu-ui-spice-core"             # console SPICE do virt-manager
)
readonly -a PKGS_FLATPAK=(
    "flatpak"
)

# Apps de usuário via Flatpak (escopo --user). Formato "ID|Nome".
# O Hydra NÃO está aqui: tem fluxo próprio (.flatpakref + hardening).
readonly -a FLATPAK_APPS=(
    "com.github.tchx84.Flatseal|Flatseal"
    "com.valvesoftware.Steam|Steam"
    "com.heroicgameslauncher.hgl|Heroic Games Launcher"
    "net.davidotek.pupgui2|ProtonUp-Qt"
    "com.spotify.Client|Spotify"
    "org.videolan.VLC|VLC"
    "org.telegram.desktop|Telegram Desktop"
    "com.rtosta.zapzap|ZapZap (WhatsApp)"
)

# ==============================================================================
# HELPERS
# ==============================================================================
# --non-interactive : nunca bloqueia esperando resposta (automação).
# --no-recommends   : ver bloco de dados acima.
# --auto-agree-with-licenses : sem isso, pacotes com EULA travariam o script.
ZYPPER_INSTALL=(sudo zypper --non-interactive install --no-recommends --auto-agree-with-licenses)

# 'zypper info' retorna não-zero (104) quando o pacote não existe nos repos.
pkg_disponivel() { sudo zypper --non-interactive --quiet info "$1" &>/dev/null; }

# Retorno: 0 = instalado/já presente | 1 = falhou | 2 = nenhum candidato existe
zypper_install_alt() {
    local spec="$1" cand escolhido=""
    local -a candidatos
    IFS='|' read -ra candidatos <<< "$spec"

    # Idempotência: se qualquer alternativa já está instalada, não faz nada.
    for cand in "${candidatos[@]}"; do
        if rpm -q --quiet "$cand"; then info "  $cand (já instalado)"; return 0; fi
    done
    for cand in "${candidatos[@]}"; do
        if pkg_disponivel "$cand"; then escolhido="$cand"; break; fi
    done
    if [[ -z "$escolhido" ]]; then return 2; fi

    if "${ZYPPER_INSTALL[@]}" "$escolhido" >>"$LOG_FILE" 2>&1; then
        log "  $escolhido"; return 0
    fi
    erro "  Falha ao instalar: $escolhido (veja $LOG_FILE)"; return 1
}

# $1 = nome do grupo | $2 = "sim" (obrigatório) ou "nao" (opcional) | resto = specs
instalar_grupo() {
    local nome="$1" obrig="$2" spec rc
    shift 2
    subtitulo "Instalando: $nome"
    for spec in "$@"; do
        rc=0; zypper_install_alt "$spec" || rc=$?
        if [[ "$rc" -eq 2 ]]; then
            if [[ "$obrig" == "sim" ]]; then erro "  Não encontrado: $spec"; falhou "$spec"
            else warn "  Opcional não encontrado (ignorado): $spec"; fi
        elif [[ "$rc" -ne 0 ]]; then
            if [[ "$obrig" == "sim" ]]; then falhou "$spec"; fi
        fi
    done
    return 0
}

servico_existe() {
    systemctl list-unit-files "$1" --no-legend 2>/dev/null | grep -q "^$1"
}

# enable --now é idempotente por natureza; só evitamos ruído quando já está ok.
habilitar_servico() {
    local unit="$1"
    if systemctl is-enabled --quiet "$unit" 2>/dev/null && systemctl is-active --quiet "$unit" 2>/dev/null; then
        info "  $unit já ativo e habilitado."; return 0
    fi
    if sudo systemctl enable --now "$unit" >>"$LOG_FILE" 2>&1; then
        log "  $unit ativo e habilitado."
    else
        erro "  Falha ao habilitar $unit."; falhou "$unit"
    fi
}

adicionar_ao_grupo() {
    local grupo="$1" criar="${2:-nao}"
    if ! getent group "$grupo" &>/dev/null; then
        if [[ "$criar" == "criar" ]]; then sudo groupadd --system "$grupo"; log "  Grupo '$grupo' criado."
        else warn "  Grupo '$grupo' não existe; pulando."; return 0; fi
    fi
    # 'id -nG USUARIO' consulta o banco de grupos (não a sessão atual): é
    # idempotente mesmo antes de o usuário refazer o login.
    if id -nG "$USER" | tr ' ' '\n' | grep -qx "$grupo"; then
        info "  $USER já está no grupo $grupo."
    else
        sudo usermod -aG "$grupo" "$USER"   # -a é CRÍTICO: sem ele, substitui os grupos
        log "  $USER adicionado ao grupo $grupo (vale após novo login)."
    fi
}

# Mantém a credencial do sudo viva durante instalações longas; morre junto com
# o script (kill -0 no PID pai) para não deixar processo órfão com sudo ativo.
iniciar_sudo_keepalive() {
    sudo -v || abortar "sudo é necessário para a PARTE root."
    ( while kill -0 "$$" 2>/dev/null; do sudo -n true 2>/dev/null || true; sleep 50; done ) &>/dev/null &
    SUDO_KEEPALIVE_PID=$!
}

# ==============================================================================
# VERIFICAÇÕES
# ==============================================================================
verificar_sistema() {
    titulo "Verificações"
    if [[ "$EUID" -eq 0 ]]; then
        abortar "Não execute como root. Use seu usuário (o script chama sudo quando preciso)."
    fi
    cmd_existe zypper || abortar "zypper não encontrado: script exclusivo para openSUSE."

    # Lock: duas execuções simultâneas brigariam pelo lock do zypper/rpm.
    exec {LOCK_FD}> "$LOCK_FILE"
    flock -n "$LOCK_FD" || abortar "Outra instância já está em execução ($LOCK_FILE)."

    local os_id="" os_nome=""
    if [[ -r /etc/os-release ]]; then
        os_id=$(. /etc/os-release && echo "${ID:-}")
        os_nome=$(. /etc/os-release && echo "${PRETTY_NAME:-desconhecido}")
    fi
    case "$os_id" in
        opensuse-tumbleweed|opensuse-slowroll|opensuse-leap) log "Sistema: $os_nome" ;;
        opensuse-microos|opensuse-aeon*) abortar "$os_nome tem raiz imutável: este script não se aplica." ;;
        *) abortar "Sistema não reconhecido como openSUSE suportado ($os_nome)." ;;
    esac

    local fs; fs=$(findmnt -no FSTYPE / 2>/dev/null || echo "?")
    if [[ "$fs" == "btrfs" ]]; then log "Raiz em Btrfs."
    else warn "Raiz em '$fs' (não Btrfs): sem snapshots, não haverá rollback."; USAR_SNAPSHOT=false; fi

    log "Kernel: $(uname -r) | Sessão: ${XDG_SESSION_TYPE:-desconhecida}"
    log "Log: $LOG_FILE"
}

# ── Snapshots snapper (rede de segurança extra) ────────────────────────────────
# O plugin zypp do snapper já cria pre/post por transação do zypper. Aqui criamos
# UM par envolvendo o script inteiro, para permitir um rollback único do
# provisionamento. Em falha, o 'post' não é criado: o 'pre' órfão marca o ponto
# de retorno.
snapshot_pre() {
    $USAR_SNAPSHOT || return 0
    if ! cmd_existe snapper; then warn "snapper ausente; sem snapshot global."; return 0; fi
    if ! sudo snapper list-configs 2>/dev/null | awk 'NR>2 {print $1}' | grep -qx root; then
        warn "snapper sem config 'root'; sem snapshot global."; return 0
    fi
    SNAP_PRE_NUM=$(sudo snapper -c root create --type pre --print-number \
        --description "01-host-workstation v${SCRIPT_VERSION} (antes)" 2>>"$LOG_FILE") || SNAP_PRE_NUM=""
    if [[ -n "$SNAP_PRE_NUM" ]]; then log "Snapshot pre #$SNAP_PRE_NUM criado."
    else warn "Não foi possível criar o snapshot pre."; fi
}
snapshot_post() {
    [[ -n "$SNAP_PRE_NUM" ]] || return 0
    if sudo snapper -c root create --type post --pre-number "$SNAP_PRE_NUM" \
        --description "01-host-workstation v${SCRIPT_VERSION} (depois)" >>"$LOG_FILE" 2>&1; then
        log "Snapshot post (par de #$SNAP_PRE_NUM) criado."
    else
        warn "Não foi possível criar o snapshot post."
    fi
}

# ==============================================================================
# ██  PARTE ROOT — requer sudo
# ==============================================================================
a_pacotes() {
    titulo "A1. Pacotes do sistema (zypper --no-recommends)"
    warn "Tumbleweed deve estar atualizado (zypper dup) antes de instalar pacotes."
    # refresh sincroniza metadados; se falhar (offline), seguimos com o cache.
    sudo zypper --non-interactive refresh >>"$LOG_FILE" 2>&1 || warn "Falha ao atualizar metadados; usando cache."

    instalar_grupo "Contêineres"                 sim "${PKGS_CONTAINERS[@]}"
    instalar_grupo "Contêineres (opcionais)"     nao "${PKGS_CONTAINERS_OPT[@]}"
    instalar_grupo "Plano de controle"           sim "${PKGS_CONTROL[@]}"
    instalar_grupo "Plano de controle (opc.)"    nao "${PKGS_CONTROL_OPT[@]}"
    instalar_grupo "Virtualização KVM/libvirt"   sim "${PKGS_KVM[@]}"
    instalar_grupo "KVM (opcionais)"             nao "${PKGS_KVM_OPT[@]}"
    instalar_grupo "Flatpak"                     sim "${PKGS_FLATPAK[@]}"
}

a_servicos() {
    titulo "A2. Serviços (systemd)"

    habilitar_servico docker.service

    # libvirt monolítico (libvirtd) ou modular (virtqemud & cia), conforme o pacote.
    if servico_existe libvirtd.service; then
        habilitar_servico libvirtd.service
    else
        warn "libvirtd.service ausente: usando os daemons modulares do libvirt."
        local s
        for s in virtqemud virtnetworkd virtstoraged virtnodedevd virtnwfilterd virtsecretd virtinterfaced; do
            if servico_existe "${s}.socket"; then habilitar_servico "${s}.socket"
            else warn "  ${s}.socket indisponível."; fi
        done
    fi

    # Rede NAT 'default': autostart é idempotente; net-start só se estiver inativa.
    if sudo virsh -c qemu:///system net-info default &>/dev/null; then
        sudo virsh -c qemu:///system net-autostart default >>"$LOG_FILE" 2>&1 || true
        if sudo virsh -c qemu:///system net-info default 2>/dev/null | grep -Eq '^Active:\s+yes'; then
            info "  Rede libvirt 'default' já ativa."
        else
            sudo virsh -c qemu:///system net-start default >>"$LOG_FILE" 2>&1 \
                || warn "  Não foi possível iniciar a rede 'default'."
        fi
        log "  Rede libvirt 'default' com autostart."
    else
        warn "Rede 'default' do libvirt não encontrada (veja: sudo virsh net-list --all)."
    fi
}

a_grupos() {
    titulo "A3. Grupos e Podman rootless"
    adicionar_ao_grupo libvirt
    adicionar_ao_grupo kvm
    adicionar_ao_grupo wireshark criar

    if $ADD_DOCKER_GROUP; then
        adicionar_ao_grupo docker
        warn "Membro do grupo 'docker' = root efetivo na máquina (monta / num contêiner)."
    else
        info "Usuário NÃO adicionado ao grupo docker (use podman rootless ou 'sudo docker')."
    fi

    # Podman rootless precisa de faixas de UID/GID subordinadas (user namespaces).
    if ! grep -q "^${USER}:" /etc/subuid 2>/dev/null || ! grep -q "^${USER}:" /etc/subgid 2>/dev/null; then
        sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$USER"
        log "  subuid/subgid definidos para $USER (100000-165535)."
    else
        info "  subuid/subgid já configurados."
    fi
}

# ── Wireshark: captura sem root ────────────────────────────────────────────────
# Causa raiz: abrir o Wireshark inteiro como root amplia a superfície de ataque
# (dissectores parseiam tráfego hostil). Solução: só o 'dumpcap' tem privilégio,
# via file capabilities (cap_net_raw, cap_net_admin) e execução restrita ao grupo
# 'wireshark'. No openSUSE isso é declarado em /etc/permissions.d e aplicado com
# 'chkstat'. Tradeoff: capabilities exigem que o FS suporte xattrs (ok no Btrfs).
a_wireshark() {
    titulo "A4. Wireshark — captura sem root"
    if ! cmd_existe dumpcap; then warn "dumpcap não encontrado; pulando."; falhou "dumpcap ausente"; return 0; fi

    sudo chkstat --system --set >>"$LOG_FILE" 2>&1 || warn "chkstat retornou avisos."

    local bin caps owner
    bin=$(readlink -f "$(command -v dumpcap)")
    caps=$(getcap "$bin" 2>/dev/null || true)
    owner=$(stat -c '%U:%G %a' "$bin")
    info "  dumpcap: $owner ${caps:+| $caps}"

    if [[ "$caps" == *cap_net_raw* && "$caps" == *cap_net_admin* ]]; then
        log "  Capabilities do dumpcap aplicadas."
    else
        warn "  dumpcap sem capabilities. Confira /etc/permissions.d/ e rode: sudo chkstat --system --set"
        falhou "capabilities do dumpcap"
    fi
}

# ==============================================================================
# ██  PARTE USUÁRIO — sem sudo
# ==============================================================================
b_flatpak_base() {
    titulo "B1. Flatpak e Flathub (--user)"
    if ! cmd_existe flatpak; then erro "flatpak ausente (rode a PARTE root antes)."; falhou "flatpak"; return 0; fi

    # Escopo --user: nada em /var/lib/flatpak, nenhum polkit, e os overrides
    # ficam em ~/.local/share/flatpak/overrides (isolados por usuário).
    if flatpak remotes --user --columns=name 2>/dev/null | grep -qx flathub; then
        info "Flathub já configurado."
    else
        if flatpak remote-add --user --if-not-exists flathub "$FLATHUB_URL" >>"$LOG_FILE" 2>&1; then
            log "Flathub adicionado (--user)."
        else
            erro "Falha ao adicionar o Flathub."; falhou "Flathub"
        fi
    fi
}

b_flatpak_apps() {
    titulo "B2. Aplicativos Flatpak"
    cmd_existe flatpak || return 0

    local entrada id nome
    for entrada in "${FLATPAK_APPS[@]}"; do
        id="${entrada%%|*}"; nome="${entrada#*|}"
        if flatpak info --user "$id" &>/dev/null; then info "  $nome já instalado."; continue; fi
        if ! flatpak remote-info --user flathub "$id" &>/dev/null; then
            erro "  $nome ($id) não encontrado no Flathub."; falhou "$nome (Flatpak)"; continue
        fi
        if flatpak install --user -y --noninteractive flathub "$id" >>"$LOG_FILE" 2>&1; then
            log "  $nome ($id)"
        else
            erro "  Falha: $nome ($id)"; falhou "$nome (Flatpak)"
        fi
    done
}

# ── Hydra Launcher via .flatpakref (substitui o RPM) ───────────────────────────
# Por que .flatpakref e não o RPM: o RPM instala código sem sandbox, com
# --allow-unsigned-rpm e acesso total ao $HOME. O Flatpak entrega o mesmo app
# dentro do bubblewrap, com permissões revisáveis (Flatseal) e atualizações
# transacionais. Tradeoff: confiamos no remote que o .flatpakref registra.
#
# Defesa em profundidade, porque o .flatpakref define remote + chave GPG:
#   1. HTTPS obrigatório (--proto '=https', TLS >= 1.2);
#   2. host na allowlist (fail-closed; liberar com ALLOW_UNTRUSTED_FLATPAKREF=1);
#   3. baixar para arquivo local e inspecionar ANTES de instalar;
#   4. o campo Name= deve ser exatamente o app esperado.
b_hydra() {
    titulo "B3. Hydra Launcher (.flatpakref)"
    cmd_existe flatpak || return 0

    if flatpak info --user "$HYDRA_ID" &>/dev/null; then info "Hydra já instalado."; return 0; fi

    local host=""
    if [[ "$HYDRA_FLATPAKREF_URL" =~ ^https://([A-Za-z0-9.-]+)(:[0-9]+)?/ ]]; then
        host="${BASH_REMATCH[1]}"
    else
        erro "URL do .flatpakref inválida ou sem HTTPS: $HYDRA_FLATPAKREF_URL"; falhou "Hydra (URL)"; return 0
    fi

    local ok_host=false h
    for h in "${FLATPAKREF_ALLOWED_HOSTS[@]}"; do
        if [[ "$host" == "$h" ]]; then ok_host=true; break; fi
    done
    if ! $ok_host; then
        if [[ "$ALLOW_UNTRUSTED_FLATPAKREF" == "1" ]]; then
            warn "Host '$host' fora da allowlist, liberado por ALLOW_UNTRUSTED_FLATPAKREF=1."
        else
            erro "Host '$host' não está na allowlist (${FLATPAKREF_ALLOWED_HOSTS[*]}). Instalação cancelada."
            erro "Confira a URL (o domínio oficial do Flathub é dl.flathub.org) ou, se confia na origem,"
            erro "reexecute com ALLOW_UNTRUSTED_FLATPAKREF=1."
            falhou "Hydra (origem fora da allowlist)"; return 0
        fi
    fi

    local tmp ref
    tmp=$(mktemp -d); TMPDIRS+=("$tmp"); ref="$tmp/hydra.flatpakref"
    info "Baixando: $HYDRA_FLATPAKREF_URL"
    if ! curl --proto '=https' --tlsv1.2 -fsSL --max-time 30 -o "$ref" "$HYDRA_FLATPAKREF_URL" 2>>"$LOG_FILE"; then
        erro "Falha ao baixar o .flatpakref."; falhou "Hydra (download)"; return 0
    fi

    local nome_ref url_ref repo_ref
    if ! head -n1 "$ref" | grep -q '^\[Flatpak Ref\]'; then
        erro "Arquivo baixado não é um .flatpakref válido."; falhou "Hydra (formato)"; return 0
    fi
    nome_ref=$(sed -n 's/^Name=//p' "$ref" | head -n1)
    url_ref=$(sed -n 's/^Url=//p' "$ref" | head -n1)
    repo_ref=$(sed -n 's/^RuntimeRepo=//p' "$ref" | head -n1)
    if [[ "$nome_ref" != "$HYDRA_ID" ]]; then
        erro "Name='$nome_ref' diverge do esperado ($HYDRA_ID)."; falhou "Hydra (nome divergente)"; return 0
    fi
    info "  Remote do app ....... ${url_ref:-?}"
    info "  Remote de runtimes .. ${repo_ref:-?}"

    if flatpak install --user -y --noninteractive --from "$ref" >>"$LOG_FILE" 2>&1; then
        log "Hydra instalado ($HYDRA_ID)."
    else
        erro "Falha ao instalar o Hydra (veja $LOG_FILE)."; falhou "Hydra (install)"
    fi
}

# ── Hardening do Hydra: 'flatpak override' ─────────────────────────────────────
# Princípio: negar por padrão, liberar o mínimo. Um launcher de jogos Electron
# não precisa ler seu $HOME (chaves SSH, perfis de navegador, tokens).
#   --nofilesystem=home|host      revoga o acesso amplo ao disco
#   --nofilesystem=host-os|etc    revoga /usr e /etc do host (flatpak >= 1.7)
#   --filesystem=GAMES_MOUNT:rw   ÚNICO caminho de leitura/escrita
#   --nosocket=ssh-auth|pcsc|cups agente SSH, smartcards e impressão
# 'flatpak override' sobrescreve chaves: reexecutar não acumula nem duplica.
# Mantidos de propósito: GPU (--device=dri) e rede — sem eles o launcher e o
# download de torrents deixam de funcionar.
b_hydra_hardening() {
    titulo "B4. Hardening do Hydra (flatpak override)"
    cmd_existe flatpak || return 0
    if ! flatpak info --user "$HYDRA_ID" &>/dev/null; then
        warn "Hydra não instalado; hardening não aplicado."; return 0
    fi

    # Rejeita pontos de montagem que anulariam o hardening.
    case "$GAMES_MOUNT" in
        /|/home|/home/*|/root|/root/*|/usr|/usr/*|/etc|/etc/*|/var|/var/*|/boot|/boot/*)
            erro "GAMES_MOUNT='$GAMES_MOUNT' é amplo/sensível demais para liberar a um app."
            falhou "Hydra (GAMES_MOUNT inseguro)"; return 0 ;;
        /*) ;;
        *) erro "GAMES_MOUNT deve ser caminho absoluto: '$GAMES_MOUNT'"; falhou "Hydra (GAMES_MOUNT)"; return 0 ;;
    esac
    if ! mountpoint -q "$GAMES_MOUNT" 2>/dev/null; then
        warn "'$GAMES_MOUNT' não é um ponto de montagem ativo (o override será aplicado mesmo assim)."
    fi

    local -a base=(--user --nofilesystem=home --nofilesystem=host
                   --nosocket=ssh-auth --nosocket=pcsc --nosocket=cups
                   "--filesystem=${GAMES_MOUNT}:rw")
    if flatpak override "${base[@]}" --nofilesystem=host-os --nofilesystem=host-etc "$HYDRA_ID" >>"$LOG_FILE" 2>&1; then
        log "Override aplicado (inclui host-os/host-etc)."
    elif flatpak override "${base[@]}" "$HYDRA_ID" >>"$LOG_FILE" 2>&1; then
        log "Override aplicado (flatpak antigo: sem host-os/host-etc)."
    else
        erro "Falha ao aplicar o override no Hydra."; falhou "Hydra (override)"; return 0
    fi

    info "Permissões efetivas de usuário para $HYDRA_ID:"
    flatpak override --user --show "$HYDRA_ID" 2>/dev/null | sed 's/^/      /' | tee -a "$LOG_FILE" || true
}

b_validar_podman() {
    titulo "B5. Podman rootless"
    if ! cmd_existe podman; then warn "podman ausente."; return 0; fi
    if podman info --format '{{.Host.Security.Rootless}}' 2>/dev/null | grep -q true; then
        log "Podman rootless funcional."
    else
        warn "Podman rootless não respondeu. Faça logout/login (subuid/subgid) e rode: podman info"
    fi
}

# ==============================================================================
# RESUMO / CLI
# ==============================================================================
resumo() {
    titulo "Resumo operacional"
    if [[ "$FALHAS" -gt 0 ]]; then
        echo -e "  ${RED}${BOLD}${FALHAS} item(ns) com falha:${NC}"
        local i
        for i in "${ITENS_FALHOS[@]}"; do echo -e "    ${RED}✘${NC} $i"; done
        echo -e "  Detalhes: ${BOLD}$LOG_FILE${NC}\n"
    fi
    cat << 'EOF'
  FAÇA LOGOUT/LOGIN (ou reinicie): grupos libvirt/kvm/wireshark e subuid só valem em nova sessão.

  VALIDAÇÃO POR CAMADA
    Podman ........ podman run --rm docker.io/library/alpine echo ok
    Docker ........ sudo docker run --rm hello-world
    Distrobox ..... distrobox create -n kali -i docker.io/kalilinux/kali-rolling && distrobox enter kali
    KVM/libvirt ... ls /dev/kvm ; virsh -c qemu:///system net-list --all
    Wireshark ..... getcap "$(readlink -f "$(command -v dumpcap)")" ; id -nG | grep wireshark
    Flatpaks ...... flatpak list --user
    Hydra ......... flatpak override --user --show gg.hydralauncher.Hydra
    Snapshots ..... sudo snapper list

  ROLLBACK: 'sudo snapper rollback <nº do pre>' e reinicie.
EOF
    echo -e "\n  ${CYAN}Log completo: $LOG_FILE${NC}\n"
}

uso() {
    cat << EOF
Uso: $0 [opções]
  --parte=root|usuario|tudo   Executa só a parte root, só a de usuário ou ambas (padrão)
  --docker-group              Adiciona o usuário ao grupo docker (equivale a root!)
  --sem-snapshot              Não cria o par pre/post do snapper
  --sim                       Não pede confirmação
  -h, --help
EOF
}

parse_args() {
    local a
    for a in "$@"; do
        case "$a" in
            --parte=root|--parte=usuario|--parte=tudo) PARTE="${a#--parte=}" ;;
            --docker-group) ADD_DOCKER_GROUP=true ;;
            --sem-snapshot) USAR_SNAPSHOT=false ;;
            --sim) ASSUMIR_SIM=true ;;
            -h|--help) uso; exit 0 ;;
            *) echo "Opção desconhecida: $a" >&2; uso >&2; exit 1 ;;
        esac
    done
}

main() {
    parse_args "$@"

    titulo "01 — Host Workstation (openSUSE) v${SCRIPT_VERSION} | parte: ${PARTE}"
    verificar_sistema

    if ! $ASSUMIR_SIM; then
        local r=""
        read -rp "  Iniciar? [s/N] " r || true
        [[ "$r" =~ ^[Ss]$ ]] || { echo "  Cancelado."; exit 0; }
    fi

    if [[ "$PARTE" == "root" || "$PARTE" == "tudo" ]]; then
        iniciar_sudo_keepalive
        snapshot_pre
        a_pacotes
        a_servicos
        a_grupos
        a_wireshark
        # Snapshot 'post' só se a parte root terminou sem falhas bloqueantes.
        if [[ "$FALHAS" -eq 0 ]]; then snapshot_post; fi
    fi
    if [[ "$PARTE" == "usuario" || "$PARTE" == "tudo" ]]; then
        b_flatpak_base
        b_flatpak_apps
        b_hydra
        b_hydra_hardening
        b_validar_podman
    fi

    resumo
    # Código de saída explícito: um '[[ ]]' falso como última linha de função
    # dispararia o ERR trap indevidamente.
    exit $(( FALHAS > 0 ? 1 : 0 ))
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then main "$@"; fi
