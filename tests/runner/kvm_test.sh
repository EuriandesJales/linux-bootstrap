# Seção KVM num computador de verdade (o runner do GitHub), sem container. Instala pacotes: não rode no seu.
# shellcheck shell=bash
# shellcheck source=/dev/null
. "$(dirname "$0")/../lib/assert.sh"
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "só roda no GitHub Actions" >&2; exit 2; }
_v() { sudo virsh -c qemu:///system "$@"; }

# Um Btrfs de verdade, num arquivo, com a configuração "root" do snapper.
test_prepara_snapper() {
    sudo apt-get update -q >/dev/null && sudo apt-get install -y -q snapper btrfs-progs >/dev/null
    truncate -s 600M /tmp/btrfs.img && mkfs.btrfs -q /tmp/btrfs.img
    sudo mkdir -p /mnt/btrfs && sudo mount -o loop /tmp/btrfs.img /mnt/btrfs
    sudo snapper -c root create-config /mnt/btrfs || _falha "create-config: $?"
}
_pares() { sudo snapper -c root list | grep -c linux-bootstrap; }
test_snapshot_pair_created() { assert_eq 2 "$(_pares)"; }
test_no_new_snapshot_on_second_run() { assert_eq 2 "$(_pares)"; }
test_capture_without_root() {
    "$RAIZ/bootstrap.sh" --secoes=programacao --yes --sem-snapshot >/tmp/prog.txt 2>&1
    grep -q 'Wireshark.*root$' /tmp/prog.txt || _falha "$(tail -20 /tmp/prog.txt)"
    ping -i 0.2 -c 20 127.0.0.1 >/dev/null &
    sg wireshark -c 'dumpcap -q -i lo -c 2 -a duration:8 -w /tmp/captura.pcapng' || _falha "não capturou"
    [ -s /tmp/captura.pcapng ] || _falha "captura vazia"
}

test_kvm_section() {
    "$RAIZ/bootstrap.sh" --secoes=kvm --yes || _falha "status $?" "$(tail -n 40 ~/.local/state/linux-bootstrap/*.log)"
}
test_network_active() {
    assert_contains "$(_v net-list)" default
    assert_contains "$(getent group libvirt)" "$(id -un)"
}
test_vm_boots() {
    sudo virt-install --connect qemu:///system --name teste --memory 256 --vcpus 1 --virt-type kvm --disk none \
        --boot hd --import --osinfo detect=on,require=off --graphics none --noautoconsole || _falha "virt-install: $?"
    sleep 3
    assert_eq running "$(_v domstate teste | head -1)"
    assert_contains "$(_v dumpxml teste)" "domain type='kvm'"
    _v destroy teste && _v undefine teste
}
test_second_run_changes_nothing() {
    local saida
    saida=$("$RAIZ/bootstrap.sh" --secoes=kvm --yes) || _falha "status $?"
    assert_eq 5 "$(grep -c 'já pronto' <<<"$saida")"
}
# A permissão dos controles com o udev de verdade, que os containers não têm.
test_controllers_permission() {
    # shellcheck disable=SC2034,SC2317,SC2329  # lidos por secoes/jogos.sh
    (
        # shellcheck source=/dev/null
        . "$RAIZ/bootstrap.sh"
        le_opcoes --secoes=jogos --yes && confere_maquina && carrega_secoes || exit 1
        DEVBOX_LOG=$(mktemp)
        roda_item controles Controles
        [ -z "$PASSOS_FALHOS" ] || { cat "$DEVBOX_LOG"; exit 1; }
        roda_item controles Controles | grep -q 'já pronto'
    ) || _falha "o item falhou"
    [ -e /dev/uinput ] || { echo "  este kernel não tem o /dev/uinput: só a regra foi conferida"; return 0; }
    assert_contains "$(udevadm info --query=property --name=/dev/uinput)" ':uaccess:'
}

# O caminho inteiro do Kali, com um disco vazio no lugar da imagem de 4 GB.
test_kali_item() {
    local pasta
    pasta=$(mktemp -d)
    sudo apt-get install -y -q 7zip >/dev/null
    qemu-img create -q -f qcow2 "$pasta/kali.qcow2" 64M
    (cd "$pasta" && 7z a -bso0 imagem.7z kali.qcow2 && python3 -m http.server 8099 --bind 127.0.0.1 >/dev/null 2>&1) &
    sleep 3
    # shellcheck disable=SC2034,SC2317,SC2329  # lidos por secoes/kali.sh
    (
        # shellcheck source=/dev/null
        . "$RAIZ/bootstrap.sh"
        le_opcoes --secoes=kali --yes && confere_maquina && carrega_secoes || exit 1
        KALI_URL=http://127.0.0.1:8099/imagem.7z
        KALI_SHA256=$(sha256sum "$pasta/imagem.7z" | cut -d' ' -f1)
        KALI_BYTES=$(stat -c %s "$pasta/imagem.7z")
        _tem_espaco() { :; }
        DEVBOX_LOG="$pasta/log"
        roda_item kali_vm Kali
        [ -z "$PASSOS_FALHOS" ] || { cat "$pasta/log"; exit 1; }
        roda_item kali_vm Kali | grep -q 'já pronto'
    ) || _falha "o item falhou"
    assert_eq "shut off" "$(_v domstate kali | head -1)"
    _v start kali || _falha "a VM não ligou"
    assert_eq running "$(_v domstate kali | head -1)"
}
test_kali_undo() {
    _v destroy kali
    desfazer_do_readme 'VM do Kali' >/tmp/desfaz.sh
    assert_eq 2 "$(wc -l </tmp/desfaz.sh)"
    bash -e /tmp/desfaz.sh || _falha "o comando do README falhou"
    assert_eq '' "$(_v list --all --name | grep kali)"
    assert_eq '' "$(sudo ls /var/lib/libvirt/images | grep kali)"
}

falhas=0
for t in test_prepara_snapper test_kvm_section test_snapshot_pair_created test_network_active test_vm_boots test_second_run_changes_nothing \
    test_no_new_snapshot_on_second_run test_kali_item test_kali_undo test_capture_without_root test_controllers_permission; do
    if ("$t"); then echo "PASS $t"; else echo "FAIL $t"; falhas=$((falhas + 1)); fi
done
[ "$falhas" -eq 0 ]
