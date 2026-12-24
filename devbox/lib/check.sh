# `devbox check ARQUIVO`: escolhe o verificador pelo tipo de arquivo.
# Status: 0 sem problemas, 1 com problemas, 2 tipo não suportado, 3 falta a ferramenta,
# 66 arquivo inexistente.
# shellcheck shell=bash

# Imprime o verificador do arquivo. Status 2 se o tipo não é suportado.
check_tool_for() {
    case "$1" in
        *.sh | *.bash) echo shellcheck ;;
        *.py) echo ruff ;;
        *.tf) echo terraform ;;
        *.ps1) echo psscriptanalyzer ;;
        *.yml | *.yaml)
            grep -qE '^[[:space:]-]*hosts:' "$1" || return 2
            echo ansible-lint
            ;;
        *)
            head -n 1 "$1" | grep -qaE '^#!.*[/ ](ba|da|k)?sh( |$)' || return 2
            echo shellcheck
            ;;
    esac
}

# Roda na própria pasta, para achar módulos locais. Os dados do `terraform init` vão para uma pasta
# temporária, e o arquivo de travas volta a ser como era.
_check_terraform() (
    cd "$(dirname "$1")" || exit 1
    trava=.terraform.lock.hcl
    status=0
    temporaria=$(mktemp -d "${TMPDIR:-/tmp}/devbox.XXXXXX") || exit 1
    # shellcheck disable=SC2317,SC2329  # chamada pelo trap
    _limpa() {
        if [ -f "$temporaria/trava" ]; then
            cmp -s "$temporaria/trava" "$trava" || cp -p "$temporaria/trava" "$trava"
        elif [ -f "$temporaria/sem-trava" ]; then
            rm -f "$trava"
        fi
        rm -rf "$temporaria"
    }
    trap _limpa EXIT
    if [ -e "$trava" ]; then cp -p "$trava" "$temporaria/trava" || exit 1; else : >"$temporaria/sem-trava"; fi

    terraform fmt -check -diff "$1" || status=1
    export TF_DATA_DIR="$temporaria/dados"
    if terraform init -backend=false -input=false >"$temporaria/init.log" 2>&1; then
        terraform validate || status=1
    else
        cat "$temporaria/init.log"
        status=1
    fi
    exit $status
)

_check_powershell() {
    # shellcheck disable=SC2016  # as variáveis são do PowerShell
    DEVBOX_ARQUIVO=$1 pwsh -NoProfile -NonInteractive -Command '
        $ErrorActionPreference = "Stop"
        $avisos = @(Invoke-ScriptAnalyzer -Path $env:DEVBOX_ARQUIVO)
        $avisos | Format-Table -AutoSize -Wrap Severity, Line, RuleName, Message
        exit [int]($avisos.Count -gt 0)'
}

run_check() {
    local arquivo ferramenta comando
    if [ ! -f "$1" ]; then
        erro "arquivo não encontrado: $1"
        return 66
    fi
    arquivo=$(cd "$(dirname -- "$1")" && pwd)/$(basename -- "$1")
    if ! ferramenta=$(check_tool_for "$arquivo"); then
        erro "tipo de arquivo não suportado: $1 (aceito shell, Python, playbook Ansible, Terraform e PowerShell)"
        return 2
    fi

    PATH="$(devbox_home)/bin:$HOME/.local/bin:$PATH"
    comando=$ferramenta
    [ "$ferramenta" != psscriptanalyzer ] || comando=pwsh
    if ! tem "$comando"; then
        if [ "$comando" = pwsh ]; then
            erro "falta o PowerShell: instale o devbox de novo e use --with-pwsh"
        else
            erro "falta o $comando: instale o devbox de novo"
        fi
        return 3
    fi

    case "$ferramenta" in
        shellcheck) shellcheck "$arquivo" ;;
        ruff) ruff check "$arquivo" ;;
        ansible-lint) ansible-lint --offline "$arquivo" ;;
        terraform) _check_terraform "$arquivo" ;;
        psscriptanalyzer) _check_powershell "$arquivo" ;;
    esac || return 1
    ok "$1: sem problemas"
}
