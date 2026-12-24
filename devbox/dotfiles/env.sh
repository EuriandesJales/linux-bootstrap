# shellcheck shell=sh
# Ambiente do devbox. O zsh já carrega este arquivo; no bash, use: . ~/.devbox/env.sh
# sh POSIX.

_devbox_path() {
    case ":$PATH:" in
        *":$1:"*) ;;
        *) PATH="$1:$PATH" ;;
    esac
}
# O cargo guarda o que você instala com ele em ~/.cargo, fora do devbox.
_devbox_path "$HOME/.cargo/bin"
# Só quando o Rust é o do devbox: estas variáveis quebrariam um rustup seu.
if [ -d "$HOME/.devbox/rust" ]; then
    _devbox_path "$HOME/.devbox/rust/bin"
    export RUSTUP_HOME="$HOME/.devbox/rust"
fi
_devbox_path "$HOME/.local/bin"
_devbox_path "$HOME/.devbox/bin"
unset -f _devbox_path
export PATH

# Sem UTF-8 o prompt e o tmux erram a largura dos símbolos. Containers costumam vir sem LANG.
if [ -z "${LANG:-}" ] && [ -z "${LC_ALL:-}" ]; then
    export LANG=C.UTF-8
fi
