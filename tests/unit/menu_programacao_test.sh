. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0 OPT_DOCKER_GROUP=0 OPT_PERMITIR_KERNEL=0 USER=ana
_distro() { DISTRO=$1; . "$RAIZ/distros/$1.sh"; }
_distro ubuntu
instala() { echo "instala $*" >>"$CHAMADAS"; }
flatpak_instala() { echo "flatpak_instala $*" >>"$CHAMADAS"; }

pkg_tem() { return 1; }
_docker_pronto() {
    falso docker
    mkdir -p "$HOME/sd"
    export SYSTEMD_RUN="$HOME/sd"
}

test_docker_group_only_with_flag() {
    . "$RAIZ/secoes/programacao.sh"
    assert_not_contains "$(secao_programacao_itens)" docker_grupo
    OPT_DOCKER_GROUP=1
    assert_contains "$(secao_programacao_itens)" docker_grupo
    assert_contains "$(secao_programacao_itens)" root
    falso getent 0 'docker:x:1:'
    falso usermod
    item_docker_grupo
    assert_contains "$(chamadas)" 'usermod -aG docker ana'
}

test_existing_docker_ce_is_kept() {
    . "$RAIZ/secoes/programacao.sh"
    _docker_pronto
    falso systemctl
    item_docker_ok || _falha "deveria estar pronto"
    item_docker
    assert_not_contains "$(chamadas)" instala
}

test_docker_service_enabled() {
    . "$RAIZ/secoes/programacao.sh"
    _docker_pronto
    falso_script systemctl <<'F'
[ "$1" != is-active ]
F
    assert_status 1 item_docker_ok
    item_docker
    assert_contains "$(chamadas)" 'systemctl enable --now docker.service'
}

test_docker_shim_without_service_is_kept() {
    . "$RAIZ/secoes/programacao.sh"
    _docker_pronto
    falso systemctl 1
    item_docker_ok || _falha "docker do podman deveria contar como pronto"
}

test_vscode_warns_about_sandbox() {
    . "$RAIZ/secoes/programacao.sh"
    item_vscode
    assert_contains "$(chamadas)" 'flatpak_instala com.visualstudio.code'
    assert_contains "${AVISOS[*]}" 'VS Code'
}
test_existing_vscode_package_is_kept() {
    . "$RAIZ/secoes/programacao.sh"
    falso flatpak 1
    falso code
    item_vscode_ok || _falha "o pacote da Microsoft deveria contar como pronto"
}

test_docker_without_compose_is_not_ready() {
    . "$RAIZ/secoes/programacao.sh"
    _docker_pronto
    falso systemctl
    pkg_tem() { [ "$1" = docker.io ]; }
    assert_status 1 item_docker_ok
    item_docker
    assert_contains "$(chamadas)" 'instala docker'
}

# $HOME/caps: o que o getcap responde.
_wireshark() {
    . "$RAIZ/secoes/programacao.sh"
    falso wireshark
    falso dumpcap
    touch "$HOME/caps"
    falso_script getcap <<'F'
cat "$HOME/caps"
F
    falso_script setcap <<'F'
echo 'dumpcap cap_net_admin,cap_net_raw=eip' >"$HOME/caps"
F
    falso_script getent <<'F'
echo "wireshark:x:9:$(cat "$HOME/membros" 2>/dev/null)"
F
    falso_script usermod <<'F'
echo ana >"$HOME/membros"
F
    falso chgrp
    falso chmod
    falso sh
}
test_wireshark_captures_without_root() {
    _wireshark
    assert_status 1 item_wireshark_ok
    item_wireshark && item_wireshark_ok || _falha "status $?" "$(chamadas)"
    assert_contains "$(chamadas)" 'instala wireshark'
    assert_contains "$(chamadas)" 'usermod -aG wireshark ana'
}
test_wireshark_keeps_distro_permissions() {
    _wireshark
    echo 'dumpcap cap_net_admin,cap_net_raw=ep' >"$HOME/caps"
    item_wireshark
    assert_eq "" "$(grep -E '^(setcap|chmod|chgrp)' "$CHAMADAS")"
}
test_wireshark_only_group_can_capture() {
    _wireshark
    item_wireshark
    assert_contains "$(chamadas)" 'chgrp wireshark'
    assert_contains "$(chamadas)" 'chmod 750'
}
