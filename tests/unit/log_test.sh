. "$RAIZ/devbox/lib/log.sh" || exit 1

test_roda_logs_output_and_status() {
    local saida status=0
    OPT_DRY_RUN=0 log_init
    assert_contains "$DEVBOX_LOG" "$HOME/.local/state/devbox/"
    saida=$(roda sh -c 'echo oi; echo ai >&2; exit 3' 2>&1) || status=$?
    assert_eq 3 "$status"
    assert_eq "" "$saida"
    assert_contains "$(cat "$DEVBOX_LOG")" "oi"
    assert_contains "$(cat "$DEVBOX_LOG")" "ai"
}

test_roda_closes_stdin() {
    OPT_DRY_RUN=0 log_init
    echo segredo-do-stdin | roda sh -c "cat; echo fim"
    assert_contains "$(cat "$DEVBOX_LOG")" "fim"
    assert_not_contains "$(cat "$DEVBOX_LOG")" "segredo-do-stdin"
}

test_messages_go_to_screen_and_log() {
    OPT_DRY_RUN=0 log_init
    assert_contains "$(info 'tudo certo' 2>/dev/null)" "tudo certo"
    assert_contains "$(erro 'deu ruim' 2>&1 >/dev/null)" "deu ruim"
    assert_contains "$(cat "$DEVBOX_LOG")" "tudo certo"
    assert_contains "$(cat "$DEVBOX_LOG")" "deu ruim"
}

test_dry_run_creates_no_log() {
    OPT_DRY_RUN=1 log_init
    info oi >/dev/null
    roda true
    assert_no_file "$HOME/.local/state"
}

test_two_runs_have_separate_logs() {
    OPT_DRY_RUN=0 log_init
    local primeiro=$DEVBOX_LOG
    OPT_DRY_RUN=0 log_init
    [ "$primeiro" != "$DEVBOX_LOG" ] || _falha "o segundo log sobrescreveria o primeiro"
}
