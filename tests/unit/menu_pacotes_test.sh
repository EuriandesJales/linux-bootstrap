. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
export ESPERA_TRAVA=0

_distro() {
    DISTRO=$1
    . "$RAIZ/distros/$1.sh"
    OPT_DRY_RUN=0
}
# Gerenciador falso: $HOME/tem lista os instalados; $HOME/existe, os disponíveis.
_opensuse() {
    _distro opensuse
    : >"$HOME/tem"
    falso_script rpm <<'F'
grep -qx -- "${@: -1}" "$HOME/tem"
F
    falso_script zypper <<'F'
case "$*" in
    *' search '*) grep -qx -- "${@: -1}" "$HOME/existe" ;;
    *' install '*) for p in "$@"; do case $p in -*|install) ;; *) grep -qx -- "$p" "$HOME/existe" && echo "$p" >>"$HOME/tem" || r=104 ;; esac; done; exit ${r:-0} ;;
esac
F
}

test_detect() {
    local par
    export OS_RELEASE_FILE="$HOME/os"
    for par in 'opensuse-tumbleweed:opensuse suse:opensuse' 'opensuse-leap:suse opensuse:opensuse' 'ubuntu:debian:ubuntu' \
        'pop:ubuntu debian:ubuntu' 'linuxmint:ubuntu debian:ubuntu' 'arch::arch' 'cachyos:arch:arch'; do
        printf 'ID="%s"\nID_LIKE="%s"\n' "$(cut -d: -f1 <<<"$par")" "$(cut -d: -f2 <<<"$par")" >"$HOME/os"
        assert_eq "${par##*:}" "$(detecta_distro)"
    done
    echo 'ID=debian' >"$HOME/os"
    assert_status 1 detecta_distro
}

test_names() {
    _distro opensuse && assert_contains " $(pkg_nome qemu) " ' qemu ' && assert_eq newt "$(pkg_nome whiptail)"
    _distro ubuntu && assert_contains "$(pkg_nome qemu)" qemu-system-x86 && assert_eq whiptail "$(pkg_nome whiptail)"
    _distro arch && assert_eq qemu-desktop "$(pkg_nome qemu)" && assert_eq libnewt "$(pkg_nome whiptail)"
}

test_every_distro_knows_the_same_names() {
    local d g
    for d in opensuse ubuntu arch; do
        _distro $d
        for g in $PACOTES_GENERICOS; do pkg_nome "$g" >/dev/null || _falha "$d não conhece $g"; done
    done
}

test_only_missing_packages_are_installed() {
    _opensuse
    echo git >"$HOME/tem"
    printf 'zsh\ntmux\n' >"$HOME/existe"
    instala git zsh tmux || _falha "status $?"
    assert_contains "$(chamadas)" 'licenses zsh tmux'
}

test_alternative_uses_first_available() {
    _opensuse
    echo segundo >"$HOME/existe"
    pkg_nome() { echo 'primeiro|segundo|terceiro'; }
    instala qualquer || _falha "status $?"
    assert_eq segundo "$(cat "$HOME/tem")"
}

test_one_bad_package_does_not_block_others() {
    _opensuse
    printf 'zsh\ntmux\n' >"$HOME/existe"
    assert_status 1 instala zsh wget tmux
    assert_eq "tmux zsh " "$(sort -u "$HOME/tem" | tr '\n' ' ')"
}

test_missing_optional_is_warning() {
    _opensuse
    : >"$HOME/existe"
    opcional wine 2>/dev/null || _falha "status $?"
    pacotes_ok wine || _falha "deveria contar como resolvido"
    assert_contains "${AVISOS[*]}" wine
}

test_refresh_once() {
    _opensuse
    printf 'zsh\ntmux\n' >"$HOME/existe"
    instala zsh && instala tmux
    assert_eq 1 "$(grep -c 'refresh$' <<<"$(grep ^zypper "$CHAMADAS")")"
}

test_locked_zypper_waits() {
    _distro opensuse
    falso rpm 1
    falso_script zypper <<'F'
case "$*" in *' install '*) [ "$(grep -c '^zypper.* install ' "$CHAMADAS")" -ge 3 ] || exit 7 ;; esac
F
    pkg_instala zsh 2>"$HOME/erro" || _falha "status $?"
    assert_contains "$(cat "$HOME/erro")" 'outro programa'
}

test_apt_waits_for_lock() {
    _distro ubuntu
    falso apt-get
    pkg_instala zsh
    assert_contains "$(chamadas)" 'DPkg::Lock::Timeout=300'
}

test_arch_never_partial_upgrade() {
    _distro arch
    falso_script pacman <<'F'
[ "$1" != -T ]
F
    instala zsh tmux
    assert_contains "$(chamadas)" 'pacman -Syu --noconfirm'
    assert_eq "" "$(grep -E 'pacman -Sy( |$)' "$CHAMADAS")"
}

test_whiptail_does_not_upgrade_arch() {
    _distro arch
    falso_script pacman <<'F'
[ "$1" != -T ]
F
    tem() { [ "$1" != whiptail ]; }
    prepara_whiptail >/dev/null 2>&1
    assert_contains "$(chamadas)" libnewt
    assert_not_contains "$(chamadas)" Syu
}

# python3 não é nome de pacote no Tumbleweed: é fornecido pelo python313.
test_opensuse_finds_provided_names() {
    _distro opensuse
    falso_script zypper <<'F'
case "$*" in *--provides*) exit 0 ;; *) exit 104 ;; esac
F
    pkg_disponivel python3 || _falha "deveria achar"
}
