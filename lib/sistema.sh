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
    if ! tem sudo || ! sudo -v; then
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
