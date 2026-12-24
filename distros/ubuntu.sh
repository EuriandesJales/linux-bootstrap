# Pacotes no Ubuntu, Pop!_OS e derivados (apt). Nomes conferidos no 24.04 em 24/12/2026.
# shellcheck shell=bash
# shellcheck disable=SC2034
AVISO_DISTRO=''

pkg_nome() {
    case "$1" in
        compiladores) echo build-essential ;;
        python) echo python3 ;;
        wireshark) echo wireshark libcap2-bin ;;
        docker) echo docker.io docker-compose-v2 docker-buildx ;;
        qemu) echo qemu-system-x86 qemu-utils ;;
        libvirt) echo libvirt-daemon-system libvirt-clients dnsmasq-base ;;
        virt-manager) echo virt-manager virtinst ;;
        uefi) echo ovmf ;;
        tpm) echo swtpm swtpm-tools ;;
        virtualbox) echo virtualbox virtualbox-dkms ;;
        libs32) echo libc6:i386 libgcc-s1:i386 libpulse0:i386 libvulkan1:i386 ;;
        whiptail | git | curl | wget | flatpak | zsh | tmux | micro | alacritty | fastfetch | podman | distrobox | 7zip | wine | winetricks | steam-devices) echo "$1" ;;
        *) return 1 ;;
    esac
}

pkg_tem() { [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }
pkg_disponivel() { LC_ALL=C apt-cache policy "$1" 2>/dev/null | grep -q '^ *Candidate: [^(]'; }
pkg_lista_atualiza() { _apt_get update; }
# --no-remove: nada que a pessoa já tenha é trocado, como o Wine do WineHQ.
pkg_instala() { _apt_get install -y --no-remove "$@"; }
pkg_simula() { sudo env LC_ALL=C apt-get -s install "$@" </dev/null 2>&1; }

# Repete enquanto outro programa segura uma trava do apt (listas, cache ou dpkg).
_apt_get() {
    local n saida
    for n in {1..30}; do
        if saida=$(LC_ALL=C sudo env LC_ALL=C DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a \
            apt-get "$@" </dev/null 2>&1 | tee -a "$DEVBOX_LOG"; exit "${PIPESTATUS[0]}"); then
            return 0
        fi
        grep -q 'Could not get lock' <<<"$saida" || return 1
        [ "$n" -gt 1 ] || warn "outro programa está instalando pacotes; esperando ele terminar..."
        sleep "${ESPERA_TRAVA:-10}"
    done
    return 1
}
