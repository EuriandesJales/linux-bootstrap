# Ferramentas de desenvolvimento: Node, Rust, shellcheck, shfmt, Terraform e as de Python via uv.
# O que o usuário já tem instalado é aproveitado.
# shellcheck shell=bash

_node_ok() { tem node && tem npm && version_ge "$(node --version)" "$NODE_MIN"; }
_node() {
    local comando
    if [ "$(detect_family)" = apk ]; then
        pkg_install nodejs npm
        return
    fi
    install_archive node "$NODE_VERSION" \
        "https://nodejs.org/dist/v$NODE_VERSION/node-v$NODE_VERSION-linux-x64.tar.xz" "$NODE_SHA256" 1 || return 1
    # `npm install -g` do usuário vai para ~/.local, que está no PATH e não some com o devbox.
    # shellcheck disable=SC2016  # quem expande ${HOME} é o npm
    echo 'prefix=${HOME}/.local' >>"$(devbox_home)/opt/node/lib/node_modules/npm/npmrc"
    for comando in node npm npx; do
        link_bin "$(devbox_home)/opt/node/bin/$comando" "$comando"
    done
}

_rust_ok() {
    ja_existe cargo rust && tem rustc && return 0
    RUSTUP_HOME="$(devbox_home)/rust" "$(devbox_home)/rust/bin/rustc" --version
}
_rust() {
    local rust pasta libc sha status=0
    rust="$(devbox_home)/rust"
    pasta="$(devbox_home)/rustup-novo"
    if [ "$(detect_libc)" = musl ]; then
        libc=musl sha=$RUSTUP_SHA256_MUSL
    else
        libc=gnu sha=$RUSTUP_SHA256_GLIBC
    fi
    # O instalador recusa executar se o arquivo tiver outro nome.
    fetch_verified "https://static.rust-lang.org/rustup/archive/$RUSTUP_VERSION/x86_64-unknown-linux-$libc/rustup-init" \
        "$sha" "$pasta/rustup-init" &&
        chmod +x "$pasta/rustup-init" &&
        manifest_add dir "$rust" &&
        roda env RUSTUP_HOME="$rust" CARGO_HOME="$rust" RUSTUP_INIT_SKIP_PATH_CHECK=yes \
            "$pasta/rustup-init" -y --profile minimal --no-modify-path || status=1
    rm -rf "$pasta"
    return $status
}

_shellcheck_ok() { tem shellcheck; }
_shellcheck() { pkg_install shellcheck; }

_shfmt_ok() { tem shfmt; }
_shfmt() { pkg_install shfmt; }

_terraform_ok() { ja_existe terraform opt/terraform || { archive_current terraform "$TERRAFORM_VERSION" && tem terraform; }; }
_terraform() {
    install_archive terraform "$TERRAFORM_VERSION" \
        "https://releases.hashicorp.com/terraform/$TERRAFORM_VERSION/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
        "$TERRAFORM_SHA256" 0 &&
        link_bin "$(devbox_home)/opt/terraform/terraform" terraform
}

# uv com tudo dentro de ~/.devbox. O Python que ele baixar também fica lá.
_uv_devbox() {
    local casa
    casa=$(devbox_home)
    UV_TOOL_DIR="$casa/uv-tools" UV_TOOL_BIN_DIR="$casa/bin" UV_PYTHON_INSTALL_DIR="$casa/uv-python" \
        UV_CACHE_DIR="$casa/cache/uv" uv "$@"
}

# _uv_tool_ok PACOTE VERSAO COMANDO
_uv_tool_ok() {
    ja_existe "$3" "uv-tools/$1" && return 0
    # O link do Python quebra se a distro trocar de versão; nesse caso, reinstala.
    [ -x "$(devbox_home)/uv-tools/$1/bin/python" ] && [ -x "$(devbox_home)/bin/$3" ] &&
        _uv_devbox tool list </dev/null | grep -qxF "$1 v$2"
}
# _uv_tool PACOTE VERSAO
_uv_tool() {
    manifest_add dir "$(devbox_home)/uv-tools/$1"
    manifest_add dir "$(devbox_home)/uv-python"
    roda _uv_devbox tool install --force --python ">=$ANSIBLE_PYTHON" "$1==$2"
}

_ansible_ok() { _uv_tool_ok ansible-core "$ANSIBLE_CORE_VERSION" ansible; }
_ansible() { _uv_tool ansible-core "$ANSIBLE_CORE_VERSION"; }
_ansible_lint_ok() { _uv_tool_ok ansible-lint "$ANSIBLE_LINT_VERSION" ansible-lint; }
_ansible_lint() { _uv_tool ansible-lint "$ANSIBLE_LINT_VERSION"; }
_ruff_ok() { _uv_tool_ok ruff "$RUFF_VERSION" ruff; }
_ruff() { _uv_tool ruff "$RUFF_VERSION"; }
_tldr_ok() { _uv_tool_ok tldr "$TLDR_VERSION" tldr; }
_tldr() { _uv_tool tldr "$TLDR_VERSION"; }

module_devtools_install() {
    passo node "Node" _node_ok _node
    passo rust "Rust" _rust_ok _rust
    passo shellcheck "shellcheck" _shellcheck_ok _shellcheck
    passo shfmt "shfmt" _shfmt_ok _shfmt
    passo terraform "Terraform $TERRAFORM_VERSION" _terraform_ok _terraform
    passo ansible "ansible-core $ANSIBLE_CORE_VERSION" _ansible_ok _ansible
    passo ansible-lint "ansible-lint $ANSIBLE_LINT_VERSION" _ansible_lint_ok _ansible_lint
    passo ruff "ruff $RUFF_VERSION" _ruff_ok _ruff
    passo tldr "tldr $TLDR_VERSION" _tldr_ok _tldr
    rm -rf "$(devbox_home)/cache"
}
