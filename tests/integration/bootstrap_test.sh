. /src/tests/lib/integra.sh

test_dry_run_installs_nothing() {
    pacotes >/tmp/antes
    saida=$(sh /src/devbox.sh --dry-run) || _falha "status $?: $saida"
    assert_contains "$saida" "[simulação]"
    assert_contains "$saida" "curl git ca-certificates"
    pacotes >/tmp/depois
    cmp /tmp/antes /tmp/depois || _falha "os pacotes mudaram"
    assert_no_file "$HOME/.devbox"
}

test_help_installs_nothing() {
    pacotes >/tmp/antes
    assert_status 0 sh /src/devbox.sh --help
    pacotes >/tmp/depois
    cmp /tmp/antes /tmp/depois || _falha "os pacotes mudaram"
}

test_uninstall_without_install_touches_nothing() {
    pacotes >/tmp/antes
    status=0
    saida=$(sh /src/devbox.sh --uninstall --yes 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "manifesto não encontrado"
    pacotes >/tmp/depois
    cmp /tmp/antes /tmp/depois || _falha "os pacotes mudaram"
}

test_no_privilege() {
    if e_alpine; then adduser -D ana; else useradd -m ana; fi
    status=0
    saida=$(su ana -c 'DEVBOX_MODULES= sh /src/devbox.sh --yes' 2>&1) || status=$?
    assert_eq 77 "$status"
    assert_contains "$saida" "precisa de root ou sudo"
}

test_home_unset() {
    (
        unset HOME
        DEVBOX_MODULES='' sh /src/devbox.sh --yes
    ) || _falha "falhou sem HOME"
}

test_bootstrap_installs_prereqs() {
    for c in bash curl git; do
        command -v $c >/dev/null || _falha "faltou $c"
    done
    assert_file /etc/ssl/certs/ca-certificates.crt
    assert_contains "$(sh /src/devbox.sh --help)" "Uso:"
}

test_pipe_does_not_hang() {
    rm -rf "$HOME/.local/state/devbox"
    cat /src/devbox.sh | DEVBOX_MODULES='' DEVBOX_SRC=/src timeout 120 sh -s -- --yes || _falha "status $?"
    # O log prova que a CLI em bash foi chamada.
    assert_eq 1 "$(ls "$HOME/.local/state/devbox" | wc -l)"
}

test_truncated_download_does_nothing() {
    assert_file /src/devbox.sh
    linhas=$(wc -l </src/devbox.sh)
    head -n $((linhas - 1)) /src/devbox.sh >/tmp/cortado.sh
    assert_eq "" "$(sh /tmp/cortado.sh --yes 2>&1)"
}

test_clones_repository() {
    rm -rf "$HOME/.devbox" /tmp/origem
    mkdir /tmp/origem
    cp -R /src/devbox /src/devbox.sh /tmp/origem/
    export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
    git -C /tmp/origem init -q -b main
    git -C /tmp/origem add -A
    git -C /tmp/origem commit -q -m um
    cp /src/devbox.sh /tmp/sozinho.sh
    export DEVBOX_REPO_URL=file:///tmp/origem DEVBOX_MODULES=''
    sh /tmp/sozinho.sh --yes || _falha "primeira execução: $?"
    assert_file "$HOME/.devbox/src/devbox/bin/devbox"
    # A segunda execução atualiza a cópia.
    touch /tmp/origem/novidade
    git -C /tmp/origem add -A
    git -C /tmp/origem commit -q -m dois
    sh /tmp/sozinho.sh --yes || _falha "segunda execução: $?"
    assert_file "$HOME/.devbox/src/novidade"
    # Sem rede, usa a cópia que já existe.
    saida=$(DEVBOX_REPO_URL=file:///nao/existe sh /tmp/sozinho.sh --yes 2>&1) || _falha "sem rede: $?"
    assert_contains "$saida" "não consegui atualizar"
}

test_failed_clone_is_reported() {
    rm -rf "$HOME/.devbox"
    status=0
    saida=$(DEVBOX_REPO_URL=file:///nao/existe sh /tmp/sozinho.sh --yes 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "não consegui baixar"
    assert_no_file "$HOME/.devbox/src"
}

executa test_dry_run_installs_nothing test_help_installs_nothing \
    test_uninstall_without_install_touches_nothing test_no_privilege test_home_unset \
    test_bootstrap_installs_prereqs test_pipe_does_not_hang test_truncated_download_does_nothing \
    test_clones_repository test_failed_clone_is_reported
