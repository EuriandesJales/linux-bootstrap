# Estrutura do repositório e o próprio runner de testes.

test_legacy_scripts_parse() {
    local n=0 f
    while IFS= read -r f; do
        bash -n "$f" || _falha "sintaxe inválida: $f"
        n=$((n + 1))
    done < <(find "$RAIZ/legado" "$RAIZ/extras" -name '*.sh')
    [ "$n" -ge 7 ] || _falha "esperava ao menos 7 scripts, achei $n"
}

test_root_is_clean() {
    local f
    for f in "$RAIZ"/*.sh; do
        case "${f##*/}" in
            devbox.sh | bootstrap.sh | '*.sh') ;;
            *) _falha "script fora do lugar: ${f##*/}" ;;
        esac
    done
    assert_no_file "$RAIZ/WIP"
    assert_no_file "$RAIZ/dotfiles"
}

test_runner_reports_failure() {
    printf 'test_quebra() { assert_eq 1 2; }\n' > ruim_test.sh
    local saida status=0
    saida=$(bash "$RAIZ/tests/run-unit.sh" "$PWD/ruim_test.sh") || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "FAIL test_quebra"
}
