. "$RAIZ/tests/lib/falsos.sh"
secoes_falsas
export BOOTSTRAP_TTY=1
# A enésima tela responde com resposta.N; sem o arquivo, a pessoa cancelou.
falso_script whiptail <<'F'
n=$(grep -c '^whiptail' "$CHAMADAS")
[ -e "$HOME/resposta.$n" ] || exit 1
cat "$HOME/resposta.$n" >&2
F

_responde() {
    local n=1 r
    for r in "$@"; do
        printf '%b' "$r" >"$HOME/resposta.$n"
        n=$((n + 1))
    done
}

_cancelou() {
    local saida
    saida=$(menu) || _falha "status $?"
    assert_contains "$saida" cancelado
    assert_eq "" "$(feitos)"
    assert_not_contains "$(chamadas)" sudo
    assert_no_file "$HOME/.local"
}
test_cancel_on_sections() { _cancelou; }
test_cancel_on_items() { _responde 'base\n' && _cancelou; }
test_cancel_on_confirmation() { _responde 'base\n' 'a_base\n' && _cancelou; }

test_nothing_selected() {
    _responde ''
    assert_contains "$(menu)" "nada a fazer"
}

test_all_items_unchecked() {
    _responde 'base\n' ''
    local saida
    saida=$(menu) || _falha "status $?"
    assert_contains "$saida" "nada a fazer"
}

test_unchecked_item_is_skipped() {
    _responde 'base\nkvm\n' 'b_base\n' 'a_kvm\nb_kvm\n' ''
    menu >/dev/null || _falha "status $?"
    assert_eq "feito.a_kvm feito.b_base feito.b_kvm " "$(feitos)"
}

test_screens_show_titles_and_defaults() {
    _responde 'base\n' 'a_base\n'
    menu >/dev/null
    assert_contains "$(chamadas)" "Ubuntu 24.04"
    assert_contains "$(chamadas)" "base Título base"
    assert_eq 1 "$(sed -n 1p "$CHAMADAS" | grep -o ' ON' | wc -l)"
    assert_eq 2 "$(sed -n 2p "$CHAMADAS" | grep -o ' ON' | wc -l)"
    assert_contains "$(tail -n +3 "$CHAMADAS")" "Item A de base"
}

test_base_is_asked_in_menu() {
    # shellcheck disable=SC2016
    echo 'item_a_devbox() { echo "$OPT_BASE_DEVBOX" >"$HOME/feito.base"; }
secao_devbox_itens() { echo "devbox_container|Container"; }
item_devbox_container_ok() { [ -e "$HOME/feito.base" ]; }
item_devbox_container() { item_a_devbox; }' >>"$HOME/secoes/devbox.sh"
    _responde 'devbox\n' 'devbox_container\n' 'alpine' ''
    menu >/dev/null || _falha "status $?"
    assert_eq alpine "$(cat "$HOME/feito.base")"
}

test_confirmation_screen_separates_what_is_ready() {
    touch "$HOME/feito.a_base"
    _responde 'base\n' 'a_base\nb_base\n'
    menu >/dev/null
    local tela
    tela=$(tail -n +3 "$CHAMADAS")
    assert_contains "$tela" 'Vou instalar:
  Item B de base
'
    assert_contains "$tela" 'Já prontos, nada muda neles:
  Item A de base'
}
test_menu_with_everything_ready_skips_confirmation() {
    touch "$HOME/feito.a_base"
    _responde 'base\n' 'a_base\n'
    assert_contains "$(menu)" 'já está pronto'
    assert_eq 2 "$(grep -c '^whiptail' "$CHAMADAS")"
}

# O printf do bash conta bytes: um título com acento empurraria a coluna do lado.
test_columns_line_up_with_accents() {
    # shellcheck disable=SC2030,SC2031
    export LC_ALL=C.UTF-8
    echo "secao_kvm_titulo='Titulo kvm'" >>"$HOME/secoes/kvm.sh"
    _responde ''
    menu >/dev/null
    assert_contains "$(chamadas)" "kvm Titulo kvm          resumo kvm"
    assert_contains "$(chamadas)" "kali Título kali         resumo kali"
}
