. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0 OPT_DOCKER_GROUP=0 OPT_PERMITIR_KERNEL=0 USER=ana
_distro() { DISTRO=$1; . "$RAIZ/distros/$1.sh"; }
_distro ubuntu
instala() { echo "instala $*" >>"$CHAMADAS"; }
flatpak_instala() { echo "flatpak_instala $*" >>"$CHAMADAS"; }

_hydra_deb() {
    falso getconf 0 "glibc ${1:-2.39}"
    fetch_verified() { echo "fetch $1 $2" >>"$CHAMADAS"; return "${QUEBRA:-0}"; }
    pkg_instala() { echo "pkg_instala $*" >>"$CHAMADAS"; }
    . "$RAIZ/secoes/jogos.sh"
}

test_hydra_hidden_on_opensuse() {
    . "$RAIZ/secoes/jogos.sh"
    assert_contains "$(secao_jogos_itens)" hydra
    DISTRO=opensuse
    assert_not_contains "$(secao_jogos_itens)" hydra
}

test_hydra_installs_pinned_deb() {
    _hydra_deb
    item_hydra
    assert_contains "$(chamadas)" "Hydra-Neo-5.0.4-b6b6f07-amd64.deb 2f69865fafbb"
    assert_contains "$(chamadas)" pkg_instala
}

test_hydra_bad_hash_not_installed() {
    _hydra_deb
    QUEBRA=1
    assert_status 1 item_hydra
    assert_not_contains "$(chamadas)" pkg_instala
}

test_hydra_needs_ubuntu_24_04() {
    _hydra_deb 2.35
    item_hydra || _falha "deveria ser aviso"
    item_hydra_ok || _falha "deveria contar como resolvido"
    assert_contains "${AVISOS[*]}" 24.04
    assert_not_contains "$(chamadas)" fetch
}

_aur() {
    _distro arch
    . "$RAIZ/secoes/jogos.sh"
    falso makepkg
    falso pacman
    falso_script git <<F
case "\$*" in *clone*) mkdir -p "\${@: -1}"; echo 'pkgname=marca-do-pkgbuild' >"\${@: -1}/PKGBUILD" ;; *rev-parse*) echo $1 ;; esac
F
}
test_hydra_aur_other_commit_refused() {
    _aur outro
    assert_status 1 item_hydra
    assert_not_contains "$(chamadas)" makepkg
}
test_hydra_aur_shows_pkgbuild() {
    _aur "$HYDRA_AUR_COMMIT"
    item_hydra >"$HOME/saida" || _falha "status $?"
    assert_contains "$(cat "$HOME/saida")" marca-do-pkgbuild
    assert_contains "$(chamadas)" 'makepkg -si --noconfirm'
}

test_i386_enabled_once() {
    . "$RAIZ/secoes/jogos.sh"
    falso_script dpkg <<'F'
case "$1" in --print-foreign-architectures) cat "$HOME/arqs" 2>/dev/null ;; --add-architecture) echo "$2" >>"$HOME/arqs" ;; esac
F
    LISTA_ATUALIZADA=1
    item_libs32
    assert_eq 0 "$LISTA_ATUALIZADA"
    item_libs32
    assert_eq 1 "$(grep -c 'add-architecture i386' <<<"$(grep ^dpkg "$CHAMADAS")")"
}

test_multilib_enabled_with_backup() {
    _distro arch
    . "$RAIZ/secoes/jogos.sh"
    PACMAN_CONF="$HOME/pacman.conf"
    printf '[options]\n#[multilib]\n#Include = /etc/pacman.d/mirrorlist\n' >"$PACMAN_CONF"
    cp "$PACMAN_CONF" "$HOME/original"
    item_libs32
    assert_eq 0 "$LISTA_ATUALIZADA"
    item_libs32
    assert_eq 1 "$(grep -c '^\[multilib\]' "$PACMAN_CONF")"
    assert_contains "$(cat "$PACMAN_CONF")" "[multilib]
Include = /etc/pacman.d/mirrorlist"
    assert_eq "$(cat "$HOME/original")" "$(cat "$PACMAN_CONF.antes-do-linux-bootstrap")"
}

test_wine_missing_is_warning() {
    . "$RAIZ/secoes/jogos.sh"
    pkg_tem() { return 1; }
    pkg_disponivel() { return 1; }
    pkg_atualiza() { :; }
    item_wine 2>/dev/null || _falha "status $?"
    item_wine_ok || _falha "deveria contar como resolvido"
    assert_contains "${AVISOS[*]}" wine
}

test_existing_wine_is_kept() {
    . "$RAIZ/secoes/jogos.sh"
    pkg_tem() { return 1; }
    falso wine
    item_wine_ok || _falha "o WineHQ deveria contar como pronto"
}

# $HOME/regras: a pasta de regras do udev. $HOME/tags: o que o udev já aplicou ao /dev/uinput.
_controles() {
    . "$RAIZ/secoes/jogos.sh"
    UDEV_REGRAS=("$HOME/regras") UINPUT="$HOME/uinput"
    mkdir -p "$HOME/regras" && touch "$UINPUT" "$HOME/tags"
    falso modprobe
    falso_script udevadm <<'F'
case "$1" in
    info) cat "$HOME/tags" ;;
    trigger) grep -qs uinput "$HOME"/regras/*.rules && echo 'TAGS=:seat:uaccess:' >"$HOME/tags" ;;
esac
F
    instala() {
        echo "instala $*" >>"$CHAMADAS"
        echo 'KERNEL=="uinput", SUBSYSTEM=="misc", TAG+="uaccess", OPTIONS+="static_node=uinput"' >"$HOME/regras/60-steam-input.rules"
    }
}
# A Steam vê o controle, mas sem gravar no /dev/uinput não cria o controle virtual que o jogo enxerga.
test_controllers_work_without_reboot() {
    _controles
    assert_status 1 item_controles_ok
    item_controles && item_controles_ok || _falha "status $?" "$(chamadas)"
    assert_contains "$(chamadas)" 'instala steam-devices'
    assert_contains "$(chamadas)" 'udevadm control --reload'
    assert_contains "${AVISOS[*]}" 'abra a Steam de novo'
}
test_controller_rules_not_applied_yet_are_pending() {
    _controles
    instala steam-devices
    : >"$CHAMADAS"
    assert_status 1 item_controles_ok
    item_controles && item_controles_ok || _falha "status $?"
    assert_not_contains "$(chamadas)" 'instala '
}
# O pacote da Valve para Ubuntu já traz as regras e conflita com o steam-devices.
test_controller_rules_from_other_package_are_kept() {
    _controles
    echo 'KERNEL=="uinput", MODE="0660", GROUP="input", TAG+="uaccess"' >"$HOME/regras/60-steam-launcher.rules"
    echo 'TAGS=:uaccess:' >"$HOME/tags"
    item_controles_ok || _falha "deveria estar pronto"
}
test_commented_controller_rule_does_not_count() {
    _controles
    echo '# KERNEL=="uinput", TAG+="uaccess"' >"$HOME/regras/60-x.rules"
    echo 'TAGS=:uaccess:' >"$HOME/tags"
    assert_status 1 item_controles_ok
}
# Uma regra que só libera o dispositivo para um grupo não atende quem está fora dele.
test_controller_rule_for_a_group_does_not_count() {
    _controles
    echo 'KERNEL=="uinput", MODE="0660", GROUP="input"' >"$HOME/regras/60-x.rules"
    echo 'TAGS=:uaccess:' >"$HOME/tags"
    assert_status 1 item_controles_ok
}
# Num container não há /dev/uinput nem udev: as regras bastam.
test_controllers_without_device_need_only_the_rules() {
    _controles
    rm "$UINPUT"
    falso udevadm 1
    item_controles && item_controles_ok || _falha "status $?"
}
test_controllers_on_arch_enable_multilib() {
    _distro arch
    _controles
    PACMAN_CONF="$HOME/pacman.conf"
    echo '[options]' >"$PACMAN_CONF"
    item_controles
    assert_contains "$(cat "$PACMAN_CONF")" '[multilib]'
}
