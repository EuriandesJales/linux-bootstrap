. "$RAIZ/tests/lib/falsos.sh"
secoes_falsas
_snapper() {
    falso_script snapper <<'F'
case "$*" in
    list-configs) printf 'Config │ Subvolume\n───────┼──────────\nroot   │ /\n' ;;
    *'--type pre'*) [ -z "${QUEBRA_SNAPSHOT:-}" ] || exit 1; echo 41 ;;
esac
F
}

test_snapper_pair_around_install() {
    _snapper
    local saida
    saida=$(menu --secoes=base --yes) || _falha "$saida"
    assert_contains "$(chamadas)" 'snapper -c root create --type pre'
    assert_contains "$(chamadas)" '--type post --pre-number 41'
    assert_contains "$saida" 41
}
test_no_snapshot_when_everything_is_ready() {
    _snapper
    menu --secoes=base --yes >/dev/null
    : >"$CHAMADAS"
    menu --secoes=base --yes >/dev/null
    assert_not_contains "$(chamadas)" 'snapper -c root create'
}
test_failed_snapshot_installs_nothing() {
    _snapper
    export QUEBRA_SNAPSHOT=1
    assert_status 1 menu --secoes=base --yes
    assert_eq "" "$(feitos)"
    assert_contains "$(menu --secoes=base --yes)" --sem-snapshot
    menu --secoes=base --yes --sem-snapshot >/dev/null || _falha "com a opção deveria instalar"
}
test_dry_run_makes_no_snapshot() {
    _snapper
    menu --secoes=base --dry-run >/dev/null
    assert_eq "" "$(chamadas)"
}
test_without_tool_warns_and_installs() {
    local saida
    saida=$(menu --secoes=base --yes) || _falha "status $?"
    assert_contains "$saida" 'sem snapshot'
    assert_eq "feito.a_base feito.b_base " "$(feitos)"
}
test_timeshift_only_when_configured() {
    falso timeshift
    export TIMESHIFT_CONF="$HOME/timeshift.json"
    menu --secoes=base --yes >/dev/null
    assert_not_contains "$(chamadas)" 'timeshift --create'
    rm "$HOME"/feito.*
    echo '{ "backup_device_uuid" : "abc-123", "do_first_run" : "false" }' >"$TIMESHIFT_CONF"
    menu --secoes=base --yes >/dev/null
    assert_contains "$(chamadas)" 'timeshift --create --scripted'
}

# O snapper do openSUSE cria dois snapshots a cada pacote instalado. No systemd-boot, cada um põe um initrd de
# 30 MB ou mais na partição de boot, que enche. Com o snapshot desta execução já criado, eles sobram.
test_zypper_adds_no_snapshot_per_package() {
    . "$RAIZ/bootstrap.sh"
    . "$RAIZ/distros/opensuse.sh"
    OPT_DRY_RUN=0
    falso_script zypper <<'F'
echo "${DISABLE_SNAPPER_ZYPP_PLUGIN:-ligado}" >>"$HOME/plugin"
F
    SNAPSHOT_PRE=41
    pkg_instala tmux || _falha "status $?"
    assert_eq 1 "$(cat "$HOME/plugin")"
    # Sem ele, como em --sem-snapshot, vale o que o sistema já faz.
    rm "$HOME/plugin"
    SNAPSHOT_PRE=''
    pkg_instala tmux || _falha "status $?"
    assert_eq ligado "$(cat "$HOME/plugin")"
}

# O rollback troca só o sistema: Flatpaks, uv e máquinas virtuais ficam em /home e /var.
test_rollback_message_says_what_it_does_not_reach() {
    _snapper
    printf 'ID=opensuse-tumbleweed\nID_LIKE="opensuse suse"\n' >"$HOME/os"
    local saida
    saida=$(menu --secoes=base --yes)
    assert_contains "$saida" 'sudo snapper rollback 41'
    assert_not_contains "$saida" 'desfazer tudo'
    assert_contains "$saida" 'Flatpaks'
    assert_contains "$saida" README
}
test_timeshift_message_says_what_it_does_not_reach() {
    falso snapper 1
    falso timeshift
    export TIMESHIFT_CONF="$HOME/timeshift.json"
    echo '{ "backup_device_uuid" : "abc-123" }' >"$TIMESHIFT_CONF"
    local saida
    saida=$(menu --secoes=base --yes)
    assert_contains "$saida" 'sudo timeshift --restore'
    assert_not_contains "$saida" 'desfazer tudo'
    assert_contains "$saida" 'Flatpaks'
}
