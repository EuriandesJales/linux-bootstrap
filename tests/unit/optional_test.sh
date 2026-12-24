. "$RAIZ/devbox/bin/devbox" || exit 1
. "$RAIZ/devbox/modules/optional.sh" || exit 1

_agy_falso() {
    AGY_BAIXADO=0
    detect_libc() { echo "${LIBC:-glibc}"; }
    tem() { [ -e "$HOME/.local/bin/$1" ]; }
    baixa_instalador_agy() {
        echo 'mkdir -p "$HOME/.local/bin"; echo x > "$HOME/.local/bin/agy"' > "$1"
        echo baixou >> baixados
    }
    : > baixados
    OPT_WITH_NMAP=0 OPT_WITH_BYOBU=0 OPT_WITH_PWSH=0 OPT_WITH_AI=1 OPT_DRY_RUN=0
    OPT_KEEP='' MISSING_OPTIONAL='' PASSOS_FALHOS=''
}

test_agy_is_recorded_when_we_install_it() {
    _agy_falso
    module_optional_install > saida 2>&1
    assert_file "$HOME/.local/bin/agy"
    assert_eq "$HOME/.local/bin/agy" "$(manifest_list file)"
    assert_contains "$(cat saida)" "sem checksum"
}

test_agy_from_user_is_left_alone() {
    _agy_falso
    mkdir -p "$HOME/.local/bin"
    echo meu > "$HOME/.local/bin/agy"
    module_optional_install > /dev/null 2>&1
    assert_eq "" "$(cat baixados)"
    assert_eq "" "$(manifest_list file)"
}

test_agy_failure_is_a_warning() {
    _agy_falso
    baixa_instalador_agy() { return 1; }
    module_optional_install > saida 2>&1
    assert_eq agy "$MISSING_OPTIONAL"
    assert_eq "" "$PASSOS_FALHOS"
    assert_eq "" "$(manifest_list file)"
}

test_agy_needs_glibc() {
    _agy_falso
    LIBC=musl
    module_optional_install > saida 2>&1
    assert_contains "$(cat saida)" "agy exige glibc"
    assert_eq "" "$(cat baixados)"
}

test_items_of_optionals() {
    assert_eq pwsh "$(items_of dir "$HOME/.devbox/pwsh-modules")"
    assert_eq pwsh "$(items_of pkg libstdc++)"
    assert_eq agy "$(items_of file "$HOME/.local/bin/agy")"
}
