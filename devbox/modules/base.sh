# Ferramentas básicas de terminal, compilador C e uv.
# shellcheck shell=bash

BASE_PACOTES='ca-certificates bash git curl wget unzip xz ssh python ripgrep fd fzf tmux htop'

# shellcheck disable=SC2086  # listas separadas por espaços
_base_pacotes_ok() { pkg_ready $BASE_PACOTES; }
# shellcheck disable=SC2086
_base_pacotes() { pkg_install $BASE_PACOTES; }

_compilador_ok() { pkg_ready compiler; }
_compilador() { pkg_install compiler; }

_btop_ok() { pkg_ready btop || [[ " $MISSING_OPTIONAL " == *' btop '* ]]; }
_btop() { pkg_install_optional btop; }

# No Debian e no Ubuntu o fd se chama fdfind.
_fd_ok() { tem fd; }
_fd() { link_bin "$(command -v fdfind)" fd; }

# O uv fica em ~/.local/bin e fora do manifesto: ele nunca é removido.
_uv_ok() { tem uv; }
_uv() {
    local pasta status=0
    pasta="$(devbox_home)/uv-novo"
    rm -rf "$pasta"
    fetch_verified "https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-x86_64-unknown-linux-musl.tar.gz" \
        "$UV_SHA256" "$pasta/uv.tar.gz" &&
        roda tar -xzof "$pasta/uv.tar.gz" -C "$pasta" --strip-components=1 &&
        mkdir -p "$HOME/.local/bin" &&
        mv "$pasta/uv" "$pasta/uvx" "$HOME/.local/bin/" || status=1
    rm -rf "$pasta"
    return $status
}

_comando_ok() { [ "$(readlink "$(devbox_home)/bin/devbox")" = "$DEVBOX_DIR/bin/devbox" ]; }
_comando() { link_bin "$DEVBOX_DIR/bin/devbox" devbox; }

module_base_install() {
    passo pacotes-base "pacotes básicos ($BASE_PACOTES)" _base_pacotes_ok _base_pacotes
    passo compilador "compilador C" _compilador_ok _compilador
    passo fd "comando fd" _fd_ok _fd
    passo btop "btop (opcional)" _btop_ok _btop
    passo uv "uv $UV_VERSION" _uv_ok _uv
    passo comando "comando devbox" _comando_ok _comando
}
