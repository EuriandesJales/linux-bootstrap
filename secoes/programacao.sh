# Ferramentas de programação do computador. As de terminal ficam no devbox.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_programacao_titulo='Programação'
secao_programacao_resumo='VS Code, Wireshark e Docker'
secao_programacao_itens() {
    cat <<'EOF'
vscode|VS Code
wireshark|Wireshark (leitura de capturas)
docker|Docker e Compose
EOF
    [ "$OPT_DOCKER_GROUP" -eq 0 ] || echo 'docker_grupo|Seu usuário no grupo docker (equivale a root)'
}

item_flatpak vscode com.visualstudio.code
item_vscode() {
    flatpak_instala com.visualstudio.code || return 1
    anota "O VS Code do Flathub roda isolado: o terminal dele não vê os programas do computador. Para usá-los, rode no terminal: flatpak-spawn --host bash"
}

item_flatpak wireshark org.wireshark.Wireshark
item_wireshark() {
    flatpak_instala org.wireshark.Wireshark || return 1
    anota "O Wireshark do Flathub não captura a rede. Capture com 'sudo tcpdump -w arquivo.pcap' e abra o arquivo nele."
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
