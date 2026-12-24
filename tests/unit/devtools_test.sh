for _l in ambiente manifest arquivos; do . "$RAIZ/devbox/lib/$_l.sh" || exit 1; done

test_ja_existe_only_when_not_ours() {
    tem() { return 0; }
    assert_status 0 ja_existe terraform opt/terraform
    mkdir -p "$HOME/.devbox/opt/terraform"
    assert_status 1 ja_existe terraform opt/terraform
    tem() { return 1; }
    assert_status 1 ja_existe ruff uv-tools/ruff
}
