#!/usr/bin/env bash
# Prepara o computador depois da instalação: abre um menu e instala o que você marcar.
# Uso: ./bootstrap.sh   (veja as opções com --help)
set -u

BOOTSTRAP_DIR=$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)
export LOG_PASTA=linux-bootstrap
for _arquivo in devbox/lib/{log,ambiente,arquivos,passo}.sh lib/{itens,menu,sistema,pacotes,flatpak,snapshot}.sh; do
    # shellcheck source=/dev/null
    . "$BOOTSTRAP_DIR/$_arquivo" || exit 1
done

# shellcheck source=/dev/null
. "$BOOTSTRAP_DIR/devbox/pins/versions.env" && . "$BOOTSTRAP_DIR/lib/versoes.env" || exit 1

ajuda() {
    cat <<EOF
Uso: ./bootstrap.sh [opções]

Sem opções, abre o menu. Espaço marca, Tab muda de botão e Enter confirma.

  --secoes=A,B         instala as seções sem abrir o menu
  --yes                não pede confirmação (só com --secoes)
  --dry-run            só mostra o que faria
  --sem-snapshot       não cria um snapshot do sistema antes de instalar
  --docker-group       põe você no grupo docker (equivale a dar acesso de root)
  --permitir-kernel    deixa o VirtualBox atualizar o kernel mesmo com GPU NVIDIA
  --base-devbox=BASE   base do container do devbox: debian (padrão) ou alpine
  --help               mostra esta ajuda

Seções:
  base          git, compiladores, Flatpak, zsh, tmux e outros
  video         driver da NVIDIA, se houver uma placa, e codecs
  programacao   VS Code, GitHub CLI, Wireshark e Docker
  aplicativos   navegadores, mensagens, música, vídeo, LibreOffice, Obsidian e outros
  jogos         Steam com controles, Heroic, Lutris, ProtonUp-Qt, Hydra e Wine
  kvm           QEMU, libvirt e virt-manager
  virtualbox    VirtualBox
  kali          baixa e cria a máquina virtual do Kali Linux (cerca de 4 GB)
  devbox        terminal de desenvolvimento num container
EOF
}

_uso_invalido() {
    printf '%s\n' "$1" "Veja as opções com --help." >&2
    return 64
}

# shellcheck disable=SC2034  # as opções também são lidas pelas seções
le_opcoes() {
    ACAO=instalar SECOES_ESCOLHIDAS=''
    OPT_YES=0 OPT_DRY_RUN=0 OPT_SNAPSHOT=1 OPT_DOCKER_GROUP=0 OPT_PERMITIR_KERNEL=0 OPT_BASE_DEVBOX=''
    local s com_secoes=0
    while [ $# -gt 0 ]; do
        case "$1" in
            --secoes=*)
                com_secoes=1
                for s in $(tr ',' ' ' <<<"${1#*=}"); do
                    case " $SECOES " in
                        *" $s "*) SECOES_ESCOLHIDAS+=" $s" ;;
                        *)
                            _uso_invalido "Seção desconhecida: $s. Existem: $SECOES"
                            return
                            ;;
                    esac
                done
                ;;
            --yes) OPT_YES=1 ;;
            --dry-run) OPT_DRY_RUN=1 ;;
            --sem-snapshot) OPT_SNAPSHOT=0 ;;
            --docker-group) OPT_DOCKER_GROUP=1 ;;
            --permitir-kernel) OPT_PERMITIR_KERNEL=1 ;;
            --base-devbox=debian | --base-devbox=alpine) OPT_BASE_DEVBOX=${1#*=} ;;
            --help | -h) ACAO=ajuda ;;
            *)
                _uso_invalido "Opção desconhecida: $1"
                return
                ;;
        esac
        shift
    done
    [ "$ACAO" = instalar ] || return 0
    if [ -z "$SECOES_ESCOLHIDAS" ] && { [ $com_secoes -eq 1 ] || [ $OPT_YES -eq 1 ]; }; then
        _uso_invalido "Diga o que instalar, por exemplo --secoes=base,kvm"
    fi
}

tem_terminal() { [ -n "${BOOTSTRAP_TTY:-}" ] || { [ -t 0 ] && [ -t 2 ]; }; }

# Os módulos do kernel em uso somem quando o pacote dele é atualizado.
_kernel_presente() { [ -d "${MODULOS:-/usr/lib/modules}/$(uname -r)" ]; }

confere_maquina() {
    if [ "${BOOTSTRAP_EUID:-$(id -u)}" -eq 0 ]; then
        erro "rode com o seu usuário, sem sudo. O script pede a senha quando precisar."
        return 77
    fi
    if [ "$(uname -m)" != x86_64 ]; then
        erro "só funciona em computadores x86_64; este é $(uname -m)."
        return 69
    fi
    DISTRO=$(detecta_distro) || {
        erro "distribuição não suportada. Funciona em openSUSE, Ubuntu, Pop!_OS, Arch e CachyOS."
        return 69
    }
    # shellcheck source=/dev/null
    . "$BOOTSTRAP_DIR/distros/$DISTRO.sh"
    KERNEL_PRESENTE=0
    ! _kernel_presente || KERNEL_PRESENTE=1
}

# Preenche ESCOLHIDOS com linhas "SECAO ID|Rótulo". Status 1: a pessoa cancelou.
escolhe() {
    local s ids linha
    ESCOLHIDOS=()
    if [ -n "$SECOES_ESCOLHIDAS" ]; then
        for s in $SECOES; do
            case " $SECOES_ESCOLHIDAS " in *" $s "*) ;; *) continue ;; esac
            while IFS= read -r linha; do ESCOLHIDOS+=("$s $linha"); done < <("secao_${s}_itens")
        done
        return 0
    fi
    prepara_whiptail || return 2
    SECOES_ESCOLHIDAS=$(escolhe_secoes) || return 1
    for s in $SECOES_ESCOLHIDAS; do
        ids=$(escolhe_itens "$s") || return 1
        if [ -z "$OPT_BASE_DEVBOX" ] && grep -qx devbox_container <<<"$ids"; then
            OPT_BASE_DEVBOX=$(pergunta_base_devbox) || return 1
        fi
        while IFS= read -r linha; do
            grep -qxF -- "${linha%%|*}" <<<"$ids" && ESCOLHIDOS+=("$s $linha")
        done < <("secao_${s}_itens")
    done
    return 0
}

confirma() {
    if [ $PELO_MENU -eq 1 ]; then
        confirma_no_menu
        return
    fi
    local resposta
    texto_da_confirmacao
    read -rp "Continuar? [s/N] " resposta
    [[ $resposta == [sS]* ]]
}

resumo() {
    local linha
    [ "$KERNEL_PRESENTE" -eq 0 ] || _kernel_presente ||
        anota "O kernel foi atualizado. Reinicie e rode de novo: até lá, KVM, Docker e VirtualBox podem falhar."
    titulo "Resumo"
    ok "prontos: $PASSOS_OK"
    for linha in "${AVISOS[@]}"; do warn "$linha"; done
    if [ -n "$PASSOS_FALHOS" ]; then
        erro "falharam: $PASSOS_FALHOS"
        info "Rode o mesmo comando de novo para tentar só o que faltou."
    fi
    [ "$DEVBOX_LOG" = /dev/null ] || info "Log: $DEVBOX_LOG"
}

main() {
    local status=0
    le_opcoes "$@" || return
    if [ "$ACAO" = ajuda ]; then
        ajuda
        return
    fi
    confere_maquina || return
    PELO_MENU=0
    [ -n "$SECOES_ESCOLHIDAS" ] || PELO_MENU=1
    if ! tem_terminal && { [ $PELO_MENU -eq 1 ] || [ $((OPT_YES + OPT_DRY_RUN)) -eq 0 ]; }; then
        _uso_invalido "Sem terminal, use --secoes=... com --yes."
        return
    fi
    carrega_secoes || return 1

    escolhe || status=$?
    if [ $status -eq 1 ]; then
        info "cancelado; nada foi instalado."
        return 0
    fi
    [ $status -eq 0 ] || return 1
    if [ ${#ESCOLHIDOS[@]} -eq 0 ]; then
        info "nada a fazer: nenhum item marcado."
        return 0
    fi
    export PATH_ORIGINAL=$PATH
    PATH="$HOME/.local/bin:$PATH"
    if [ $OPT_DRY_RUN -eq 0 ]; then
        info "conferindo o que já está pronto..."
        separa_prontos
    fi
    if [ $((OPT_YES + OPT_DRY_RUN)) -eq 0 ]; then
        if [ ${#PENDENTES[@]} -eq 0 ]; then
            ok "tudo o que você escolheu já está pronto."
            return 0
        fi
        confirma || {
            info "cancelado; nada foi instalado."
            return 0
        }
    fi

    if [ $OPT_DRY_RUN -eq 0 ]; then
        mantem_sudo || return 77
        log_init || return 1
        if [ $OPT_SNAPSHOT -eq 1 ] && [ ${#PENDENTES[@]} -gt 0 ]; then
            snapshot_antes || return 1
        fi
    fi
    roda_escolhidos
    snapshot_depois
    [ $OPT_DRY_RUN -eq 1 ] || resumo
    [ -z "$PASSOS_FALHOS" ]
}

# Só executa quando chamado direto: os testes carregam este arquivo com `.`.
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    main "$@"
    exit
fi
