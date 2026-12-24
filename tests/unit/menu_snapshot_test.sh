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
