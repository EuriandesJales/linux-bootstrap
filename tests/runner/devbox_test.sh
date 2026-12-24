# Seção devbox num computador de verdade (o runner do GitHub). Uso: devbox_test.sh debian|alpine
# shellcheck shell=bash
# shellcheck source=/dev/null
. "$(dirname "$0")/../lib/assert.sh"
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "só roda no GitHub Actions" >&2; exit 2; }
BASE=$1
CASA="$HOME/.local/share/devbox-$BASE"
_menu() { "$RAIZ/bootstrap.sh" --secoes=devbox "--base-devbox=$BASE" --yes; }

test_devbox_section() {
    echo original >"$HOME/.zshrc"
    _menu || _falha "status $?" "$(tail -n 60 ~/.local/state/linux-bootstrap/*.log)"
}
test_tools_work_inside() {
    local saida
    saida=$(distrobox enter --no-tty "devbox-$BASE" -- zsh -ic 'command -v nvim uv; nvim --version | head -1' </dev/null 2>/dev/null)
    assert_contains "$saida" "$CASA"
    assert_contains "$saida" "NVIM v"
}
test_host_untouched() {
    assert_eq original "$(cat "$HOME/.zshrc")"
    assert_no_file "$HOME/.devbox"
}
test_second_run_changes_nothing() {
    assert_eq 2 "$(_menu | grep -c 'já pronto')"
}
test_undo() {
    desfazer_do_readme 'Container do devbox' | sed "s/devbox-debian/devbox-$BASE/" >/tmp/desfaz.sh
    assert_eq 2 "$(wc -l </tmp/desfaz.sh)"
    bash -e /tmp/desfaz.sh || _falha "o comando do README falhou"
    assert_eq '' "$(distrobox list | grep "devbox-$BASE")"
    assert_no_file "$CASA"
}

falhas=0
for t in test_devbox_section test_tools_work_inside test_host_untouched test_second_run_changes_nothing test_undo; do
    if ("$t"); then echo "PASS $t"; else echo "FAIL $t"; falhas=$((falhas + 1)); fi
done
[ "$falhas" -eq 0 ]
