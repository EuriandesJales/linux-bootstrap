# Instalação de pacotes por nome genérico. Cada arquivo de distros/ define:
#   pkg_nome GENERICO      nomes na distro; "a|b" são alternativas; status 1 se desconhecido
#   pkg_tem NOME           já instalado?
#   pkg_disponivel NOME    existe nos repositórios?
#   pkg_lista_atualiza     atualiza a lista de pacotes
#   pkg_instala NOME...    instala
#   pkg_lista              nomes de tudo o que está instalado
#   pkg_remove NOME...     remove
#   pkg_simula NOME...     mostra o que a instalação mudaria, sem mudar
#   pkg_repo NOME URL URL_DA_CHAVE IMPRESSAO [PRIORIDADE]
#                          acrescenta um repositório de fora da distro, se ainda não existir.
#                          Só no openSUSE e no Ubuntu
#   AVISO_DISTRO           texto mostrado antes de confirmar
#   EXIGE_LISTA            1 se nada pode ser instalado quando a atualização falha
# shellcheck shell=bash

# Usado nos testes: toda distro precisa conhecer todos estes nomes.
# shellcheck disable=SC2034
PACOTES_GENERICOS='whiptail git gh curl wget gpg compiladores python flatpak zsh tmux micro alacritty fastfetch
    wireshark docker podman distrobox qemu libvirt virt-manager uefi tpm 7zip virtualbox libs32 wine winetricks steam-devices codecs'

LISTA_ATUALIZADA=0
LISTA_FALHOU=0
DISPENSADOS=''

# Status 1: a atualização falhou, e nesta distro não dá para instalar sem ela.
pkg_atualiza() {
    if [ $LISTA_ATUALIZADA -eq 0 ]; then
        LISTA_ATUALIZADA=1 LISTA_FALHOU=0
        pkg_lista_atualiza || {
            LISTA_FALHOU=1
            warn "não consegui atualizar a lista de pacotes. Veja o motivo no log."
        }
    fi
    [ $LISTA_FALHOU -eq 0 ] || [ "${EXIGE_LISTA:-0}" -eq 0 ] || {
        erro "a atualização do sistema falhou; instalar pacotes sem ela pode quebrá-lo. Rode 'sudo pacman -Syu' e tente de novo."
        return 1
    }
}

# _resolve "a|b": a alternativa instalada; senão, a primeira disponível; senão, a primeira.
_resolve() {
    local -a nomes
    local n
    IFS='|' read -ra nomes <<<"$1"
    if [ ${#nomes[@]} -gt 1 ]; then
        for n in "${nomes[@]}"; do pkg_tem "$n" && echo "$n" && return; done
        for n in "${nomes[@]}"; do pkg_disponivel "$n" && echo "$n" && return; done
    fi
    echo "${nomes[0]}"
}

# _faltam GENERICO...: nomes da distro que ainda não estão instalados.
_faltam() {
    local g n nomes
    for g in "$@"; do
        nomes=$(pkg_nome "$g") || {
            echo "$g"
            continue
        }
        for n in $nomes; do
            n=$(_resolve "$n")
            pkg_tem "$n" || echo "$n"
        done
    done
}

# pacotes_ok GENERICO...: todos instalados, ou dispensados por não existirem na distro.
pacotes_ok() {
    local g
    for g in "$@"; do
        case " $DISPENSADOS " in *" $g "*) continue ;; esac
        [ -z "$(_faltam "$g")" ] || return 1
    done
}

# instala GENERICO...: se o grupo falhar, tenta um a um, para um pacote ruim não travar os outros.
instala() {
    local n status=0
    local -a nomes
    [ -n "$(_faltam "$@")" ] || return 0
    pkg_atualiza || return 1
    mapfile -t nomes < <(_faltam "$@")
    [ ${#nomes[@]} -gt 0 ] || return 0
    pkg_instala "${nomes[@]}" && return 0
    [ ${#nomes[@]} -gt 1 ] || {
        erro "não consegui instalar: ${nomes[0]}"
        return 1
    }
    for n in "${nomes[@]}"; do
        pkg_tem "$n" || pkg_instala "$n" || {
            erro "não consegui instalar: $n"
            status=1
        }
    done
    return $status
}

# opcional GENERICO...: o que não existe na distro vira aviso, não falha.
opcional() {
    local g n status=0
    for g in "$@"; do
        [ -n "$(_faltam "$g")" ] || continue
        pkg_atualiza || return 1
        for n in $(_faltam "$g"); do
            if ! pkg_disponivel "$n"; then
                if [ $LISTA_FALHOU -eq 1 ]; then
                    erro "não consegui consultar os repositórios para instalar $g."
                    status=1
                    continue 2
                fi
                DISPENSADOS+=" $g"
                anota "$g não existe nos repositórios desta distribuição e ficou de fora."
                continue 2
            fi
        done
        instala "$g" || status=1
    done
    return $status
}

# item_pacotes ID GENERICO...: declara um item que só instala pacotes.
item_pacotes() {
    local id=$1
    shift
    eval "item_${id}_ok() { pacotes_ok $*; }; item_$id() { instala $*; }"
}
item_opcional() {
    local id=$1
    shift
    eval "item_${id}_ok() { pacotes_ok $*; }; item_$id() { opcional $*; }"
}

# baixa_chave URL IMPRESSAO DESTINO [--armor]: guarda em DESTINO só a chave pública que tem essa
# impressão digital. O arquivo baixado pode trazer outras, e elas não passam a ser aceitas.
baixa_chave() {
    local pasta status=0
    instala curl gpg && pasta=$(mktemp -d) || return 1
    if ! roda curl -fsSL --retry 3 --connect-timeout 30 -o "$pasta/baixadas" "$1"; then
        erro "não consegui baixar a chave $1"
        status=1
    else
        roda gpg --homedir "$pasta" --batch --no-autostart --import "$pasta/baixadas"
        gpg --homedir "$pasta" --batch --no-autostart ${4:+"$4"} --export "$2" >"$pasta/chave" 2>>"$DEVBOX_LOG"
        if [ -s "$pasta/chave" ]; then
            cp "$pasta/chave" "$3" || status=1
        else
            erro "a chave de $1 não é a esperada ($2)."
            status=1
        fi
    fi
    rm -rf "$pasta"
    return $status
}

# instala_deb URL SHA256
instala_deb() {
    local pasta status=0
    pasta=$(mktemp -d) || return 1
    chmod 755 "$pasta"
    fetch_verified "$1" "$2" "$pasta/pacote.deb" && pkg_instala "$pasta/pacote.deb" || status=1
    rm -rf "$pasta"
    return $status
}
