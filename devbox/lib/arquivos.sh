# Arquivos do usuário (backup e restauração), downloads verificados e instalação em ~/.devbox.
# shellcheck shell=bash

MARCA_DEVBOX='# devbox:managed'

# Caminho ainda livre com data e hora: CAMINHO.SUFIXO.AAAAMMDD-HHMMSS
_caminho_datado() {
    local base n=1 caminho
    base="$1.$2.$(date +%Y%m%d-%H%M%S)"
    caminho=$base
    while [ -e "$caminho" ] || [ -L "$caminho" ]; do
        n=$((n + 1))
        caminho="$base-$n"
    done
    echo "$caminho"
}

# Um link nunca é nosso: o usuário pôs o arquivo em outro lugar (stow, repositório de dotfiles).
_e_do_devbox() {
    [ ! -L "$1" ] || return 1
    manifest_has file "$1" || manifest_has dir "$1" ||
        { [ -f "$1" ] && [ "$(head -n 1 "$1" 2>/dev/null)" = "$MARCA_DEVBOX" ]; }
}

# Guarda o que já existia no caminho. Não faz nada se o conteúdo é do próprio devbox.
backup_if_exists() {
    local copia
    [ -e "$1" ] || [ -L "$1" ] || return 0
    _e_do_devbox "$1" && return 0
    copia=$(_caminho_datado "$1" devbox-bak)
    manifest_add backup "$1|$copia" && mv "$1" "$copia"
}

# Tira do caminho algo que é do usuário, sem copiar: funciona até com o disco cheio.
_separa_do_usuario() {
    local novo
    novo=$(_caminho_datado "$1" devbox-editado)
    mv "$1" "$novo" && warn "$1 tem conteúdo seu; guardei em $novo"
}

# Devolve o que havia no caminho antes do devbox. Nunca sobrescreve algo do usuário.
restore_backup() {
    local linha copia devolvido=0
    while IFS= read -r linha; do
        [ "${linha%%|*}" = "$1" ] || continue
        copia=${linha#*|}
        if [ ! -e "$copia" ] && [ ! -L "$copia" ]; then
            manifest_remove backup "$linha"
            continue
        fi
        # Mais de uma cópia: a mais antiga é o original, e as outras ficam onde estão.
        if [ $devolvido -eq 1 ]; then
            warn "há outra versão sua de $1 em $copia"
            manifest_remove backup "$linha"
            continue
        fi
        if [ -e "$1" ] || [ -L "$1" ]; then
            if [ -f "$1" ] && [ ! -L "$1" ] && cmp -s "$1" "$(_copia_instalada "$1")"; then
                rm -f "$1" || return 1
            elif manifest_has file "$1" || manifest_has dir "$1"; then
                erro "não devolvi $1: a versão do devbox ainda está no lugar. O original está em $copia"
                return 1
            else
                _separa_do_usuario "$1" || return 1
            fi
        fi
        mv "$copia" "$1" || return 1
        manifest_remove backup "$linha"
        devolvido=1
    done < <(manifest_list backup)
}

# Onde fica a cópia do que instalamos, para saber depois se o usuário editou.
_copia_instalada() { echo "$(devbox_home)/instalado/${1#"$(resolve_home)"/}"; }

# Arquivos que o próprio LazyVim regrava. Compará-los byte a byte acusaria edições que não houve.
_ignorado() {
    case "$1" in
        ./lazy-lock.json | ./lazyvim.json) return 0 ;;
    esac
    return 1
}

# A parte desses arquivos que representa uma escolha do usuário: extras e versões dos plugins.
_escolhas() {
    case "$1" in
        *lazyvim.json) grep -o '"lazyvim\.plugins\.extras[^"]*"' "$1" ;;
        *) sed -n 's/^ *"\([^"]*\)": {.*"commit": "\([^"]*\)".*/\1 \2/p' "$1" ;;
    esac 2>/dev/null | LC_ALL=C sort
}

# _mudou_escolhas INSTALADO ATUAL
_mudou_escolhas() {
    [ -e "$2" ] && [ "$(_escolhas "$1")" != "$(_escolhas "$2")" ]
}

# Verdadeiro se algum arquivo instalado pelo devbox foi alterado.
_alterado() {
    local destino=$1 instalada rel
    [ -e "$destino" ] || return 1
    instalada=$(_copia_instalada "$destino")
    [ -e "$instalada" ] || return 0
    if [ ! -d "$destino" ]; then
        ! cmp -s "$instalada" "$destino"
        return
    fi
    _mudou_escolhas "$instalada/lazyvim.json" "$destino/lazyvim.json" && return 0
    while IFS= read -r rel; do
        _ignorado "$rel" && continue
        [ ! -e "$destino/$rel" ] || cmp -s "$instalada/$rel" "$destino/$rel" || return 0
    done < <(cd "$instalada" && find . -type f)
    return 1
}

# Verdadeiro se há trabalho do usuário no caminho: arquivo alterado ou, em pastas, arquivo a mais.
foi_editado() {
    local destino=$1 instalada rel
    _alterado "$destino" && return 0
    [ -d "$destino" ] || return 1
    instalada=$(_copia_instalada "$destino")
    while IFS= read -r rel; do
        _ignorado "$rel" || [ -e "$instalada/$rel" ] || return 0
    done < <(cd "$destino" && find . ! -type d)
    return 1
}

# Copia a versão do usuário para CAMINHO.devbox-editado.<data>.
salva_edicao() {
    local copia
    copia=$(_caminho_datado "$1" devbox-editado)
    cp -a "$1" "$copia" && warn "você editou $1; guardei sua versão em $copia"
}

# write_managed ORIGEM DESTINO: instala um arquivo de configuração com a marca do devbox.
write_managed() {
    local origem=$1 destino=$2 instalada novo
    instalada=$(_copia_instalada "$destino")
    backup_if_exists "$destino" || return 1
    if _alterado "$destino"; then salva_edicao "$destino" || return 1; fi
    manifest_add file "$destino"
    mkdir -p "$(dirname "$destino")" "$(dirname "$instalada")" || return 1
    novo="$destino.devbox-novo"
    { echo "$MARCA_DEVBOX" && cat "$origem"; } >"$novo" &&
        cp "$novo" "$instalada" && mv "$novo" "$destino"
}

# Verdadeiro se instalar ORIGEM por cima de DESTINO apagaria algo escrito pelo usuário.
_perderia_edicao() {
    local origem=$1 destino=$2 instalada rel
    instalada=$(_copia_instalada "$destino")
    while IFS= read -r rel; do
        if [ ! -e "$destino/$rel" ] || _ignorado "$rel"; then continue; fi
        cmp -s "$destino/$rel" "$origem/$rel" || cmp -s "$destino/$rel" "$instalada/$rel" || return 0
    done < <(cd "$origem" && find . -type f)
    return 1
}

# Grava um arquivo dentro de RAIZ. Links do usuário no caminho são desfeitos, nunca seguidos.
_grava_sem_links() {
    local origem=$1 raiz=$2 rel=${3#./} pasta parte
    local -a partes
    pasta=$raiz
    IFS=/ read -ra partes <<<"$rel"
    for parte in "${partes[@]}"; do
        pasta="$pasta/$parte"
        [ ! -L "$pasta" ] || rm -f "$pasta" || return 1
    done
    mkdir -p "$(dirname "$raiz/$rel")" && cp "$origem/$rel" "$raiz/$rel"
}

# copy_managed_dir ORIGEM DESTINO: instala uma pasta de configuração.
# Arquivos que o usuário criou dentro dela continuam lá.
copy_managed_dir() {
    local origem=$1 destino=$2 instalada rel
    instalada=$(_copia_instalada "$destino")
    backup_if_exists "$destino" || return 1
    if _perderia_edicao "$origem" "$destino"; then salva_edicao "$destino" || return 1; fi
    manifest_add dir "$destino"
    mkdir -p "$destino" || return 1
    while IFS= read -r rel; do
        if _ignorado "$rel" && [ -e "$instalada/$rel" ] && _mudou_escolhas "$instalada/$rel" "$destino/$rel"; then
            info "mantive suas escolhas em $destino/${rel#./}"
            continue
        fi
        _grava_sem_links "$origem" "$destino" "$rel" || return 1
    done < <(cd "$origem" && find . -type f)
    # Só depois: se a cópia parar no meio, a próxima execução ainda distingue o que é edição.
    rm -rf "$instalada"
    mkdir -p "$instalada" && cp -R "$origem/." "$instalada/"
}

# fetch_verified URL SHA256 DESTINO: o destino só aparece se o checksum conferir.
fetch_verified() {
    local url=$1 sha=$2 destino=$3 obtido
    mkdir -p "$(dirname "$destino")" || return 1
    if ! roda curl -fsSL --retry 3 --connect-timeout 30 -o "$destino.part" "$url"; then
        rm -f "$destino.part"
        erro "download falhou: $url"
        return 1
    fi
    obtido=$(sha256sum "$destino.part" | cut -d' ' -f1)
    if [ "$obtido" != "$sha" ]; then
        rm -f "$destino.part"
        erro "checksum não confere: $url (esperado $sha, obtido $obtido)"
        return 1
    fi
    mv "$destino.part" "$destino"
}

# install_archive NOME VERSAO URL SHA256 STRIP: extrai em ~/.devbox/opt/NOME.
# A versão anterior só sai depois que a nova estiver completa.
install_archive() {
    local nome=$1 versao=$2 url=$3 sha=$4 strip=$5 opt novo arquivo status=0
    opt="$(devbox_home)/opt"
    novo="$opt/.$nome.novo"
    arquivo="$opt/.$nome.download"
    rm -rf "$novo"
    fetch_verified "$url" "$sha" "$arquivo" || return 1
    mkdir -p "$novo"
    # -o: não manter o dono gravado no pacote quando roda como root.
    case "$url" in
        *.tar.gz) roda tar -xzof "$arquivo" -C "$novo" --strip-components="$strip" || status=1 ;;
        *.tar.xz) roda tar -xJof "$arquivo" -C "$novo" --strip-components="$strip" || status=1 ;;
        *.zip | *.nupkg) roda unzip -q "$arquivo" -d "$novo" || status=1 ;;
        *) status=1 ;;
    esac
    rm -f "$arquivo"
    if [ $status -ne 0 ]; then
        rm -rf "$novo"
        erro "não consegui extrair $nome"
        return 1
    fi
    echo "$versao" >"$novo/.versao"
    manifest_add dir "$opt/$nome"
    rm -rf "${opt:?}/$nome" && mv "$novo" "$opt/$nome"
}

archive_current() {
    [ "$(cat "$(devbox_home)/opt/$1/.versao" 2>/dev/null)" = "$2" ]
}

# link_bin ALVO NOME: cria ~/.devbox/bin/NOME.
link_bin() {
    local bin
    bin="$(devbox_home)/bin"
    mkdir -p "$bin" && ln -sfn "$1" "$bin/$2"
}

# clone_pinned URL TAG COMMIT DESTINO: a tag precisa apontar para o commit conferido.
clone_pinned() {
    local url=$1 tag=$2 commit=$3 destino=$4 novo="$4.novo"
    rm -rf "$novo"
    mkdir -p "$(dirname "$destino")"
    if ! roda git clone -q --depth 1 --branch "$tag" "$url" "$novo"; then
        rm -rf "$novo"
        erro "não consegui clonar $url"
        return 1
    fi
    if ! clone_current "$commit" "$novo"; then
        rm -rf "$novo"
        erro "$url: a tag $tag não aponta para o commit esperado ($commit)"
        return 1
    fi
    manifest_add dir "$destino"
    rm -rf "$destino" && mv "$novo" "$destino"
}

clone_current() {
    [ -d "$2/.git" ] && [ "$(git -C "$2" rev-parse HEAD 2>/dev/null)" = "$1" ]
}

# Verdadeiro se DESTINO é exatamente o que write_managed gravaria a partir de ORIGEM.
managed_current() {
    manifest_has file "$2" && [ -f "$2" ] && { echo "$MARCA_DEVBOX" && cat "$1"; } | cmp -s - "$2"
}

# Verdadeiro se todos os arquivos de ORIGEM já estão em DESTINO. Dos que o LazyVim regrava,
# compara o que instalamos: o que está em uso pode ter mudado por escolha do usuário.
managed_dir_current() {
    local rel instalada
    instalada=$(_copia_instalada "$2")
    manifest_has dir "$2" && [ -d "$2" ] || return 1
    while IFS= read -r rel; do
        if _ignorado "$rel"; then
            cmp -s "$1/$rel" "$instalada/$rel" && [ -e "$2/$rel" ] || return 1
        else
            cmp -s "$1/$rel" "$2/$rel" || return 1
        fi
    done < <(cd "$1" && find . -type f)
}

# ja_existe COMANDO PASTA: o usuário já tem o comando e ele não é o nosso (~/.devbox/PASTA).
ja_existe() {
    [ ! -e "$(devbox_home)/$2" ] && tem "$1"
}
