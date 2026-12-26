. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0
export PCI_PASTA="$HOME/pci" MODULOS="$HOME/modulos" OS_RELEASE_FILE="$HOME/os" EFIVARS="$HOME/efivars"
# Os do computador que roda os testes não podem valer.
tem_nvidia() { [ -e "$HOME/driver" ]; }

# _placa ID [CLASSE] [FABRICANTE]: põe uma placa no computador de mentira.
_placa() {
    local d="$PCI_PASTA/$1-${2:-0x030000}"
    mkdir -p "$d"
    echo "${3:-0x10de}" >"$d/vendor"
    echo "${2:-0x030000}" >"$d/class"
    echo "0x$1" >"$d/device"
}
# _maquina DISTRO [ID]: distro, seção carregada e um kernel instalado que recebe o módulo da NVIDIA.
_maquina() {
    DISTRO=$1
    echo "ID=${2:-$1}" >"$HOME/os"
    . "$RAIZ/distros/$1.sh"
    . "$RAIZ/secoes/video.sh"
    mkdir -p "$MODULOS/7.3.10-1-default" && touch "$MODULOS/7.3.10-1-default/modules.order"
    falso lspci
    falso mokutil
    falso passwd 0 'root P 2026-12-24 -1 -1 -1 -1'
    falso uname 0 7.3.10-1-default
    falso_script modinfo <<'F'
[ -e "$HOME/modulo-pronto" ]
F
    pkg_atualiza() { :; }
    pkg_repo() { echo "pkg_repo $*" >>"$CHAMADAS"; }
    pkg_lista() { cat "$HOME/instalados" 2>/dev/null; }
    pkg_instala() {
        echo "pkg_instala $*" >>"$CHAMADAS"
        printf '%s\n' "$@" nvidia-comum >>"$HOME/instalados"
        [ -n "${SEM_MODULO:-}" ] || touch "$HOME/modulo-pronto"
        touch "$HOME/driver"
        return "${INSTALA_FALHA:-0}"
    }
    pkg_remove() { echo "pkg_remove $*" >>"$CHAMADAS"; rm -f "$HOME/driver"; }
}
_instalou() { sed -n 's/^pkg_instala //p' "$CHAMADAS"; }

test_driver_item_needs_a_card() {
    _maquina ubuntu
    _placa 73ff 0x030000 0x1002
    _placa 0fb9 0x040300
    assert_not_contains "$(secao_video_itens)" 'nvidia|'
    assert_contains "$(secao_video_itens)" 'codecs|'
    _placa 1c91
    assert_contains "$(secao_video_itens)" 'nvidia|Driver da NVIDIA'
}
# Em notebooks, a placa costuma aparecer como "3D controller".
test_notebook_card_counts() {
    _maquina ubuntu
    _placa 25a2 0x030200
    assert_contains "$(secao_video_itens)" 'nvidia|'
}
test_card_name_is_shown() {
    _maquina ubuntu
    _placa 1c91
    falso lspci 0 '01:00.0 "VGA compatible controller" "NVIDIA Corporation" "GP107M [GeForce GTX 1050 Mobile]" -ra1 "Marca [X]" "Device 1"
'
    assert_contains "$(secao_video_itens)" 'nvidia|Driver da NVIDIA (GeForce GTX 1050 Mobile)'
}
test_existing_driver_is_kept() {
    _maquina ubuntu
    touch "$HOME/driver"
    item_nvidia_ok || _falha "deveria estar pronto"
}

# O repositório da NVIDIA para o openSUSE: cada pacote -kmp-meta lista as placas que atende.
_opensuse() {
    _maquina opensuse opensuse-tumbleweed
    falso_script zypper <<'F'
case "$*" in
    *"info kernel-"*) echo "Status         : ${KERNEL_STATUS:-up-to-date}" ;;
    *search*) printf ' | %s | package\n' nvidia-driver-G06-kmp-meta nvidia-open-driver-G06-signed-kmp-meta nvidia-open-driver-G07-signed-kmp-meta ;;
    *--supplements*nvidia-driver-G06*) printf '(kernel-default and namespace:modalias(pci:v000010DEd0000%ssv*sd*bc03sc0[02]i00*))\n' 1C91 13C2 1E04 ;;
    *--supplements*G07*) printf '(kernel-default and namespace:modalias(pci:v000010DEd0000%ssv*sd*bc03sc0[02]i00*))\n' 1E04 2684 ;;
esac
F
}
test_opensuse_picks_the_driver_for_the_card() {
    local par
    _opensuse
    for par in '1c91 nvidia-driver-G06-kmp-meta nvidia-driver-G06-kmp-default' \
        '2684 nvidia-open-driver-G07-signed-kmp-meta nvidia-open-driver-G07-signed-kmp-default' \
        '1e04 nvidia-open-driver-G07-signed-kmp-meta nvidia-open-driver-G07-signed-kmp-default'; do
        rm -rf "$PCI_PASTA" "$HOME/driver"
        : >"$CHAMADAS"
        _placa "${par%% *}"
        item_nvidia && item_nvidia_ok || _falha "${par%% *}: status $?" "$(chamadas)"
        assert_eq "${par#* }" "$(_instalou)"
    done
    assert_contains "$(chamadas)" "pkg_repo nvidia https://download.nvidia.com/opensuse/tumbleweed https://download.nvidia.com/opensuse/tumbleweed/repodata/repomd.xml.key $CHAVE_NVIDIA"
}
test_opensuse_longterm_kernel_gets_its_module() {
    _opensuse
    _placa 1c91
    falso uname 0 6.18.67-1-longterm
    mkdir -p "$MODULOS/6.18.67-1-longterm" && touch "$MODULOS/6.18.67-1-longterm/modules.order"
    item_nvidia || _falha "status $?"
    assert_contains "$(_instalou)" nvidia-driver-G06-kmp-longterm
    assert_contains "$(chamadas)" 'modinfo -k 6.18.67-1-longterm nvidia'
}
test_leap_uses_its_own_repository() {
    _opensuse
    printf 'ID="opensuse-leap"\nVERSION_ID="16.0"\n' >"$HOME/os"
    _placa 1c91
    item_nvidia || _falha "status $?"
    assert_contains "$(chamadas)" 'pkg_repo nvidia https://download.nvidia.com/opensuse/leap/16.0 '
}
# O módulo é montado para o kernel mais novo do repositório, e não serviria para o antigo.
test_opensuse_with_old_kernel_is_refused() {
    _opensuse
    _placa 1c91
    export KERNEL_STATUS='out-of-date (version 7.3.8-1.1 installed)'
    assert_contains "$(item_nvidia 2>&1)" 'zypper dup'
    assert_eq "" "$(_instalou)"
}
# Uma placa antiga continua com o driver livre, e isso não conta como falha.
test_card_without_driver_keeps_nouveau() {
    _opensuse
    _placa 1180
    item_nvidia && item_nvidia_ok || _falha "status $?"
    assert_eq "" "$(_instalou)"
    assert_contains "${AVISOS[*]}" nouveau
}
test_two_cards_need_one_driver_for_both() {
    _opensuse
    _placa 1c91
    _placa 1e04
    item_nvidia || _falha "status $?"
    assert_contains "$(_instalou)" nvidia-driver-G06-kmp-meta
}

test_ubuntu_installs_what_the_distro_recommends() {
    _maquina ubuntu
    _placa 1c91
    instala() { echo "instala $*" >>"$CHAMADAS"; }
    falso ubuntu-drivers 0 'nvidia-driver-580 linux-modules-nvidia-580-generic
'
    item_nvidia && item_nvidia_ok || _falha "status $?"
    assert_contains "$(chamadas)" 'ubuntu-drivers list --recommended'
    assert_eq 'nvidia-driver-580 linux-modules-nvidia-580-generic' "$(_instalou)"
}
test_ubuntu_without_recommendation_keeps_nouveau() {
    _maquina ubuntu
    _placa 1004
    instala() { :; }
    falso ubuntu-drivers
    item_nvidia && item_nvidia_ok || _falha "status $?"
    assert_eq "" "$(_instalou)"
}
# Num kernel de fora do Ubuntu, a lista vem sem os módulos assinados e com o driver errado na frente.
test_ubuntu_needs_a_signed_module_for_the_kernel() {
    _maquina ubuntu
    _placa 1c91
    instala() { :; }
    falso ubuntu-drivers 0 'nvidia-driver-470
nvidia-driver-580
'
    item_nvidia && item_nvidia_ok || _falha "status $?"
    assert_eq "" "$(_instalou)"
}
# No Pop!_OS, o ubuntu-drivers indica o driver errado: vale a lista de placas de cada pacote.
test_pop_picks_the_newest_driver_for_the_card() {
    local par
    _maquina ubuntu pop
    falso_script apt-cache <<'F'
case "$*" in
    pkgnames*) printf '%s\n' nvidia-driver-470 nvidia-driver-580 nvidia-driver-595 nvidia-driver-620-open nvidia-driver-latest-open ;;
    *nvidia-driver-470*) echo 'Modaliases: nvidia(pci:v000010DEd00001004sv*sd*bc03sc*i*, pci:v000010DEd00001C91sv*sd*bc03sc*i*)' ;;
    *nvidia-driver-580*) echo 'Modaliases: nvidia(pci:v000010DEd00001C91sv*sd*bc03sc*i*, pci:v000010DEd00002503sv*sd*bc03sc*i*)' ;;
    *nvidia-driver-620-open*) echo 'Modaliases: nvidia(pci:v000010DEd00002503sv*sd*bc03sc*i*)' ;;
esac
F
    for par in 1c91:nvidia-driver-580 2503:nvidia-driver-620-open 1004:; do
        rm -rf "$PCI_PASTA" "$HOME/driver"
        : >"$CHAMADAS"
        _placa "${par%%:*}"
        item_nvidia || _falha "${par%%:*}: status $?"
        assert_eq "${par#*:}" "$(_instalou)"
    done
}

# Há pacote pronto para os kernels linux e linux-lts. Com qualquer outro instalado, o módulo é montado para todos.
test_arch_driver_matches_the_installed_kernels() {
    local par k
    _maquina arch
    _placa 1e02
    for par in 'linux:nvidia-utils nvidia-open' \
        'linux linux-lts:nvidia-utils nvidia-open nvidia-open-lts' \
        'linux linux-zen:nvidia-utils nvidia-open-dkms linux-headers linux-zen-headers'; do
        rm -rf "$MODULOS" "$HOME/driver"
        : >"$CHAMADAS"
        for k in ${par%%:*}; do
            mkdir -p "$MODULOS/7.3-$k" && touch "$MODULOS/7.3-$k/modules.order" && echo "$k" >"$MODULOS/7.3-$k/pkgbase"
        done
        item_nvidia || _falha "$par: status $?"
        assert_eq "${par#*:}" "$(_instalou)"
    done
}
test_arch_driver_starts_at_turing() {
    _maquina arch
    _placa 1c91
    item_nvidia || _falha "status $?"
    assert_eq "" "$(_instalou)"
    assert_contains "${AVISOS[*]}" AUR
}
test_cachyos_uses_its_own_tool() {
    _maquina arch cachyos
    _placa 1c91
    falso_script chwd <<'F'
touch "$HOME/driver" "$HOME/modulo-pronto"
F
    item_nvidia && item_nvidia_ok || _falha "status $?"
    assert_contains "$(chamadas)" 'sudo chwd -a'
    assert_eq "" "$(_instalou)"
}

# Os pacotes do driver desligam o nouveau: sem o módulo pronto, o computador ligaria sem nenhum dos dois.
test_driver_without_module_is_removed() {
    _opensuse
    _placa 1c91
    printf '%s\n' bash nvidia-texture-tools >"$HOME/instalados"
    SEM_MODULO=1
    assert_status 1 item_nvidia
    assert_contains "$(chamadas)" 'pkg_remove nvidia-comum nvidia-driver-G06-kmp-default nvidia-driver-G06-kmp-meta'
    assert_not_contains "$(grep ^pkg_remove "$CHAMADAS")" texture
}
test_half_installed_driver_is_removed() {
    _opensuse
    _placa 1c91
    INSTALA_FALHA=1
    assert_status 1 item_nvidia
    assert_contains "$(chamadas)" 'pkg_remove nvidia-comum'
}
test_module_is_checked_for_the_kernel_that_boots_next() {
    _opensuse
    _placa 1c91
    mkdir -p "$MODULOS/7.3.9-1-default" "$MODULOS/7.4.1-1-default"
    touch "$MODULOS/7.3.9-1-default/modules.order"
    item_nvidia || _falha "status $?"
    # A pasta sem modules.order é sobra de um kernel removido.
    assert_contains "$(chamadas)" 'modinfo -k 7.3.10-1-default nvidia'
}

test_reboot_and_flatpak_are_reminded() {
    _opensuse
    _placa 1c91
    item_nvidia
    assert_contains "${AVISOS[*]}" reinicie
    assert_contains "${AVISOS[*]}" 'flatpak update'
    assert_not_contains "${AVISOS[*]}" 'Enroll MOK'
}
test_pending_secure_boot_key_is_explained() {
    _opensuse
    _placa 1c91
    falso mokutil 0 '[key 1]
'
    mkdir -p "$EFIVARS" && printf '\6\0\0\0\1' >"$EFIVARS/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    item_nvidia
    assert_contains "${AVISOS[*]}" 'Enroll MOK'
}
# A chave é registrada com a senha do root. Sem ela, o driver não carregaria e o nouveau estaria desligado.
test_secure_boot_without_root_password_is_refused() {
    _opensuse
    _placa 1c91
    falso passwd 0 'root L 2026-12-24 -1 -1 -1 -1'
    mkdir -p "$EFIVARS" && printf '\6\0\0\0\1' >"$EFIVARS/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    assert_contains "$(item_nvidia 2>&1)" 'sudo passwd root'
    assert_eq "" "$(_instalou)"
    # O driver das placas novas já vem assinado pela distro.
    rm -rf "$PCI_PASTA"
    _placa 2684
    item_nvidia || _falha "status $?"
    assert_contains "$(_instalou)" signed
}
# Com o Secure Boot desligado, a chave não faz falta.
test_key_without_secure_boot_is_not_mentioned() {
    _opensuse
    _placa 1c91
    falso mokutil 0 '[key 1]
'
    mkdir -p "$EFIVARS" && printf '\6\0\0\0\0' >"$EFIVARS/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"
    item_nvidia
    assert_not_contains "${AVISOS[*]}" 'Enroll MOK'
}

test_codecs_are_packages_outside_opensuse() {
    local d
    for d in ubuntu arch; do
        _maquina $d
        instala() { echo "instala $*" >>"$CHAMADAS"; }
        : >"$CHAMADAS"
        item_codecs || _falha "$d: status $?"
        assert_contains "$(chamadas)" 'instala codecs'
        assert_not_contains "$(chamadas)" packman
    done
}
# No openSUSE, o ffmpeg da distro não abre H.264, H.265 e AAC. $HOME/rpms: "nome origem" de cada libavcodec.
_ffmpeg() {
    _maquina opensuse opensuse-tumbleweed
    printf 'libavcodec62 openSUSE\nlibavcodec63 openSUSE\n' >"$HOME/rpms"
    instala() { echo "instala $*" >>"$CHAMADAS"; }
    pacotes_ok() { :; }
    touch "$HOME/repos"
    falso_script rpm <<'F'
case "$*" in
    *whatprovides*) awk '$2 == "packman" { print $1 }' "$HOME/rpms" ;;
    *) awk '{ print $1 }' "$HOME/rpms" ;;
esac
F
    falso_script zypper <<'F'
case "$*" in
    *' lr '*) cat "$HOME/repos" ;;
    *' install '*) sed -i 's/openSUSE/packman/' "$HOME/rpms" ;;
esac
F
}
test_opensuse_codecs_come_from_packman() {
    _ffmpeg
    assert_status 1 item_codecs_ok
    item_codecs && item_codecs_ok || _falha "status $?" "$(chamadas)"
    assert_contains "$(chamadas)" "pkg_repo packman https://ftp.gwdg.de/pub/linux/misc/packman/suse/openSUSE_Tumbleweed/Essentials/ https://ftp.gwdg.de/pub/linux/misc/packman/suse/openSUSE_Tumbleweed/Essentials/repodata/repomd.xml.key $CHAVE_PACKMAN 90"
    assert_contains "$(chamadas)" '--allow-vendor-change --from packman ffmpeg libavcodec62 libavcodec63'
}
# Uma libavcodec antiga da distro continuaria sem os codecs, mesmo com outra do Packman ao lado.
test_one_incomplete_library_is_pending() {
    _ffmpeg
    printf 'libavcodec62 openSUSE\nlibavcodec63 packman\n' >"$HOME/rpms"
    assert_status 1 item_codecs_ok
    printf 'libavcodec62 packman\nlibavcodec63 packman\n' >"$HOME/rpms"
    item_codecs_ok || _falha "deveria estar pronto"
}
test_existing_packman_is_used() {
    _ffmpeg
    echo '3 | meu-packman | Packman | Yes | https://outro.espelho/packman/suse/openSUSE_Tumbleweed/' >"$HOME/repos"
    item_codecs || _falha "status $?"
    assert_not_contains "$(chamadas)" pkg_repo
    assert_contains "$(chamadas)" '--from meu-packman ffmpeg'
}
