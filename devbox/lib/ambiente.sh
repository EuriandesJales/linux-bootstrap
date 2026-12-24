# Detecção da máquina: distro, libc, privilégio, versões e comandos.
# shellcheck shell=bash

# Imprime "apk" ou "apt".
detect_family() {
    local arquivo=${OS_RELEASE_FILE:-/etc/os-release} ids
    ids=$(sed -n 's/^ID\(_LIKE\)\{0,1\}=//p' "$arquivo" 2>/dev/null | tr -d '"' | tr '\n' ' ')
    case " $ids " in
        *' alpine '*) echo apk ;;
        *' debian '* | *' ubuntu '*) echo apt ;;
        *)
            echo "distribuição não suportada: ${ids:-desconhecida}. Use Alpine, Debian ou Ubuntu." >&2
            return 1
            ;;
    esac
}

libc_from_ldd_output() {
    case "$1" in
        *musl*) echo musl ;;
        *) echo glibc ;;
    esac
}

detect_libc() {
    libc_from_ldd_output "$(ldd --version 2>&1)"
}

# Imprime "root", "sudo" ou "none".
detect_privilege() {
    if [ "${DEVBOX_EUID:-$(id -u)}" -eq 0 ]; then
        echo root
    elif command -v sudo >/dev/null 2>&1; then
        echo sudo
    else
        echo none
    fi
}

# Executa como root, direto ou com sudo.
run_priv() {
    case "$(detect_privilege)" in
        root) "$@" ;;
        sudo) sudo "$@" ;;
        *)
            echo "precisa de root ou sudo para: $*" >&2
            return 77
            ;;
    esac
}

require_x86_64() {
    local arq=${1:-$(uname -m)}
    if [ "$arq" != x86_64 ]; then
        echo "o devbox funciona em somente x86_64; esta máquina é $arq." >&2
        return 1
    fi
}

# version_ge ATUAL MINIMA: compara campo a campo. Evita `sort -V`, que o busybox pode não ter.
version_ge() {
    local -a a b
    local i x y
    x=${1#v} y=${2#v}
    IFS=. read -ra a <<<"${x%%[!0-9.]*}"
    IFS=. read -ra b <<<"${y%%[!0-9.]*}"
    for ((i = 0; i < ${#a[@]} || i < ${#b[@]}; i++)); do
        x=$((10#${a[i]:-0})) y=$((10#${b[i]:-0}))
        ((x == y)) || {
            ((x > y))
            return
        }
    done
}

caminho_de() { command -v "$1" 2>/dev/null; }

# Verdadeiro se o comando existe no Linux. No WSL, o PATH inclui programas do Windows (/mnt/c/...).
tem() {
    local caminho
    caminho=$(caminho_de "$1") || return 1
    case "$caminho" in
        /mnt/*) return 1 ;;
    esac
}

# Pasta pessoal, mesmo com HOME vazio (comum em containers e cron).
resolve_home() {
    if [ -n "${HOME:-}" ]; then
        echo "$HOME"
    else
        getent passwd "$(id -u)" | cut -d: -f6
    fi
}

shell_de_login() { getent passwd "$(id -u)" | cut -d: -f7; }

# muda_shell USUARIO SHELL
muda_shell() {
    if tem usermod; then
        run_priv usermod -s "$2" "$1"
    elif tem chsh; then
        run_priv chsh -s "$2" "$1"
    else
        return 1
    fi
}
