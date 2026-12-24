# O devbox dentro de um container do Distrobox, com pasta pessoal própria.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_devbox_titulo='Devbox'
secao_devbox_resumo='terminal de desenvolvimento num container'
secao_devbox_itens() {
    cat <<'EOF'
distrobox|Podman e Distrobox
devbox_container|Container com o devbox (cerca de 3 GB)
EOF
}

# O Podman sem root precisa de uma faixa de UIDs e de GIDs para cada usuário.
_tem_faixa() { grep -q "^${USER:-$(usuario)}:" "$1" 2>/dev/null; }
item_distrobox_ok() {
    pacotes_ok podman distrobox && _tem_faixa "${SUBUID:-/etc/subuid}" && _tem_faixa "${SUBGID:-/etc/subgid}"
}
item_distrobox() {
    local inicio subuid=${SUBUID:-/etc/subuid} subgid=${SUBGID:-/etc/subgid}
    instala podman distrobox || return 1
    if ! _tem_faixa "$subuid" || ! _tem_faixa "$subgid"; then
        # Começa depois da última faixa em uso, para não dividir UIDs com outra pessoa.
        inicio=$(cat "$subuid" "$subgid" 2>/dev/null |
            awk -F: 'BEGIN { m = 100000 } $2 + $3 > m { m = $2 + $3 } END { print m }')
        roda sudo usermod --add-subuids "$inicio-$((inicio + 65535))" \
            --add-subgids "$inicio-$((inicio + 65535))" "${USER:-$(usuario)}"
    fi
}

_devbox_nome() { echo "devbox-${OPT_BASE_DEVBOX:-debian}"; }
_devbox_casa() { echo "$HOME/.local/share/$(_devbox_nome)"; }

# A marca só é gravada quando o devbox termina sem falhas.
item_devbox_container_ok() {
    [ -e "$(_devbox_casa)/.devbox-instalado" ] && tem podman && podman container exists "$(_devbox_nome)"
}

# O Distrobox 1.7 (Ubuntu 24.04) para na preparação do Alpine 3.24 ou mais novo: o chpasswd recusa a senha
# provisória que ele gera. Como faz o Distrobox 1.8, a recusa é ignorada, só durante a preparação.
_tolera_chpasswd() {
    mkdir -p "$1" &&
        printf '#!/bin/sh\n/usr/sbin/chpasswd "$@" || true\n' >"$1/.chpasswd-provisorio" &&
        chmod +x "$1/.chpasswd-provisorio" || return 1
    ajuste=(--pre-init-hooks "cp $1/.chpasswd-provisorio /usr/local/bin/chpasswd")
}

item_devbox_container() {
    local nome casa imagem versao repo=$BOOTSTRAP_DIR
    local -a ajuste=()
    nome=$(_devbox_nome) casa=$(_devbox_casa)
    case "$nome" in
        *alpine)
            imagem=docker.io/library/alpine:latest
            versao=$(distrobox version 2>/dev/null)
            version_ge "${versao##* }" 1.8 || _tolera_chpasswd "$casa" || return 1
            ;;
        *) imagem=docker.io/library/debian:stable ;;
    esac
    # Fora da pasta pessoal, o container vê os arquivos do computador em /run/host.
    case "$repo/" in "$HOME"/*) ;; *) repo="/run/host$repo" ;; esac
    export DBX_CONTAINER_MANAGER=podman
    mkdir -p "$casa" || return 1
    if ! podman container exists "$nome"; then
        roda distrobox create --yes --name "$nome" --image "$imagem" --home "$casa" "${ajuste[@]}" || return 1
        info "preparando o container..."
        if ! roda distrobox enter --no-tty "$nome" -- true; then
            # Sem isto, as próximas tentativas usariam o container quebrado. A pasta pessoal fica.
            roda podman rm -f "$nome"
            erro "o container não iniciou."
            return 1
        fi
        if [ ${#ajuste[@]} -gt 0 ]; then
            roda distrobox enter --no-tty "$nome" -- sudo rm -f /usr/local/bin/chpasswd
            rm -f "$casa/.chpasswd-provisorio"
        fi
    fi
    info "instalando o devbox no container; leva alguns minutos..."
    # PATH limpo: o do computador inclui ~/.local/bin, e o devbox acharia que já tem tudo.
    (
        set -o pipefail
        env -u LOG_PASTA distrobox enter --no-tty "$nome" -- \
            env PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
            sh "$repo/devbox.sh" --yes </dev/null 2>&1 | tee -a "$DEVBOX_LOG"
    ) || return 1
    touch "$casa/.devbox-instalado"
    anota "Devbox: entre com 'distrobox enter $nome -- zsh'. Ele tem pasta pessoal própria, em $casa."
}
