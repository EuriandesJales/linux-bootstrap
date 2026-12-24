# Teste manual no WSL

Os testes automáticos rodam em containers, como root. Este roteiro cobre o que eles não alcançam: um
usuário comum com `sudo`, o PATH do Windows e um terminal de verdade. Use uma distro que possa ser
descartada.

No PowerShell do Windows:

```powershell
wsl --install Ubuntu-24.04 --name devbox-teste
```

Dentro dela, com o usuário comum:

1. **Preparar.** Deixe um `.zshrc` seu e guarde a lista de pacotes.

   ```bash
   echo ORIGINAL > ~/.zshrc; dpkg-query -W -f '${Package}\n' | sort > ~/antes.txt
   ```

2. **Instalar.** Só o `sudo` pode pedir senha. O resumo não deve ter linhas em "falharam".

   ```bash
   wget -qO- https://raw.githubusercontent.com/EuriandesJales/linux-bootstrap/main/devbox.sh | sh -s -- --yes
   ```

3. **Conferir o PATH.** O caminho não pode começar com `/mnt/c`, mesmo com Node instalado no Windows.

   ```bash
   . ~/.devbox/env.sh; command -v node npm
   ```

4. **Abrir o zsh.** O prompt aparece sem quadrados no lugar de ícones. Digite `gi` e veja a sugestão em
   cinza; `Ctrl-R` abre a busca no histórico.

   ```bash
   zsh
   ```

5. **Abrir o editor.** Em alguns segundos aparece um aviso do shellcheck na linha `echo $x`. Saia com `:qa`.

   ```bash
   printf '#!/bin/sh\nx=$1\necho $x\n' > /tmp/ruim.sh; nvim /tmp/ruim.sh
   ```

6. **Desinstalar.** Responda `s`.

   ```bash
   wget -qO- https://raw.githubusercontent.com/EuriandesJales/linux-bootstrap/main/devbox.sh | sh -s -- --uninstall
   ```

7. **Conferir.** O primeiro comando mostra `ORIGINAL`; o segundo não mostra nada (nenhum pacote seu
   sumiu). Depois abra um terminal novo: ele deve entrar no mesmo shell de antes.

   ```bash
   cat ~/.zshrc; dpkg-query -W -f '${Package}\n' | sort | comm -23 ~/antes.txt -
   ```

Para apagar a distro de teste, no PowerShell:

```powershell
wsl --unregister devbox-teste
```
