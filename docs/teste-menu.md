# Roteiro de teste do menu em computador real

O CI instala em containers a seção `base`, o VS Code, os codecs, as bibliotecas de 32 bits, o Hydra e a
permissão dos controles, e confere qual driver da NVIDIA seria escolhido para três placas. No Ubuntu, também
liga uma máquina virtual com KVM, cria o container do devbox e desfaz os dois. Este roteiro cobre o resto.
Faça uma vez em cada família: openSUSE, Ubuntu ou Pop!\_OS, e Arch ou CachyOS.

Antes: faça um backup, atualize o sistema e reinicie. O snapshot é criado pelo menu, se o snapper ou o
Timeshift estiver configurado.

## Em todas

1. `./bootstrap.sh --secoes=base,aplicativos --dry-run`: lista os itens e não muda nada.
2. `./bootstrap.sh`: abra o menu, entre em uma seção, vá com Tab até Cancelar. A mensagem é "cancelado".
3. `./bootstrap.sh`, marcando `base`, `video`, `programacao`, `aplicativos`, `jogos` e `kvm`. A confirmação
   separa o que falta do que já está pronto, e o resumo não mostra falhas.
4. Saia da sessão, entre de novo e rode o passo 3 outra vez: todos os itens aparecem como "já pronto".
5. Abra pelo menu do sistema: Chrome, VS Code, Discord, Steam e Hydra (menos no openSUSE). Fora do Arch, o
   terminal do VS Code encontra o `git` e o `docker` do computador.
   No Wireshark, capture na sua placa de rede sem usar `sudo`.
   `sudo snapper -c root list` mostra um par `pre`/`post` do passo 3, e nenhum par novo do passo 4.
6. Abra o virt-manager. Ele conecta sem pedir senha, e a rede `default` está ativa.
7. Com a Steam fechada, conecte um controle, abra a Steam e um jogo: ele responde ao controle, sem reiniciar o
   computador. Se não responder, `getfacl /dev/uinput` precisa mostrar o seu usuário, e
   `~/.var/app/com.valvesoftware.Steam/.local/share/Steam/logs/console_log.txt` não pode ter
   "Couldn't open /dev/uinput".
8. Um vídeo H.264 ou H.265 abre num programa da distribuição, como o Firefox.

## Com placa NVIDIA

9. Num computador ainda sem o driver, o item mostra o nome certo da placa. Depois de instalar e reiniciar, o
   vídeo volta e `nvidia-smi` responde. Com Secure Boot no openSUSE, a tela azul aparece como o resumo avisou.
10. O caminho de volta da seção "Desfazer" do README, em um terminal aberto com Ctrl+Alt+F3, traz o nouveau.
11. `flatpak update` e `flatpak list --user | grep nvidia`: mostra `GL` e `GL32` com a versão de `nvidia-smi`.
12. Um jogo da Steam abre com aceleração (confira o uso da placa em `nvidia-smi`).
13. `./bootstrap.sh --secoes=virtualbox --yes`: se o kernel mudaria, o item falha com explicação e nada é
    instalado. Reinicie depois de qualquer instalação e confira o vídeo.

## Máquinas virtuais

14. `./bootstrap.sh --secoes=kali --yes`: interrompa o download com Ctrl+C e rode de novo. Ele continua de
    onde parou. No fim, a VM `kali` aparece no virt-manager, liga, e aceita usuário e senha `kali`.
15. `./bootstrap.sh --secoes=virtualbox --yes` e reinicie. Uma máquina virtual do VirtualBox liga.
16. Com Secure Boot ligado, `sudo modprobe vboxdrv` funciona, ou o resumo explicou o que fazer.
17. Com o Docker instalado e ligado, uma VM do KVM acessa a internet.

## Devbox

18. `./bootstrap.sh --secoes=devbox --yes` e depois `distrobox enter devbox-debian -- zsh`. O `nvim` abre, e o
    `~/.zshrc` do computador não mudou.

## Resultado

| Computador | Distro | Passos que falharam | Data |
| --- | --- | --- | --- |
| | | | |
