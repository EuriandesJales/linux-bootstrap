# Neovim com LazyVim, parsers do treesitter e servidores de linguagem.
# shellcheck shell=bash

PARSERS_ESSENCIAIS='bash hcl json lua markdown powershell python terraform yaml'
LSP_COMANDOS='ansible-language-server bash-language-server docker-compose-langserver docker-langserver
    pyright pyright-langserver vscode-json-language-server yaml-language-server'

# nvim_version_ok TEXTO MINIMA: TEXTO é a primeira linha de `nvim --version`.
nvim_version_ok() {
    local versao=${1#NVIM }
    [ -n "$versao" ] && version_ge "$versao" "$2"
}

# Passa a cuidar de uma pasta do usuário: guarda a que existia e registra no manifesto.
adota_pasta() {
    backup_if_exists "$1" && manifest_add dir "$1"
}

_pastas_nvim() {
    printf '%s\n' "$HOME/.local/share/nvim" "$HOME/.local/state/nvim" "$HOME/.cache/nvim" "$HOME/.cache/tree-sitter"
}

_nvim_ok() {
    if [ "$(detect_family)" = apt ]; then archive_current nvim "$NVIM_VERSION" || return 1; fi
    tem nvim && nvim_version_ok "$(nvim --version | head -n 1)" "$NVIM_MIN"
}
_nvim() {
    if [ "$(detect_family)" = apk ]; then
        pkg_install neovim || return 1
        nvim_version_ok "$(nvim --version | head -n 1)" "$NVIM_MIN" && return 0
        erro "o Neovim desta versão do Alpine é antigo: preciso do $NVIM_MIN ou mais novo"
        return 1
    fi
    install_archive nvim "$NVIM_VERSION" \
        "https://github.com/neovim/neovim/releases/download/v$NVIM_VERSION/nvim-linux-x86_64.tar.gz" \
        "$NVIM_SHA256" 1 &&
        link_bin "$(devbox_home)/opt/nvim/bin/nvim" nvim
}

# O nvim-treesitter compila os parsers com este comando; o do Debian e do Ubuntu é antigo demais.
_tree_sitter_ok() {
    if [ "$(detect_family)" = apk ]; then
        pkg_ready tree-sitter
    else
        archive_current tree-sitter "$TREE_SITTER_VERSION" && tree-sitter --version
    fi
}
_tree_sitter() {
    if [ "$(detect_family)" = apk ]; then
        pkg_install tree-sitter
        return
    fi
    local pasta
    pasta="$(devbox_home)/opt/tree-sitter"
    manifest_add dir "$pasta"
    rm -rf "$pasta"
    fetch_verified \
        "https://github.com/tree-sitter/tree-sitter/releases/download/v$TREE_SITTER_VERSION/tree-sitter-linux-x64.gz" \
        "$TREE_SITTER_SHA256" "$pasta/tree-sitter.gz" &&
        gunzip "$pasta/tree-sitter.gz" &&
        chmod +x "$pasta/tree-sitter" &&
        link_bin "$pasta/tree-sitter" tree-sitter &&
        echo "$TREE_SITTER_VERSION" >"$pasta/.versao"
}

_terraform_ls_ok() { archive_current terraform-ls "$TERRAFORM_LS_VERSION" && tem terraform-ls; }
_terraform_ls() {
    install_archive terraform-ls "$TERRAFORM_LS_VERSION" \
        "https://releases.hashicorp.com/terraform-ls/$TERRAFORM_LS_VERSION/terraform-ls_${TERRAFORM_LS_VERSION}_linux_amd64.zip" \
        "$TERRAFORM_LS_SHA256" 0 &&
        link_bin "$(devbox_home)/opt/terraform-ls/terraform-ls" terraform-ls
}

_lsp_ok() {
    local comando
    cmp -s "$DEVBOX_DIR/lsp/package-lock.json" "$(devbox_home)/opt/lsp/package-lock.json" || return 1
    for comando in $LSP_COMANDOS; do tem "$comando" || return 1; done
}
_lsp() {
    local opt novo comando
    opt="$(devbox_home)/opt"
    novo="$opt/.lsp.novo"
    rm -rf "$novo"
    mkdir -p "$novo" && cp "$DEVBOX_DIR/lsp/package.json" "$DEVBOX_DIR/lsp/package-lock.json" "$novo/" || return 1
    if ! roda env npm_config_cache="$(devbox_home)/cache/npm" \
        npm --prefix "$novo" ci --ignore-scripts --no-audit --no-fund; then
        rm -rf "$novo"
        return 1
    fi
    manifest_add dir "$opt/lsp"
    rm -rf "$opt/lsp" && mv "$novo" "$opt/lsp" || return 1
    for comando in $LSP_COMANDOS; do
        link_bin "$opt/lsp/node_modules/.bin/$comando" "$comando"
    done
}

_config_nvim_ok() {
    managed_dir_current "$DEVBOX_DIR/dotfiles/nvim" "$HOME/.config/nvim" || return 1
    local pasta
    while IFS= read -r pasta; do manifest_has dir "$pasta" || return 1; done < <(_pastas_nvim)
}
_config_nvim() {
    local pasta
    copy_managed_dir "$DEVBOX_DIR/dotfiles/nvim" "$HOME/.config/nvim" || return 1
    while IFS= read -r pasta; do adota_pasta "$pasta" || return 1; done < <(_pastas_nvim)
}

# Compara com o lockfile em uso, não com o do repositório: se você atualizou os plugins com
# :Lazy update, eles continuam atualizados.
_plugins_nvim_ok() {
    local nome commit n=0
    while read -r nome commit; do
        clone_current "$commit" "$HOME/.local/share/nvim/lazy/$nome" || return 1
        n=$((n + 1))
    done < <(sed -n 's/^ *"\([^"]*\)": {.*"commit": "\([0-9a-f]*\)".*/\1 \2/p' "$HOME/.config/nvim/lazy-lock.json")
    [ $n -gt 0 ]
}
_plugins_nvim() {
    rm -rf "$HOME/.cache/tree-sitter/lock"
    # Baixar os plugins já dispara a compilação dos parsers, e o Neovim precisa ficar aberto até
    # ela acabar. Se algum parser faltar, quem acusa e tenta de novo é o passo seguinte.
    roda nvim --headless '+Lazy! restore' -c "luafile $HOME/.config/nvim/parsers.lua"
    return 0
}

_parsers_ok() {
    local parser
    for parser in $PARSERS_ESSENCIAIS; do
        [ -f "$HOME/.local/share/nvim/site/parser/$parser.so" ] || return 1
    done
}
_parsers() {
    # Travas de uma compilação interrompida fariam o tree-sitter esperar minutos.
    rm -rf "$HOME/.cache/tree-sitter/lock"
    roda nvim --headless -c "luafile $HOME/.config/nvim/parsers.lua"
}

module_editor_install() {
    passo nvim "Neovim" _nvim_ok _nvim
    passo tree-sitter "tree-sitter" _tree_sitter_ok _tree_sitter
    passo terraform-ls "servidor do Terraform" _terraform_ls_ok _terraform_ls
    passo servidores-lsp "servidores de linguagem" _lsp_ok _lsp
    passo config-nvim "configuração do LazyVim" _config_nvim_ok _config_nvim
    passo plugins-nvim "plugins do Neovim (pode levar alguns minutos)" _plugins_nvim_ok _plugins_nvim
    passo parsers-nvim "parsers do treesitter" _parsers_ok _parsers
    rm -rf "$(devbox_home)/cache"
}
