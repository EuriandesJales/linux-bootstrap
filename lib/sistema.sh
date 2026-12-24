# Distribuição, sudo, serviços e grupos do computador.
# shellcheck shell=bash

_os() { sed -n "s/^$1=//p" "${OS_RELEASE_FILE:-/etc/os-release}" 2>/dev/null | tr -d '"'; }

nome_da_distro() { _os PRETTY_NAME; }

# Imprime opensuse, ubuntu ou arch. Debian puro não entra: os pacotes são outros.
detecta_distro() {
    local id
    for id in $(_os ID) $(_os ID_LIKE); do
        case "$id" in
            opensuse* | suse) echo opensuse && return ;;
            ubuntu | pop) echo ubuntu && return ;;
            arch | cachyos) echo arch && return ;;
        esac
    done
    return 1
}

# Pede a senha uma vez e a mantém válida enquanto o script roda.
mantem_sudo() {
    if ! tem sudo || ! { sudo -n true 2>/dev/null || sudo -v; }; then
        erro "preciso do sudo para instalar pacotes."
        return 77
    fi
    (
        trap 'kill "$sono" 2>/dev/null; exit' TERM
        while sudo -n true; do
            sleep "${SUDO_INTERVALO:-50}" &
            sono=$!
            wait "$sono"
        done
    ) </dev/null >/dev/null 2>&1 &
    SUDO_PID=$!
    trap encerra_sudo EXIT
}
encerra_sudo() { kill "$SUDO_PID" 2>/dev/null; }

# --- Serviços ---
tem_systemd() { [ -d "${SYSTEMD_RUN:-/run/systemd/system}" ]; }
servico_existe() { systemctl cat "$1" >/dev/null 2>&1; }
servico_ligado() {
    tem_systemd && systemctl is-active --quiet "$1" && systemctl is-enabled --quiet "$1"
}
# servico_liga UNIDADE...
servico_liga() {
    if ! tem_systemd; then
        erro "o systemd não está em execução; não dá para ligar: $*"
        return 1
    fi
    roda sudo systemctl enable --now "$@"
}

# --- Grupos ---
usuario() { id -un; }
grupo_tem() {
    local membros
    membros=$(getent group "$1" | cut -d: -f4)
    case ",$membros," in *",${USER:-$(usuario)},"*) ;; *) return 1 ;; esac
}
grupo_entra() {
    ! grupo_tem "$1" || return 0
    getent group "$1" >/dev/null || roda sudo groupadd --system "$1" || return 1
    roda sudo usermod -aG "$1" "${USER:-$(usuario)}" || return 1
    anota "Saia da sessão e entre de novo para os grupos novos valerem."
}

# --- Kernel e NVIDIA ---
tem_nvidia() { tem nvidia-smi || [ -e "${NVIDIA_PROC:-/proc/driver/nvidia/version}" ]; }

# troca_kernel GENERICO...: instalar isto trocaria o kernel? Sem conseguir simular, assume que sim.
troca_kernel() {
    local plano padrao status=0
    local -a nomes
    mapfile -t nomes < <(_faltam "$@")
    [ ${#nomes[@]} -gt 0 ] || return 1
    plano=$(pkg_simula "${nomes[@]}") || status=$?
    [ $status -eq 0 ] || { [ $status -ge 100 ] && [ $status -le 103 ]; } || {
        printf '%s\n' "$plano" >>"$DEVBOX_LOG"
        return 0
    }
    case "$DISTRO" in
        opensuse) padrao='(^|[[:space:]])kernel-(default|longterm|stable)([[:space:]]|$)' ;;
        ubuntu) padrao='^Inst linux-image' ;;
        *) padrao='^linux(-lts|-zen|-hardened|-cachyos[a-z-]*)?$' ;;
    esac
    [ "$DISTRO" != arch ] || plano=$(grep -v -- '-headers$' <<<"$plano")
    grep -qE "$padrao" <<<"$plano"
}
