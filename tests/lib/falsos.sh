# Comandos falsos no começo do PATH. Cada chamada vira uma linha em $HOME/chamadas.
# shellcheck shell=bash

FALSOS="$HOME/falsos"
CHAMADAS="$HOME/chamadas"
export FALSOS CHAMADAS
mkdir -p "$FALSOS"
: >"$CHAMADAS"
PATH="$FALSOS:$PATH"

# falso_script NOME: corpo pela entrada padrão, executado depois de registrar a chamada.
falso_script() {
    {
        # shellcheck disable=SC2016  # quem expande é o comando falso
        printf '#!/usr/bin/env bash\necho "%s $*" >>"$CHAMADAS"\n' "$1"
        cat
    } >"$FALSOS/$1"
    chmod +x "$FALSOS/$1"
}

# falso NOME [STATUS] [SAIDA]
falso() {
    printf '%s' "${3:-}" >"$FALSOS/.$1.saida"
    # shellcheck disable=SC2016  # quem expande é o comando falso
    printf 'cat "$FALSOS/.%s.saida"\nexit %s\n' "$1" "${2:-0}" | falso_script "$1"
}

# sudo que registra e executa o comando.
falso_sudo() {
    falso_script sudo <<'F'
while [ "${1:-}" = -n ] || [ "${1:-}" = -v ]; do
    [ "$1" = -v ] && exit 0
    shift
done
"$@"
F
}

chamadas() { cat "$CHAMADAS"; }

# Nove seções de mentira, com os itens a_SECAO e b_SECAO, que registram a execução.
secoes_falsas() {
    mkdir -p "$HOME/secoes"
    local s
    for s in base video programacao aplicativos jogos kvm virtualbox kali devbox; do
        cat >"$HOME/secoes/$s.sh" <<F
secao_${s}_titulo='Título $s'
secao_${s}_resumo='resumo $s'
secao_${s}_itens() { printf 'a_$s|Item A de $s\nb_$s|Item B de $s\n'; }
item_a_${s}_ok() { [ -e "\$HOME/feito.a_$s" ]; }
item_a_$s() { [ -z "\${QUEBRA_A:-}" ] && touch "\$HOME/feito.a_$s"; }
item_b_${s}_ok() { [ -e "\$HOME/feito.b_$s" ]; }
item_b_$s() { touch "\$HOME/feito.b_$s"; }
F
    done
    printf 'ID=ubuntu\nPRETTY_NAME="Ubuntu 24.04"\n' >"$HOME/os"
    export BOOTSTRAP_SECOES="$HOME/secoes" OS_RELEASE_FILE="$HOME/os" BOOTSTRAP_EUID=1000
    falso_sudo
}
menu() { bash "$RAIZ/bootstrap.sh" "$@" 2>&1; }
feitos() { find "$HOME" -maxdepth 1 -name 'feito.*' -printf '%f\n' | sort | tr '\n' ' '; }

# Nenhum teste unitário pode chegar ao gerenciador de pacotes de verdade.
for _gerenciador in apt-get zypper pacman; do falso "$_gerenciador"; done
