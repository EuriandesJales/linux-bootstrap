# Mensagens na tela e no arquivo de log. Um arquivo por execução.
# shellcheck shell=bash

DEVBOX_LOG=${DEVBOX_LOG:-/dev/null}

# Cria o arquivo de log. Em --dry-run nada é gravado.
log_init() {
    DEVBOX_LOG=/dev/null
    [ "${OPT_DRY_RUN:-0}" -eq 0 ] || return 0
    local pasta base n=1
    pasta="${XDG_STATE_HOME:-$HOME/.local/state}/${LOG_PASTA:-devbox}"
    mkdir -p "$pasta" || return 1
    base="$pasta/$(date +%Y%m%d-%H%M%S)"
    DEVBOX_LOG="$base.log"
    while [ -e "$DEVBOX_LOG" ]; do
        n=$((n + 1))
        DEVBOX_LOG="$base-$n.log"
    done
    : >"$DEVBOX_LOG"
}

# _mensagem COR SIMBOLO TEXTO: cor só quando a saída é um terminal.
_mensagem() {
    printf '%s %s\n' "$2" "$3" >>"$DEVBOX_LOG"
    if [ -t 1 ]; then
        printf '\033[%sm%s\033[0m %s\n' "$1" "$2" "$3"
    else
        printf '%s %s\n' "$2" "$3"
    fi
}

info() { _mensagem '0;36' '[i]' "$1"; }
ok() { _mensagem '0;32' '[✔]' "$1"; }
warn() { _mensagem '1;33' '[!]' "$1" >&2; }
erro() { _mensagem '0;31' '[✘]' "$1" >&2; }
titulo() { _mensagem '1;34' '==' "$1"; }

# Executa um comando sem stdin e com a saída só no log. Devolve o status dele.
roda() {
    printf '$ %s\n' "$*" >>"$DEVBOX_LOG"
    "$@" </dev/null >>"$DEVBOX_LOG" 2>&1
}
