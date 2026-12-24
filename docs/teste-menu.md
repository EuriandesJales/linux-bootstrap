# Roteiro de teste do menu em computador real

O CI instala as seções `base`, bibliotecas de 32 bits e Hydra em containers, liga uma máquina virtual com
KVM e cria o container do devbox no Ubuntu. Este roteiro cobre o resto. Faça uma vez em cada família:
openSUSE, Ubuntu ou Pop!\_OS, e Arch ou CachyOS.

Antes: faça um backup, atualize o sistema e reinicie. O snapshot é criado pelo menu, se o snapper ou o
Timeshift estiver configurado.

## Em todas

1. `./bootstrap.sh --secoes=base,aplicativos --dry-run`: lista os itens e não muda nada.
2. `./bootstrap.sh`: abra o menu, entre em uma seção, vá com Tab até Cancelar. A mensagem é "cancelado".
3. `./bootstrap.sh`, marcando `base`, `programacao`, `aplicativos`, `jogos` e `kvm`. O resumo não mostra falhas.
4. Saia da sessão, entre de novo e rode o passo 3 outra vez: todos os itens aparecem como "já pronto".
5. Abra pelo menu do sistema: Chrome, VS Code, Discord, Steam e Hydra (menos no openSUSE).
   No Wireshark, capture na sua placa de rede sem usar `sudo`.
   `sudo snapper -c root list` mostra um par `pre`/`post` do passo 3, e nenhum par novo do passo 4.
6. Abra o virt-manager. Ele conecta sem pedir senha, e a rede `default` está ativa.

## Com placa NVIDIA

7. `flatpak list --user | grep nvidia`: mostra `GL` e `GL32` com a versão de `nvidia-smi`.
8. Um jogo da Steam abre com aceleração (confira o uso da placa em `nvidia-smi`).
9. `./bootstrap.sh --secoes=virtualbox --yes`: se o kernel mudaria, o item falha com explicação e nada é
   instalado. Reinicie depois de qualquer instalação e confira o vídeo.

## Máquinas virtuais

10. `./bootstrap.sh --secoes=kali --yes`: interrompa o download com Ctrl+C e rode de novo. Ele continua de
    onde parou. No fim, a VM `kali` aparece no virt-manager, liga, e aceita usuário e senha `kali`.
11. `./bootstrap.sh --secoes=virtualbox --yes` e reinicie. Uma máquina virtual do VirtualBox liga.
12. Com Secure Boot ligado, `sudo modprobe vboxdrv` funciona, ou o resumo explicou o que fazer.

13. Com o Docker instalado e ligado, uma VM do KVM acessa a internet.

## Devbox

14. `./bootstrap.sh --secoes=devbox --yes` e depois `distrobox enter devbox-debian -- zsh`. O `nvim` abre, e o
    `~/.zshrc` do computador não mudou.

## Resultado

| Computador | Distro | Passos que falharam | Data |
| --- | --- | --- | --- |
| | | | |
