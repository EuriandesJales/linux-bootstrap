PINS="$RAIZ/devbox/pins/versions.env"

test_pins_are_valid() {
    local nome valor n=0
    while IFS='=' read -r nome valor; do
        case "$nome" in '' | '#'*) continue ;; esac
        n=$((n + 1))
        case "$nome" in
            *_SHA256*) [[ $valor =~ ^[0-9a-f]{64}$ ]] || _falha "$nome inválido: $valor" ;;
            *_COMMIT) [[ $valor =~ ^[0-9a-f]{40}$ ]] || _falha "$nome inválido: $valor" ;;
            *) [ -n "$valor" ] || _falha "$nome vazio" ;;
        esac
    done <"$PINS"
    [ "$n" -gt 20 ] || _falha "só $n pins"
}
