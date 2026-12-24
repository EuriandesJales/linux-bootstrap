# Execução de cada etapa: verifica, age, verifica de novo e anota falhas.
# shellcheck shell=bash

PASSOS_OK=0
PASSOS_FALHOS=''

# passo NOME DESCRICAO VERIFICA EXECUTA
# VERIFICA e EXECUTA são nomes de função. Uma falha não interrompe os passos seguintes.
passo() {
    local nome=$1 descricao=$2 verifica=$3 executa=$4
    if "$verifica" >/dev/null 2>&1; then
        PASSOS_OK=$((PASSOS_OK + 1))
        ok "$descricao: já pronto"
    elif [ "${OPT_DRY_RUN:-0}" -eq 1 ]; then
        printf '[simulação] %s\n' "$descricao"
    else
        info "$descricao..."
        if "$executa" && "$verifica" >/dev/null 2>&1; then
            PASSOS_OK=$((PASSOS_OK + 1))
            ok "$descricao"
        else
            PASSOS_FALHOS="${PASSOS_FALHOS:+$PASSOS_FALHOS }$nome"
            erro "falhou: $descricao"
        fi
    fi
    return 0
}
