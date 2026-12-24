test_repo_has_no_secrets() {
    local achados
    achados=$(git -C "$RAIZ" -c safe.directory="$RAIZ" grep -nIE --untracked \
        'BEGIN (OPENSSH|RSA|EC) PRIVATE KEY|gh[pousr]_[A-Za-z0-9]{20}|github_pat_|AKIA[0-9A-Z]{16}' \
        -- . ':!tests/unit/secrets_test.sh' ':!docs') || [ $? -eq 1 ] || _falha "git grep falhou" "$achados"
    assert_eq "" "$achados"
}

test_shellcheck_clean() {
    if ! command -v shellcheck > /dev/null; then
        [ -z "${CI:-}" ] || _falha "falta o shellcheck"
        return 0
    fi
    cd "$RAIZ" || exit 1
    shopt -s nullglob
    shellcheck -x devbox.sh devbox/bin/devbox devbox/lib/*.sh devbox/modules/*.sh devbox/dotfiles/env.sh tests/*.sh bootstrap.sh tests/runner/*.sh lib/*.sh distros/*.sh secoes/*.sh tests/lib/falsos.sh ||
        _falha "o shellcheck achou problemas"
    shellcheck -s sh devbox.sh || _falha "devbox.sh não é sh POSIX"
}
