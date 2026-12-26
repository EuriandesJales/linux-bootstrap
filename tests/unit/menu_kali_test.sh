. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
OPT_DRY_RUN=0 OPT_YES=1 OPT_BASE_DEVBOX= USER=ana
DISTRO=ubuntu
. "$RAIZ/distros/ubuntu.sh"
instala() { echo "instala $*" >>"$CHAMADAS"; }

# Um "7z" que é só um arquivo de texto: o wget, o 7z e o libvirt são falsos; o SHA256 é de verdade.
. "$RAIZ/secoes/kvm.sh"
. "$RAIZ/secoes/kali.sh"
echo 'imagem de mentira' >"$HOME/origem.7z"
KALI_SHA256=$(sha256sum "$HOME/origem.7z" | cut -d' ' -f1)
KALI_BYTES=$(wc -c <"$HOME/origem.7z")
KALI_DISCOS="$HOME/discos"
mkdir -p "$KALI_DISCOS"
baixado="$HOME/.cache/linux-bootstrap/kali-linux-2026.4-qemu-amd64.7z"
disco="$KALI_DISCOS/kali-2026.4.qcow2"
item_kvm_rede_ok() { :; }
falso df 0 'Filesystem 1024-blocks Used Available Capacity Mounted
/dev/x 99999999 1 50000000 1% /'
falso_script wget <<'F'
cat "$HOME/origem.7z" >"${@: -2:1}"
F
falso_script 7z <<'F'
for a in "$@"; do case $a in -o*) d=${a#-o} ;; esac; done
[ -z "$(ls -A "$d" 2>/dev/null)" ] || { echo "sobrou lixo" >&2; exit 1; }
mkdir -p "$d/kali" && echo disco >"$d/kali/kali.qcow2"
F
falso_script virsh <<'F'
case "$*" in *dominfo*) [ -e "$HOME/vm" ] ;; esac
F
falso_script virt-install <<'F'
touch "$HOME/vm"
F

test_creates_vm() {
    assert_status 1 item_kali_vm_ok
    item_kali_vm >/dev/null && item_kali_vm_ok || _falha "status $?" "$(chamadas)"
    assert_eq disco "$(cat "$disco")"
    assert_contains "$(chamadas)" "--name kali"
    assert_contains "$(chamadas)" "--noreboot"
}
test_checking_vm_never_asks_for_password() {
    touch "$HOME/vm"
    falso sudo 1
    item_kali_vm_ok || _falha "a VM já existe"
    assert_eq "" "$(grep '^sudo' "$CHAMADAS")"
}
test_not_enough_space() {
    falso df 0 'Filesystem 1024-blocks Used Available Capacity Mounted
/dev/x 99999999 1 20000000 99% /'
    assert_status 1 item_kali_vm
    assert_contains "$(item_kali_vm 2>&1)" '30 GB'
    assert_not_contains "$(chamadas)" wget
}
test_download_resumes() {
    mkdir -p "$(dirname "$baixado")"
    head -c 5 "$HOME/origem.7z" >"$baixado"
    item_kali_vm >/dev/null
    assert_contains "$(grep ^wget "$CHAMADAS")" ' -c '
}
test_failed_download_is_kept() {
    falso_script wget <<'F'
head -c 5 "$HOME/origem.7z" >"${@: -2:1}"; exit 4
F
    assert_status 1 item_kali_vm
    assert_file "$baixado"
    assert_no_file "$disco"
}
test_complete_download_is_not_repeated() {
    mkdir -p "$(dirname "$baixado")"
    cp "$HOME/origem.7z" "$baixado"
    item_kali_vm >/dev/null || _falha "status $?"
    assert_not_contains "$(chamadas)" wget
}
test_bad_hash_not_extracted() {
    KALI_SHA256=errado
    assert_status 1 item_kali_vm
    assert_no_file "$baixado"
    assert_eq "" "$(grep '^7z' "$CHAMADAS")"
}
test_existing_vm_untouched() {
    touch "$HOME/vm"
    item_kali_vm_ok || _falha "deveria estar pronto"
}
test_existing_disk_is_never_overwritten() {
    echo 'dados da pessoa' >"$disco"
    item_kali_vm >/dev/null || _falha "status $?"
    assert_eq 'dados da pessoa' "$(cat "$disco")"
    assert_not_contains "$(chamadas)" wget
}
test_interrupted_extraction_restarts() {
    mkdir -p "$KALI_DISCOS/.kali-extraindo/pela-metade"
    item_kali_vm >/dev/null || _falha "status $?"
    assert_no_file "$KALI_DISCOS/.kali-extraindo"
}
test_archive_removed_after_success() {
    item_kali_vm >/dev/null
    assert_no_file "$baixado"
}
test_mentions_default_password() {
    item_kali_vm >/dev/null
    assert_contains "${AVISOS[*]}" passwd
}
test_without_kvm_fails_clearly() {
    item_kvm_rede_ok() { return 1; }
    assert_status 1 item_kali_vm
    assert_contains "$(item_kali_vm 2>&1)" KVM/QEMU
    assert_not_contains "$(chamadas)" wget
}
test_dry_run_never_asks_password() {
    OPT_DRY_RUN=1
    item_kali_vm_ok
    assert_eq "" "$(grep '^sudo' "$CHAMADAS" | grep -v 'sudo -n')"
}

# No Ubuntu 22.04, o pacote 7zip só traz o comando 7zz.
test_7zz_is_accepted() {
    mv "$FALSOS/7z" "$FALSOS/7zz"
    tem() { [ "$1" != 7z ] && command -v "$1" >/dev/null; }
    item_kali_vm >/dev/null || _falha "status $?"
    assert_contains "$(chamadas)" 'sudo 7zz x'
}
test_no_extractor_stops_before_download() {
    tem() { case "$1" in 7z*) return 1 ;; esac; command -v "$1" >/dev/null; }
    assert_status 1 item_kali_vm
    assert_not_contains "$(chamadas)" wget
}
