#!/usr/bin/env bash
# Roda os testes unitários: cada função test_* num subshell com HOME vazio.
# Uso: tests/run-unit.sh [ARQUIVO...]   (padrão: tests/unit/*_test.sh)
set -u

RAIZ=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
export RAIZ
arquivos=("$@")
[ $# -gt 0 ] || arquivos=("$RAIZ"/tests/unit/*_test.sh)

area=$(mktemp -d)
trap 'rm -rf "$area"' EXIT
passou=0
falhou=0

for arquivo in "${arquivos[@]}"; do
    caminho=$(realpath "$arquivo")
    testes=$(sed -n 's/^\(test_[A-Za-z0-9_]*\)().*/\1/p' "$arquivo")
    if [ -z "$testes" ]; then
        echo "FAIL $arquivo: nenhum teste encontrado"
        falhou=$((falhou + 1))
        continue
    fi
    for teste in $testes; do
        casa="$area/$teste"
        mkdir -p "$casa"
        # shellcheck disable=SC2016  # quem expande é o bash do teste
        if saida=$(
            cd "$casa" || exit 1
            env -u DEVBOX_HOME -u XDG_STATE_HOME -u XDG_CONFIG_HOME -u SUDO_USER HOME="$casa" \
                bash -c '. "$RAIZ/tests/lib/assert.sh"; . "$1" || exit 1; "$2"' _ "$caminho" "$teste" 2>&1 </dev/null
        ); then
            echo "PASS $teste"
            passou=$((passou + 1))
        else
            echo "FAIL $teste ($(basename "$arquivo"))"
            printf '%s\n' "$saida" | tail -n 20
            falhou=$((falhou + 1))
        fi
    done
done

echo "$passou passaram, $falhou falharam"
[ "$falhou" -eq 0 ]
