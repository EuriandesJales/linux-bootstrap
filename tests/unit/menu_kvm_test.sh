. "$RAIZ/tests/lib/falsos.sh"
. "$RAIZ/bootstrap.sh"
falso_sudo
DISTRO=ubuntu OPT_DRY_RUN=0 USER=ana
. "$RAIZ/distros/ubuntu.sh"
. "$RAIZ/secoes/kvm.sh"
instala() { :; }

# systemd falso: $HOME/unidades lista as que existem e $HOME/ativas, as ligadas.
_systemd() {
    printf '%s\n' "$@" >"$HOME/unidades"
    touch "$HOME/ativas"
    mkdir -p "$HOME/run-systemd"
    export SYSTEMD_RUN="$HOME/run-systemd"
    falso_script systemctl <<'F'
case "$1" in
    cat) grep -qx -- "$2" "$HOME/unidades" ;;
    is-active | is-enabled) grep -qx -- "${@: -1}" "$HOME/ativas" ;;
    enable) for u in "$@"; do case $u in *.*) echo "$u" >>"$HOME/ativas" ;; esac; done ;;
esac
F
}
# libvirt falso: $HOME/redes tem "nome ativa autostart". A conexão só de leitura recusa mudanças.
_libvirt() {
    printf '%s' "$1" >"$HOME/redes"
    falso_script virsh <<'F'
if [ "$1" = --readonly ]; then shift; [ "$3" = net-info ] || exit 1; fi
[ "$1" = -c ] && shift 2
r=$(cat "$HOME/redes")
case "$1" in
    net-info) [ -n "$r" ] || exit 1; set -- $r; printf 'Name: %s\nActive:         %s\nAutostart:      %s\n' "$@" ;;
    net-define) echo 'default no no' >"$HOME/redes" ;;
    net-start) sed -i 's/default no/default yes/' "$HOME/redes" ;;
    net-autostart) sed -i 's/no$/yes/' "$HOME/redes" ;;
esac
F
}

test_cpu_without_vmx_or_svm() {
    echo 'flags : fpu sse2' >"$HOME/cpuinfo"
    CPUINFO="$HOME/cpuinfo" KVM_DEV="$HOME/kvm"
    assert_status 1 item_kvm_cpu_ok
    assert_contains "$(item_kvm_cpu 2>&1)" 'não tem'
}

test_kvm_device_missing_mentions_bios() {
    echo 'flags : fpu vmx sse2' >"$HOME/cpuinfo"
    CPUINFO="$HOME/cpuinfo" KVM_DEV="$HOME/kvm"
    falso modprobe 1
    assert_status 1 item_kvm_cpu_ok
    assert_status 1 item_kvm_cpu
    assert_contains "$(item_kvm_cpu 2>&1)" BIOS
    : >"$KVM_DEV"
    item_kvm_cpu_ok || _falha "com o dispositivo deveria estar pronto"
}

test_monolithic_libvirtd() {
    _systemd libvirtd.service libvirtd.socket
    assert_status 1 item_kvm_servico_ok
    item_kvm_servico && item_kvm_servico_ok || _falha "status $?"
    assert_eq libvirtd.service "$(cat "$HOME/ativas")"
}

test_modular_daemons() {
    _systemd virtqemud.service virtqemud.socket virtnetworkd.socket virtstoraged.socket virtnodedevd.socket virtsecretd.socket virtnwfilterd.socket
    item_kvm_servico && item_kvm_servico_ok || _falha "status $?"
    assert_eq "virtnetworkd.socket virtnodedevd.socket virtnwfilterd.socket virtqemud.socket virtsecretd.socket virtstoraged.socket " \
        "$(sort "$HOME/ativas" | tr '\n' ' ')"
}

test_running_libvirtd_wins_over_modular() {
    _systemd libvirtd.service virtqemud.socket virtnetworkd.socket virtstoraged.socket virtnodedevd.socket virtsecretd.socket virtnwfilterd.socket
    echo libvirtd.service >"$HOME/ativas"
    item_kvm_servico_ok || _falha "libvirtd ligado já basta"
}

test_without_systemd_explains() {
    export SYSTEMD_RUN="$HOME/nada"
    assert_status 1 item_kvm_servico
    assert_contains "$(item_kvm_servico 2>&1)" systemd
}

test_default_network_started_and_autostart() {
    _libvirt 'default no no'
    item_kvm_rede && item_kvm_rede_ok || _falha "status $?"
    assert_contains "$(chamadas)" 'net-autostart default'
    assert_not_contains "$(chamadas)" net-define
}

test_network_defined_when_missing() {
    _libvirt ''
    item_kvm_rede && item_kvm_rede_ok || _falha "status $?"
    assert_contains "$(chamadas)" 'net-define /usr/share/libvirt/networks/default.xml'
}

test_active_network_untouched() {
    _libvirt 'default yes yes'
    item_kvm_rede_ok || _falha "já estava ativa"
    item_kvm_rede
    assert_not_contains "$(chamadas)" net-start
}

# Sem --readonly e sem sudo, o libvirt pode abrir a janela de senha do sistema.
test_dry_run_sees_network_without_password() {
    _libvirt 'default yes yes'
    falso sudo 1
    OPT_DRY_RUN=1
    item_kvm_rede_ok || _falha "a rede já está ativa"
    assert_eq "" "$(grep '^sudo' "$CHAMADAS")"
    assert_eq "" "$(grep '^virsh' "$CHAMADAS" | grep -v -- --readonly)"
}

test_user_joins_libvirt_group_once() {
    falso_script getent <<'F'
[ "$2" = libvirt ] && echo "libvirt:x:123:$(cat "$HOME/membros" 2>/dev/null)"
F
    falso_script usermod <<'F'
echo ana >"$HOME/membros"
F
    assert_status 1 item_kvm_grupo_ok
    item_kvm_grupo && item_kvm_grupo_ok || _falha "status $?"
    item_kvm_grupo
    assert_eq "usermod -aG libvirt ana" "$(grep ^usermod "$CHAMADAS")"
    assert_contains "${AVISOS[*]}" 'Saia da sessão'
}
