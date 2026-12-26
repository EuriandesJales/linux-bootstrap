# Driver da NVIDIA, escolhido pela placa, e codecs de vídeo.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_video_titulo='Vídeo'
secao_video_resumo='driver da NVIDIA para a sua placa e codecs'
secao_video_itens() {
    [ -z "$(_placas_nvidia)" ] || echo "nvidia|Driver da NVIDIA ($(_nome_da_placa))"
    echo 'codecs|Codecs de vídeo e áudio (H.264, H.265 e AAC)'
}

# O ID de cada placa de vídeo da NVIDIA, como 1C91. A parte de áudio da placa não conta.
_placas_nvidia() {
    local d
    for d in "${PCI_PASTA:-/sys/bus/pci/devices}"/*; do
        case "$(cat "$d/vendor" "$d/class" 2>/dev/null | tr '\n' ' ')" in
            '0x10de 0x0300'* | '0x10de 0x0302'* | '0x10de 0x0380'*) cut -c3- "$d/device" | tr a-f A-F ;;
        esac
    done
}
_nome_da_placa() {
    local id nome
    id=$(_placas_nvidia | head -n 1)
    nome=$(PATH="$PATH:/usr/sbin:/sbin" lspci -mm -d "10de:$id" 2>/dev/null | sed -n '1s/^[^[]*\[\([^]]*\)\].*/\1/p')
    echo "${nome:-placa $id}"
}
# _atende LISTA: a lista de placas de um driver, tirada do próprio pacote, inclui todas as deste computador?
_atende() {
    local id
    for id in $(_placas_nvidia); do
        case "$1" in *"v000010DEd0000${id}sv"*) ;; *) return 1 ;; esac
    done
}

# Um driver que já existe fica como está.
item_nvidia_ok() {
    case " $DISPENSADOS " in *' nvidia '*) return 0 ;; esac
    tem_nvidia
}
item_nvidia() {
    local antes kernel status=0
    local -a novos
    pkg_atualiza || return 1
    antes=$(pkg_lista | sort)
    "_nvidia_$DISTRO" || status=$?
    if [ $status -eq 2 ]; then
        DISPENSADOS+=' nvidia'
        anota "Esta distribuição não tem um driver atual da NVIDIA para a sua placa. O livre (nouveau) continua em uso.${SEM_DRIVER:+ $SEM_DRIVER}"
        return 0
    fi
    kernel=$(_proximo_kernel)
    if [ $status -eq 0 ] && PATH="$PATH:/usr/sbin:/sbin" modinfo -k "$kernel" nvidia >/dev/null 2>&1; then
        _avisos_nvidia
        return 0
    fi
    # Os pacotes do driver desligam o nouveau: sem o módulo, o computador ligaria sem nenhum dos dois.
    mapfile -t novos < <(comm -13 <(echo "$antes") <(pkg_lista | sort) | grep nvidia)
    [ ${#novos[@]} -eq 0 ] || {
        pkg_remove "${novos[@]}"
        erro "o driver da NVIDIA não ficou pronto para o kernel $kernel e foi retirado. O livre (nouveau) continua em uso."
    }
    return 1
}

# O kernel que liga da próxima vez: o mais novo e, no openSUSE, do mesmo tipo do atual.
# Uma pasta sem modules.order é sobra de um kernel removido.
_proximo_kernel() {
    local k
    for k in "${MODULOS:-/usr/lib/modules}"/*/modules.order; do
        k=$(basename "$(dirname "$k")")
        [ "$DISTRO" != opensuse ] || [ "${k##*-}" = "$(_sabor_do_kernel)" ] || continue
        echo "$k"
    done | sort -V | tail -n 1
}

_secure_boot() {
    [ "$(tail -c 1 "${EFIVARS:-/sys/firmware/efi/efivars}"/SecureBoot-* 2>/dev/null | od -An -tu1 | tr -d ' ')" = 1 ]
}
_avisos_nvidia() {
    anota "Driver da NVIDIA: reinicie para ele entrar em uso e, depois, rode: flatpak update. Se ficar sem vídeo, veja \"Desfazer\" no README."
    # O módulo montado no computador é assinado com uma chave nova, que só vale depois de registrada.
    ! _secure_boot || [ -z "$(sudo mokutil --list-new 2>/dev/null)" ] ||
        anota "Secure Boot: ao reiniciar, aparece uma tela azul. Escolha Enroll MOK, Continue e Yes, e digite a senha do root (o teclado fica no padrão americano). Sem isso, o driver não carrega."
}

# Cada _nvidia_DISTRO instala o driver que a própria distro indica para a placa.
# Status 2: não há um para ela.

# O módulo é montado para o kernel mais novo do repositório e não serviria para um anterior.
_kernel_em_dia() {
    LC_ALL=C zypper --non-interactive --no-refresh info "kernel-$(_sabor_do_kernel)" | grep -q '^Status *: up-to-date'
}
# No repositório da NVIDIA para o openSUSE, cada pacote "-kmp-meta" traz a lista das placas que atende.
_nvidia_opensuse() {
    local meta sabor url=https://download.nvidia.com/opensuse/tumbleweed
    sabor=$(_sabor_do_kernel)
    [ "$(_os ID)" != opensuse-leap ] || url=https://download.nvidia.com/opensuse/leap/$(_os VERSION_ID)
    _kernel_em_dia || {
        erro "há um kernel mais novo que o deste computador, e o driver seria montado para ele. Rode antes 'sudo zypper dup' e reinicie."
        return 1
    }
    pkg_repo nvidia "$url" "$url/repodata/repomd.xml.key" "$CHAVE_NVIDIA" || return 1
    for meta in $(LC_ALL=C zypper --non-interactive --no-refresh search 'nvidia*-kmp-meta' |
        grep -o 'nvidia[^ ]*-kmp-meta' | sed 's/.*-G\([0-9]*\)-.*/\1 &/' | sort -rn | cut -d' ' -f2); do
        _atende "$(LC_ALL=C zypper --non-interactive --no-refresh info --supplements "$meta")" || continue
        # Só os "signed" já vêm assinados pela distro. A chave dos outros é registrada com a senha do root.
        if [[ $meta != *-signed-* ]] && _secure_boot && ! sudo passwd -S root | grep -q '^root P'; then
            erro "com o Secure Boot ligado, este driver precisa que o root tenha uma senha. Crie uma com 'sudo passwd root' e rode de novo."
            return 1
        fi
        pkg_instala "$meta" "${meta%meta}$sabor" || return 1
        return 0
    done
    return 2
}

_nvidia_ubuntu() {
    local -a pacotes
    if [ "$(_os ID)" = pop ]; then
        mapfile -t pacotes < <(_driver_do_pop)
    else
        instala ubuntu-drivers || return 1
        # Só vale a indicação que traz o módulo já assinado para o kernel em uso.
        read -ra pacotes < <(ubuntu-drivers list --recommended 2>/dev/null | grep -m 1 linux-modules-nvidia)
    fi
    [ ${#pacotes[@]} -gt 0 ] || return 2
    pkg_instala "${pacotes[@]}" || return 1
}
# O ubuntu-drivers não conhece bem os pacotes do Pop!_OS. Neles, o campo Modaliases lista as placas.
_driver_do_pop() {
    local p
    for p in $(apt-cache pkgnames nvidia-driver- | grep -E '^nvidia-driver-[5-9][0-9][0-9](-open)?$' | sort -rV); do
        _atende "$(apt-cache --no-all-versions show "$p")" && echo "$p" && return
    done
}

_nvidia_arch() {
    local id
    local -a kernels pacotes
    # O CachyOS tem uma ferramenta própria, que também atende placas antigas.
    if tem chwd; then
        roda sudo chwd -a || return 1
        tem_nvidia || return 2
        return 0
    fi
    # O driver do Arch atende da série GTX 16 em diante (ID 1E00).
    for id in $(_placas_nvidia); do
        [ $((16#$id)) -ge $((16#1E00)) ] || {
            SEM_DRIVER='O anterior, 580, só existe no AUR: nvidia-580xx-dkms.'
            return 2
        }
    done
    # Só os kernels linux e linux-lts têm o módulo pronto. Com outro instalado, ele é montado para todos.
    mapfile -t kernels < <(cat "${MODULOS:-/usr/lib/modules}"/*/pkgbase 2>/dev/null | sort -u)
    [ ${#kernels[@]} -gt 0 ] || kernels=(linux)
    case "${kernels[*]}" in
        linux | linux-lts | 'linux linux-lts') pacotes=("${kernels[@]/#linux/nvidia-open}") ;;
        *) pacotes=(nvidia-open-dkms "${kernels[@]/%/-headers}") ;;
    esac
    pkg_instala nvidia-utils "${pacotes[@]}" || return 1
}

item_codecs_ok() { pacotes_ok codecs && { [ "$DISTRO" != opensuse ] || _ffmpeg_completo; }; }
item_codecs() {
    instala codecs || return 1
    [ "$DISTRO" != opensuse ] || _ffmpeg_completo || _ffmpeg_do_packman
}

# O ffmpeg do openSUSE vem sem H.264, H.265 e AAC. O do Packman vem completo, e cada libavcodec dele
# fornece "libavcodec-full". Podem existir várias versões instaladas, e cada programa usa a sua.
_libavcodec() { rpm -qa --qf '%{NAME}\n' 'libavcodec[0-9]*' | grep -v -- -32bit | sort -u; }
_ffmpeg_completo() {
    [ "$(_libavcodec)" = "$(rpm -q --whatprovides --qf '%{NAME}\n' libavcodec-full | grep -v -- -32bit | sort -u)" ]
}
_ffmpeg_do_packman() {
    local repo url=https://ftp.gwdg.de/pub/linux/misc/packman/suse
    repo=$(zypper --non-interactive --no-refresh lr --uri --show-enabled-only | grep -i packman | head -n 1 | cut -d'|' -f2 | tr -d ' ')
    if [ -z "$repo" ]; then
        # O "Essentials" tem só os codecs. O repositório completo também trocaria o driver de vídeo livre.
        case "$(_os ID)" in
            opensuse-leap) url+="/openSUSE_Leap_$(_os VERSION_ID)/Essentials/" ;;
            opensuse-slowroll) url+=/openSUSE_Slowroll/Essentials/ ;;
            *) url+=/openSUSE_Tumbleweed/Essentials/ ;;
        esac
        pkg_repo packman "$url" "${url}repodata/repomd.xml.key" "$CHAVE_PACKMAN" 90 || return 1
        repo=packman
    fi
    # shellcheck disable=SC2046  # um pacote por palavra
    _zypper install --no-recommends --auto-agree-with-licenses --allow-vendor-change --from "$repo" ffmpeg $(_libavcodec)
}
