# Pacotes no Ubuntu, Pop!_OS e derivados (apt). Nomes conferidos no 24.04 em 24/12/2026.
# shellcheck shell=bash
# shellcheck disable=SC2034
AVISO_DISTRO=''

pkg_nome() {
    case "$1" in
        compiladores) echo build-essential ;;
        codecs) echo ffmpeg gstreamer1.0-libav gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly ;;
        ubuntu-drivers) echo ubuntu-drivers-common ;;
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
        whiptail | git | gh | curl | wget | gpg | flatpak | zsh | tmux | micro | alacritty | fastfetch | podman | distrobox | 7zip | wine | winetricks | steam-devices) echo "$1" ;;
        *) return 1 ;;
    esac
}

pkg_tem() { [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }
pkg_disponivel() { LC_ALL=C apt-cache policy "$1" 2>/dev/null | grep -q '^ *Candidate: [^(]'; }
pkg_lista_atualiza() { _apt_get update; }
# --no-remove: nada que a pessoa já tenha é trocado, como o Wine do WineHQ.
pkg_instala() { _apt_get install -y --no-remove "$@"; }
pkg_lista() { dpkg-query -W -f '${db:Status-Status} ${Package}\n' | sed '/^not-installed /d; /^config-files /d; s/^[^ ]* //'; }
pkg_remove() { _apt_get purge -y "$@"; }
pkg_simula() { sudo env LC_ALL=C apt-get -s install "$@" </dev/null 2>&1; }

APT_FONTES=/etc/apt/sources.list.d
APT_CHAVES=/usr/share/keyrings
# A chave fica com o nome do arquivo de origem. Para o VS Code, estes são os nomes que o pacote dele
# procura: com outros, ele criaria um segundo arquivo para o mesmo repositório.
pkg_repo() {
    local pasta chave fonte="$APT_FONTES/$1.sources" status=0
    ! grep -rhsF -- "$2" /etc/apt/sources.list "$APT_FONTES" | grep -qv '^ *#' || return 0
    chave="$APT_CHAVES/$(basename "$3" .asc).gpg"
    pasta=$(mktemp -d) || return 1
    printf '%s\n' 'Types: deb' "URIs: $2" 'Suites: stable' 'Components: main' 'Architectures: amd64' \
        "Signed-By: $chave" >"$pasta/fonte"
    baixa_chave "$3" "$4" "$pasta/chave" &&
        roda sudo install -D -m 644 "$pasta/chave" "$chave" &&
        roda sudo install -D -m 644 "$pasta/fonte" "$fonte" || status=1
    rm -rf "$pasta"
    [ $status -eq 0 ] || return 1
    # Só a lista deste repositório: um erro em outro não o reprova.
    _apt_get update -o "Dir::Etc::sourcelist=$fonte" -o Dir::Etc::sourceparts=- \
        -o APT::Get::List-Cleanup=0 -o APT::Update::Error-Mode=any || {
        roda sudo rm -f "$fonte"
        erro "o repositório $2 não respondeu como esperado e foi retirado."
        return 1
    }
}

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
