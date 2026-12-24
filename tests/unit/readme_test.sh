. "$RAIZ/devbox/lib/args.sh" || exit 1

test_readme_documents_every_flag() {
    local flag flags
    flags=$(usage | grep -oE '^ +--[a-z-]+(, --[a-z-]+)?' | grep -oE -- '--[a-z-]+')
    [ "$(echo "$flags" | wc -l)" -gt 10 ] || _falha "não achei as flags no usage"
    for flag in $flags; do
        grep -qF -- "\`$flag" "$RAIZ/README.md" || _falha "o README não explica $flag"
    done
}

test_readme_links_exist() {
    local link
    for link in $(grep -oE '\]\([^)#]+\)' "$RAIZ/README.md" | sed 's/^](//;s/)$//' | grep -v '^http'); do
        assert_file "$RAIZ/$link"
    done
}

test_readme_lists_every_flag_and_section() {
    local x ajuda
    ajuda=$(bash "$RAIZ/bootstrap.sh" --help)
    for x in $(grep -oE '^ +--[a-z-]+' <<<"$ajuda"); do
        grep -qF -- "\`$x" "$RAIZ/README.md" || _falha "o README não explica $x"
    done
    for x in base video programacao aplicativos jogos kvm virtualbox kali devbox; do
        grep -qF "\`$x\`" "$RAIZ/README.md" || _falha "o README não explica a seção $x"
    done
    assert_file "$RAIZ/docs/teste-menu.md"
}

# Todo repositório de fora que o menu acrescenta tem, em "Desfazer", o comando que o retira.
test_readme_undoes_every_repository() {
    local r repos desfazer
    desfazer=$(sed -n '/^### Desfazer/,/^## /p' "$RAIZ/README.md")
    repos=$(grep -ohE '^ *pkg_repo [a-z]+' "$RAIZ"/secoes/*.sh | awk '{ print $2 }')
    assert_contains "$repos" nvidia
    for r in $repos; do
        assert_contains "$desfazer" "\`sudo zypper removerepo $r\`"
    done
    assert_contains "$desfazer" "\`flatpak remote-delete --user flathub\`"
}
