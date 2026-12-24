# Apoio aos testes de integração, dentro do container. sh POSIX.
. /src/tests/lib/assert.sh

pacotes() {
    if command -v apk >/dev/null; then apk info 2>/dev/null; else dpkg-query -W -f '${db:Status-Status} ${Package}\n' | sed -n 's/^installed //p'; fi | LC_ALL=C sort
}

e_alpine() { command -v apk >/dev/null; }

# executa TESTE...: roda na ordem dada, no mesmo container. Falha se algum falhar.
executa() {
    _falhas=0
    for _t in "$@"; do
        _inicio=$(date +%s)
        if ("$_t") >/tmp/saida 2>&1; then
            echo "PASS $_t ($(($(date +%s) - _inicio))s)"
            grep '^SKIP' /tmp/saida
        else
            echo "FAIL $_t"
            tail -n 40 /tmp/saida | sed 's/^/    /'
            _falhas=$((_falhas + 1))
        fi
    done
    echo "$(($# - _falhas)) passaram, $_falhas falharam"
    [ "$_falhas" -eq 0 ]
}
