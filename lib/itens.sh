# Seções e itens do menu. Cada arquivo de secoes/ define secao_N_titulo, secao_N_resumo e
# secao_N_itens (linhas "ID|Rótulo"); cada item define item_ID_ok e item_ID.
# shellcheck shell=bash

SECOES='base programacao aplicativos jogos kvm virtualbox kali devbox'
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

# Falta fazer algum dos itens escolhidos?
algum_pendente() {
    local linha
    for linha in "${ESCOLHIDOS[@]}"; do
        linha=${linha#* }
        "item_${linha%%|*}_ok" >/dev/null 2>&1 || return 0
    done
    return 1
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
