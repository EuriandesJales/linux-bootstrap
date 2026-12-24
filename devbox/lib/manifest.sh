# Manifesto: tudo que o devbox adicionou à máquina. O desinstalador só remove o que está aqui.
# Cada linha é "TIPO<TAB>VALOR":
#   pkg     pacote pedido pelo devbox          dir     pasta criada
#   dep     dependência trazida por um pacote  file    arquivo ou link criado
#   backup  CAMINHO|CÓPIA do arquivo original  shell   shell de login original
# shellcheck shell=bash

devbox_home() { echo "${DEVBOX_HOME:-$(resolve_home)/.devbox}"; }

_manifesto() { echo "$(devbox_home)/manifest"; }

manifest_has() {
    grep -qxF -- "$1"$'\t'"$2" "$(_manifesto)" 2>/dev/null || return 1
}

manifest_add() {
    manifest_has "$1" "$2" && return 0
    mkdir -p "$(devbox_home)" && printf '%s\t%s\n' "$1" "$2" >>"$(_manifesto)"
}

manifest_remove() {
    local arquivo
    arquivo=$(_manifesto)
    [ -f "$arquivo" ] || return 0
    # grep devolve 1 quando não sobra nenhuma linha; só 2 é erro.
    grep -vxF -- "$1"$'\t'"$2" "$arquivo" >"$arquivo.novo"
    [ $? -le 1 ] && mv "$arquivo.novo" "$arquivo"
}

manifest_list() {
    sed -n "s/^$1"$'\t'"//p" "$(_manifesto)" 2>/dev/null
}

# Falha se o manifesto não existe, está vazio ou tem alguma linha fora do formato.
manifest_valid() {
    local arquivo
    arquivo=$(_manifesto)
    [ -s "$arquivo" ] || return 1
    ! grep -qvE "^(pkg|dep|dir|file|backup|shell)"$'\t'".+" "$arquivo"
}
