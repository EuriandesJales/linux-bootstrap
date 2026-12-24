#!/bin/sh
# devbox — instala a IDE de terminal em Alpine, Debian e Ubuntu (container, VM ou WSL).
#
#   sh devbox.sh --yes          instala
#   sh devbox.sh --uninstall    remove o que foi instalado
#   sh devbox.sh --help         mostra as opções
#
# Este arquivo é sh POSIX porque o Alpine não tem bash. Ele só garante bash, curl, git e
# ca-certificates, obtém o repositório e chama devbox/bin/devbox.

DEVBOX_REPO_URL=${DEVBOX_REPO_URL:-https://github.com/EuriandesJales/linux-bootstrap}
DEVBOX_REF=${DEVBOX_REF:-main}

aviso() { printf '%s\n' "$*" >&2; }

como_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@" </dev/null
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@" </dev/null
    else
        aviso "precisa de root ou sudo para instalar: $faltam"
        exit 77
    fi
}

# Define $faltam com os pacotes que o devbox precisa para começar.
confere_requisitos() {
    faltam=''
    for comando in bash curl git; do
        command -v "$comando" >/dev/null 2>&1 || faltam="$faltam $comando"
    done
    [ -s /etc/ssl/certs/ca-certificates.crt ] && [ -z "$faltam" ] || faltam="$faltam ca-certificates"
    faltam=${faltam# }
}

instala_requisitos() {
    aviso "Instalando: $faltam"
    # shellcheck disable=SC2086  # lista de pacotes separada por espaços
    if command -v apk >/dev/null 2>&1; then
        como_root apk add -q --update-cache $faltam
    elif command -v apt-get >/dev/null 2>&1; then
        como_root apt-get -qq update &&
            como_root env DEBIAN_FRONTEND=noninteractive apt-get -qq -y -o DPkg::Lock::Timeout=120 \
                install --no-install-recommends $faltam >/dev/null
    else
        aviso "distribuição não suportada. Use Alpine, Debian ou Ubuntu."
        return 1
    fi
}

# Deixa uma cópia do repositório em $1. Se já existe, atualiza.
obtem_repositorio() {
    if [ -d "$1/.git" ]; then
        if ! { git -C "$1" fetch -q --depth 1 "$DEVBOX_REPO_URL" "$DEVBOX_REF" &&
            git -C "$1" reset -q --hard FETCH_HEAD; } </dev/null; then
            aviso "não consegui atualizar o devbox; uso a cópia que já está em $1"
        fi
        return 0
    fi
    rm -rf "$1.novo"
    mkdir -p "$(dirname "$1")"
    if git clone -q --depth 1 --branch "$DEVBOX_REF" "$DEVBOX_REPO_URL" "$1.novo" </dev/null; then
        mv "$1.novo" "$1"
    else
        rm -rf "$1.novo"
        aviso "não consegui baixar $DEVBOX_REPO_URL"
        return 1
    fi
}

main() {
    acao=instalar
    simular=0
    sim=0
    for opcao in "$@"; do
        case "$opcao" in
            --uninstall) acao=desinstalar ;;
            --help | -h) acao=ajuda ;;
            --dry-run) simular=1 ;;
            --yes | --no-confirm) sim=1 ;;
        esac
    done

    if [ -z "${HOME:-}" ]; then
        HOME=$(getent passwd "$(id -u)" | cut -d: -f6)
        export HOME
    fi
    casa=${DEVBOX_HOME:-$HOME/.devbox}

    # Rodando de dentro do repositório, usa os arquivos ao lado deste script.
    if [ -z "${DEVBOX_SRC:-}" ] && [ "$(basename "$0")" = devbox.sh ]; then
        aqui=$(cd "$(dirname "$0")" && pwd)
        [ ! -f "$aqui/devbox/bin/devbox" ] || DEVBOX_SRC=$aqui
    fi
    confere_requisitos

    if [ "$acao" = desinstalar ] && [ ! -f "$casa/manifest" ]; then
        aviso "manifesto não encontrado em $casa: o devbox não está instalado. Nada foi removido."
        exit 1
    fi

    if [ "$acao" = ajuda ] && { ! command -v bash >/dev/null 2>&1 || [ -z "${DEVBOX_SRC:-}" ]; }; then
        sed -n '2,/^$/s/^# \{0,1\}//p' "$0" 2>/dev/null
        echo "Todas as opções: $DEVBOX_REPO_URL"
        exit 0
    fi

    if [ $simular -eq 1 ]; then
        [ -z "$faltam" ] || echo "[simulação] instalar pacotes: $faltam"
        [ -n "${DEVBOX_SRC:-}" ] || [ ! -d "$casa/src" ] || DEVBOX_SRC=$casa/src
        if [ -z "${DEVBOX_SRC:-}" ]; then
            echo "[simulação] baixar $DEVBOX_REPO_URL para $casa/src"
        fi
        if [ -z "${DEVBOX_SRC:-}" ] || ! command -v bash >/dev/null 2>&1; then
            echo "[simulação] instalar os módulos do devbox"
            exit 0
        fi
    elif [ "$acao" != ajuda ]; then
        if [ -n "$faltam" ]; then instala_requisitos || exit 1; fi
        if [ -z "${DEVBOX_SRC:-}" ]; then
            DEVBOX_SRC=$casa/src
            [ "$acao" = desinstalar ] && [ -d "$DEVBOX_SRC" ] || obtem_repositorio "$DEVBOX_SRC" || exit 1
        fi
    fi
    export DEVBOX_SRC

    # Com `curl | sh`, o stdin é este script: a confirmação precisa vir do terminal.
    if [ "$acao" = desinstalar ] && [ $sim -eq 0 ] && (: </dev/tty) 2>/dev/null; then
        exec bash "$DEVBOX_SRC/devbox/bin/devbox" "$@" </dev/tty
    fi
    exec bash "$DEVBOX_SRC/devbox/bin/devbox" "$@" </dev/null
}

# Última linha: um download cortado não executa nada.
main "$@"
