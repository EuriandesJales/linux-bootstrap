# Seção KVM num computador de verdade (o runner do GitHub), sem container. Instala pacotes: não rode no seu.
# shellcheck shell=bash
# shellcheck source=/dev/null
. "$(dirname "$0")/../lib/assert.sh"
RAIZ=$(cd "$(dirname "$0")/../.." && pwd)
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "só roda no GitHub Actions" >&2; exit 2; }
_v() { sudo virsh -c qemu:///system "$@"; }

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

falhas=0
for t in test_kvm_section test_network_active test_vm_boots test_second_run_changes_nothing; do
    if ("$t"); then echo "PASS $t"; else echo "FAIL $t"; falhas=$((falhas + 1)); fi
done
[ "$falhas" -eq 0 ]
