# Telas do menu, com whiptail. Cancelar em qualquer uma devolve status diferente de zero.
# shellcheck shell=bash

prepara_whiptail() {
    tem whiptail && return 0
    if [ "$OPT_DRY_RUN" -eq 1 ]; then
        erro "o menu precisa do whiptail, que não está instalado. Use --secoes=... com --dry-run."
        return 1
    fi
    info "instalando o whiptail, que desenha o menu..."
    if [ "$DISTRO" = arch ]; then
        # Sem -Syu: atualizar o sistema inteiro só depois da confirmação.
        pkg_instala libnewt
    else
        instala whiptail
    fi
    tem whiptail || {
        erro "não consegui instalar o whiptail. Use --secoes=... --yes."
        return 1
    }
}

# O whiptail desenha na saída padrão e responde na de erro: aqui elas são trocadas.
_whiptail() {
    whiptail --title "linux-bootstrap · $(nome_da_distro)" --ok-button Continuar --cancel-button Cancelar \
        "$@" 3>&1 1>&2 2>&3
}

escolhe_secoes() {
    local s t r marcada
    local -a linhas=()
    for s in $SECOES; do
        t="secao_${s}_titulo" r="secao_${s}_resumo"
        marcada=OFF
        [ "$s" != base ] || marcada=ON
        linhas+=("$s" "$(printf '%-19s %s' "${!t}" "${!r}")" "$marcada")
    done
    _whiptail --notags --separate-output --checklist "Espaço marca, Tab muda de botão, Enter confirma." 18 76 8 "${linhas[@]}"
}

# escolhe_itens SECAO
escolhe_itens() {
    local t="secao_$1_titulo" linha altura
    local -a linhas=()
    while IFS= read -r linha; do linhas+=("${linha%%|*}" "${linha#*|}" ON); done < <("secao_$1_itens")
    altura=$((${#linhas[@]} / 3))
    [ $altura -le 14 ] || altura=14
    _whiptail --notags --separate-output --checklist "${!t}: desmarque o que não quiser." $((altura + 8)) 76 $altura "${linhas[@]}"
}

confirma_no_menu() {
    local texto
    texto=$(printf '%s\n' "Vou instalar:" "" "${ESCOLHIDOS[@]#*|}" "" "$AVISO_DISTRO")
    whiptail --title "linux-bootstrap · $(nome_da_distro)" --yes-button Instalar --no-button Cancelar \
        --scrolltext --yesno "$texto" 20 76
}

pergunta_base_devbox() {
    _whiptail --notags --radiolist "Devbox: qual base para o container?" 10 76 2 \
        debian "Debian (recomendado)" ON alpine "Alpine (menor)" OFF
}
