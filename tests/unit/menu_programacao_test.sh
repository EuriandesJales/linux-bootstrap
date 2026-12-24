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

# No Arch, o pacote da distro é outra edição do VS Code: lá ele vem do Flathub, que roda isolado.
test_vscode_on_arch_comes_from_flathub_with_warning() {
    . "$RAIZ/secoes/programacao.sh"
    _distro arch
    item_vscode
    assert_contains "$(chamadas)" 'flatpak_instala com.visualstudio.code'
    assert_contains "${AVISOS[*]}" 'VS Code'
}
test_vscode_comes_from_microsoft_elsewhere() {
    . "$RAIZ/secoes/programacao.sh"
    local d
    for d in ubuntu opensuse; do
        _distro $d
        : >"$CHAMADAS"
        pkg_repo() { echo "pkg_repo $*" >>"$CHAMADAS"; }
        pkg_atualiza() { :; }
        pkg_instala() { echo "pkg_instala $*" >>"$CHAMADAS"; }
        item_vscode || _falha "$d: status $?"
        assert_contains "$(chamadas)" 'pkg_repo vscode https://packages.microsoft.com/'
        assert_contains "$(chamadas)" 'BC528686B50D79E339D3721CEB3E94ADBE1229CF'
        assert_contains "$(chamadas)" 'pkg_instala code'
        assert_not_contains "$(chamadas)" flatpak
    done
}
test_vscode_without_repository_is_not_installed() {
    . "$RAIZ/secoes/programacao.sh"
    pkg_repo() { return 1; }
    pkg_instala() { echo "pkg_instala $*" >>"$CHAMADAS"; }
    assert_status 1 item_vscode
    assert_not_contains "$(chamadas)" pkg_instala
}
test_github_cli_is_a_package() {
    . "$RAIZ/secoes/programacao.sh"
    assert_contains "$(secao_programacao_itens)" 'gh|'
    item_gh
    assert_contains "$(chamadas)" 'instala gh'
    _distro arch
    assert_eq github-cli "$(pkg_nome gh)"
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
