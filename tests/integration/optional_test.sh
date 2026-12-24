. /src/tests/lib/integra.sh
export DEVBOX_MODULES='base optional'
PATH="$HOME/.devbox/bin:$HOME/.local/bin:$PATH"

test_defaults_install_no_optionals() {
    sh /src/devbox.sh --yes || _falha "status $?"
    for c in nmap arp-scan pwsh agy byobu; do
        ! command -v $c || _falha "$c foi instalado sem ser pedido"
    done
}

test_install_with_optionals() {
    pacotes >/tmp/antes
    saida=$(sh /src/devbox.sh --yes --with-nmap --with-byobu --with-pwsh 2>&1) || _falha "status $?" "$saida"
    assert_not_contains "$saida" "opcionais que não entraram"
}

test_nmap_and_byobu_run() {
    nmap --version || _falha "nmap não roda"
    command -v arp-scan || _falha "faltou arp-scan"
    byobu --version || _falha "byobu não roda"
}

test_pwsh_runs() {
    assert_eq 7 "$(pwsh -NoProfile -Command '$PSVersionTable.PSVersion.Major')"
}

test_script_analyzer_works() {
    echo 'gci' >/tmp/a.ps1
    assert_contains "$(pwsh -NoProfile -Command 'Invoke-ScriptAnalyzer /tmp/a.ps1 | Format-List')" PSAvoidUsingCmdletAliases
}

test_second_run_does_nothing() {
    rm -rf "$HOME/.local/state/devbox"
    sh /src/devbox.sh --yes --with-nmap --with-byobu --with-pwsh || _falha "status $?"
    assert_not_contains "$(cat "$HOME"/.local/state/devbox/*.log)" '$ '
}

test_with_ai() {
    status=0
    saida=$(sh /src/devbox.sh --yes --with-ai 2>&1) || status=$?
    assert_eq 0 "$status"
    if e_alpine; then
        assert_contains "$saida" "agy exige glibc"
        assert_not_contains "$(cat "$HOME"/.local/state/devbox/*.log)" "antigravity.google"
    elif curl -fsSo /dev/null https://antigravity.google/cli/install.sh; then
        agy --version || _falha "agy não roda"
    else
        echo "SKIP: sem acesso a antigravity.google, agy não foi testado"
        assert_contains "$saida" "opcionais que não entraram: agy"
    fi
}

test_uninstall_removes_optionals() {
    sh /src/devbox.sh --uninstall --yes || _falha "status $?"
    for c in nmap arp-scan pwsh agy byobu; do
        ! command -v $c || _falha "sobrou $c"
    done
    assert_no_file "$HOME/.devbox"
}

executa test_defaults_install_no_optionals test_install_with_optionals test_nmap_and_byobu_run test_pwsh_runs \
    test_script_analyzer_works test_second_run_does_nothing test_with_ai test_uninstall_removes_optionals
