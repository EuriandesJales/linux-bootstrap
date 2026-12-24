. "$RAIZ/devbox/lib/ambiente.sh" || exit 1

_familia() { OS_RELEASE_FILE="$RAIZ/tests/fixtures/os-release.$1" detect_family; }

test_detect_family() {
    assert_eq apk "$(_familia alpine)"
    assert_eq apt "$(_familia debian)"
    assert_eq apt "$(_familia ubuntu)"
    local saida status=0
    saida=$(_familia fedora 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "distribuição não suportada"
}

test_detect_family_accepts_quoted_derivative() {
    printf 'ID=pop\nID_LIKE="ubuntu debian"\n' > os
    assert_eq apt "$(OS_RELEASE_FILE=os detect_family)"
}

test_libc_from_ldd_output() {
    assert_eq musl "$(libc_from_ldd_output 'musl libc (x86_64)')"
    assert_eq glibc "$(libc_from_ldd_output 'ldd (Debian GLIBC 2.41-12) 2.41')"
}

test_detect_privilege() {
    mkdir vazio comsudo
    printf '#!/bin/sh\n' > comsudo/sudo
    chmod +x comsudo/sudo
    assert_eq root "$(DEVBOX_EUID=0 PATH=$PWD/vazio detect_privilege)"
    assert_eq sudo "$(DEVBOX_EUID=1000 PATH=$PWD/comsudo detect_privilege)"
    assert_eq none "$(DEVBOX_EUID=1000 PATH=$PWD/vazio detect_privilege)"
}

test_run_priv_aborts_without_privilege() {
    local saida status=0
    detect_privilege() { echo none; }
    saida=$(run_priv touch criado 2>&1) || status=$?
    assert_eq 77 "$status"
    assert_contains "$saida" "precisa de root ou sudo"
    assert_no_file criado
}

test_run_priv_uses_sudo() {
    detect_privilege() { echo sudo; }
    sudo() { echo "sudo: $*"; }
    assert_eq "sudo: id -u" "$(run_priv id -u)"
}

test_require_x86_64() {
    assert_status 0 require_x86_64 x86_64
    local saida status=0
    saida=$(require_x86_64 aarch64 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "somente x86_64"
}

test_version_ge() {
    assert_status 0 version_ge 0.13.0 0.12.0
    assert_status 1 version_ge 0.9.5 0.12.0
    assert_status 0 version_ge v26.15.1 24
    assert_status 1 version_ge v18.19.1 24
    assert_status 0 version_ge 2.41 2.34
    assert_status 0 version_ge 0.12.0-dev 0.12.0
    assert_status 1 version_ge 24 24.1
    assert_status 0 version_ge 1.08 1.8
}

test_tem_ignores_windows_path() {
    caminho_de() { echo "/mnt/c/Program Files/nodejs/node"; }
    assert_status 1 tem node
    caminho_de() { echo /usr/bin/node; }
    assert_status 0 tem node
    caminho_de() { return 1; }
    assert_status 1 tem node
}

test_tem_finds_real_commands() {
    assert_status 0 tem sh
    assert_status 1 tem comando-que-nao-existe
}

test_resolve_home_without_HOME() {
    assert_eq "$HOME" "$(resolve_home)"
    local esperado
    esperado=$(getent passwd "$(id -u)" | cut -d: -f6)
    assert_eq "$esperado" "$(unset HOME; resolve_home)"
    assert_eq "$esperado" "$(HOME='' resolve_home)"
}

test_muda_shell_uses_available_tool() {
    detect_privilege() { echo root; }
    tem() { [ "$1" = usermod ]; }
    usermod() { echo "usermod $*"; }
    chsh() { echo "chsh $*"; }
    assert_eq "usermod -s /bin/zsh ana" "$(muda_shell ana /bin/zsh)"
    tem() { [ "$1" = chsh ]; }
    assert_eq "chsh -s /bin/zsh ana" "$(muda_shell ana /bin/zsh)"
    tem() { return 1; }
    assert_status 1 muda_shell ana /bin/zsh
}
