# Pacotes no Arch, CachyOS e derivados (pacman). Nomes conferidos em 24/12/2026.
# shellcheck shell=bash
# shellcheck disable=SC2034,SC2046
# Sem o sistema atualizado, instalar pacotes soltos quebra dependências.
EXIGE_LISTA=1
AVISO_DISTRO='No Arch, o sistema inteiro é atualizado antes (pacman -Syu).'

pkg_nome() {
    case "$1" in
        whiptail) echo libnewt ;;
        gh) echo github-cli ;;
        gpg) echo gnupg ;;
        codecs) echo ffmpeg gst-libav gst-plugins-good gst-plugins-bad gst-plugins-ugly ;;
        compiladores) echo base-devel ;;
        wireshark) echo wireshark-qt libcap ;;
        docker) echo docker docker-compose docker-buildx ;;
        qemu) echo qemu-desktop ;;
        libvirt) echo libvirt dnsmasq ;;
        virt-manager) echo virt-manager virt-install ;;
        uefi) echo edk2-ovmf ;;
        tpm) echo swtpm ;;
        virtualbox) echo virtualbox virtualbox-host-dkms $(_headers_do_kernel) ;;
        libs32) echo lib32-glibc lib32-gcc-libs lib32-libpulse lib32-vulkan-icd-loader ;;
        git | curl | wget | python | flatpak | zsh | tmux | micro | alacritty | fastfetch | podman | distrobox | 7zip | wine | winetricks | steam-devices) echo "$1" ;;
        *) return 1 ;;
    esac
}

# linux, linux-lts, linux-cachyos...: o pacote de cada kernel está em /usr/lib/modules/*/pkgbase.
# Lido uma vez, no início: atualizar o sistema apaga a pasta do kernel em uso.
_kernels() {
    local pasta=${MODULOS:-/usr/lib/modules}
    cat "$pasta/$(uname -r)/pkgbase" 2>/dev/null || cat "$pasta"/*/pkgbase 2>/dev/null || echo linux
}
KERNELS=$(_kernels | sort -u)
_headers_do_kernel() {
    local k
    for k in $KERNELS; do echo "$k-headers"; done
}

pkg_tem() { pacman -T "$1" >/dev/null 2>&1; }
pkg_disponivel() { pacman -Si "$1" >/dev/null 2>&1; }
# Atualizar só a lista (-Sy) e instalar depois quebra dependências no Arch.
pkg_lista_atualiza() { _pacman -Syu; }
pkg_instala() { _pacman -S --needed "$@"; }
pkg_lista() { pacman -Qq; }
pkg_remove() { _pacman -Rns "$@"; }
pkg_simula() { pacman -Sp --print-format '%n' "$@" 2>&1; }

_pacman() {
    local n
    for n in {1..30}; do
        [ -e /var/lib/pacman/db.lck ] || break
        [ "$n" -gt 1 ] || warn "outro programa está instalando pacotes; esperando ele terminar..."
        sleep "${ESPERA_TRAVA:-10}"
    done
    roda sudo pacman "$1" --noconfirm "${@:2}"
}
