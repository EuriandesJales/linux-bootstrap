# Pacotes do sistema (apk e apt). Só registra no manifesto o que ainda não existia.
# As funções pm_* falam com o gerenciador e são substituídas nos testes.
# shellcheck shell=bash

MISSING_OPTIONAL=${MISSING_OPTIONAL:-}
# Pacotes que a remoção nunca pode atingir, nem como dependência.
PKG_PROTEGIDOS=${PKG_PROTEGIDOS:-}
PM_ATUALIZADO=0

# Traduz um nome lógico para os nomes da distro. Status 1 se o pacote não existe nela.
pkg_name() {
    case "$(detect_family):$1" in
        apt:ssh) echo openssh-client ;;
        apk:ssh) echo openssh-client-default ;;
        *:python) echo python3 ;;
        apt:fd) echo fd-find ;;
        apt:xz) echo xz-utils ;;
        apt:compiler) echo gcc libc6-dev make ;;
        apk:compiler) echo build-base ;;
        apk:tree-sitter) echo tree-sitter-cli ;;
        apk:neovim | apk:nodejs | apk:npm | apk:shadow | apk:libgcc | apk:libstdc++) echo "$1" ;;
        *:git | *:curl | *:wget | *:unzip | *:ripgrep | *:fzf | *:tmux | *:htop | *:btop | *:zsh) echo "$1" ;;
        *:nmap | *:arp-scan | *:byobu | *:shellcheck | *:shfmt | *:ca-certificates | *:bash) echo "$1" ;;
        apk:fd | apk:xz) echo "$1" ;;
        *) return 1 ;;
    esac
}

# As opções de remoção valem mesmo que a configuração do usuário diga outra coisa.
_apt() {
    run_priv env LC_ALL=C DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=120 \
        -o APT::Get::Purge=false -o APT::Get::AutomaticRemove=false "$@" </dev/null
}

# Nomes que uma simulação do apt removeria.
_apt_sairiam() { sed -n 's/^\(Remv\|Purg\) \([^ ]*\).*/\2/p'; }

pm_installed() {
    case "$(detect_family)" in
        apk) apk info -e "$1" >/dev/null 2>&1 ;;
        *) [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null)" = installed ] ;;
    esac
}

# Todos os pacotes instalados, em ordem.
pm_list() {
    case "$(detect_family)" in
        apk) apk info 2>/dev/null ;;
        *) dpkg-query -W -f '${db:Status-Status} ${Package}\n' | sed -n 's/^installed //p' ;;
    esac | LC_ALL=C sort -u
}

# Pacotes escolhidos por alguém, e não trazidos como dependência.
pm_manual() {
    case "$(detect_family)" in
        apk) sed 's/[<>=~@].*//' /etc/apk/world 2>/dev/null ;;
        *) apt-mark showmanual 2>/dev/null ;;
    esac | sed 's/:.*//'
}

pm_install() {
    if [ "$(detect_family)" = apk ]; then
        roda run_priv apk add --update-cache "$@"
        return
    fi
    if [ "$PM_ATUALIZADO" -eq 0 ]; then
        roda _apt update || warn "não consegui atualizar a lista de pacotes"
        PM_ATUALIZADO=1
    fi
    roda _apt install -y --no-remove --no-install-recommends "$@"
}

pm_remove() {
    if [ "$(detect_family)" = apk ]; then
        roda run_priv apk del "$@"
    else
        roda _apt remove -y "$@"
    fi
}

# Nomes que sairiam ao remover os pacotes dados, incluindo quem depende deles.
# O apk nunca remove um pacote de que outro depende, então basta repetir os nomes.
pm_simulate_remove() {
    if [ "$(detect_family)" = apk ]; then
        printf '%s\n' "$@"
    else
        _apt -s remove "$@" 2>/dev/null | _apt_sairiam
    fi
}

# Dependências sem uso. É só uma simulação: o autoremove de verdade nunca é executado.
# O apk já remove as dependências sozinho.
pm_orphans() {
    [ "$(detect_family)" = apt ] || return 0
    _apt -s autoremove 2>/dev/null | _apt_sairiam
}

# Anota como dependência o que entrou desde a lista de antes. Roda também no começo de cada
# instalação, para o caso de a anterior ter sido morta antes de anotar.
pkg_concilia() {
    local antes nome manuais
    antes="$(devbox_home)/pacotes-antes"
    [ -f "$antes" ] || return 0
    manuais=$(pm_manual)
    while IFS= read -r nome; do
        manifest_has pkg "$nome" && continue
        # Pedido pelo usuário por conta própria: não é nosso.
        grep -qxF -- "$nome" <<<"$manuais" || manifest_add dep "$nome"
    done < <(pm_list | LC_ALL=C comm -13 "$antes" -)
    rm -f "$antes"
}

# Verdadeiro se todos os pacotes já estão instalados.
pkg_ready() {
    local logico nome nomes
    for logico in "$@"; do
        nomes=$(pkg_name "$logico") || return 1
        for nome in $nomes; do pm_installed "$nome" || return 1; done
    done
}

# pkg_install LOGICO...: instala o que falta e registra. Status 1 se algo não entrou.
pkg_install() {
    local logico nome nomes status=0 antes
    local -a faltam=()
    for logico in "$@"; do
        if ! nomes=$(pkg_name "$logico"); then
            warn "pacote sem equivalente nesta distro: $logico"
            status=1
            continue
        fi
        for nome in $nomes; do
            pm_installed "$nome" || faltam+=("$nome")
        done
    done
    [ ${#faltam[@]} -gt 0 ] || return $status

    # A lista de antes fica em disco: se a instalação for interrompida, a próxima
    # execução ainda descobre quais dependências entraram.
    antes="$(devbox_home)/pacotes-antes"
    mkdir -p "$(devbox_home)"
    if [ ! -f "$antes" ]; then
        pm_list >"$antes.novo"
        # Uma lista vazia faria tudo que há na máquina parecer trazido pelo devbox.
        if [ ! -s "$antes.novo" ]; then
            rm -f "$antes.novo"
            erro "não consegui listar os pacotes instalados"
            return 1
        fi
        mv "$antes.novo" "$antes" || return 1
    fi
    for nome in "${faltam[@]}"; do manifest_add pkg "$nome"; done

    # O apt não instala nada se um só pacote do grupo falhar: nesse caso, tenta um a um.
    if ! pm_install "${faltam[@]}" && [ ${#faltam[@]} -gt 1 ]; then
        for nome in "${faltam[@]}"; do pm_installed "$nome" || pm_install "$nome"; done
    fi

    for nome in "${faltam[@]}"; do
        pm_installed "$nome" && continue
        manifest_remove pkg "$nome"
        status=1
    done
    pkg_concilia
    return $status
}

# Igual a pkg_install, mas a falta só gera aviso.
pkg_install_optional() {
    local logico
    for logico in "$@"; do
        pkg_install "$logico" && continue
        warn "opcional não instalado: $logico"
        MISSING_OPTIONAL="${MISSING_OPTIONAL:+$MISSING_OPTIONAL }$logico"
    done
    return 0
}

_na_lista() {
    local procurado=$1 item
    shift
    for item in "$@"; do [ "$item" = "$procurado" ] && return 0; done
    return 1
}

# _atingidos_alheios ALVO... -- NOSSO...: simula a remoção dos alvos juntos e imprime os pacotes
# que sairiam sem poder. Uma simulação que não mostra os próprios alvos não prova nada.
_atingidos_alheios() {
    local nome sairiam manuais
    local -a alvos=()
    while [ "$1" != -- ]; do
        alvos+=("$1")
        shift
    done
    shift
    sairiam=$(pm_simulate_remove "${alvos[@]}")
    for nome in "${alvos[@]}"; do
        grep -qxF -- "$nome" <<<"$sairiam" || echo "simulação falhou"
    done
    manuais=$(pm_manual)
    # shellcheck disable=SC2086  # lista separada por espaços
    while IFS= read -r nome; do
        [ -n "$nome" ] || continue
        if _na_lista "$nome" $PKG_PROTEGIDOS; then
            echo "$nome"
        elif _na_lista "$nome" "$@"; then
            continue
        elif ! manifest_has dep "$nome" || grep -qxF -- "$nome" <<<"$manuais"; then
            echo "$nome"
        fi
    done <<<"$sairiam"
}

# Remove pacotes do devbox sem levar junto nada que o usuário tenha instalado.
pkg_remove_safe() {
    local nome alheios
    local -a pedidos=() remover orfaos
    for nome in "$@"; do pm_installed "$nome" && pedidos+=("$nome"); done

    # Se a remoção em conjunto atinge algo alheio, acrescenta um pacote por vez e deixa de fora os
    # que causam isso. Repete até o conjunto inteiro ser seguro.
    while [ ${#pedidos[@]} -gt 0 ] && [ -n "$(_atingidos_alheios "${pedidos[@]}" -- "${pedidos[@]}")" ]; do
        remover=()
        for nome in "${pedidos[@]}"; do
            alheios=$(_atingidos_alheios "${remover[@]}" "$nome" -- "${pedidos[@]}" | tr '\n' ' ')
            if [ -n "$alheios" ]; then
                warn "mantido: $nome (necessário para: ${alheios% })"
            else
                remover+=("$nome")
            fi
        done
        [ ${#remover[@]} -lt ${#pedidos[@]} ] || break
        pedidos=("${remover[@]}")
    done
    remover=("${pedidos[@]}")

    if [ ${#remover[@]} -gt 0 ]; then
        pm_remove "${remover[@]}" || return 1
        for nome in "${remover[@]}"; do manifest_remove pkg "$nome"; done
    fi

    # Dependências que ficaram sem uso, desde que tenham vindo com o devbox.
    while :; do
        orfaos=()
        while IFS= read -r nome; do
            # shellcheck disable=SC2086
            if manifest_has dep "$nome" && ! _na_lista "$nome" $PKG_PROTEGIDOS; then orfaos+=("$nome"); fi
        done < <(pm_orphans)
        [ ${#orfaos[@]} -gt 0 ] || break
        if [ -n "$(_atingidos_alheios "${orfaos[@]}" -- "${orfaos[@]}")" ]; then
            warn "mantidas algumas dependências, usadas por outros pacotes: ${orfaos[*]}"
            break
        fi
        pm_remove "${orfaos[@]}" || return 1
        for nome in "${orfaos[@]}"; do manifest_remove dep "$nome"; done
    done
}
