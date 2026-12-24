# Virtualização com KVM/QEMU, libvirt e virt-manager.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_kvm_titulo='KVM/QEMU'
secao_kvm_resumo='QEMU, libvirt e virt-manager'
secao_kvm_itens() {
    cat <<'EOF'
kvm_cpu|Virtualização no processador (/dev/kvm)
kvm_pacotes|QEMU, libvirt, virt-manager, UEFI e TPM
kvm_servico|Serviço libvirt
kvm_rede|Rede padrão das máquinas virtuais
kvm_grupo|Seu usuário no grupo libvirt
EOF
}

LIBVIRT_MODULAR='virtqemud virtnetworkd virtstoraged virtnodedevd virtsecretd virtnwfilterd'

item_kvm_cpu_ok() { [ -e "${KVM_DEV:-/dev/kvm}" ]; }
item_kvm_cpu() {
    local modulo
    case " $(grep -m 1 '^flags' "${CPUINFO:-/proc/cpuinfo}") " in
        *' vmx '*) modulo=kvm_intel ;;
        *' svm '*) modulo=kvm_amd ;;
        *)
            erro "o processador não tem virtualização, ou ela está escondida (comum dentro de outra máquina virtual)."
            return 1
            ;;
    esac
    roda sudo modprobe "$modulo"
    item_kvm_cpu_ok || {
        erro "o /dev/kvm não apareceu. Ligue a virtualização (Intel VT-x ou AMD SVM) na BIOS e reinicie."
        return 1
    }
}

item_pacotes kvm_pacotes qemu libvirt virt-manager uefi tpm

# O libvirt tem um serviço único (libvirtd) ou um por função, conforme a distro.
item_kvm_servico_ok() {
    local s
    servico_ligado libvirtd.service && return 0
    for s in $LIBVIRT_MODULAR; do servico_ligado "$s.socket" || return 1; done
}
item_kvm_servico() {
    local s
    local -a unidades=()
    if ! tem_systemd || servico_existe libvirtd.service; then
        servico_liga libvirtd.service
        return
    fi
    for s in $LIBVIRT_MODULAR; do unidades+=("$s.socket"); done
    servico_liga "${unidades[@]}"
}

# Na simulação, conexão só de leitura: o libvirt a libera para qualquer usuário, sem senha.
_virsh() {
    if [ "$OPT_DRY_RUN" -eq 1 ]; then
        LC_ALL=C virsh --readonly -c qemu:///system "$@"
    else
        sudo env LC_ALL=C virsh -c qemu:///system "$@"
    fi
}
item_kvm_rede_ok() {
    local info
    tem virsh || return 1
    info=$(_virsh net-info default 2>/dev/null) || return 1
    grep -Eq '^Active: +yes' <<<"$info" && grep -Eq '^Autostart: +yes' <<<"$info"
}
item_kvm_rede() {
    local info
    info=$(_virsh net-info default 2>/dev/null) || {
        roda _virsh net-define /usr/share/libvirt/networks/default.xml || return 1
        info=''
    }
    grep -Eq '^Active: +yes' <<<"$info" || roda _virsh net-start default || return 1
    roda _virsh net-autostart default
}

item_kvm_grupo_ok() { grupo_tem libvirt; }
item_kvm_grupo() { grupo_entra libvirt; }
