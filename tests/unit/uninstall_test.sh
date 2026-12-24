. "$RAIZ/devbox/bin/devbox" || exit 1

# Máquina falsa com um pouco de cada coisa instalada pelo devbox.
_instalado() {
    OPT_KEEP='' OPT_YES=1 OPT_DRY_RUN=0 DEVBOX_ACTION=uninstall
    : > chamadas
    printf '%s\n' bash ca-certificates curl git nodejs openssh-client python3 tmux zsh > instalados
    echo /bin/ash > shell-atual
    detect_family() { echo apk; }
    detect_privilege() { echo root; }
    pm_list() { LC_ALL=C sort instalados; }
    pm_installed() { grep -qxF "$1" instalados; }
    pm_remove() {
        echo "remove $*" >> chamadas
        local p
        for p in "$@"; do grep -vxF "$p" instalados > resto; mv resto instalados; done
    }
    muda_shell() { echo "shell $*" >> chamadas; echo "$2" > shell-atual; }
    getent() { echo "ana:x:$(id -u):0::$HOME:$(cat shell-atual)"; }

    C=$HOME/.devbox
    mkdir -p "$C/bin" "$C/opt/node" "$C/opt/nvim" "$C/zsh/plugins/a" "$HOME/.local/bin" "$HOME/projetos/x" \
        "$HOME/.local/share/nvim"
    touch "$HOME/.local/bin/uv" "$HOME/.zsh_history" "$C/opt/node/node" "$C/opt/nvim/nvim"
    ln -s "$C/opt/node/node" "$C/bin/node"
    ln -s "$C/opt/nvim/nvim" "$C/bin/nvim"
    manifest_add pkg tmux
    manifest_add pkg nodejs
    manifest_add dir "$C/opt/node"
    manifest_add dir "$C/opt/nvim"
    manifest_add dir "$C/zsh/plugins/a"
    manifest_add dir "$HOME/.local/share/nvim"
    echo ORIGINAL > "$HOME/.zshrc"
    echo novo > modelo
    write_managed modelo "$HOME/.zshrc"
    mkdir -p origem
    echo init > origem/init.lua
    copy_managed_dir origem "$HOME/.config/nvim"
}

test_removes_everything_and_restores_backup() {
    _instalado
    run_uninstall > saida 2>&1 || _falha "status $?" "$(cat saida)"
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
    assert_no_file "$HOME/.devbox"
    assert_no_file "$HOME/.config/nvim"
    assert_no_file "$HOME/.local/share/nvim"
    assert_eq 0 "$(ls -A "$HOME" | grep -c devbox-)"
    assert_contains "$(cat saida)" ".local/state/devbox/"
}

test_never_removes_protected() {
    _instalado
    manifest_remove pkg nodejs
    local p
    for p in git curl python3 openssh-client openssh-client-default ca-certificates bash; do manifest_add pkg $p; done
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_eq "remove tmux" "$(cat chamadas)"
    assert_file "$HOME/.local/bin/uv"
}

test_keep_preserves_item() {
    _instalado
    OPT_KEEP=node
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_file "$HOME/.devbox/opt/node/node"
    assert_file "$HOME/.devbox/bin/node"
    assert_eq "" "$(find "$HOME/.devbox/bin" -name nvim)"
    assert_eq "pkg	nodejs
dir	$HOME/.devbox/opt/node" "$(cat "$HOME/.devbox/manifest")"
    assert_eq "remove tmux" "$(cat chamadas)"
    OPT_KEEP=''
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_no_file "$HOME/.devbox"
    assert_contains "$(cat chamadas)" "remove nodejs"
}

test_keep_nvim_keeps_node() {
    _instalado
    OPT_KEEP=nvim
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_file "$HOME/.devbox/opt/node/node"
    assert_file "$HOME/.config/nvim/init.lua"
    assert_file "$HOME/.local/share/nvim"
}

test_keep_zsh_keeps_config_and_login_shell() {
    _instalado
    manifest_add pkg zsh
    manifest_add shell /bin/ash
    echo /bin/zsh > shell-atual
    OPT_KEEP=zsh
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_eq /bin/zsh "$(cat shell-atual)"
    assert_contains "$(cat "$HOME/.zshrc")" novo
    assert_eq 1 "$(manifest_list backup | wc -l)"
    assert_eq "/bin/ash" "$(manifest_list shell)"
}

test_items_of() {
    local c="$HOME/.devbox"
    detect_family() { echo apt; }
    assert_eq tmux "$(items_of pkg tmux)"
    assert_eq "node nvim" "$(items_of pkg nodejs)"
    assert_eq "node nvim" "$(items_of pkg npm)"
    assert_eq "node nvim" "$(items_of dir "$c/opt/node")"
    assert_eq nvim "$(items_of dir "$c/opt/nvim")"
    assert_eq nvim "$(items_of dir "$c/opt/lsp")"
    assert_eq nvim "$(items_of dir "$c/opt/tree-sitter")"
    assert_eq nvim "$(items_of dir "$c/opt/terraform-ls")"
    assert_eq nvim "$(items_of dir "$HOME/.config/nvim")"
    assert_eq nvim "$(items_of dir "$HOME/.local/state/nvim")"
    assert_eq nvim "$(items_of dir "$HOME/.cache/tree-sitter")"
    assert_eq "nvim rust" "$(items_of pkg gcc)"
    assert_eq "nvim rust" "$(items_of pkg build-base)"
    assert_eq nvim "$(items_of pkg ripgrep)"
    assert_eq zsh "$(items_of dir "$c/zsh/plugins/zsh-completions")"
    assert_eq zsh "$(items_of dir "$c/opt/starship")"
    assert_eq zsh "$(items_of file "$HOME/.zshrc")"
    assert_eq zsh "$(items_of file "$HOME/.config/starship.toml")"
    assert_eq zsh "$(items_of shell /bin/ash)"
    assert_eq tmux "$(items_of backup "$HOME/.tmux.conf|$HOME/.tmux.conf.devbox-bak.1")"
    assert_eq ansible "$(items_of dir "$c/uv-tools/ansible-lint")"
    assert_eq ansible "$(items_of dir "$c/uv-tools/ansible-core")"
    assert_eq ruff "$(items_of dir "$c/uv-tools/ruff")"
    assert_eq "ansible ruff tldr" "$(items_of dir "$c/uv-python")"
    assert_eq rust "$(items_of dir "$c/rust")"
    assert_eq terraform "$(items_of dir "$c/opt/terraform")"
    assert_eq pwsh "$(items_of dir "$c/opt/pwsh")"
    assert_eq nmap "$(items_of pkg arp-scan)"
    assert_eq "" "$(items_of pkg unzip)"
}

_nada_removido() {
    assert_eq "" "$(cat chamadas)"
    assert_file "$HOME/.devbox/opt/node/node"
    assert_file "$HOME/.config/nvim/init.lua"
    assert_contains "$(cat "$HOME/.zshrc")" novo
}

test_missing_manifest_aborts() {
    _instalado
    rm "$HOME/.devbox/manifest"
    local status=0
    run_uninstall > saida 2>&1 || status=$?
    assert_eq 1 "$status"
    assert_contains "$(cat saida)" "manifesto não encontrado"
    _nada_removido
}

test_corrupt_manifest_aborts() {
    _instalado
    cp "$HOME/.devbox/manifest" bom
    local linha status
    for linha in 'lixo' "dir	/etc" "dir	$HOME" "dir	$HOME/" "file	$HOME/../x" "dir	$HOME/." "dir	$HOME/./" \
        "backup	/etc/passwd|$HOME/a" "backup	$HOME/a|/etc/passwd" "backup	$HOME/a" "pkg	-o" "shell	zsh" \
        "dir	$HOME/.local" "dir	$HOME/.config" "dir	$HOME/.devbox"; do
        { cat bom; echo "$linha"; } > "$HOME/.devbox/manifest"
        status=0
        run_uninstall > saida 2>&1 || status=$?
        assert_eq 1 "$status"
        assert_contains "$(cat saida)" "manifesto inválido"
        _nada_removido
    done
}

test_never_touches_unlisted_paths() {
    _instalado
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_file "$HOME/projetos/x"
    assert_file "$HOME/.zsh_history"
}

test_edited_config_is_saved() {
    _instalado
    echo 'alias meu=1' >> "$HOME/.zshrc"
    mkdir -p "$HOME/.config/nvim/lua/plugins"
    echo meu > "$HOME/.config/nvim/lua/plugins/meu.lua"
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_contains "$(cat "$HOME"/.zshrc.devbox-editado.*)" "alias meu=1"
    assert_eq meu "$(cat "$HOME"/.config/nvim.devbox-editado.*/lua/plugins/meu.lua)"
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
}

test_shell_restored_before_zsh_removed() {
    _instalado
    manifest_add pkg zsh
    manifest_add shell /bin/sh
    echo /bin/zsh > shell-atual
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_contains "$(sed -n 1p chamadas)" "/bin/sh"
    assert_contains "$(sed -n 2p chamadas)" "zsh"
}

test_later_shell_choice_is_respected() {
    _instalado
    manifest_add pkg zsh
    manifest_add shell /bin/sh
    echo /bin/fish > shell-atual
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_eq /bin/fish "$(cat shell-atual)"
}

test_zsh_kept_if_user_login_shell() {
    _instalado
    manifest_add pkg zsh
    echo /bin/zsh > shell-atual
    run_uninstall > saida 2>&1 || _falha "status $?"
    assert_contains "$(cat saida)" "é o seu shell de login"
    assert_not_contains "$(cat chamadas)" zsh
}

test_zsh_kept_if_restore_fails() {
    _instalado
    manifest_add pkg zsh
    manifest_add shell /bin/sh
    echo /bin/zsh > shell-atual
    muda_shell() { return 1; }
    local status=0
    run_uninstall > saida 2>&1 || status=$?
    assert_eq 1 "$status"
    assert_not_contains "$(cat chamadas)" zsh
    assert_eq /bin/sh "$(manifest_list shell)"
}

test_zsh_kept_if_other_account_uses_it() {
    _instalado
    manifest_add pkg zsh
    getent() {
        echo "ana:x:$(id -u):0::$HOME:/bin/ash"
        [ $# -gt 1 ] || echo "bia:x:4242:0::/home/bia:/usr/bin/zsh"
    }
    run_uninstall > saida 2>&1 || _falha "status $?"
    assert_contains "$(cat saida)" bia
    assert_not_contains "$(cat chamadas)" zsh
}

test_package_failure_can_be_repeated() {
    _instalado
    eval "$(declare -f pm_remove | sed '1s/pm_remove/_remove_ok/')"
    pm_remove() { return 1; }
    local status=0
    run_uninstall > /dev/null 2>&1 || status=$?
    assert_eq 1 "$status"
    assert_file "$HOME/.devbox/manifest"
    assert_contains "$(manifest_list pkg)" tmux
    pm_remove() { _remove_ok "$@"; }
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_no_file "$HOME/.devbox"
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
}

test_without_yes_aborts_on_closed_stdin() {
    _instalado
    OPT_YES=0
    local status=0
    run_uninstall > saida 2>&1 < /dev/null || status=$?
    assert_eq 1 "$status"
    assert_contains "$(cat saida)" "--yes"
    _nada_removido
}

test_confirmation_answers() {
    _instalado
    OPT_YES=0
    local status=0
    echo n | run_uninstall > /dev/null 2>&1 || status=$?
    assert_eq 1 "$status"
    _nada_removido
    echo s | run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_no_file "$HOME/.devbox"
}

test_uninstall_dry_run_removes_nothing() {
    _instalado
    OPT_DRY_RUN=1 OPT_YES=0
    run_uninstall > saida 2>&1 < /dev/null || _falha "status $?"
    assert_contains "$(cat saida)" "[simulação] remover pacote tmux"
    assert_contains "$(cat saida)" "$HOME/.devbox/opt/node"
    assert_contains "$(cat saida)" "$HOME/.zshrc"
    _nada_removido
    assert_no_file "$HOME/.local/state/devbox"
}

test_uninstall_needs_privilege_for_packages() {
    _instalado
    detect_privilege() { echo none; }
    local status=0
    run_uninstall > /dev/null 2>&1 || status=$?
    assert_eq 77 "$status"
    _nada_removido
}

# Disco cheio: copiar falha, mover funciona.
test_edited_file_survives_full_disk() {
    _instalado
    echo EDITADO >> "$HOME/.zshrc"
    cp() { return 1; }
    run_uninstall > /dev/null 2>&1 || true
    assert_contains "$(cat "$HOME"/.zshrc*)" EDITADO
    assert_contains "$(cat "$HOME"/.zshrc*)" ORIGINAL
}

test_edited_file_survives_when_it_cannot_be_moved() {
    _instalado
    echo EDITADO >> "$HOME/.zshrc"
    # Disco cheio ou pasta protegida: nem copiar nem mover o arquivo editado funciona.
    cp() { return 1; }
    mv() { case "$1" in "$HOME/.zshrc") return 1 ;; esac; command mv "$@"; }
    local status=0
    run_uninstall > /dev/null 2>&1 || status=$?
    assert_eq 1 "$status"
    assert_contains "$(cat "$HOME/.zshrc")" EDITADO
    assert_eq 1 "$(manifest_list backup | wc -l)"
}

test_interrupted_uninstall_never_leaves_config_missing() {
    _instalado
    # Morre ao remover a primeira pasta depois do .zshrc.
    roda() { case "$*" in *"$HOME/.config/nvim"*) exit 130 ;; esac; "$@"; }
    (run_uninstall) > /dev/null 2>&1
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
}

test_file_created_after_interruption_is_kept() {
    _instalado
    rm "$HOME/.zshrc"
    manifest_remove file "$HOME/.zshrc"
    echo NOVO > "$HOME/.zshrc"
    run_uninstall > /dev/null 2>&1 || _falha "status $?"
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
    assert_eq NOVO "$(cat "$HOME"/.zshrc.devbox-editado.*)"
}

test_notes_and_swap_from_neovim_are_kept() {
    _instalado
    manifest_add dir "$HOME/.local/state/nvim"
    mkdir -p "$HOME/.local/share/nvim/scratch" "$HOME/.local/share/nvim/lazy/x" "$HOME/.local/state/nvim/swap"
    echo nota > "$HOME/.local/share/nvim/scratch/nota.md"
    run_uninstall > saida 2>&1 || _falha "status $?"
    assert_eq nota "$(cat "$HOME"/.local/share/nvim.devbox-editado.*/scratch/nota.md)"
    assert_eq scratch "$(ls "$HOME"/.local/share/nvim.devbox-editado.*)"
    assert_no_file "$HOME/.local/share/nvim"
    assert_eq "" "$(ls -d "$HOME"/.local/state/nvim* 2> /dev/null)"
    assert_contains "$(cat saida)" "nvim.devbox-editado"
}

test_missing_original_shell_falls_back() {
    _instalado
    manifest_add pkg zsh
    manifest_add shell /usr/bin/fish-que-nao-existe
    echo /bin/zsh > shell-atual
    run_uninstall > saida 2>&1 || _falha "status $?"
    assert_eq /bin/bash "$(cat shell-atual)"
    assert_contains "$(cat saida)" "fish-que-nao-existe"
}
