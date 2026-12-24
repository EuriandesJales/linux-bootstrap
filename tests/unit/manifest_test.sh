. "$RAIZ/devbox/lib/ambiente.sh" || exit 1
. "$RAIZ/devbox/lib/manifest.sh" || exit 1

test_devbox_home() {
    assert_eq "$HOME/.devbox" "$(devbox_home)"
    assert_eq /outro "$(DEVBOX_HOME=/outro devbox_home)"
}

test_manifest_add_is_idempotent() {
    manifest_add pkg tmux
    manifest_add pkg tmux
    manifest_add dir "$HOME/pasta com espaço"
    assert_eq 2 "$(wc -l <"$HOME/.devbox/manifest")"
    assert_status 0 manifest_has pkg tmux
    assert_status 1 manifest_has pkg tmu
    assert_status 1 manifest_has dep tmux
    assert_eq "$HOME/pasta com espaço" "$(manifest_list dir)"
}

test_manifest_remove() {
    manifest_add pkg tmux
    manifest_add pkg zsh
    manifest_remove pkg tmux
    assert_eq zsh "$(manifest_list pkg)"
    manifest_remove pkg zsh
    assert_eq "" "$(manifest_list pkg)"
    assert_status 0 manifest_remove pkg nunca-existiu
}

test_manifest_valid() {
    assert_status 1 manifest_valid
    manifest_add pkg tmux
    assert_status 0 manifest_valid
    printf 'linha sem tab\n' >> "$HOME/.devbox/manifest"
    assert_status 1 manifest_valid
}

test_manifest_valid_rejects_unknown_kind_and_empty_value() {
    mkdir -p "$HOME/.devbox"
    printf 'coisa\tx\n' > "$HOME/.devbox/manifest"
    assert_status 1 manifest_valid
    printf 'pkg\t\n' > "$HOME/.devbox/manifest"
    assert_status 1 manifest_valid
    : > "$HOME/.devbox/manifest"
    assert_status 1 manifest_valid
}
