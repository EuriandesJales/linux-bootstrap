. /src/tests/lib/integra.sh

shell_atual() { getent passwd root | cut -d: -f7; }

test_install_everything() {
    echo ORIGINAL >"$HOME/.zshrc"
    mkdir -p "$HOME/projetos/x"
    pacotes >/tmp/antes
    shell_atual >/tmp/shell-original
    sh /src/devbox.sh --yes --set-default-shell || _falha "status $?"
    assert_eq "$(command -v zsh)" "$(shell_atual)"
}

# O usuário instala por conta própria algo que depende do nosso tmux.
test_foreign_package_added() {
    e_alpine && return 0
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends byobu || _falha "byobu não instalou"
}

test_dry_run_keeps_everything() {
    pacotes >/tmp/instalados
    sh /src/devbox.sh --uninstall --dry-run || _falha "status $?"
    pacotes | cmp - /tmp/instalados || _falha "a simulação mudou pacotes"
    assert_file "$HOME/.devbox/opt/lsp"
}

test_uninstall_ok() { sh /src/devbox.sh --uninstall --yes || _falha "status $?"; }

test_previous_packages_survive() {
    pacotes >/tmp/depois
    assert_eq "" "$(comm -23 /tmp/antes /tmp/depois)"
}

test_only_protected_packages_remain() {
    comm -13 /tmp/antes /tmp/depois >/tmp/novos
    if e_alpine; then
        # O apk remove dependências sozinho: tudo que sobrou de novo é pedido ou usado por um protegido.
        for p in tmux htop zsh nodejs npm neovim build-base gcc shellcheck shfmt fzf ripgrep; do
            ! grep -qxF $p /tmp/novos || _falha "sobrou $p"
        done
    else
        apt-get -s autoremove | sed -n 's/^Remv \([^ ]*\).*/\1/p' | sort >/tmp/orfaos
        assert_eq "" "$(comm -12 /tmp/novos /tmp/orfaos)"
        for p in htop zsh gcc make shellcheck shfmt fzf ripgrep; do
            ! grep -qxF $p /tmp/novos || _falha "sobrou $p"
        done
    fi
}

test_tools_are_gone() {
    for c in zsh htop nvim node rustc shellcheck terraform ansible; do
        ! command -v $c || _falha "sobrou $c"
    done
}

test_foreign_dependent_survives() {
    if e_alpine; then
        ! command -v tmux || _falha "sobrou tmux"
    else
        command -v byobu && command -v tmux || _falha "byobu ou tmux sumiu"
    fi
}

test_protected_tools_remain() {
    for c in python3 git curl ssh; do command -v $c || _falha "sumiu $c"; done
    "$HOME/.local/bin/uv" --version || _falha "sumiu uv"
    curl -fsSI https://github.com >/dev/null || _falha "curl sem certificados"
}

test_home_is_restored() {
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
    assert_eq "$(cat /tmp/shell-original)" "$(shell_atual)"
    assert_file "$HOME/projetos/x"
    assert_no_file "$HOME/.devbox"
    assert_no_file "$HOME/.config/nvim"
    assert_no_file "$HOME/.tmux.conf"
    assert_eq "" "$(find "$HOME" -name '*devbox-*' -not -path '*/state/*')"
}

test_second_uninstall_refuses() {
    status=0
    saida=$(sh /src/devbox.sh --uninstall --yes 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "manifesto não encontrado"
}

executa test_install_everything test_foreign_package_added test_dry_run_keeps_everything test_uninstall_ok \
    test_previous_packages_survive test_only_protected_packages_remain test_tools_are_gone \
    test_foreign_dependent_survives test_protected_tools_remain test_home_is_restored test_second_uninstall_refuses
