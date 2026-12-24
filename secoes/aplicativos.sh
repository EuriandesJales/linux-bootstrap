# Aplicativos gráficos do dia a dia, todos do Flathub.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_aplicativos_titulo='Aplicativos'
secao_aplicativos_resumo='Chrome, Telegram, Discord, Spotify, VLC...'
secao_aplicativos_itens() {
    cat <<'EOF'
chrome|Google Chrome
telegram|Telegram
discord|Discord
spotify|Spotify
vlc|VLC
zapzap|ZapZap (WhatsApp)
flatseal|Flatseal (permissões dos Flatpaks)
EOF
}

item_flatpak chrome com.google.Chrome google-chrome-stable
item_flatpak telegram org.telegram.desktop
item_flatpak discord com.discordapp.Discord
item_flatpak spotify com.spotify.Client
item_flatpak vlc org.videolan.VLC
item_flatpak zapzap com.rtosta.zapzap
item_flatpak flatseal com.github.tchx84.Flatseal
