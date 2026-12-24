. /src/tests/lib/integra.sh
export DEVBOX_MODULES='base shell devtools'

# Um checksum errado derruba só aquela ferramenta; a execução seguinte completa.
test_bad_checksum_isolates_failure() {
    sed "s/^TERRAFORM_SHA256=.*/TERRAFORM_SHA256=$(printf '%064d' 0)/" /src/devbox/pins/versions.env >/tmp/pins.env
    status=0
    saida=$(DEVBOX_PINS=/tmp/pins.env sh /src/devbox.sh --yes 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "falharam: terraform"
    assert_no_file "$HOME/.devbox/bin/terraform"
    assert_file "$HOME/.devbox/bin/ruff"
}

test_second_run_completes() {
    sh /src/devbox.sh --yes || _falha "status $?"
    assert_file "$HOME/.devbox/bin/terraform"
}

test_devtools_present() {
    . "$HOME/.devbox/env.sh"
    for c in rustc cargo shellcheck shfmt ansible ansible-lint ruff tldr npm; do
        $c --version || _falha "$c não roda"
    done
    terraform version || _falha "terraform não roda"
    versao=$(node --version)
    versao=${versao#v}
    [ "${versao%%.*}" -ge 24 ] || _falha "node $versao"
}

test_rust_compiles() {
    . "$HOME/.devbox/env.sh"
    echo 'fn main() { println!("oi"); }' >/tmp/a.rs
    rustc -o /tmp/a-rs /tmp/a.rs || _falha "rustc falhou"
    assert_eq oi "$(/tmp/a-rs)"
}

# O que o usuário instala com o nosso npm fica fora de ~/.devbox e no PATH.
test_npm_global_goes_to_user_folder() {
    e_alpine && return 0
    . "$HOME/.devbox/env.sh"
    mkdir /tmp/ola && cd /tmp/ola || exit 1
    echo '{"name":"ola","version":"1.0.0","bin":{"ola":"ola.js"}}' >package.json
    printf '#!/usr/bin/env node\nconsole.log("oi")\n' >ola.js
    npm install -g --no-audit --no-fund /tmp/ola || _falha "npm install -g falhou"
    assert_file "$HOME/.local/bin/ola"
    assert_eq oi "$(ola)"
    npm uninstall -g ola
    rm -rf "$HOME/.npm"
}

test_no_caches_left_behind() {
    assert_no_file "$HOME/.cache/uv"
    assert_no_file "$HOME/.devbox/cache"
    assert_no_file "$HOME/.cargo"
    assert_no_file "$HOME/.rustup"
}

test_third_run_does_nothing() {
    rm -rf "$HOME/.local/state/devbox"
    sh /src/devbox.sh --yes || _falha "status $?"
    assert_not_contains "$(cat "$HOME"/.local/state/devbox/*.log)" '$ '
}

executa test_bad_checksum_isolates_failure test_second_run_completes test_devtools_present \
    test_rust_compiles test_npm_global_goes_to_user_folder test_no_caches_left_behind test_third_run_does_nothing
