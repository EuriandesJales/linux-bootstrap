for _l in ambiente manifest arquivos; do . "$RAIZ/devbox/lib/$_l.sh" || exit 1; done
. "$RAIZ/devbox/modules/editor.sh" || exit 1

test_nvim_version_ok() {
    assert_status 0 nvim_version_ok 'NVIM v0.12.2' 0.12.0
    assert_status 0 nvim_version_ok 'NVIM v0.13.0-dev+12' 0.12.0
    assert_status 1 nvim_version_ok 'NVIM v0.10.4' 0.12.0
    assert_status 1 nvim_version_ok '' 0.12.0
}

test_lsp_lock_has_integrity() {
    python3 - "$RAIZ/devbox/lsp/package-lock.json" <<'P' || _falha "lockfile inválido"
import json, sys
pacotes = json.load(open(sys.argv[1]))["packages"]
sem = [n for n, p in pacotes.items() if "resolved" in p and not p.get("integrity")]
assert not sem, sem
assert pacotes["node_modules/@ansible/ansible-language-server"]["version"] == "26.6.0"
P
}

test_adota_pasta_backs_up_only_once() {
    mkdir -p "$HOME/.cache/nvim"
    echo meu > "$HOME/.cache/nvim/arquivo"
    adota_pasta "$HOME/.cache/nvim"
    assert_no_file "$HOME/.cache/nvim"
    mkdir "$HOME/.cache/nvim"
    adota_pasta "$HOME/.cache/nvim"
    assert_file "$HOME/.cache/nvim"
    assert_eq 1 "$(manifest_list backup | wc -l)"
}
