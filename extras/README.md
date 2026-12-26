# Extras

- `install-rice-opensuse.sh`: desktop Hyprland + Noctalia, tema Ultravioleta, para openSUSE Tumbleweed e Leap 16.
- `wallpapers/`: papel de parede do rice, em duas versões: 16:9 e ultrawide (21:9).
- `i3conf`: configuração antiga do i3.

## Rice

Rode de dentro do repositório clonado, com seu usuário comum (ele pede a senha do sudo quando precisa):

```bash
./extras/install-rice-opensuse.sh
```

Arquivos de configuração diferentes dos do script são trocados; o antigo fica ao lado, como `.bak.<data>`.

| Atalho | Abre |
| --- | --- |
| Super+Enter | terminal (Alacritty) |
| Super+D | busca de aplicativos (Fuzzel) |
| Super+E | arquivos (Nautilus) |
| Super+A | agenda |
| Super+V | histórico da área de transferência |
| Super+, | configurações do Noctalia |

O papel de parede segue o formato de cada monitor: ultrawide recebe a versão 21:9, os outros a 16:9. Isso
acontece no login e quando você liga um monitor; com dois monitores, cada um fica com a sua.

Se você escolher outra imagem no Noctalia, ela não é trocada. Para voltar às do rice:

```bash
noctalia msg wallpaper-set ~/.local/share/wallpapers/ultravioleta-16x9.webp
wallpaper-auto
```

## Conectar o Google Agenda

Uma única vez:

1. Tecle **Super+A** e depois **Enter**. Abre Configurações → Calendário.
2. Em **Contas**, adicione uma conta e escolha **Google**.
3. No **ID da Conta**, ponha um apelido, como `pessoal`. Não é o e-mail.
4. Clique em **Salvar e Conectar** e autorize no navegador.

Depois disso, Super+A mostra os eventos. Se a conta aparecer desconectada, edite-a e clique em
**Salvar e Conectar** de novo.

O acesso é só de leitura. O login passa pelo servidor do projeto Noctalia (`api.noctalia.dev`), e a
credencial fica no chaveiro do sistema.
[Documentação do Noctalia](https://docs.noctalia.dev/noctalia/v5.7.0/services/calendar/).

### Alternativa: agenda no terminal, com credenciais próprias

Não passa pelo servidor do Noctalia, mas exige um projeto no Google Cloud:

1. Em <https://console.cloud.google.com>, crie um projeto e ative a **CalDAV API**.
2. Configure a tela de consentimento como **Externo** e publique o aplicativo. Em modo de teste, o Google
   derruba o login [a cada 7 dias](https://support.google.com/cloud/answer/15549945).
3. Crie um ID do cliente OAuth do tipo **App para computador** e cole os valores em
   `~/.config/vdirsyncer/client_id` e `~/.config/vdirsyncer/client_secret`.
4. Rode:

```bash
vdirsyncer discover google_cal
vdirsyncer sync
systemctl --user enable --now vdirsyncer.timer
```

O comando `agenda` lista os próximos 14 dias, e Super+A passa a usar essa agenda.
