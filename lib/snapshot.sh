# Snapshot do sistema antes de instalar, com o snapper ou o Timeshift, se já estiverem configurados.
# shellcheck shell=bash

SNAPSHOT_PRE=''
# O snapshot cobre os pacotes e o /etc. O resto fica na pasta pessoal e em /var.
FORA_DO_SNAPSHOT='Flatpaks, uv e máquinas virtuais não voltam junto: veja "Desfazer" no README.'

_snapper_pronto() { tem snapper && sudo snapper list-configs 2>/dev/null | grep -qE '^root[[:space:]]'; }
_timeshift_pronto() {
    tem timeshift && sudo grep -qE '"backup_device_uuid" *: *"[^"]+"' "${TIMESHIFT_CONF:-/etc/timeshift/timeshift.json}" 2>/dev/null
}

# Status 1: há onde criar o snapshot, mas ele falhou. Nesse caso, nada deve ser instalado.
snapshot_antes() {
    if _snapper_pronto; then
        SNAPSHOT_PRE=$(sudo snapper -c root create --type pre --print-number --cleanup-algorithm number \
            --description 'linux-bootstrap' 2>>"$DEVBOX_LOG" </dev/null)
        [[ $SNAPSHOT_PRE =~ ^[0-9]+$ ]] || {
            SNAPSHOT_PRE=''
            _snapshot_falhou
            return 1
        }
        ok "snapshot $SNAPSHOT_PRE criado com o snapper"
        if [ "$DISTRO" = opensuse ]; then
            anota "Para voltar o sistema ao que era antes: sudo snapper rollback $SNAPSHOT_PRE, e reinicie. $FORA_DO_SNAPSHOT"
        else
            anota "Snapshot de antes da instalação: $SNAPSHOT_PRE (veja com: sudo snapper -c root list). $FORA_DO_SNAPSHOT"
        fi
    elif _timeshift_pronto; then
        info "criando um snapshot com o Timeshift; o primeiro pode demorar..."
        roda sudo timeshift --create --scripted --comments 'linux-bootstrap' || {
            _snapshot_falhou
            return 1
        }
        ok "snapshot criado com o Timeshift"
        anota "Para voltar o sistema ao que era antes: sudo timeshift --restore. $FORA_DO_SNAPSHOT"
    else
        warn "sem snapshot: nem o snapper nem o Timeshift estão configurados neste computador."
    fi
}

_snapshot_falhou() {
    erro "não consegui criar o snapshot, e nada foi instalado. Para instalar sem ele: --sem-snapshot"
}

# Fecha o par do snapper, para comparar o antes e o depois.
snapshot_depois() {
    [ -n "$SNAPSHOT_PRE" ] || return 0
    roda sudo snapper -c root create --type post --pre-number "$SNAPSHOT_PRE" --cleanup-algorithm number \
        --description 'linux-bootstrap' || warn "não consegui criar o snapshot final."
}
