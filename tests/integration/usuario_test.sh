. /src/tests/lib/integra.sh
export DEVBOX_MODULES='base shell'

# Usuário comum com sudo, como no WSL. O env_keep serve para o proxy de quem roda os testes.
prepara() {
    if e_alpine; then
        apk add --update-cache sudo && adduser -D ana
    else
        apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends sudo &&
            useradd -m -s /bin/bash ana
    fi
    echo 'Defaults env_keep += "https_proxy HTTPS_PROXY no_proxy NO_PROXY SSL_CERT_FILE"' >/etc/sudoers.d/ana
    echo 'ana ALL=(ALL) NOPASSWD: ALL' >>/etc/sudoers.d/ana
    cp -r /src /home/ana/repo && chown -R ana /home/ana/repo
    getent passwd ana | cut -d: -f7 >/tmp/shell-original
}

como_ana() { sudo -u ana --preserve-env HOME=/home/ana sh -c "cd && $1"; }

test_install_as_user() {
    prepara || _falha "preparação falhou"
    como_ana 'sh repo/devbox.sh --yes --set-default-shell' || _falha "status $?"
    assert_file /home/ana/.devbox/bin/starship
    assert_no_file /root/.devbox
    assert_eq "$(command -v zsh)" "$(getent passwd ana | cut -d: -f7)"
}

test_everything_belongs_to_user() {
    assert_eq "" "$(find /home/ana ! -user ana | head)"
}

test_zsh_works() {
    assert_contains "$(como_ana 'zsh -ic "command -v uv starship"')" "/home/ana/.local/bin/uv"
}

test_uninstall_as_user() {
    como_ana 'sh repo/devbox.sh --uninstall --yes' || _falha "status $?"
    ! command -v zsh || _falha "sobrou zsh"
    assert_no_file /home/ana/.devbox
    assert_eq "$(cat /tmp/shell-original)" "$(getent passwd ana | cut -d: -f7)"
}

executa test_install_as_user test_everything_belongs_to_user test_zsh_works test_uninstall_as_user
