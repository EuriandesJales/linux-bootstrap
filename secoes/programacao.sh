# Ferramentas de programação do computador. As de terminal ficam no devbox, menos o gh: é ele que
# guarda o login do GitHub que o git do computador usa.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_programacao_titulo='Programação'
secao_programacao_resumo='VS Code, GitHub CLI, Wireshark e Docker'
secao_programacao_itens() {
    cat <<'EOF'
vscode|VS Code
gh|GitHub CLI (gh)
wireshark|Wireshark, com captura de rede sem root
docker|Docker e Compose
EOF
    [ "$OPT_DOCKER_GROUP" -eq 0 ] || echo 'docker_grupo|Seu usuário no grupo docker (equivale a root)'
}

# O VS Code do Flathub roda isolado e não enxerga git, Node e Docker do computador: ele só é usado no
# Arch, para o qual a Microsoft não publica pacote.
item_flatpak vscode com.visualstudio.code code
item_vscode() {
    local url
    case "$DISTRO" in
        opensuse) url=https://packages.microsoft.com/yumrepos/vscode ;;
        ubuntu) url=https://packages.microsoft.com/repos/code ;;
        *)
            flatpak_instala com.visualstudio.code || return 1
            anota "O VS Code do Flathub roda isolado: o terminal dele não vê os programas do computador. Para usá-los, rode no terminal: flatpak-spawn --host bash"
            return
            ;;
    esac
    pkg_atualiza
    pkg_repo vscode "$url" https://packages.microsoft.com/keys/microsoft.asc "$CHAVE_MICROSOFT" && pkg_instala code
}

item_pacotes gh gh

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
