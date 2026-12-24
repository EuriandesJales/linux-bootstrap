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

# Trabalha numa cópia, porque o `terraform init` cria arquivos na pasta.
_check_terraform() {
    local pasta copia status=0
    pasta=$(dirname "$1")
    terraform fmt -check -diff "$1" || status=1
    copia=$(mktemp -d "${TMPDIR:-/tmp}/devbox.XXXXXX") || return 1
    if tar -C "$pasta" --exclude=.terraform --exclude=.git -cf - . | tar -C "$copia" -xf -; then
        (cd "$copia" && terraform init -backend=false -input=false >"$copia/.init.log" 2>&1) ||
            { cat "$copia/.init.log"; status=1; }
        (cd "$copia" && terraform validate) || status=1
    else
        status=1
    fi
    rm -rf "$copia"
    return $status
}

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
