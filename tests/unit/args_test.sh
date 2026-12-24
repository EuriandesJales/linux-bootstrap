. "$RAIZ/devbox/lib/args.sh" || exit 1

test_default_action_is_install() {
    parse_args
    assert_eq install "$DEVBOX_ACTION"
    assert_eq 0 "$OPT_YES"
    assert_eq 0 "$OPT_DRY_RUN"
}

test_yes_and_alias() {
    parse_args --yes
    assert_eq 1 "$OPT_YES"
    parse_args
    assert_eq 0 "$OPT_YES"
    parse_args --no-confirm
    assert_eq 1 "$OPT_YES"
}

test_dry_run_flag() {
    parse_args --dry-run
    assert_eq 1 "$OPT_DRY_RUN"
}

test_help_action() {
    parse_args --help
    assert_eq help "$DEVBOX_ACTION"
    assert_contains "$(usage)" "Uso:"
}

test_uninstall_with_keep() {
    parse_args --uninstall --keep node --keep nmap
    assert_eq uninstall "$DEVBOX_ACTION"
    assert_eq 'node nmap' "$OPT_KEEP"
}

test_with_flags() {
    parse_args --with-pwsh --with-ai --set-default-shell --nerd-font
    assert_eq 1 "$OPT_WITH_PWSH"
    assert_eq 1 "$OPT_WITH_AI"
    assert_eq 0 "$OPT_WITH_NMAP"
    assert_eq 0 "$OPT_WITH_BYOBU"
    assert_eq 1 "$OPT_SET_DEFAULT_SHELL"
    assert_eq 1 "$OPT_NERD_FONT"
}

test_check_takes_file() {
    parse_args check x.sh
    assert_eq check "$DEVBOX_ACTION"
    assert_eq x.sh "$OPT_FILE"
    assert_status 64 parse_args check 2>/dev/null
}

test_unknown_flag_returns_64() {
    local saida status=0
    saida=$(parse_args --xyz 2>&1 >/dev/null) || status=$?
    assert_eq 64 "$status"
    assert_contains "$saida" "Opção desconhecida: --xyz"
}

test_keep_unknown_item_returns_64() {
    local saida status=0
    saida=$(parse_args --uninstall --keep banana 2>&1 >/dev/null) || status=$?
    assert_eq 64 "$status"
    assert_contains "$saida" "node nmap ansible terraform pwsh agy shellcheck shfmt ruff rust tmux byobu zsh nvim htop tldr"
}

test_keep_without_value_returns_64() {
    assert_status 64 parse_args --uninstall --keep 2>/dev/null
}

# --keep numa instalação não faz nada: melhor avisar do que ignorar.
test_keep_requires_uninstall() {
    assert_status 64 parse_args --keep node 2>/dev/null
}
