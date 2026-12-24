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

_e_do_devbox() {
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

# Devolve o que havia no caminho. Uma pasta no destino precisa ser removida antes.
restore_backup() {
    local linha copia
    if [ -d "$1" ] && [ ! -L "$1" ] && manifest_list backup | grep -qF -- "$1|"; then
        erro "não restaurei $1: já existe uma pasta no lugar"
        return 1
    fi
    while IFS= read -r linha; do
        [ "${linha%%|*}" = "$1" ] || continue
        copia=${linha#*|}
        if [ -e "$copia" ] || [ -L "$copia" ]; then
            mv "$copia" "$1" || return 1
        fi
        manifest_remove backup "$linha"
    done < <(manifest_list backup)
}

# Onde fica a cópia do que instalamos, para saber depois se o usuário editou.
_copia_instalada() { echo "$(devbox_home)/instalado/${1#"$(resolve_home)"/}"; }

# Arquivos que o próprio LazyVim reescreve: mudança neles não é edição do usuário.
_ignorado() {
    case "$1" in
        ./lazy-lock.json | ./lazyvim.json) return 0 ;;
    esac
    return 1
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

# copy_managed_dir ORIGEM DESTINO: instala uma pasta de configuração.
# Arquivos que o usuário criou dentro dela continuam lá.
copy_managed_dir() {
    local origem=$1 destino=$2 instalada
    instalada=$(_copia_instalada "$destino")
    backup_if_exists "$destino" || return 1
    if _alterado "$destino"; then salva_edicao "$destino" || return 1; fi
    manifest_add dir "$destino"
    rm -rf "$instalada"
    mkdir -p "$destino" "$instalada" || return 1
    cp -R "$origem/." "$instalada/" && cp -R "$origem/." "$destino/"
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

# Verdadeiro se todos os arquivos de ORIGEM estão iguais em DESTINO.
managed_dir_current() {
    local rel
    manifest_has dir "$2" && [ -d "$2" ] || return 1
    while IFS= read -r rel; do
        _ignorado "$rel" || cmp -s "$1/$rel" "$2/$rel" || return 1
    done < <(cd "$1" && find . -type f)
}

# ja_existe COMANDO PASTA: o usuário já tem o comando e ele não é o nosso (~/.devbox/PASTA).
ja_existe() {
    [ ! -e "$(devbox_home)/$2" ] && tem "$1"
}
