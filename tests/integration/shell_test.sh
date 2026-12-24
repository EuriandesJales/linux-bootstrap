. /src/tests/lib/integra.sh
export DEVBOX_MODULES='base shell'

shell_atual() { getent passwd root | cut -d: -f7; }

test_install_ok() {
    echo ORIGINAL >"$HOME/.zshrc"
    shell_atual >/tmp/shell-original
    sh /src/devbox.sh --yes || _falha "status $?"
}

test_zsh_loads_with_plugins() {
    saida=$(zsh -ic 'echo $ZSH_VERSION; whence -w _zsh_autosuggest_start history-substring-search-up _zsh_highlight; echo $PROMPT; echo $PATH' 2>/tmp/erro) || _falha "status $?"
    assert_eq "" "$(cat /tmp/erro)"
    assert_contains "$saida" "_zsh_autosuggest_start: function"
    assert_contains "$saida" "history-substring-search-up: function"
    assert_contains "$saida" "_zsh_highlight: function"
    assert_contains "$saida" "starship"
    assert_contains "$saida" "$HOME/.devbox/bin"
}

# Num terminal de verdade, com zle e fzf ligados.
test_zsh_is_clean_in_a_terminal() {
    saida=$(python3 -c 'import pty; pty.spawn(["zsh", "-ic", "bindkey ^R; echo fim"])' </dev/null 2>&1)
    assert_contains "$saida" "fim"
    # O fzf 0.44 do Ubuntu 24.04 lê as teclas de /usr/share/doc, que as imagens de container omitem.
    if fzf --zsh </dev/null >/dev/null 2>&1; then assert_contains "$saida" "fzf-history-widget"; fi
    assert_not_contains "$saida" "zshrc:"
    assert_not_contains "$saida" "(eval)"
}

test_no_aliases_for_standard_commands() {
    for c in grep find cat; do
        ! zsh -ic "alias $c" || _falha "há alias para $c"
    done
}

test_zshrc_local_is_loaded() {
    echo 'export MEU=1' >"$HOME/.zshrc.local"
    assert_eq 1 "$(zsh -ic 'echo $MEU')"
    rm "$HOME/.zshrc.local"
}

test_login_shell_unchanged() {
    assert_eq "$(cat /tmp/shell-original)" "$(shell_atual)"
}

test_tmux_conf_loads_clean() {
    erros=$(tmux -L t -f /dev/null new-session -d ';' source-file "$HOME/.tmux.conf" ';' kill-server 2>&1)
    assert_eq "" "$erros"
}

test_default_prompt_has_no_nerd_font() {
    icones=$(printf '\356|\357[\200-\243]|\363[\260-\264]')
    ! LC_ALL=C grep -qE "$icones" "$HOME/.config/starship.toml" || _falha "há ícones Nerd Font"
    sh /src/devbox.sh --yes --nerd-font || _falha "status $?"
    LC_ALL=C grep -qE "$icones" "$HOME/.config/starship.toml" || _falha "--nerd-font não ligou os ícones"
}

test_original_zshrc_survives_two_runs() {
    assert_eq 1 "$(ls -A "$HOME" | grep -c 'zshrc.devbox-bak')"
    assert_eq ORIGINAL "$(cat "$HOME"/.zshrc.devbox-bak.*)"
    assert_eq 0 "$(ls -A "$HOME" | grep -c 'devbox-editado')"
}

test_set_default_shell_records_original() {
    for vez in 1 2; do
        sh /src/devbox.sh --yes --set-default-shell || _falha "status $? na vez $vez"
    done
    assert_eq "$(command -v zsh)" "$(shell_atual)"
    grep -qxF "$(shell_atual)" /etc/shells || _falha "zsh fora de /etc/shells"
    assert_eq "$(printf 'shell\t%s' "$(cat /tmp/shell-original)")" "$(grep '^shell' "$HOME/.devbox/manifest")"
}

executa test_install_ok test_zsh_loads_with_plugins test_zsh_is_clean_in_a_terminal test_no_aliases_for_standard_commands \
    test_zshrc_local_is_loaded test_login_shell_unchanged test_tmux_conf_loads_clean \
    test_default_prompt_has_no_nerd_font test_original_zshrc_survives_two_runs \
    test_set_default_shell_records_original
