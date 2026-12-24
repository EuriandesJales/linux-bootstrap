. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0 OPT_YES=1 OPT_BASE_DEVBOX= USER=ana
DISTRO=ubuntu
. "$RAIZ/distros/ubuntu.sh"
instala() { echo "instala $*" >>"$CHAMADAS"; }

. "$RAIZ/secoes/devbox.sh"
falso podman 1
falso distrobox
casa="$HOME/.local/share/devbox-debian"

test_container_has_own_home() {
    item_devbox_container >/dev/null || _falha "status $?"
    assert_contains "$(chamadas)" "distrobox create --yes --name devbox-debian --image docker.io/library/debian:stable --home $casa"
}
test_devbox_runs_inside() {
    item_devbox_container >/dev/null
    assert_contains "$(grep '^distrobox enter' "$CHAMADAS")" devbox-debian
    assert_contains "$(grep '^distrobox enter' "$CHAMADAS")" "/devbox.sh --yes"
}
test_host_settings_do_not_leak() {
    falso_script distrobox <<'F'
[ "$1" != enter ] || echo "log:${LOG_PASTA:-vazio}" >"$HOME/vazou"
F
    item_devbox_container >/dev/null
    assert_eq log:vazio "$(cat "$HOME/vazou")"
    assert_contains "$(chamadas)" 'env PATH=/usr/local/sbin:'
}
test_existing_container_only_updates() {
    falso podman
    item_devbox_container >/dev/null
    assert_not_contains "$(chamadas)" 'distrobox create'
    assert_contains "$(chamadas)" 'distrobox enter'
}
test_ready_only_after_devbox_finishes() {
    falso podman
    falso_script distrobox <<'F'
[ "$1" != enter ] || exit 1
F
    assert_status 1 item_devbox_container
    assert_status 1 item_devbox_container_ok
    falso distrobox
    item_devbox_container >/dev/null && item_devbox_container_ok || _falha "deveria estar pronto"
}
test_host_zshrc_untouched() {
    echo original >"$HOME/.zshrc"
    item_devbox_container >/dev/null
    assert_eq original "$(cat "$HOME/.zshrc")"
}
test_alpine_base() {
    OPT_BASE_DEVBOX=alpine
    falso distrobox 0 'distrobox: 1.8.2.2'
    item_devbox_container >/dev/null
    assert_contains "$(chamadas)" '--name devbox-alpine --image docker.io/library/alpine:latest'
}
test_subuid_added_only_when_missing() {
    SUBUID="$HOME/subuid" SUBGID="$HOME/subgid"
    echo 'bia:100000:65536' | tee "$SUBUID" >"$SUBGID"
    falso_script usermod <<'F'
echo 'ana:165536:65536' | tee -a "$HOME/subuid" >>"$HOME/subgid"
F
    pacotes_ok() { :; }
    assert_status 1 item_distrobox_ok
    item_distrobox && item_distrobox_ok || _falha "status $?"
    item_distrobox
    assert_eq 'usermod --add-subuids 165536-231071 --add-subgids 165536-231071 ana' "$(grep ^usermod "$CHAMADAS")"
}

# O Distrobox 1.7 (Ubuntu 24.04) gera uma senha que o chpasswd do Alpine 3.24+ recusa.
test_old_distrobox_tolerates_new_chpasswd() {
    OPT_BASE_DEVBOX=alpine
    falso distrobox 0 'distrobox: 1.7.0'
    item_devbox_container >/dev/null || _falha "status $?"
    assert_contains "$(grep '^distrobox create' "$CHAMADAS")" '--pre-init-hooks cp '
    assert_contains "$(chamadas)" 'sudo rm -f /usr/local/bin/chpasswd'
}
test_new_distrobox_needs_no_workaround() {
    OPT_BASE_DEVBOX=alpine
    falso distrobox 0 'distrobox: 1.8.2.2'
    item_devbox_container >/dev/null
    assert_not_contains "$(chamadas)" chpasswd
}
test_new_container_that_does_not_start_is_removed() {
    falso_script distrobox <<'F'
[ "$1" != enter ] || exit 1
F
    assert_status 1 item_devbox_container
    assert_contains "$(chamadas)" 'podman rm -f devbox-debian'
}
test_old_container_is_never_removed() {
    falso podman
    falso_script distrobox <<'F'
[ "$1" != enter ] || exit 1
F
    assert_status 1 item_devbox_container
    assert_not_contains "$(chamadas)" 'podman rm'
}
