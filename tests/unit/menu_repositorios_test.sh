# Repositórios de fora da distro: só entram com a chave esperada e saem se não responderem.
. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0
_distro() { DISTRO=$1; . "$RAIZ/distros/$1.sh"; pkg_tem() { :; }; }
_distro ubuntu

# tests/fixtures/chaves.asc tem duas chaves públicas: a certa e outra.
CERTA=63ADB03E0076C473B1FB4DBE53F6A2B5B4EFAC4D
OUTRA=C3FD52E58351A00F620D7B4204BB48602491084F
falso_script curl <<'F'
[ -z "${SEM_REDE:-}" ] || exit 6
while [ $# -gt 0 ]; do [ "$1" != -o ] || cp "$RAIZ/tests/fixtures/chaves.asc" "$2"; shift; done
F
_impressoes() { gpg --show-keys --with-colons "$1" 2>/dev/null | awk -F: '/^fpr/ { print $10 }'; }

test_only_the_expected_key_is_kept() {
    baixa_chave https://x/chaves.asc $CERTA "$HOME/chave" || _falha "status $?"
    assert_eq $CERTA "$(_impressoes "$HOME/chave")"
}
test_unexpected_key_is_refused() {
    assert_status 1 baixa_chave https://x/chaves.asc 0000000000000000000000000000000000000000 "$HOME/chave"
    assert_contains "$(baixa_chave https://x/chaves.asc 0000000000000000000000000000000000000000 "$HOME/chave" 2>&1)" 'não é a esperada'
    assert_no_file "$HOME/chave"
}
test_key_download_failure_is_reported() {
    export SEM_REDE=1
    assert_status 1 baixa_chave https://x/chaves.asc $CERTA "$HOME/chave"
    assert_no_file "$HOME/chave"
}

# zypper falso: $HOME/repos lista "alias url"; QUEBRA faz a atualização do repositório falhar.
_zypper_falso() {
    _distro opensuse
    touch "$HOME/repos"
    falso_script rpm <<'F'
[ "$1" != --import ] || cp "$2" "$HOME/importada"
F
    falso_script zypper <<'F'
case "$*" in
    *' lr '* | *' lr') cat "$HOME/repos" ;;
    *addrepo*) echo "${@: -1} ${@: -2:1}" >>"$HOME/repos" ;;
    *removerepo*) : >"$HOME/repos" ;;
    *refresh*) [ -z "${QUEBRA:-}" ] ;;
esac
F
}
test_zypper_repo_is_added_with_its_key() {
    _zypper_falso
    pkg_repo loja https://loja.example/rpm https://loja.example/chaves.asc $CERTA 90 || _falha "status $?" "$(chamadas)"
    assert_eq "loja https://loja.example/rpm" "$(cat "$HOME/repos")"
    assert_eq $CERTA "$(_impressoes "$HOME/importada")"
    assert_contains "$(chamadas)" '--priority 90'
    assert_not_contains "$(chamadas)" 'auto-import'
}
test_zypper_existing_repo_is_untouched() {
    _zypper_falso
    echo 'outro-nome https://loja.example/rpm' >"$HOME/repos"
    pkg_repo loja https://loja.example/rpm https://loja.example/chaves.asc $CERTA || _falha "status $?"
    assert_not_contains "$(chamadas)" addrepo
    assert_not_contains "$(chamadas)" --import
}
test_zypper_broken_repo_is_removed() {
    _zypper_falso
    export QUEBRA=1
    assert_status 1 pkg_repo loja https://loja.example/rpm https://loja.example/chaves.asc $CERTA
    assert_eq "" "$(cat "$HOME/repos")"
}
test_zypper_repo_with_wrong_key_is_not_added() {
    _zypper_falso
    assert_status 1 pkg_repo loja https://loja.example/rpm https://loja.example/chaves.asc 0000000000000000000000000000000000000000
    assert_not_contains "$(chamadas)" addrepo
    assert_not_contains "$(chamadas)" --import
}

_apt_falso() {
    _distro ubuntu
    APT_FONTES="$HOME/fontes" APT_CHAVES="$HOME/chaveiros"
    mkdir -p "$APT_FONTES" "$APT_CHAVES"
    falso apt-get "${1:-0}"
}
test_apt_repo_is_added_with_its_key() {
    _apt_falso
    pkg_repo loja https://loja.example/deb https://loja.example/chaves.asc $CERTA || _falha "status $?" "$(chamadas)"
    assert_eq $CERTA "$(_impressoes "$APT_CHAVES/chaves.gpg")"
    assert_contains "$(cat "$APT_FONTES/loja.sources")" 'URIs: https://loja.example/deb'
    assert_contains "$(cat "$APT_FONTES/loja.sources")" "Signed-By: $APT_CHAVES/chaves.gpg"
    # O apt roda com outro usuário: os dois arquivos precisam ser legíveis por todos.
    assert_eq "644 644" "$(stat -c %a "$APT_CHAVES/chaves.gpg" "$APT_FONTES/loja.sources" | tr '\n' ' ' | sed 's/ $//')"
}
test_apt_existing_repo_is_untouched() {
    _apt_falso
    echo 'deb [arch=amd64] https://loja.example/deb stable main' >"$APT_FONTES/antigo.list"
    pkg_repo loja https://loja.example/deb https://loja.example/chaves.asc $CERTA || _falha "status $?"
    assert_no_file "$APT_FONTES/loja.sources"
}
test_apt_broken_repo_is_removed() {
    _apt_falso 100
    assert_status 1 pkg_repo loja https://loja.example/deb https://loja.example/chaves.asc $CERTA
    assert_no_file "$APT_FONTES/loja.sources"
}

test_pinned_keys_are_full_fingerprints() {
    local nome n=0
    for nome in ${!CHAVE_*}; do
        n=$((n + 1))
        [[ ${!nome} =~ ^[0-9A-F]{40}$ ]] || _falha "$nome inválida: ${!nome}"
    done
    assert_eq 1 "$n"
}
