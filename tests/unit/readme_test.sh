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
