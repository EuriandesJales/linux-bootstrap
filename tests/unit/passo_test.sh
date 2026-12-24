. "$RAIZ/devbox/lib/log.sh" || exit 1
. "$RAIZ/devbox/lib/passo.sh" || exit 1

_feito() { [ -e feito ]; }
_faz() { touch feito; }
_quebra() { return 1; }
_nada() { :; }

test_passo_skips_when_ok() {
    touch feito
    _faz() { echo executou >> chamadas; }
    passo item "instalar item" _feito _faz >/dev/null
    assert_no_file chamadas
    assert_eq 1 "$PASSOS_OK"
    assert_eq "" "$PASSOS_FALHOS"
}

test_passo_runs_when_missing() {
    passo item "instalar item" _feito _faz >/dev/null
    assert_file feito
    assert_eq 1 "$PASSOS_OK"
}

test_passo_continues_after_failure() {
    passo ruim "instalar ruim" _feito _quebra >/dev/null 2>&1
    assert_eq 0 $?
    passo bom "instalar bom" _feito _faz >/dev/null
    assert_file feito
    assert_eq ruim "$PASSOS_FALHOS"
    assert_eq 1 "$PASSOS_OK"
}

test_passo_fails_if_check_still_fails() {
    passo mentiroso "instalar" _feito _nada >/dev/null 2>&1
    assert_eq mentiroso "$PASSOS_FALHOS"
}

test_passo_dry_run_changes_nothing() {
    local saida
    OPT_DRY_RUN=1
    saida=$(passo item "instalar item" _feito _faz)
    assert_no_file feito
    assert_contains "$saida" "[simulação] instalar item"
}
