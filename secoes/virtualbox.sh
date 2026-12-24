# VirtualBox, com proteção para não trocar o kernel de quem usa o driver da NVIDIA.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_virtualbox_titulo='VirtualBox'
secao_virtualbox_resumo='VirtualBox e módulo do kernel'
secao_virtualbox_itens() {
    cat <<'EOF'
virtualbox|VirtualBox e módulo do kernel
vbox_grupo|Seu usuário no grupo vboxusers (USB nas máquinas virtuais)
EOF
}

# O VirtualBox da Oracle vale como está. O da distro só está pronto com o módulo do kernel.
item_virtualbox_ok() {
    tem VBoxManage || return 1
    ! pkg_tem virtualbox || PATH="$PATH:/usr/sbin:/sbin" modinfo vboxdrv || pacotes_ok virtualbox
}
item_virtualbox() {
    pkg_atualiza || return 1
    if [ "$OPT_PERMITIR_KERNEL" -eq 0 ] && tem_nvidia && troca_kernel virtualbox; then
        erro "instalar o VirtualBox agora trocaria o kernel, e o driver da NVIDIA pode parar de funcionar.
    Atualize o sistema, reinicie, confira o vídeo e rode de novo. Para instalar assim mesmo: --permitir-kernel"
        return 1
    fi
    instala virtualbox || return 1
    roda sudo modprobe vboxdrv ||
        anota "O módulo do VirtualBox não carregou. Reinicie. Se continuar, o Secure Boot pode estar bloqueando: registre a chave ou desligue-o na BIOS."
    _avisa_vbox_com_kvm
}

_avisa_vbox_com_kvm() {
    local versao kernel
    versao=$(VBoxManage --version 2>/dev/null | tail -n 1)
    kernel=$(uname -r)
    if ! version_ge "${versao:-0}" 7.2.2; then
        anota "VirtualBox ${versao%%[_r]*}: antes do 7.2.2, ele e o KVM não ligam máquinas virtuais ao mesmo tempo."
    elif ! version_ge "$kernel" 6.16; then
        anota "Kernel $kernel: antes do 6.16, o VirtualBox e o KVM não ligam máquinas virtuais ao mesmo tempo."
    fi
}

item_vbox_grupo_ok() { grupo_tem vboxusers; }
item_vbox_grupo() { grupo_entra vboxusers; }
