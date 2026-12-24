# Sistema base: compiladores, Flathub, terminal e ferramentas de Python.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_base_titulo='Sistema base'
secao_base_resumo='git, compiladores, Flatpak, zsh, tmux...'
secao_base_itens() {
    cat <<'EOF'
essenciais|git, curl, wget e compiladores
flathub|Flatpak com o Flathub
zsh|zsh
tmux|tmux
micro|micro (editor de terminal)
alacritty|Alacritty (terminal)
fastfetch|fastfetch
uv|uv (gerenciador de Python)
tldr|tldr (exemplos de comandos)
ipython|ipython
EOF
}

item_pacotes essenciais git curl wget compiladores python
item_pacotes zsh zsh
item_pacotes tmux tmux
item_opcional micro micro
item_opcional alacritty alacritty

item_flathub_ok() { flathub_pronto; }
item_flathub() { prepara_flathub; }

# O Ubuntu 24.04 não tem o fastfetch: nesse caso, vale o .deb oficial.
item_fastfetch_ok() { tem fastfetch; }
item_fastfetch() {
    pkg_atualiza
    if [ "$DISTRO" != ubuntu ] || pkg_disponivel fastfetch; then
        instala fastfetch
        return
    fi
    instala_deb "https://github.com/fastfetch-cli/fastfetch/releases/download/$FASTFETCH_VERSION/fastfetch-linux-amd64.deb" \
        "$FASTFETCH_SHA256"
}

# instala_deb URL SHA256
instala_deb() {
    local pasta status=0
    pasta=$(mktemp -d) || return 1
    chmod 755 "$pasta"
    fetch_verified "$1" "$2" "$pasta/pacote.deb" && pkg_instala "$pasta/pacote.deb" || status=1
    rm -rf "$pasta"
    return $status
}

item_uv_ok() { tem uv; }
item_uv() {
    local pasta status=0
    pasta=$(mktemp -d) || return 1
    instala curl &&
        fetch_verified "https://github.com/astral-sh/uv/releases/download/$UV_VERSION/uv-x86_64-unknown-linux-musl.tar.gz" \
            "$UV_SHA256" "$pasta/uv.tar.gz" &&
        roda tar -xzof "$pasta/uv.tar.gz" -C "$pasta" --strip-components=1 &&
        mkdir -p "$HOME/.local/bin" &&
        mv "$pasta/uv" "$pasta/uvx" "$HOME/.local/bin/" || status=1
    rm -rf "$pasta"
    _avisa_path
    return $status
}

_avisa_path() {
    case ":${PATH_ORIGINAL:-}:" in
        *":$HOME/.local/bin:"*) ;;
        *) anota "Abra um novo terminal. Se uv, tldr ou ipython não aparecerem, ponha ~/.local/bin no PATH." ;;
    esac
}

# _ferramenta_python PACOTE VERSAO
_ferramenta_python() {
    { item_uv_ok || item_uv; } && roda uv tool install "$1==$2" && _avisa_path
}
item_tldr_ok() { tem tldr; }
item_tldr() { _ferramenta_python tldr "$TLDR_VERSION"; }
item_ipython_ok() { tem ipython; }
item_ipython() { _ferramenta_python ipython "$IPYTHON_VERSION"; }
