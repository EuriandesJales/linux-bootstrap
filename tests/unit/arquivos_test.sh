for _l in log ambiente manifest arquivos; do . "$RAIZ/devbox/lib/$_l.sh" || exit 1; done
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null

_conta() { find "$HOME" -maxdepth 1 -name "$1" | wc -l; }

test_backup_moves_original_and_records() {
    echo ORIGINAL > "$HOME/.zshrc"
    backup_if_exists "$HOME/.zshrc"
    assert_no_file "$HOME/.zshrc"
    local copia
    copia=$(manifest_list backup)
    assert_contains "$copia" "$HOME/.zshrc|$HOME/.zshrc.devbox-bak."
    assert_eq ORIGINAL "$(cat "${copia#*|}")"
}

test_backup_of_missing_path_is_noop() {
    backup_if_exists "$HOME/.zshrc"
    assert_no_file "$HOME/.devbox"
}

test_backup_keeps_symlink() {
    echo ORIGINAL > "$HOME/real"
    ln -s "$HOME/real" "$HOME/.zshrc"
    echo novo > origem
    write_managed origem "$HOME/.zshrc"
    assert_eq ORIGINAL "$(cat "$HOME/real")"
    restore_backup "$HOME/.zshrc"
    assert_eq "$HOME/real" "$(readlink "$HOME/.zshrc")"
}

test_second_write_makes_no_second_backup() {
    echo ORIGINAL > "$HOME/.zshrc"
    echo novo > origem
    write_managed origem "$HOME/.zshrc"
    write_managed origem "$HOME/.zshrc"
    assert_eq 1 "$(_conta '.zshrc.devbox-bak.*')"
    assert_eq ORIGINAL "$(cat "$HOME"/.zshrc.devbox-bak.*)"
    assert_eq "# devbox:managed
novo" "$(cat "$HOME/.zshrc")"
    assert_status 0 manifest_has file "$HOME/.zshrc"
}

test_restore_backup_restores_content() {
    echo ORIGINAL > "$HOME/.zshrc"
    echo novo > origem
    write_managed origem "$HOME/.zshrc"
    restore_backup "$HOME/.zshrc"
    assert_eq ORIGINAL "$(cat "$HOME/.zshrc")"
    assert_eq 0 "$(_conta '.zshrc.devbox-bak.*')"
    assert_eq "" "$(manifest_list backup)"
}

test_reinstall_preserves_user_edit() {
    echo novo > origem
    write_managed origem "$HOME/.zshrc"
    write_managed origem "$HOME/.zshrc"
    assert_eq 0 "$(_conta '.zshrc.devbox-editado.*')"
    echo 'minha linha' >> "$HOME/.zshrc"
    write_managed origem "$HOME/.zshrc" >/dev/null 2>&1
    assert_contains "$(cat "$HOME"/.zshrc.devbox-editado.*)" "minha linha"
    assert_not_contains "$(cat "$HOME/.zshrc")" "minha linha"
}

test_new_version_is_not_an_edit() {
    echo v1 > origem
    write_managed origem "$HOME/.zshrc"
    echo v2 > origem
    write_managed origem "$HOME/.zshrc"
    assert_contains "$(cat "$HOME/.zshrc")" v2
    assert_eq 0 "$(_conta '.zshrc.devbox-editado.*')"
}

_pasta_nvim() {
    mkdir -p origem/lua/plugins
    echo base > origem/init.lua
    echo plug > origem/lua/plugins/devbox.lua
    echo '{}' > origem/lazy-lock.json
    copy_managed_dir origem "$HOME/nvim"
}

test_copy_managed_dir_keeps_extra_files() {
    _pasta_nvim
    echo meu > "$HOME/nvim/lua/plugins/meu.lua"
    copy_managed_dir origem "$HOME/nvim"
    assert_eq meu "$(cat "$HOME/nvim/lua/plugins/meu.lua")"
    # Um arquivo a mais não é perdido na reinstalação, então não gera cópia.
    assert_eq 0 "$(_conta 'nvim.devbox-editado.*')"
    # Mas conta como edição na hora de apagar a pasta.
    assert_status 0 foi_editado "$HOME/nvim"
}

test_copy_managed_dir_saves_edited_file() {
    _pasta_nvim
    echo mudei >> "$HOME/nvim/init.lua"
    copy_managed_dir origem "$HOME/nvim" >/dev/null 2>&1
    assert_eq base "$(cat "$HOME/nvim/init.lua")"
    assert_contains "$(cat "$HOME"/nvim.devbox-editado.*/init.lua)" mudei
}

test_copy_managed_dir_backs_up_original() {
    mkdir "$HOME/nvim"
    touch "$HOME/nvim/ORIGINAL"
    _pasta_nvim
    assert_no_file "$HOME/nvim/ORIGINAL"
    assert_eq 1 "$(_conta 'nvim.devbox-bak.*')"
    copy_managed_dir origem "$HOME/nvim"
    assert_eq 1 "$(_conta 'nvim.devbox-bak.*')"
}

test_lockfile_change_is_not_edit() {
    _pasta_nvim
    assert_status 1 foi_editado "$HOME/nvim"
    echo mudou > "$HOME/nvim/lazy-lock.json"
    echo novo > "$HOME/nvim/lazyvim.json"
    assert_status 1 foi_editado "$HOME/nvim"
}

_sha() { sha256sum "$1" | cut -d' ' -f1; }

test_fetch_verified_ok() {
    echo dado > fonte
    fetch_verified "file://$PWD/fonte" "$(_sha fonte)" "$PWD/sub/destino"
    assert_eq dado "$(cat sub/destino)"
    assert_no_file sub/destino.part
}

test_fetch_verified_mismatch_leaves_nothing() {
    echo dado > fonte
    assert_status 1 fetch_verified "file://$PWD/fonte" "$(printf '%064d' 0)" "$PWD/destino" 2>/dev/null
    assert_no_file destino
    assert_no_file destino.part
}

test_install_archive_formats() {
    mkdir -p pacote/bin
    echo v1 > pacote/bin/prog
    tar czf a.tar.gz pacote
    tar cJf a.tar.xz pacote
    python3 -c "import zipfile; zipfile.ZipFile('a.zip','w').write('pacote/bin/prog','prog')"
    install_archive um 1 "file://$PWD/a.tar.gz" "$(_sha a.tar.gz)" 1
    install_archive dois 1 "file://$PWD/a.tar.xz" "$(_sha a.tar.xz)" 1
    install_archive tres 1 "file://$PWD/a.zip" "$(_sha a.zip)" 0
    assert_eq v1 "$(cat "$HOME/.devbox/opt/um/bin/prog")"
    assert_eq v1 "$(cat "$HOME/.devbox/opt/dois/bin/prog")"
    assert_eq v1 "$(cat "$HOME/.devbox/opt/tres/prog")"
    assert_status 0 archive_current um 1
    assert_status 1 archive_current um 2
    assert_status 1 archive_current nenhum 1
    assert_status 0 manifest_has dir "$HOME/.devbox/opt/um"
}

test_install_archive_bad_checksum_keeps_previous() {
    mkdir pacote
    echo v1 > pacote/prog
    tar czf a.tar.gz pacote
    install_archive prog 1 "file://$PWD/a.tar.gz" "$(_sha a.tar.gz)" 1
    assert_status 1 install_archive prog 2 "file://$PWD/a.tar.gz" "$(printf '%064d' 0)" 1 2>/dev/null
    assert_status 0 archive_current prog 1
    assert_eq v1 "$(cat "$HOME/.devbox/opt/prog/prog")"
}

test_install_archive_replaces_old_version() {
    mkdir pacote
    echo v1 > pacote/antigo
    tar czf 1.tar.gz pacote
    install_archive prog 1 "file://$PWD/1.tar.gz" "$(_sha 1.tar.gz)" 1
    mv pacote/antigo pacote/novo
    tar czf 2.tar.gz pacote
    install_archive prog 2 "file://$PWD/2.tar.gz" "$(_sha 2.tar.gz)" 1
    assert_file "$HOME/.devbox/opt/prog/novo"
    assert_no_file "$HOME/.devbox/opt/prog/antigo"
    assert_eq "opt/prog" "$(cd "$HOME/.devbox" && find opt -mindepth 1 -maxdepth 1)"
}

test_link_bin() {
    echo x > alvo
    link_bin "$PWD/alvo" prog
    link_bin "$PWD/alvo" prog
    assert_eq "$PWD/alvo" "$(readlink "$HOME/.devbox/bin/prog")"
}

_repo_git() {
    git init -q repo
    git -C repo -c user.name=t -c user.email=t@t commit -q --allow-empty -m um
    git -C repo tag v1
    git -C repo rev-parse HEAD
}

test_clone_pinned() {
    local commit
    commit=$(_repo_git)
    clone_pinned "file://$PWD/repo" v1 "$commit" "$HOME/.devbox/plug"
    assert_status 0 clone_current "$commit" "$HOME/.devbox/plug"
    assert_status 0 manifest_has dir "$HOME/.devbox/plug"
}

test_clone_pinned_rejects_other_commit() {
    _repo_git >/dev/null
    assert_status 1 clone_pinned "file://$PWD/repo" v1 "$(printf '%040d' 0)" "$HOME/.devbox/plug" 2>/dev/null
    assert_no_file "$HOME/.devbox/plug"
    assert_status 1 clone_current "$(printf '%040d' 0)" "$HOME/.devbox/plug"
}

test_restore_backup_never_nests_into_existing_dir() {
    mkdir "$HOME/nvim"
    touch "$HOME/nvim/ORIGINAL"
    backup_if_exists "$HOME/nvim"
    mkdir "$HOME/nvim"
    assert_status 1 restore_backup "$HOME/nvim" 2>/dev/null
    assert_eq "" "$(ls "$HOME/nvim")"
    assert_eq 1 "$(_conta 'nvim.devbox-bak.*')"
}

test_managed_current() {
    echo v1 > origem
    assert_status 1 managed_current origem "$HOME/.zshrc"
    write_managed origem "$HOME/.zshrc"
    assert_status 0 managed_current origem "$HOME/.zshrc"
    echo v2 > origem
    assert_status 1 managed_current origem "$HOME/.zshrc"
}

test_managed_dir_current() {
    _pasta_nvim
    assert_status 0 managed_dir_current origem "$HOME/nvim"
    echo meu > "$HOME/nvim/extra.lua"
    echo mudou > "$HOME/nvim/lazy-lock.json"
    assert_status 0 managed_dir_current origem "$HOME/nvim"
    echo v2 > origem/init.lua
    assert_status 1 managed_dir_current origem "$HOME/nvim"
}
