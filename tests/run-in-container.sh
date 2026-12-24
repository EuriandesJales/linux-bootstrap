#!/usr/bin/env bash
# Roda um teste de integração num container limpo.
# Uso: tests/run-in-container.sh IMAGEM SCRIPT
#   CONTAINER_CLI   docker ou podman (padrão: o que existir)
#   CONTAINER_ARGS  argumentos extras do "run", separados por espaço
#   TEST_PREP       script executado antes, dentro do container (proxy, espelhos)
set -u

if [ $# -ne 2 ]; then
    echo "Uso: $0 IMAGEM SCRIPT" >&2
    exit 64
fi
RAIZ=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
imagem=$1
script=$(realpath "$2")
script=${script#"$RAIZ"/}

cli=${CONTAINER_CLI:-}
for candidato in docker podman; do
    [ -n "$cli" ] || ! command -v "$candidato" >/dev/null || cli=$candidato
done
[ -n "$cli" ] || { echo "preciso de docker ou podman" >&2; exit 1; }

extras=()
read -ra extras <<<"${CONTAINER_ARGS:-}"
[ -z "${TEST_PREP:-}" ] || extras+=(-v "$(realpath "$TEST_PREP"):/prep.sh:ro")

echo "== $imagem: $script"
# shellcheck disable=SC2016  # quem expande $1 é o sh do container
"$cli" run --rm -v "$RAIZ:/src:ro" "${extras[@]}" "$imagem" \
    sh -c 'if [ -f /prep.sh ]; then . /prep.sh; fi; exec sh "/src/$1"' _ "$script" </dev/null
