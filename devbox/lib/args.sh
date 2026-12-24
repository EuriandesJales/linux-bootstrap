# Leitura dos argumentos de linha de comando.
# shellcheck shell=bash
# shellcheck disable=SC2034  # as variáveis OPT_* são lidas por outros arquivos

KEEP_ITEMS='node nmap ansible terraform pwsh agy shellcheck shfmt ruff rust tmux byobu zsh nvim htop tldr'

usage() {
    cat <<EOF
Uso: sh devbox.sh [opções]
     devbox check ARQUIVO

Instala a IDE de terminal (LazyVim, zsh, tmux e ferramentas) em Alpine, Debian e Ubuntu.

  --yes, --no-confirm    não faz perguntas (só --uninstall pede confirmação)
  --dry-run              só mostra o que faria
  --with-nmap            instala também nmap e arp-scan
  --with-byobu           instala também byobu
  --with-pwsh            instala também PowerShell e PSScriptAnalyzer
  --with-ai              instala também o Antigravity CLI (agy)
  --set-default-shell    torna o zsh o shell de login
  --nerd-font            usa ícones Nerd Font no prompt
  --uninstall            remove o que o devbox instalou
  --keep ITEM            com --uninstall, preserva um item (pode repetir)
  --help                 mostra esta ajuda

Itens de --keep: $KEEP_ITEMS
EOF
}

_uso_invalido() {
    printf '%s\n' "$1" "Veja as opções com --help." >&2
    return 64
}

parse_args() {
    DEVBOX_ACTION=install
    OPT_YES=0 OPT_DRY_RUN=0 OPT_KEEP='' OPT_FILE=''
    OPT_WITH_NMAP=0 OPT_WITH_BYOBU=0 OPT_WITH_PWSH=0 OPT_WITH_AI=0
    OPT_SET_DEFAULT_SHELL=0 OPT_NERD_FONT=0

    while [ $# -gt 0 ]; do
        case "$1" in
            --yes | --no-confirm) OPT_YES=1 ;;
            --dry-run) OPT_DRY_RUN=1 ;;
            --with-nmap) OPT_WITH_NMAP=1 ;;
            --with-byobu) OPT_WITH_BYOBU=1 ;;
            --with-pwsh) OPT_WITH_PWSH=1 ;;
            --with-ai) OPT_WITH_AI=1 ;;
            --set-default-shell) OPT_SET_DEFAULT_SHELL=1 ;;
            --nerd-font) OPT_NERD_FONT=1 ;;
            --uninstall) DEVBOX_ACTION=uninstall ;;
            --help | -h) DEVBOX_ACTION=help ;;
            --keep)
                case " $KEEP_ITEMS " in
                    *" ${2:-?} "*) OPT_KEEP="${OPT_KEEP:+$OPT_KEEP }$2" ;;
                    *)
                        _uso_invalido "Item inválido em --keep: '${2:-}'. Itens válidos: $KEEP_ITEMS"
                        return
                        ;;
                esac
                shift
                ;;
            check)
                DEVBOX_ACTION=check
                OPT_FILE=${2:-}
                if [ -z "$OPT_FILE" ]; then
                    _uso_invalido "Falta o arquivo: devbox check ARQUIVO"
                    return
                fi
                shift
                ;;
            *)
                _uso_invalido "Opção desconhecida: $1"
                return
                ;;
        esac
        shift
    done

    if [ -n "$OPT_KEEP" ] && [ "$DEVBOX_ACTION" = install ]; then
        _uso_invalido "--keep só vale junto com --uninstall."
        return
    fi
}
