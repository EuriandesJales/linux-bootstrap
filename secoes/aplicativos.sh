# Aplicativos gráficos do dia a dia, todos do Flathub. Quem já tem o pacote da distro ou do
# fabricante fica com ele, sem ganhar uma cópia.
# shellcheck shell=bash
# shellcheck disable=SC2034
secao_aplicativos_titulo='Aplicativos'
secao_aplicativos_resumo='Chrome, Brave, Discord, LibreOffice, OBS...'
secao_aplicativos_itens() {
    cat <<'EOF'
chrome|Google Chrome
brave|Brave
telegram|Telegram
discord|Discord
zapzap|ZapZap (WhatsApp)
spotify|Spotify
vlc|VLC
obs|OBS Studio
libreoffice|LibreOffice
obsidian|Obsidian
transmission|Transmission (torrents)
flatseal|Flatseal (permissões dos Flatpaks)
EOF
}

item_flatpak chrome com.google.Chrome google-chrome-stable
item_flatpak brave com.brave.Browser brave-browser brave
item_flatpak telegram org.telegram.desktop
item_flatpak discord com.discordapp.Discord
item_flatpak zapzap com.rtosta.zapzap
item_flatpak spotify com.spotify.Client
item_flatpak vlc org.videolan.VLC
item_flatpak obs com.obsproject.Studio obs
item_flatpak libreoffice org.libreoffice.LibreOffice soffice
item_flatpak obsidian md.obsidian.Obsidian obsidian
item_flatpak transmission com.transmissionbt.Transmission transmission-gtk transmission-qt
item_flatpak flatseal com.github.tchx84.Flatseal
