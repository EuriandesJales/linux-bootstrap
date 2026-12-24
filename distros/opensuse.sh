# Pacotes no openSUSE (zypper). Nomes conferidos no Tumbleweed em 24/12/2026.
# shellcheck shell=bash
# shellcheck disable=SC2034
AVISO_DISTRO='No Tumbleweed, rode "sudo zypper dup" e reinicie antes, se faz tempo que não atualiza.'

pkg_nome() {
    case "$1" in
        whiptail) echo newt ;;
        compiladores) echo gcc gcc-c++ make ;;
        python) echo python3 ;;
        micro) echo 'micro-editor|micro' ;;
        wireshark) echo wireshark 'wireshark-ui-qt|wireshark-qt' libcap-progs ;;
        docker) echo docker docker-compose docker-buildx ;;
        qemu) echo qemu qemu-tools qemu-spice qemu-hw-usb-host qemu-hw-usb-redirect qemu-hw-display-virtio-vga ;;
        libvirt) echo libvirt libvirt-client libvirt-daemon-qemu libvirt-daemon-config-network dnsmasq ;;
        virt-manager) echo virt-manager virt-install ;;
        uefi) echo qemu-ovmf-x86_64 ;;
        tpm) echo swtpm ;;
        virtualbox) echo virtualbox virtualbox-qt "virtualbox-kmp-$(_sabor_do_kernel)" ;;
        libs32) echo glibc-32bit libgcc_s1-32bit libpulse0-32bit libvulkan1-32bit ;;
        git | curl | wget | flatpak | zsh | tmux | alacritty | fastfetch | podman | distrobox | 7zip | wine | winetricks | steam-devices) echo "$1" ;;
        *) return 1 ;;
    esac
}

# O módulo do VirtualBox é de um kernel específico: 7.3.10-1-default → default.
_sabor_do_kernel() {
    case "$(uname -r)" in
        *-longterm) echo longterm ;;
        *) echo default ;;
    esac
}

pkg_tem() { rpm -q --whatprovides "$1" >/dev/null 2>&1; }
pkg_disponivel() { zypper --non-interactive --no-refresh search --provides --match-exact "$1" >/dev/null 2>&1; }
pkg_lista_atualiza() { _zypper refresh; }
pkg_instala() { _zypper install --no-recommends --auto-agree-with-licenses "$@"; }
pkg_simula() {
    sudo env LC_ALL=C zypper --non-interactive install --dry-run --no-recommends --auto-agree-with-licenses "$@" </dev/null 2>&1
}

# Status 7: outro programa está usando o zypper. De 100 a 103: instalou, com um recado.
_zypper() {
    local n status
    for n in {1..30}; do
        status=0
        roda sudo zypper --non-interactive "$@" || status=$?
        [ $status -eq 7 ] || break
        [ "$n" -gt 1 ] || warn "outro programa está instalando pacotes; esperando ele terminar..."
        sleep "${ESPERA_TRAVA:-10}"
    done
    [ $status -eq 0 ] || { [ $status -ge 100 ] && [ $status -le 103 ]; }
}
