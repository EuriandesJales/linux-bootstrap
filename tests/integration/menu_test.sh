# O menu num computador recém-instalado: openSUSE, Ubuntu e Arch, com um usuário comum e sudo.
. /src/tests/lib/integra.sh

lista_pacotes() {
    if command -v rpm >/dev/null && ! command -v dpkg >/dev/null; then
        rpm -qa | sort
    elif command -v pacman >/dev/null; then
        pacman -Q
    else
        dpkg-query -W -f '${Package} ${Version}\n'
    fi
}

como_ana() { sudo -u ana --preserve-env HOME=/home/ana LANG=C.UTF-8 bash -c "cd && $1"; }
menu() { como_ana "repo/bootstrap.sh $*"; }

test_prepara() {
    if command -v zypper >/dev/null; then
        zypper --non-interactive --gpg-auto-import-keys refresh && zypper --non-interactive install --no-recommends sudo util-linux
    elif command -v pacman >/dev/null; then
        grep -q '^\[multilib\]' /etc/pacman.conf || touch /tmp/sem-multilib
        pacman -Syu --noconfirm --needed sudo
    else
        apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y sudo
    fi || _falha "preparação falhou"
    useradd -m -s /bin/bash ana
    echo 'Defaults env_keep += "https_proxy HTTPS_PROXY no_proxy NO_PROXY SSL_CERT_FILE"' >/etc/sudoers.d/ana
    echo 'ana ALL=(ALL) NOPASSWD: ALL' >>/etc/sudoers.d/ana
    cp -r /src /home/ana/repo && chown -R ana /home/ana/repo
}

test_cancel_changes_nothing() {
    # Com o whiptail presente, o botão Cancelar da primeira tela não muda nada.
    como_ana '. repo/bootstrap.sh; confere_maquina; pkg_atualiza; pkg_instala $(pkg_nome whiptail)' || _falha "sem whiptail"
    lista_pacotes >/tmp/antes
    # O whiptail descarta o que for digitado antes de a tela abrir.
    : >/tmp/tela
    {
        for _ in $(seq 60); do
            grep -aq Cancelar /tmp/tela && break
            sleep 0.5
        done
        sleep 1
        printf '\t'; sleep 0.3; printf '\t'; sleep 0.3; printf '\r'
        sleep 3
    } | como_ana 'TERM=xterm timeout 40 script -qec repo/bootstrap.sh /dev/null' >/tmp/tela || _falha "status $?" "$(tail -c 600 /tmp/tela)"
    grep -aq 'Sistema base' /tmp/tela || _falha "o menu não abriu" "$(tail -c 600 /tmp/tela)"
    grep -aq cancelado /tmp/tela || _falha "não cancelou" "$(tail -c 600 /tmp/tela)"
    [ "$(lista_pacotes)" = "$(cat /tmp/antes)" ] || _falha "algo foi instalado"
    assert_no_file /home/ana/.local/state/linux-bootstrap
}

test_base_installs() {
    menu --secoes=base --yes || _falha "status $?" "$(tail -n 25 /home/ana/.local/state/linux-bootstrap/*.log)"
    for c in git curl wget gcc make zsh tmux micro alacritty fastfetch flatpak uv tldr ipython; do
        como_ana "PATH=\$HOME/.local/bin:\$PATH; command -v $c" || _falha "falta $c"
    done
}

test_second_run_changes_nothing() {
    lista_pacotes >/tmp/antes
    menu --secoes=base --yes >/tmp/segunda || _falha "status $?"
    assert_eq 10 "$(grep -c 'já pronto' /tmp/segunda)"
    [ "$(lista_pacotes)" = "$(cat /tmp/antes)" ] || _falha "pacotes mudaram"
}

test_all_flatpak_ids_exist() {
    como_ana '. repo/bootstrap.sh; confere_maquina && carrega_secoes || exit 1
        for id in "${FLATPAKS[@]}"; do flatpak remote-info --user flathub "$id" >/dev/null 2>&1 || { echo "não existe: $id"; r=1; }; done
        echo "${#FLATPAKS[@]} aplicativos"; exit ${r:-0}' || _falha "ID errado no Flathub"
}

# Todos os nomes de pacote de distros/ existem. Só o wine pode faltar.
test_all_package_names_exist() {
    como_ana '. repo/bootstrap.sh; confere_maquina || exit 1
        # No Arch, estes dois ficam no multilib, que ainda não foi ligado.
        [ "$DISTRO" != arch ] || PACOTES_GENERICOS=$(tr " " "\n" <<<"$PACOTES_GENERICOS" | grep -vxE "libs32|steam-devices")
        for g in $PACOTES_GENERICOS; do for n in $(pkg_nome $g); do
            n=${n%:i386}
                n=$(_resolve "$n"); pkg_disponivel "$n" || pkg_tem "$n" || case "$n" in
                wine) echo "sem wine" ;; fastfetch) [ "$DISTRO" = ubuntu ] ;; *) false ;;
            esac || { echo "não existe: $n"; r=1; }
        done; done; exit ${r:-0}' || _falha "nome de pacote errado"
}

so_itens() { como_ana ". repo/bootstrap.sh; confere_maquina && le_opcoes --secoes=jogos --yes && carrega_secoes || exit 1
    DEVBOX_LOG=/tmp/itens.log; : >/tmp/itens.log
    for i in $*; do roda_item \$i \$i; done; printf '%s\n' \"\${AVISOS[@]}\"
    [ -z \"\$PASSOS_FALHOS\" ] || { tail -n 30 /tmp/itens.log; exit 1; }"; }

test_libs32_install() {
    so_itens libs32 || _falha "status $?"
}

test_hydra_installs() {
    if command -v zypper >/dev/null; then
        echo "SKIP o Hydra não tem pacote para openSUSE"
        return 0
    fi
    so_itens hydra || _falha "status $?"
    assert_file /opt/hydra-neo/hydra
}

# O virt-manager usa vídeo virtio e SPICE por padrão. No openSUSE cada um é um pacote.
test_qemu_has_desktop_devices() {
    como_ana '. repo/bootstrap.sh; confere_maquina && instala qemu' || _falha "não instalou"
    # Uma peça que falta encerra o QEMU na hora; com todas, quem encerra é o timeout (124).
    local status=0
    timeout 5 qemu-system-x86_64 -display none -S -device virtio-vga -device qemu-xhci -device virtio-serial \
        -spice port=5999,disable-ticketing=on -audiodev spice,id=som \
        -chardev spicevmc,id=agente,name=vdagent -device virtserialport,chardev=agente,name=com.redhat.spice.0 \
        -chardev spicevmc,id=usb,name=usbredir -device usb-redir,chardev=usb || status=$?
    assert_eq 124 "$status"
}

test_wireshark_captures_without_root() {
    so_itens wireshark || _falha "status $?"
    PATH="$PATH:/usr/sbin" getcap "$(readlink -f "$(command -v dumpcap)")" | grep -q cap_net_raw || _falha "sem permissão de captura"
    assert_eq "wireshark" "$(stat -c %G "$(readlink -f "$(command -v dumpcap)")")"
    assert_eq "" "$(find "$(readlink -f "$(command -v dumpcap)")" -perm /o+x)"
    assert_contains "$(getent group wireshark)" ana
}

# A regra do udev que deixa a Steam criar o controle virtual que o jogo enxerga.
test_controllers_rule_installs() {
    so_itens controles || _falha "status $?"
    grep -rqE '^[^#]*uinput.*uaccess' /usr/lib/udev/rules.d || _falha "sem a regra do uinput"
}

# O pacote do VS Code sabe acrescentar o próprio repositório: ele não pode aparecer duas vezes.
test_vscode_comes_from_microsoft() {
    if command -v pacman >/dev/null; then
        echo "SKIP no Arch, o VS Code vem do Flathub"
        return 0
    fi
    so_itens vscode || _falha "status $?"
    command -v code || _falha "falta code"
    if command -v zypper >/dev/null; then
        assert_eq 1 "$(zypper --non-interactive lr --uri | grep -c packages.microsoft.com)"
    else
        assert_eq 1 "$(grep -rl packages.microsoft.com /etc/apt/sources.list.d | wc -l)"
    fi
}

executa test_prepara test_cancel_changes_nothing test_base_installs test_second_run_changes_nothing \
    test_all_flatpak_ids_exist test_all_package_names_exist test_libs32_install test_hydra_installs \
    test_qemu_has_desktop_devices test_wireshark_captures_without_root test_controllers_rule_installs \
    test_vscode_comes_from_microsoft
