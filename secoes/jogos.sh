# Lojas de jogos e compatibilidade com jogos do Windows.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_jogos_titulo='Jogos'
secao_jogos_resumo='Steam, Heroic, Lutris, Hydra, Wine...'
secao_jogos_itens() {
    cat <<'EOF'
steam|Steam
controles|Controles de videogame na Steam
heroic|Heroic (Epic, GOG e Amazon)
lutris|Lutris
protonup|ProtonUp-Qt
libs32|Bibliotecas de 32 bits
wine|Wine
winetricks|winetricks
EOF
    # O projeto só publica .deb e AppImage.
    [ "$DISTRO" = opensuse ] || echo 'hydra|Hydra Launcher'
}

item_flatpak steam com.valvesoftware.Steam
item_flatpak heroic com.heroicgameslauncher.hgl
item_flatpak lutris net.lutris.Lutris
item_flatpak protonup net.davidotek.pupgui2
item_opcional wine wine
# Vale o Wine de outra origem, como o do WineHQ.
item_wine_ok() { tem wine || pacotes_ok wine; }
item_opcional winetricks winetricks

# A Steam entrega o controle ao jogo criando um controle virtual no /dev/uinput, que só o root pode usar.
# As regras do steam-devices liberam isso para quem está no computador, e o Flatpak não consegue instalá-las.
UDEV_REGRAS=(/usr/lib/udev/rules.d /etc/udev/rules.d)
UINPUT=/dev/uinput
_regra_do_uinput() { grep -rqsE --include='*.rules' '^[^#]*uinput.*uaccess' "${UDEV_REGRAS[@]}"; }
# Sem o /dev/uinput, como num container, basta a regra. Com ele, ela já precisa ter sido aplicada.
item_controles_ok() {
    _regra_do_uinput || return 1
    [ ! -e "$UINPUT" ] || udevadm info --query=property --name="$UINPUT" | grep -q '^TAGS=.*:uaccess:'
}
item_controles() {
    if ! _regra_do_uinput; then
        [ "$DISTRO" != arch ] || _liga_multilib || return 1
        instala steam-devices || return 1
    fi
    # Sem isto, a regra só valeria depois de reiniciar.
    roda sudo modprobe uinput
    roda sudo udevadm control --reload
    roda sudo udevadm trigger --settle "$UINPUT"
    anota "Controles: reconecte o controle. Se a Steam estava aberta, saia dela (menu Steam > Sair) e abra a Steam de novo."
}

item_libs32_ok() { pacotes_ok libs32; }
item_libs32() {
    case "$DISTRO" in
        ubuntu) _liga_i386 || return 1 ;;
        arch) _liga_multilib || return 1 ;;
    esac
    instala libs32
}

_liga_i386() {
    dpkg --print-foreign-architectures | grep -qx i386 && return 0
    roda sudo dpkg --add-architecture i386 && LISTA_ATUALIZADA=0
}

_liga_multilib() {
    local conf=${PACMAN_CONF:-/etc/pacman.conf}
    grep -q '^\[multilib\]' "$conf" && return 0
    [ -e "$conf.antes-do-linux-bootstrap" ] || roda sudo cp -p "$conf" "$conf.antes-do-linux-bootstrap" || return 1
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a "$conf" >/dev/null || return 1
    LISTA_ATUALIZADA=0
}

item_hydra_ok() {
    case " $DISPENSADOS " in *' hydra '*) return 0 ;; esac
    [ -x /opt/hydra-neo/hydra ] || tem hydralauncher
}
item_hydra() {
    if [ "$DISTRO" = arch ]; then
        _hydra_aur
        return
    fi
    local libc
    libc=$(getconf GNU_LIBC_VERSION)
    if ! version_ge "${libc#glibc }" 2.39; then
        DISPENSADOS+=' hydra'
        anota "O Hydra precisa do Ubuntu 24.04 ou mais novo e ficou de fora."
        return 0
    fi
    pkg_atualiza
    instala_deb "$HYDRA_URL" "$HYDRA_SHA256"
}

# Só constrói a receita do AUR no commit conferido. Ela aparece na tela e no log.
_hydra_aur() {
    local pasta status=0
    # A receita instala dependências com o pacman: vale a mesma exigência de sistema atualizado.
    pkg_atualiza && instala git compiladores || return 1
    pasta=$(mktemp -d) || return 1
    if ! roda git clone -q https://aur.archlinux.org/hydra-launcher-bin.git "$pasta/aur"; then
        erro "não consegui baixar a receita do Hydra no AUR."
        status=1
    elif ! roda git -C "$pasta/aur" checkout -q "$HYDRA_AUR_COMMIT" ||
        [ "$(git -C "$pasta/aur" rev-parse HEAD)" != "$HYDRA_AUR_COMMIT" ]; then
        erro "a receita do Hydra no AUR não é a que foi conferida ($HYDRA_AUR_COMMIT)."
        status=1
    else
        info "receita do AUR que será construída:"
        tee -a "$DEVBOX_LOG" <"$pasta/aur/PKGBUILD"
        (cd "$pasta/aur" && roda makepkg -si --noconfirm) || status=1
    fi
    rm -rf "$pasta"
    return $status
}
