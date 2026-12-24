. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
DISTRO=ubuntu OPT_DRY_RUN=0
. "$RAIZ/distros/ubuntu.sh"
pkg_tem() { [ "$1" = flatpak ]; }
# Flatpak falso: $HOME/apps lista os instalados e $HOME/remotos, os repositórios do usuário.
_flatpak() {
    touch "$HOME/apps" "$HOME/remotos"
    falso_script flatpak <<'F'
case "$1" in
    remotes) cat "$HOME/remotos" ;;
    remote-add) echo flathub >>"$HOME/remotos" ;;
    info) grep -qx -- "${@: -1}" "$HOME/apps" ;;
    install) case "$*" in *ruim*) exit 1 ;; esac; echo "${@: -1}" >>"$HOME/apps" ;;
esac
F
}

test_flathub_added_for_user_once() {
    _flatpak
    prepara_flathub && prepara_flathub || _falha "status $?"
    assert_eq 1 "$(grep -c 'remote-add' "$CHAMADAS")"
    assert_eq "" "$(grep -E '^flatpak (remote-add|install)' "$CHAMADAS" | grep -v -- --user)"
}

test_app_installed_for_user() {
    _flatpak
    item_flatpak vlc org.videolan.VLC
    item_vlc && item_vlc_ok || _falha "status $?"
    assert_contains "$(chamadas)" 'flatpak install --user --noninteractive -y flathub org.videolan.VLC'
}

test_app_already_there_counts_as_ready() {
    _flatpak
    item_flatpak vlc org.videolan.VLC
    assert_status 1 item_vlc_ok
    echo org.videolan.VLC >"$HOME/apps"
    item_vlc_ok || _falha "deveria estar pronto"
    assert_contains "$(chamadas)" 'flatpak info org.videolan.VLC'
}

test_app_from_other_source_counts_as_ready() {
    _flatpak
    item_flatpak x com.exemplo.App programa-de-fora
    assert_status 1 item_x_ok
    echo com.exemplo.App >"$HOME/apps"
    item_x_ok || _falha "o do Flathub deveria contar como pronto"
    : >"$HOME/apps"
    falso programa-de-fora
    item_x_ok || _falha "o de outra origem deveria contar como pronto"
}

test_app_accepts_any_of_several_commands() {
    _flatpak
    item_flatpak x com.exemplo.App nome-no-ubuntu nome-no-arch
    assert_status 1 item_x_ok
    falso nome-no-arch
    item_x_ok || _falha "o segundo nome também deveria contar"
}

# Um pacote da distro ou do fabricante não ganha uma cópia em Flatpak.
test_existing_packages_are_kept() {
    . "$RAIZ/secoes/aplicativos.sh"
    _flatpak
    local par
    for par in chrome:google-chrome-stable brave:brave-browser brave:brave obsidian:obsidian obs:obs \
        libreoffice:soffice transmission:transmission-gtk transmission:transmission-qt; do
        falso "${par#*:}"
        "item_${par%%:*}_ok" || _falha "${par#*:} instalado deveria contar como pronto"
        rm "$FALSOS/${par#*:}"
    done
}

# Cada projeto instala o que é dele: o Mission Center é do rice.
test_apps_of_other_projects_stay_there() {
    . "$RAIZ/secoes/aplicativos.sh"
    . "$RAIZ/secoes/programacao.sh"
    assert_not_contains "${FLATPAKS[*]}" missioncenter
}

test_app_failure_is_reported() {
    _flatpak
    item_flatpak x com.ruim.App
    assert_status 1 item_x
}

test_nvidia_gl_matches_driver() {
    _flatpak
    falso nvidia-smi 0 '580.119.02
'
    flatpak_instala org.videolan.VLC
    assert_contains "$(chamadas)" 'org.freedesktop.Platform.GL.nvidia-580-119-02'
    assert_contains "$(chamadas)" 'org.freedesktop.Platform.GL32.nvidia-580-119-02'
}

test_without_nvidia_no_extension() {
    _flatpak
    flatpak_instala org.videolan.VLC
    assert_not_contains "$(chamadas)" nvidia
}

test_fastfetch_deb_only_when_apt_lacks_it() {
    . "$RAIZ/secoes/base.sh"
    falso apt-get
    falso dpkg-query
    falso_script apt-cache <<'F'
echo '  Candidate: (none)'
F
    fetch_verified() { echo "$1 $2" >>"$CHAMADAS"; }
    item_fastfetch
    assert_contains "$(chamadas)" 'fastfetch-linux-amd64.deb 2654351546c3'
    falso apt-cache 0 '  Candidate: 2.1'
    : >"$CHAMADAS"
    item_fastfetch
    assert_not_contains "$(chamadas)" linux-amd64
}

# Logo depois de instalar o driver, o nvidia-smi existe, mas só responde quando o computador reiniciar.
test_driver_waiting_for_reboot_has_no_version_yet() {
    _flatpak
    falso nvidia-smi 9 "NVIDIA-SMI has failed because it couldn't communicate with the NVIDIA driver.
"
    flatpak_instala org.videolan.VLC || _falha "status $?"
    assert_not_contains "$(chamadas)" org.freedesktop.Platform.GL
    assert_eq 0 ${#AVISOS[@]}
}
