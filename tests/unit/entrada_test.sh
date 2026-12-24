# O bash lê scripts aos poucos: se o arquivo mudar no meio (git pull, por exemplo), nada do que
# foi acrescentado pode ser executado.
test_cli_survives_being_changed_while_running() {
    mkdir -p copia
    cp -r "$RAIZ/devbox" copia/
    cat > copia/devbox/modules/muda.sh <<'F'
module_muda_install() { echo 'echo INVASOR; "aspas abertas' >> "$DEVBOX_DIR/bin/devbox"; }
F
    local saida
    saida=$(DEVBOX_EUID=0 DEVBOX_MODULES=muda bash copia/devbox/bin/devbox --yes 2>&1) || _falha "status $?" "$saida"
    assert_not_contains "$saida" INVASOR
    assert_not_contains "$saida" "unexpected EOF"
}
