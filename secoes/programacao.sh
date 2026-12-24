# Ferramentas de programação do computador. As de terminal ficam no devbox.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_programacao_titulo='Programação'
secao_programacao_resumo='VS Code, Wireshark e Docker'
secao_programacao_itens() {
    cat <<'EOF'
vscode|VS Code
wireshark|Wireshark, com captura de rede sem root
docker|Docker e Compose
EOF
    [ "$OPT_DOCKER_GROUP" -eq 0 ] || echo 'docker_grupo|Seu usuário no grupo docker (equivale a root)'
}

item_flatpak vscode com.visualstudio.code code
item_vscode() {
    flatpak_instala com.visualstudio.code || return 1
    anota "O VS Code do Flathub roda isolado: o terminal dele não vê os programas do computador. Para usá-los, rode no terminal: flatpak-spawn --host bash"
}

# Só o dumpcap, que captura, tem privilégio, e só o grupo wireshark o executa. O Wireshark roda sem root.
# Pacote da distro, e não Flatpak: isolado, ele não captura.
_dumpcap() { readlink -f "$(command -v dumpcap || echo /usr/bin/dumpcap)"; }
_dumpcap_captura() {
    local caps
    caps=$(PATH="$PATH:/usr/sbin:/sbin" getcap "$(_dumpcap)" 2>/dev/null)
    [[ $caps == *cap_net_raw* && $caps == *cap_net_admin* ]]
}
item_wireshark_ok() { tem wireshark && _dumpcap_captura && grupo_tem wireshark; }
item_wireshark() {
    instala wireshark || return 1
    # Primeiro o jeito da distro, que sobrevive às atualizações do pacote.
    if ! _dumpcap_captura; then
        case "$DISTRO" in
            ubuntu) roda sudo sh -c 'echo "wireshark-common wireshark-common/install-setuid boolean true" | debconf-set-selections && dpkg-reconfigure -f noninteractive wireshark-common' ;;
            opensuse) roda sudo chkstat --system --set ;;
        esac
    fi
    grupo_entra wireshark || return 1
    _dumpcap_captura || {
        roda sudo chgrp wireshark "$(_dumpcap)" &&
            roda sudo chmod 750 "$(_dumpcap)" &&
            roda sudo setcap cap_net_raw,cap_net_admin+eip "$(_dumpcap)"
    }
}

# Vale qualquer Docker já instalado: o da distro, o Docker CE ou o atalho do Podman, que não tem serviço.
_docker_da_distro() { pkg_tem "$(pkg_nome docker | cut -d' ' -f1)"; }
item_docker_ok() {
    tem docker && tem_systemd || return 1
    ! _docker_da_distro || pacotes_ok docker || return 1
    servico_ligado docker.service || ! servico_existe docker.service
}
item_docker() {
    if ! tem docker || _docker_da_distro; then
        instala docker || return 1
    fi
    servico_liga docker.service || return 1
    [ "$OPT_DOCKER_GROUP" -eq 1 ] || anota "Use o Docker com sudo. Para dispensar o sudo, veja --docker-group no --help."
}

item_docker_grupo_ok() { grupo_tem docker; }
item_docker_grupo() { grupo_entra docker; }
