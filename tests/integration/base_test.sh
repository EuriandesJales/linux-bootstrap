. /src/tests/lib/integra.sh
export DEVBOX_MODULES=base

test_install_ok() { sh /src/devbox.sh --yes || _falha "status $?"; }

test_base_tools_present() {
    PATH="$HOME/.devbox/bin:$HOME/.local/bin:$PATH"
    for c in git curl wget ssh python3 rg fd fzf tmux htop gcc make unzip xz; do
        command -v $c >/dev/null || _falha "faltou $c"
    done
    assert_contains "$("$HOME/.local/bin/uv" --version)" 0.14.0
    fd --version || _falha "fd não roda"
}

test_compiler_compiles() {
    printf '#include <stdio.h>\nint main(void){puts("oi");return 0;}\n' >/tmp/a.c
    gcc -o /tmp/a /tmp/a.c || _falha "gcc falhou"
    assert_eq oi "$(/tmp/a)"
}

test_uv_is_not_in_manifest() {
    assert_file "$HOME/.devbox/manifest"
    assert_not_contains "$(cat "$HOME/.devbox/manifest")" .local/bin
}

test_install_twice_is_idempotent() {
    cp "$HOME/.devbox/manifest" /tmp/manifesto
    rm -rf "$HOME/.local/state/devbox"
    sh /src/devbox.sh --yes || _falha "status $?"
    cmp /tmp/manifesto "$HOME/.devbox/manifest" || _falha "o manifesto mudou"
    assert_not_contains "$(cat "$HOME"/.local/state/devbox/*.log)" '$ '
}

executa test_install_ok test_base_tools_present test_compiler_compiles test_uv_is_not_in_manifest \
    test_install_twice_is_idempotent
