# Máquina virtual do Kali Linux, a partir da imagem oficial para QEMU.
# shellcheck shell=bash
# shellcheck disable=SC2034
# shellcheck source=/dev/null
. "$BOOTSTRAP_DIR/imagens/kali.env"

secao_kali_titulo='VM do Kali'
secao_kali_resumo='baixa 4 GB e ocupa cerca de 17 GB'
secao_kali_itens() { echo "kali_vm|Máquina virtual do Kali $KALI_VERSION"; }

KALI_DISCOS=/var/lib/libvirt/images

item_kali_vm_ok() { tem virsh && _virsh_le dominfo kali >/dev/null 2>&1; }
item_kali_vm() {
    local disco="$KALI_DISCOS/kali-$KALI_VERSION.qcow2"
    if ! item_kvm_rede_ok; then
        erro "a VM do Kali precisa do KVM/QEMU funcionando. Marque também a seção KVM/QEMU."
        return 1
    fi
    # Um disco que já existe pode ter dados da pessoa: é usado como está.
    if ! sudo test -e "$disco"; then
        instala 7zip || return 1
        _kali_7z >/dev/null || {
            erro "não achei o comando 7z depois de instalar o pacote 7zip."
            return 1
        }
        _kali_baixa && _kali_extrai "$disco" || return 1
    fi
    instala virt-manager || return 1
    roda sudo virt-install --connect qemu:///system --name kali --memory 4096 --vcpus 2 \
        --cpu host-passthrough --disk "path=$disco,format=qcow2,bus=virtio" --network network=default \
        --graphics spice --import --osinfo detect=on,require=off --noautoconsole --noreboot || return 1
    anota "Kali: abra o virt-manager e ligue a VM. Usuário e senha são kali: troque a senha com o comando passwd."
}

# No Ubuntu 22.04, o pacote 7zip só traz o comando 7zz.
_kali_7z() {
    local c
    for c in 7z 7zz; do tem "$c" && echo "$c" && return; done
    return 1
}
_kali_arquivo() { echo "$HOME/.cache/linux-bootstrap/$(basename "$KALI_URL")"; }

# _tem_espaco PASTA GB
_tem_espaco() {
    local livres
    livres=$(LC_ALL=C df -Pk "$1" | awk 'NR == 2 { print $4 }')
    [ "${livres:-0}" -ge $(($2 * 1024 * 1024)) ] || {
        erro "falta espaço em $1: são necessários $2 GB livres."
        return 1
    }
}

_kali_baixa() {
    local arquivo tamanho
    arquivo=$(_kali_arquivo)
    mkdir -p "$(dirname "$arquivo")" || return 1
    tamanho=$(stat -c %s "$arquivo" 2>/dev/null || echo 0)
    _tem_espaco "$KALI_DISCOS" 30 || return 1
    if [ "$tamanho" -lt "$KALI_BYTES" ]; then
        _tem_espaco "$(dirname "$arquivo")" 5 || return 1
        instala wget || return 1
        info "baixando 4 GB; se parar no meio, rode de novo que ele continua."
        # Sem `roda`: o progresso precisa aparecer na tela.
        wget -q --show-progress --tries=5 --timeout=60 -c -O "$arquivo" "$KALI_URL" </dev/null || {
            erro "o download parou. Rode de novo para continuar de onde estava."
            return 1
        }
    fi
    info "conferindo o arquivo..."
    if [ "$(sha256sum "$arquivo" | cut -d' ' -f1)" != "$KALI_SHA256" ]; then
        rm -f "$arquivo"
        erro "o arquivo baixado não confere com o oficial e foi apagado. Rode de novo."
        return 1
    fi
}

# Extrai ao lado do destino e só então dá o nome final: um disco pela metade nunca é usado.
_kali_extrai() {
    local disco=$1 pasta="$KALI_DISCOS/.kali-extraindo" status=0
    local arquivo imagem
    arquivo=$(_kali_arquivo)
    info "extraindo..."
    roda sudo rm -rf "$pasta" &&
        roda sudo mkdir "$pasta" &&
        roda sudo "$(_kali_7z)" x -y "-o$pasta" "$arquivo" &&
        imagem=$(sudo find "$pasta" -name '*.qcow2' | head -n 1) &&
        [ -n "$imagem" ] && roda sudo mv "$imagem" "$disco" || status=1
    roda sudo rm -rf "$pasta"
    [ $status -eq 0 ] || {
        erro "não consegui extrair a imagem do Kali."
        return 1
    }
    rm -f "$arquivo"
}
