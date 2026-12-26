. "$RAIZ/tests/lib/falsos.sh"
secoes_falsas

test_help_changes_nothing() {
    local s saida
    saida=$(menu --help) || _falha "status $?"
    for s in base video programacao aplicativos jogos kvm virtualbox kali devbox; do assert_contains "$saida" "$s"; done
    assert_eq "" "$(chamadas)"
}

test_refuses_root() {
    export BOOTSTRAP_EUID=0
    assert_status 77 menu --secoes=base --yes
}

test_unknown_distro() {
    echo 'ID=void' >"$HOME/os"
    assert_status 69 menu --secoes=base --yes
}

test_unknown_section() {
    assert_status 64 menu --secoes=base,xyz --yes
    assert_contains "$(menu --secoes=base,xyz --yes)" xyz
    assert_eq "" "$(feitos)"
}

test_unknown_flag_and_empty_sections() {
    assert_status 64 menu --nada
    assert_status 64 menu --secoes= --yes
    assert_status 64 menu --yes
}

test_without_terminal_asks_for_secoes() {
    assert_status 64 menu
    assert_contains "$(menu)" --secoes
}

test_sections_without_yes_need_terminal() {
    assert_status 64 menu --secoes=base
    assert_eq "" "$(feitos)"
}

test_runs_chosen_sections_in_order() {
    menu --secoes=kvm,base --yes >"$HOME/saida" || _falha "$(cat "$HOME/saida")"
    assert_eq "feito.a_base feito.a_kvm feito.b_base feito.b_kvm " "$(feitos)"
    assert_eq "== Título base == Título kvm " "$(grep '^== Tít' "$HOME/saida" | tr '\n' ' ')"
}

test_second_run_changes_nothing() {
    menu --secoes=base --yes >/dev/null
    assert_contains "$(menu --secoes=base --yes)" "Item A de base: já pronto"
}

test_failure_does_not_stop_others() {
    export QUEBRA_A=1
    local saida status=0
    saida=$(menu --secoes=base --yes) || status=$?
    assert_eq 1 "$status"
    assert_eq "feito.b_base " "$(feitos)"
    assert_contains "$saida" "falharam: a_base"
}

test_dry_run_writes_nothing() {
    local antes
    antes=$(find "$HOME" | sort)
    assert_contains "$(menu --secoes=base --dry-run)" "[simulação] Item A de base"
    assert_eq "$antes" "$(find "$HOME" | sort)"
    assert_eq "" "$(chamadas)"
}

test_log_goes_to_own_folder() {
    menu --secoes=base --yes >/dev/null
    assert_contains "$(cat "$HOME"/.local/state/linux-bootstrap/*.log)" "Item A de base"
    assert_no_file "$HOME/.local/state/devbox"
}

test_sudo_kept_alive_and_finished() {
    echo 'item_a_base() { sleep 1; touch "$HOME/feito.a_base"; }' >>"$HOME/secoes/base.sh"
    export SUDO_INTERVALO=0.2
    menu --secoes=base --yes >/dev/null || _falha "status $?"
    local n
    n=$(grep -c '^sudo -n true' "$CHAMADAS")
    [ "$n" -ge 2 ] || _falha "sudo não foi renovado" "$(chamadas)"
    sleep 0.6
    assert_eq "$n" "$(grep -c '^sudo -n true' "$CHAMADAS")"
}

test_sudo_refused_stops() {
    falso sudo 1
    assert_status 77 menu --secoes=base --yes
    assert_eq "" "$(feitos)"
}

# No openSUSE, sudo -v pede senha mesmo a quem tem NOPASSWD, por causa do targetpw.
test_nopasswd_is_not_asked_for_password() {
    falso_script sudo <<'F'
[ "$1" != -v ] || exit 1
[ "$1" != -n ] || shift
"$@"
F
    menu --secoes=base --yes >/dev/null || _falha "status $?"
    assert_eq "feito.a_base feito.b_base " "$(feitos)"
}

test_kernel_upgraded_during_run_asks_for_reboot() {
    export MODULOS="$HOME/modulos"
    mkdir -p "$MODULOS/$(uname -r)"
    assert_not_contains "$(menu --secoes=kvm --yes)" einicie
    # shellcheck disable=SC2016
    echo 'item_a_base() { rm -r "$MODULOS/$(uname -r)"; return 1; }' >>"$HOME/secoes/base.sh"
    assert_contains "$(menu --secoes=base --yes)" 'Reinicie e rode de novo'
}

# No terminal, sem --yes: a resposta vem pela entrada padrão.
_pergunta() { printf '%s\n' "$1" | BOOTSTRAP_TTY=1 menu --secoes="$2" --sem-snapshot; }

test_confirmation_separates_what_is_ready() {
    touch "$HOME/feito.a_base"
    local saida
    saida=$(_pergunta n base) || _falha "status $?"
    assert_contains "$saida" 'Vou instalar:
  Item B de base
'
    assert_contains "$saida" 'Já prontos, nada muda neles:
  Item A de base
'
    assert_eq "feito.a_base " "$(feitos)"
    assert_eq "" "$(chamadas)"
}
test_confirmation_without_ready_items_is_short() {
    assert_not_contains "$(_pergunta n base)" 'Já prontos'
}
test_confirmed_items_are_installed() {
    _pergunta s base >/dev/null || _falha "status $?"
    assert_eq "feito.a_base feito.b_base " "$(feitos)"
}
test_everything_ready_asks_nothing() {
    touch "$HOME/feito.a_base" "$HOME/feito.b_base"
    local saida
    saida=$(BOOTSTRAP_TTY=1 menu --secoes=base </dev/null) || _falha "status $?" "$saida"
    assert_contains "$saida" 'já está pronto'
    assert_eq "" "$(chamadas)"
}
# uv, tldr e ipython ficam em ~/.local/bin, que pode não estar no PATH de quem chama.
test_confirmation_sees_local_bin() {
    mkdir -p "$HOME/.local/bin"
    printf '#!/bin/sh\n' >"$HOME/.local/bin/so-aqui" && chmod +x "$HOME/.local/bin/so-aqui"
    echo 'item_a_base_ok() { tem so-aqui; }' >>"$HOME/secoes/base.sh"
    assert_contains "$(_pergunta n base)" 'Já prontos'
}
