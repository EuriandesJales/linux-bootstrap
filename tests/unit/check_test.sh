. "$RAIZ/devbox/bin/devbox" || exit 1
F="$RAIZ/tests/fixtures"

test_check_tool_for() {
    assert_eq shellcheck "$(check_tool_for "$F/good.sh")"
    assert_eq ruff "$(check_tool_for "$F/bad.py")"
    assert_eq ansible-lint "$(check_tool_for "$F/play.yml")"
    assert_eq terraform "$(check_tool_for "$F/main.tf")"
    assert_eq psscriptanalyzer "$(check_tool_for "$F/bad.ps1")"
    printf '#!/bin/bash\n' > script
    assert_eq shellcheck "$(check_tool_for script)"
    printf '#!/usr/bin/env -S bash -e\n' > script
    assert_eq shellcheck "$(check_tool_for script)"
    printf '#!/usr/bin/env fish\n' > script
    assert_status 2 check_tool_for script
    assert_status 2 check_tool_for "$F/notes.txt"
    echo 'a: 1' > dados.yaml
    assert_status 2 check_tool_for dados.yaml
}

test_missing_tool_status_3() {
    tem() { return 1; }
    local status=0
    main check "$F/bad.ps1" > saida 2>&1 || status=$?
    assert_eq 3 "$status"
    assert_contains "$(cat saida)" "--with-pwsh"
}

test_unsupported_status_2() {
    local status=0
    main check "$F/notes.txt" > saida 2>&1 || status=$?
    assert_eq 2 "$status"
    assert_contains "$(cat saida)" "notes.txt"
}

test_missing_file_status_66() {
    local status=0
    main check nao-existe.sh > /dev/null 2>&1 || status=$?
    assert_eq 66 "$status"
    status=0
    main check . > /dev/null 2>&1 || status=$?
    assert_eq 66 "$status"
}

# Os verificadores usam códigos variados; o devbox devolve sempre 0 ou 1.
test_status_is_normalized_and_path_is_absolute() {
    tem() { return 0; }
    ruff() { echo "$*" > chamada; return 2; }
    echo x > -f.py
    local status=0
    main check -f.py > /dev/null 2>&1 || status=$?
    assert_eq 1 "$status"
    assert_eq "check $PWD/-f.py" "$(cat chamada)"
    assert_no_file "$HOME/.local"
}
