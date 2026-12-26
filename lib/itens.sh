# Seções e itens do menu. Cada arquivo de secoes/ define secao_N_titulo, secao_N_resumo e
# secao_N_itens (linhas "ID|Rótulo"); cada item define item_ID_ok e item_ID.
# shellcheck shell=bash

SECOES='base video programacao aplicativos jogos kvm virtualbox kali devbox'
AVISOS=()

# anota TEXTO: lembrete mostrado no resumo final, uma vez só.
anota() {
    local a
    for a in "${AVISOS[@]}"; do [ "$a" != "$1" ] || return 0; done
    AVISOS+=("$1")
}

carrega_secoes() {
    local s
    for s in $SECOES; do
        # shellcheck source=/dev/null
        . "${BOOTSTRAP_SECOES:-$BOOTSTRAP_DIR/secoes}/$s.sh" || return 1
    done
}

# roda_item ID RÓTULO
roda_item() { passo "$1" "$2" "item_$1_ok" "item_$1"; }

# Divide os rótulos dos itens escolhidos entre PRONTOS e PENDENTES. Só confere, sem pedir senha.
separa_prontos() {
    local linha
    PRONTOS=() PENDENTES=()
    for linha in "${ESCOLHIDOS[@]}"; do
        linha=${linha#* }
        if "item_${linha%%|*}_ok" >/dev/null 2>&1; then
            PRONTOS+=("${linha#*|}")
        else
            PENDENTES+=("${linha#*|}")
        fi
    done
}

texto_da_confirmacao() {
    printf 'Vou instalar:\n'
    printf '  %s\n' "${PENDENTES[@]}"
    [ ${#PRONTOS[@]} -eq 0 ] || {
        printf '\nJá prontos, nada muda neles:\n'
        printf '  %s\n' "${PRONTOS[@]}"
    }
    [ -z "$AVISO_DISTRO" ] || printf '\n%s\n' "$AVISO_DISTRO"
}

roda_escolhidos() {
    local linha secao atual='' item titulo_secao
    for linha in "${ESCOLHIDOS[@]}"; do
        secao=${linha%% *} item=${linha#* }
        if [ "$secao" != "$atual" ]; then
            titulo_secao="secao_${secao}_titulo"
            titulo "${!titulo_secao}"
            atual=$secao
        fi
        roda_item "${item%%|*}" "${item#*|}"
    done
}
