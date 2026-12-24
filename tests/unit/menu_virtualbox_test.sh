. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0 OPT_DOCKER_GROUP=0 OPT_PERMITIR_KERNEL=0 USER=ana
_distro() { DISTRO=$1; . "$RAIZ/distros/$1.sh"; }
_distro ubuntu
instala() { echo "instala $*" >>"$CHAMADAS"; }
flatpak_instala() { echo "flatpak_instala $*" >>"$CHAMADAS"; }

_vbox() {
    . "$RAIZ/secoes/virtualbox.sh"
    pkg_atualiza() { :; }
    falso modprobe
    falso nvidia-smi
    NVIDIA_PROC="$HOME/nada"
}

test_nvidia_kernel_change_skips() {
    _vbox
    _distro opensuse
    falso zypper 0 'The following 2 packages are going to be upgraded:
  kernel-default virtualbox'
    assert_status 1 item_virtualbox
    assert_contains "$(item_virtualbox 2>&1)" --permitir-kernel
    assert_not_contains "$(chamadas)" 'instala virtualbox'
}

test_simulation_error_is_not_permission() {
    _vbox
    _distro opensuse
    falso zypper 104 'erro'
    assert_status 1 item_virtualbox
    assert_not_contains "$(chamadas)" 'instala virtualbox'
}

test_kernel_change_detected_in_each_distro() {
    _vbox
    pkg_simula() { cat "$HOME/plano"; }
    local d
    for d in 'opensuse:  kernel-longterm' 'ubuntu:Inst linux-image-7.1.0-3-generic [6.8]' 'arch:linux-cachyos'; do
        _distro "${d%%:*}"
        pkg_simula() { cat "$HOME/plano"; }
        pkg_tem() { return 1; }
        echo "${d#*:}" >"$HOME/plano"
        troca_kernel virtualbox || _falha "não viu a troca: $d"
    done
    for d in 'opensuse:  virtualbox-kmp-default kernel-default-devel' 'ubuntu:Inst linux-headers-generic' 'arch:linux-headers'; do
        _distro "${d%%:*}"
        pkg_simula() { cat "$HOME/plano"; }
        pkg_tem() { return 1; }
        echo "${d#*:}" >"$HOME/plano"
        ! troca_kernel virtualbox || _falha "alarme falso: $d"
    done
}

test_permitir_kernel_installs() {
    _vbox
    OPT_PERMITIR_KERNEL=1
    item_virtualbox
    assert_contains "$(chamadas)" 'instala virtualbox'
}

test_without_nvidia_installs() {
    _vbox
    rm "$FALSOS/nvidia-smi"
    troca_kernel() { return 0; }
    item_virtualbox
    assert_contains "$(chamadas)" 'instala virtualbox'
}

test_warns_old_virtualbox_with_kvm() {
    _vbox
    OPT_PERMITIR_KERNEL=1
    falso uname 0 7.3.10-1-default
    falso VBoxManage 0 7.0.16_Ubuntur162802
    item_virtualbox
    assert_contains "${AVISOS[*]}" 7.2.2
    AVISOS=()
    falso VBoxManage 0 7.2.24r170000
    item_virtualbox
    assert_eq "" "${AVISOS[*]}"
    falso uname 0 6.8.0-50-generic
    item_virtualbox
    assert_contains "${AVISOS[*]}" 6.16
}

test_kmp_matches_running_kernel() {
    _distro opensuse
    falso uname 0 6.18.1-1-longterm
    assert_contains "$(pkg_nome virtualbox)" virtualbox-kmp-longterm
    falso uname 0 7.3.10-1-default
    assert_contains "$(pkg_nome virtualbox)" virtualbox-kmp-default
}

test_existing_oracle_package_is_kept() {
    _vbox
    falso VBoxManage
    falso modinfo 1
    pkg_tem() { return 1; }
    item_virtualbox_ok || _falha "deveria estar pronto"
}

test_missing_module_package_is_not_ready() {
    _vbox
    falso VBoxManage
    falso modinfo 1
    pkg_tem() { [ "$1" = virtualbox ]; }
    assert_status 1 item_virtualbox_ok
    falso modinfo
    item_virtualbox_ok || _falha "com o módulo deveria estar pronto"
}

test_module_not_loaded_mentions_secure_boot() {
    _vbox
    OPT_PERMITIR_KERNEL=1
    falso modprobe 1
    falso VBoxManage 0 7.2.24
    falso uname 0 7.3.1
    item_virtualbox
    assert_contains "${AVISOS[*]}" 'Secure Boot'
}

test_vboxusers_group_once() {
    _vbox
    falso_script getent <<'F'
echo "vboxusers:x:9:$(cat "$HOME/membros" 2>/dev/null)"
F
    falso_script usermod <<'F'
echo ana >"$HOME/membros"
F
    item_vbox_grupo && item_vbox_grupo && item_vbox_grupo_ok || _falha "status $?"
    assert_eq 1 "$(grep -c ^usermod "$CHAMADAS")"
}
