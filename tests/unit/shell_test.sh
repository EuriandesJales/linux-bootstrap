# env.sh é carregado por bash, zsh e sh: precisa ser POSIX e não duplicar o PATH.
test_env_sh_adds_path_once() {
    local saida
    saida=$(sh -c '. "$RAIZ/devbox/dotfiles/env.sh"; . "$RAIZ/devbox/dotfiles/env.sh"; echo "$PATH"')
    assert_contains "$saida" "$HOME/.devbox/bin:"
    assert_eq 1 "$(echo "$saida" | tr ':' '\n' | grep -cxF "$HOME/.devbox/bin")"
    assert_eq 1 "$(echo "$saida" | tr ':' '\n' | grep -cxF "$HOME/.local/bin")"
}

# Ferramentas que o usuário instalar com `uv tool install` não podem cair em ~/.devbox,
# que é apagado na desinstalação.
test_env_sh_keeps_user_uv_tools_outside_devbox() {
    assert_not_contains "$(env -i HOME="$HOME" PATH="$PATH" sh -c '. "$0"; env' "$RAIZ/devbox/dotfiles/env.sh")" "UV_"
}
