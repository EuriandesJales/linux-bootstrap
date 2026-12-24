# Desinstalação: remove só o que está no manifesto, menos os itens de --keep.
# Ordem: shell de login, arquivos e pastas, backups, pacotes e, por fim, ~/.devbox.
# shellcheck shell=bash

# Nomes lógicos que ficam na máquina mesmo quando foi o devbox que os instalou.
SEMPRE_FICAM='git curl ssh python ca-certificates bash'

# items_of TIPO VALOR: itens de --keep a que a entrada serve. Ela fica se um deles for preservado.
items_of() {
    local casa valor=$2
    casa=$(devbox_home)
    case "$1" in
        shell) echo zsh ;;
        dep) ;;
        pkg)
            case "$valor" in
                nodejs | npm) echo "node nvim" ;;
                # O Rust também precisa do compilador C, para ligar os programas.
                gcc | libc6-dev | make | build-base) echo "nvim rust" ;;
                neovim | tree-sitter-cli | ripgrep | fd | fd-find) echo nvim ;;
                arp-scan) echo nmap ;;
                libgcc | libstdc++) echo pwsh ;;
                *) case " $KEEP_ITEMS " in *" $valor "*) echo "$valor" ;; esac ;;
            esac
            ;;
        *)
            case "${valor%%|*}" in
                "$casa/env.sh" | "$casa/bin" | "$casa/bin/"*) echo "$KEEP_ITEMS" ;;
                "$casa/opt/node") echo "node nvim" ;;
                "$casa/opt/nvim" | "$casa/opt/lsp" | "$casa/opt/tree-sitter" | "$casa/opt/terraform-ls") echo nvim ;;
                "$HOME/.config/nvim" | "$HOME/.local/share/nvim" | "$HOME/.local/state/nvim") echo nvim ;;
                "$HOME/.cache/nvim" | "$HOME/.cache/tree-sitter") echo nvim ;;
                "$casa/zsh/"* | "$casa/opt/starship" | "$HOME/.zshrc" | "$HOME/.config/starship.toml") echo zsh ;;
                "$HOME/.tmux.conf") echo tmux ;;
                "$casa/uv-tools/ansible"*) echo ansible ;;
                "$casa/uv-tools/ruff") echo ruff ;;
                "$casa/uv-tools/tldr") echo tldr ;;
                "$casa/uv-python") echo "ansible ruff tldr" ;;
                "$casa/rust") echo rust ;;
                "$casa/opt/terraform") echo terraform ;;
                "$casa/opt/pwsh" | "$casa/opt/pssa" | "$casa/pwsh-modules") echo pwsh ;;
                "$HOME/.local/bin/agy") echo agy ;;
            esac
            ;;
    esac
}

# _fica TIPO VALOR: verdadeiro se --keep preserva a entrada.
_fica() {
    local item
    for item in $(items_of "$1" "$2"); do
        case " $OPT_KEEP " in *" $item "*) return 0 ;; esac
    done
    return 1
}

# Só aceita caminhos dentro da home, e nunca uma pasta que o usuário divide com outros programas.
_caminho_seguro() {
    case "$1" in
        *//* | */ | */. | */.. | */./* | */../*) return 1 ;;
        "$HOME/.config" | "$HOME/.local" | "$HOME/.local/share" | "$HOME/.local/state" | "$HOME/.local/bin") return 1 ;;
        "$HOME/.cache" | "$HOME/.ssh" | "$(devbox_home)") return 1 ;;
        "$HOME"/?*) return 0 ;;
    esac
    return 1
}

# Confere todas as linhas antes de remover qualquer coisa.
_manifesto_seguro() {
    local tipo valor
    manifest_valid && [ "${HOME#/}" != "$HOME" ] && [ "$HOME" != / ] || return 1
    case "$(devbox_home)" in "$HOME"/?*) ;; *) return 1 ;; esac
    while IFS=$'\t' read -r tipo valor; do
        case "$tipo" in
            dir | file) _caminho_seguro "$valor" || return 1 ;;
            backup)
                case "$valor" in *'|'*) ;; *) return 1 ;; esac
                _caminho_seguro "${valor%%|*}" && _caminho_seguro "${valor#*|}" || return 1
                ;;
            pkg | dep) [[ $valor =~ ^[A-Za-z0-9._][A-Za-z0-9._+:-]*$ ]] || return 1 ;;
            shell) [[ $valor == /* ]] || return 1 ;;
        esac
    done <"$(devbox_home)/manifest"
}

_pacotes_que_ficam() {
    local logico nome
    for logico in $SEMPRE_FICAM; do pkg_name "$logico"; done | tr ' ' '\n'
    # No Alpine, o pacote ssh padrão pode ter sido trocado por este.
    echo openssh-client
    while IFS= read -r nome; do
        if _fica pkg "$nome"; then echo "$nome"; fi
    done < <(manifest_list pkg)
}

# Imprime "TIPO<TAB>VALOR" do que vai sair.
_o_que_sai() {
    local tipo valor
    while IFS=$'\t' read -r tipo valor; do
        _fica "$tipo" "$valor" && continue
        # shellcheck disable=SC2086  # lista separada por espaços
        [ "$tipo" = pkg ] && _na_lista "$valor" $PKG_PROTEGIDOS && continue
        printf '%s\t%s\n' "$tipo" "$valor"
    done <"$(devbox_home)/manifest"
}

# Mostra a lista. $1 é o prefixo de cada linha.
_mostra_o_que_sai() {
    local tipo valor
    while IFS=$'\t' read -r tipo valor; do
        case "$tipo" in
            pkg) echo "$1 remover pacote $valor" ;;
            dir | file) echo "$1 remover $valor" ;;
            backup) echo "$1 devolver ${valor%%|*} (de ${valor#*|})" ;;
            shell) echo "$1 voltar o shell de login para $valor" ;;
        esac
    done < <(_o_que_sai)
    [ -n "$OPT_KEEP" ] || echo "$1 remover $(devbox_home)"
}

_confirma() {
    local resposta=''
    [ "$OPT_YES" -eq 0 ] || return 0
    printf 'Continuar? [s/N] '
    if ! read -r resposta; then
        echo
        erro "não consegui perguntar. Para desinstalar sem confirmação, use --yes. Nada foi removido."
        return 1
    fi
    case "$resposta" in
        s | S | sim | Sim | SIM) return 0 ;;
    esac
    info "Nada foi removido."
    return 1
}

# Volta o shell original, a não ser que o usuário já tenha escolhido outro.
_restaura_shell() {
    local original registrado
    original=$(manifest_list shell | head -n 1)
    [ -n "$original" ] && ! _fica shell "$original" || return 0
    case "$(shell_de_login)" in
        */zsh)
            if [ ! -x "$original" ]; then
                warn "o shell de antes, $original, não existe mais"
                registrado=$original
                original=/bin/bash
                [ -x "$original" ] || original=/bin/sh
            fi
            if ! roda muda_shell "$(id -un)" "$original"; then
                erro "não consegui voltar o shell de login para $original"
                return 1
            fi
            ok "shell de login: $original"
            ;;
    esac
    manifest_remove shell "${registrado:-$original}"
}

# Dados que os programas geram: ninguém os edita à mão.
_e_dado_gerado() {
    case "$1" in
        "$(devbox_home)"/* | "$HOME/.local/"* | "$HOME/.cache/"*) return 0 ;;
    esac
    return 1
}

# Rascunhos do LazyVim (<leader>.) e trabalho não salvo (swap) ficam no meio dos dados gerados.
_separa_notas() {
    local pasta destino
    for pasta in scratch swap; do
        [ -n "$(ls -A "$1/$pasta" 2>/dev/null)" ] || continue
        destino=$(_caminho_datado "$1" devbox-editado)
        mkdir -p "$destino" && mv "$1/$pasta" "$destino/" || return 1
        warn "guardei suas notas ou arquivos não salvos do Neovim em $destino"
    done
}

# Remove cada caminho e já devolve o original dele: uma interrupção não deixa a pessoa sem nenhum.
_remove_arquivos() {
    local tipo caminho status=0
    while IFS=$'\t' read -r tipo caminho; do
        case "$tipo" in dir | file) ;; *) continue ;; esac
        if _e_dado_gerado "$caminho"; then
            case "$caminho" in */nvim) _separa_notas "$caminho" || { status=1; continue; } ;; esac
        elif foi_editado "$caminho" && ! _separa_do_usuario "$caminho"; then
            erro "mantido: $caminho (não consegui guardar sua versão)"
            status=1
            continue
        fi
        if ! roda rm -rf "$caminho"; then
            erro "não consegui remover $caminho"
            status=1
            continue
        fi
        rm -rf "$(_copia_instalada "$caminho")"
        manifest_remove "$tipo" "$caminho"
        restore_backup "$caminho" || status=1
    done < <(_o_que_sai)
    return $status
}

# Os que sobraram, de caminhos que já não estão no manifesto.
_devolve_backups() {
    local tipo linha status=0
    while IFS=$'\t' read -r tipo linha; do
        [ "$tipo" = backup ] || continue
        restore_backup "${linha%%|*}" || status=1
    done < <(_o_que_sai)
    return $status
}

# Contas da máquina que entram direto no zsh. Remover o zsh impediria o login delas.
_contas_com_zsh() { getent passwd | sed -n 's/^\([^:]*\):.*\/zsh$/\1/p' | tr '\n' ' '; }

_remove_pacotes() {
    local tipo nome contas
    local -a alvos=()
    while IFS=$'\t' read -r tipo nome; do
        [ "$tipo" = pkg ] || continue
        if [ "$nome" = zsh ]; then
            contas=$(_contas_com_zsh)
            if [[ "$(shell_de_login)" == */zsh ]]; then
                warn "mantido: zsh (é o seu shell de login)"
                PKG_PROTEGIDOS="$PKG_PROTEGIDOS zsh"
                continue
            elif [ -n "$contas" ]; then
                warn "mantido: zsh (é o shell de login de: ${contas% })"
                PKG_PROTEGIDOS="$PKG_PROTEGIDOS zsh"
                continue
            fi
        fi
        alvos+=("$nome")
    done < <(_o_que_sai)
    # Mesmo sem pacotes pedidos, podem ter sobrado dependências de uma execução interrompida.
    pkg_remove_safe "${alvos[@]}"
}

run_uninstall() {
    local casa status=0 PKG_PROTEGIDOS=''
    casa=$(devbox_home)
    if [ ! -f "$casa/manifest" ]; then
        erro "manifesto não encontrado em $casa: o devbox não está instalado. Nada foi removido."
        return 1
    fi
    if ! _manifesto_seguro; then
        erro "manifesto inválido: $casa/manifest. Nada foi removido."
        return 1
    fi
    PKG_PROTEGIDOS=$(_pacotes_que_ficam | sort -u | tr '\n' ' ')

    if [ "$OPT_DRY_RUN" -eq 1 ]; then
        _mostra_o_que_sai '[simulação]'
        return 0
    fi
    if [ "$(detect_privilege)" = none ] && _o_que_sai | grep -q '^pkg'; then
        erro "precisa de root ou sudo para remover pacotes"
        return 77
    fi
    titulo "Será feito"
    _mostra_o_que_sai '  -'
    _confirma || return 1

    log_init || return 1
    _restaura_shell || status=1
    _remove_arquivos || status=1
    _devolve_backups || status=1
    _remove_pacotes || status=1

    if [ $status -ne 0 ]; then
        erro "a desinstalação ficou incompleta. Rode de novo para tentar o que faltou."
    elif [ -n "$OPT_KEEP" ]; then
        # Links em ~/.devbox/bin que apontavam para o que saiu.
        [ ! -d "$casa/bin" ] || find -L "$casa/bin" -type l -exec rm -f {} +
        ok "devbox removido, menos: $OPT_KEEP"
    else
        rm -rf "$casa"
        ok "devbox removido"
    fi
    info "Log: $DEVBOX_LOG"
    return $status
}
