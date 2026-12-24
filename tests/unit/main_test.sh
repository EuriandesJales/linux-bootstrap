. "$RAIZ/devbox/bin/devbox" || exit 1

# Módulos de mentira no lugar dos reais.
_modulos_falsos() {
    DEVBOX_DIR=$PWD/falso
    mkdir -p falso/modules falso/pins
    echo 'X_VERSION=1' > falso/pins/versions.env
    cat > falso/modules/ruim.sh <<'F'
_nunca() { return 1; }
module_ruim_install() { passo ferramenta-ruim "instalar ruim" _nunca _nunca; }
F
    cat > falso/modules/bom.sh <<'F'
_tem_bom() { [ -e "$HOME/bom" ]; }
_faz_bom() { touch "$HOME/bom"; }
module_bom_install() { passo bom "instalar bom" _tem_bom _faz_bom; }
F
    cat > falso/modules/opcional.sh <<'F'
module_opcional_install() { MISSING_OPTIONAL='byobu arp-scan'; }
F
    detect_family() { echo apt; }
    detect_privilege() { echo root; }
}

test_failed_step_sets_exit_1() {
    _modulos_falsos
    local saida status=0
    saida=$(DEVBOX_MODULES='ruim bom' main --yes 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "Resumo"
    assert_contains "$saida" "ferramenta-ruim"
    assert_contains "$saida" "$HOME/.local/state/devbox/"
    assert_file "$HOME/bom"
}

test_optional_missing_does_not_fail() {
    _modulos_falsos
    local saida status=0
    saida=$(DEVBOX_MODULES='opcional' main --yes 2>&1) || status=$?
    assert_eq 0 "$status"
    assert_contains "$saida" "byobu arp-scan"
}

test_unknown_module_fails() {
    _modulos_falsos
    local saida status=0
    saida=$(DEVBOX_MODULES='nao-existe bom' main --yes 2>&1) || status=$?
    assert_eq 1 "$status"
    assert_contains "$saida" "nao-existe"
    assert_file "$HOME/bom"
}

test_warns_when_run_with_sudo() {
    _modulos_falsos
    local saida
    saida=$(SUDO_USER=ana DEVBOX_EUID=0 DEVBOX_MODULES='bom' main --yes 2>&1)
    assert_contains "$saida" "instalando para o root, não para ana"
    saida=$(DEVBOX_EUID=0 DEVBOX_MODULES='bom' main --yes 2>&1)
    assert_not_contains "$saida" "instalando para o root"
}

test_install_without_privilege_aborts_early() {
    _modulos_falsos
    detect_privilege() { echo none; }
    local status=0
    DEVBOX_MODULES='bom' main --yes >/dev/null 2>&1 || status=$?
    assert_eq 77 "$status"
    assert_no_file "$HOME/bom"
}

test_dry_run_lists_steps_and_changes_nothing() {
    _modulos_falsos
    local saida
    saida=$(DEVBOX_MODULES='bom' main --dry-run 2>&1) || _falha "status $?"
    assert_contains "$saida" "[simulação] instalar bom"
    assert_no_file "$HOME/bom"
    assert_no_file "$HOME/.local"
    assert_no_file "$HOME/.devbox"
}

test_pins_can_be_overridden() {
    _modulos_falsos
    echo 'X_VERSION=2' > outros.env
    cat > falso/modules/mostra.sh <<'F'
module_mostra_install() { echo "pin=$X_VERSION"; }
F
    assert_contains "$(DEVBOX_MODULES=mostra main --yes 2>&1)" "pin=1"
    assert_contains "$(DEVBOX_PINS=$PWD/outros.env DEVBOX_MODULES=mostra main --yes 2>&1)" "pin=2"
}

test_leftover_snapshot_is_settled_before_modules() {
    _modulos_falsos
    mkdir -p "$HOME/.devbox"
    echo git > "$HOME/.devbox/pacotes-antes"
    pm_list() { printf 'git\nliba\n'; }
    pm_manual() { :; }
    DEVBOX_MODULES='' main --yes > /dev/null 2>&1 || _falha "status $?"
    assert_eq liba "$(manifest_list dep)"
    assert_no_file "$HOME/.devbox/pacotes-antes"
}
