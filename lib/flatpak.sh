# Flathub e aplicativos em Flatpak, sempre na conta do usuário (--user).
# shellcheck shell=bash

FLATHUB_URL=https://dl.flathub.org/repo/flathub.flatpakrepo
FLATPAKS=()

flathub_pronto() { tem flatpak && flatpak remotes --user --columns=name 2>/dev/null | grep -qx flathub; }

prepara_flathub() {
    instala flatpak || return 1
    flathub_pronto || roda flatpak remote-add --user --if-not-exists flathub "$FLATHUB_URL"
}

# Vale também o que estiver instalado para o sistema todo.
flatpak_tem() { tem flatpak && flatpak info "$1" >/dev/null 2>&1; }

flatpak_instala() {
    prepara_flathub && _flatpak_install "$1" && flatpak_nvidia
}
_flatpak_install() { roda flatpak install --user --noninteractive -y flathub "$1"; }

# Com o driver da NVIDIA, os aplicativos só têm aceleração com a extensão da mesma versão.
flatpak_nvidia() {
    tem nvidia-smi || return 0
    local versao tipo
    versao=$(nvidia-smi --query-gpu=driver_version --format=csv,noheader 2>/dev/null | head -n 1 | tr -d '[:space:]')
    # Um driver recém-instalado só responde depois de reiniciar. Até lá, o nvidia-smi escreve um erro.
    [[ $versao =~ ^[0-9.]+$ ]] || return 0
    for tipo in GL GL32; do
        flatpak_tem "org.freedesktop.Platform.$tipo.nvidia-${versao//./-}" ||
            _flatpak_install "org.freedesktop.Platform.$tipo.nvidia-${versao//./-}" ||
            anota "não achei a extensão $tipo do driver NVIDIA $versao no Flathub; jogos podem ficar sem aceleração."
    done
    anota "Depois de cada atualização do driver NVIDIA, rode: flatpak update"
}

# item_flatpak NOME ID [COMANDO...]: declara o item NOME, que instala o aplicativo ID.
# Com COMANDO, vale também o programa de outra origem, como o pacote da distro ou do fabricante.
item_flatpak() {
    local nome=$1 id=$2
    shift 2
    FLATPAKS+=("$id")
    eval "item_${nome}_ok() { _tem_algum $* || flatpak_tem $id; }; item_$nome() { flatpak_instala $id; }"
}
_tem_algum() {
    local c
    for c in "$@"; do tem "$c" && return; done
    return 1
}
