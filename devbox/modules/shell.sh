# zsh, plugins, starship e tmux.
# shellcheck shell=bash

_zsh_ok() { pkg_ready zsh; }
_zsh() { pkg_install zsh; }

_env_ok() { cmp -s "$DEVBOX_DIR/dotfiles/env.sh" "$(devbox_home)/env.sh"; }
_env() { mkdir -p "$(devbox_home)" && cp "$DEVBOX_DIR/dotfiles/env.sh" "$(devbox_home)/env.sh"; }

# Imprime "NOME TAG COMMIT" de cada plugin.
_plugins_zsh() {
    echo "zsh-autosuggestions $ZSH_AUTOSUGGESTIONS_TAG $ZSH_AUTOSUGGESTIONS_COMMIT"
    echo "zsh-syntax-highlighting $ZSH_SYNTAX_HIGHLIGHTING_TAG $ZSH_SYNTAX_HIGHLIGHTING_COMMIT"
    echo "zsh-history-substring-search $ZSH_HISTORY_SUBSTRING_SEARCH_TAG $ZSH_HISTORY_SUBSTRING_SEARCH_COMMIT"
    echo "zsh-completions $ZSH_COMPLETIONS_TAG $ZSH_COMPLETIONS_COMMIT"
}
_plugins_ok() {
    local nome commit
    while read -r nome _ commit; do
        clone_current "$commit" "$(devbox_home)/zsh/plugins/$nome" || return 1
    done < <(_plugins_zsh)
}
_plugins() {
    local nome tag commit destino status=0
    while read -r nome tag commit; do
        destino="$(devbox_home)/zsh/plugins/$nome"
        clone_current "$commit" "$destino" ||
            clone_pinned "https://github.com/zsh-users/$nome" "$tag" "$commit" "$destino" || status=1
    done < <(_plugins_zsh)
    return $status
}

_starship_ok() { archive_current starship "$STARSHIP_VERSION" && tem starship; }
_starship() {
    install_archive starship "$STARSHIP_VERSION" \
        "https://github.com/starship/starship/releases/download/v$STARSHIP_VERSION/starship-x86_64-unknown-linux-musl.tar.gz" \
        "$STARSHIP_SHA256" 0 &&
        link_bin "$(devbox_home)/opt/starship/starship" starship
}

_tema_preset() {
    if [ "$OPT_NERD_FONT" -eq 1 ]; then echo nerd-font-symbols; else echo no-nerd-font; fi
}
_tema_ok() { managed_current <(starship preset "$(_tema_preset)") "$HOME/.config/starship.toml"; }
_tema() {
    local modelo status=0
    modelo="$(devbox_home)/starship.toml.novo"
    starship preset "$(_tema_preset)" >"$modelo" 2>>"$DEVBOX_LOG" &&
        write_managed "$modelo" "$HOME/.config/starship.toml" || status=1
    rm -f "$modelo"
    return $status
}

_zshrc_ok() { managed_current "$DEVBOX_DIR/dotfiles/zshrc" "$HOME/.zshrc"; }
_zshrc() { write_managed "$DEVBOX_DIR/dotfiles/zshrc" "$HOME/.zshrc"; }

_tmux_ok() { managed_current "$DEVBOX_DIR/dotfiles/tmux.conf" "$HOME/.tmux.conf"; }
_tmux() { write_managed "$DEVBOX_DIR/dotfiles/tmux.conf" "$HOME/.tmux.conf"; }

_shell_padrao_ok() { [ "$(shell_de_login)" = "$(command -v zsh)" ]; }
_shell_padrao() {
    local zsh original
    zsh=$(command -v zsh) || return 1
    # Sem isso, alguns programas (e o próprio chsh) recusam o shell.
    if ! grep -qxF "$zsh" /etc/shells; then
        erro "$zsh não está em /etc/shells"
        return 1
    fi
    # O Alpine só tem usermod no pacote shadow.
    tem usermod || tem chsh || pkg_install shadow || return 1
    original=$(shell_de_login)
    # Campo vazio no passwd significa /bin/sh.
    [ -n "$(manifest_list shell)" ] || manifest_add shell "${original:-/bin/sh}"
    roda muda_shell "$(id -un)" "$zsh"
}

module_shell_install() {
    passo zsh "zsh" _zsh_ok _zsh
    passo ambiente "ambiente (~/.devbox/env.sh)" _env_ok _env
    passo plugins-zsh "plugins do zsh" _plugins_ok _plugins
    passo starship "starship $STARSHIP_VERSION" _starship_ok _starship
    passo tema "tema do prompt" _tema_ok _tema
    passo zshrc "configuração do zsh" _zshrc_ok _zshrc
    passo tmux-conf "configuração do tmux" _tmux_ok _tmux
    if [ "$OPT_SET_DEFAULT_SHELL" -eq 1 ]; then
        passo shell-padrao "zsh como shell de login" _shell_padrao_ok _shell_padrao
    fi
}
