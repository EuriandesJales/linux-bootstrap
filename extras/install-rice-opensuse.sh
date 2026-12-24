#!/usr/bin/env bash
# =============================================================================
#  install-rice-opensuse.sh
#  Hyprland (config em Lua) + Noctalia Shell v5 — tema Ultravioleta / Azul Profundo
#  Alvo: openSUSE Tumbleweed / Leap 16
#
#  Uso:   chmod +x install-rice-opensuse.sh && ./install-rice-opensuse.sh
#  Rode como USUÁRIO COMUM (nunca com sudo). O script chama `sudo` apenas nas
#  funções as_root / pkg_install, e todo o resto roda em nível de $USER.
#
#  Idempotente: repositórios só são adicionados se ausentes; pacotes já
#  instalados são ignorados; arquivos de config só são reescritos se mudarem
#  (com backup .bak.<timestamp>); clones/downloads são pulados se já existem.
# =============================================================================
set -euo pipefail
set -E   # ERR trap também dentro de funções

# ----------------------------- LOG --------------------------------------------
# Tudo (stdout+stderr, inclusive zypper/curl/pip) vai para a tela E para o arquivo
# de log (sem cores ANSI). Logs em: ~/.local/state/rice-install/
LOG_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/rice-install"
mkdir -p "$LOG_DIR"
LOG="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"
SUMMARY="${LOG%.log}.summary.txt"
ln -sf "$LOG" "$LOG_DIR/latest.log"
exec > >(tee >(sed -u -E 's/\x1b\[[0-9;?]*[A-Za-z]//g' >>"$LOG")) 2>&1
WARNINGS=(); ERRORS=(); STEPS_OK=(); MISSING_PKGS=()
SCRIPT_START=$(date +%s)
echo "### rice install iniciado em $(date -Is) | usuário=${USER:-$(id -un)} | host=$(hostname)"
echo "### $(grep -m1 PRETTY_NAME /etc/os-release) | kernel=$(uname -r)"

on_err() {
  local rc=$? line=${BASH_LINENO[0]:-?}
  ERRORS+=("linha $line (rc=$rc): $BASH_COMMAND")
  printf '[ERRO] linha %s (rc=%s): %s\n' "$line" "$rc" "$BASH_COMMAND" >&2
}
trap on_err ERR

on_exit() {
  local rc=$? dur=$(( $(date +%s) - SCRIPT_START ))
  {
    echo
    echo "================ RESUMO ($(date -Is), ${dur}s, exit=$rc) ================"
    echo "Hyprland: $(Hyprland --version 2>/dev/null | head -1 || echo 'não instalado')"
    echo "Binários: noctalia=$(command -v noctalia || echo AUSENTE) | mpvpaper=$(command -v mpvpaper || echo AUSENTE) | satty=$(command -v satty || echo AUSENTE) | fuzzel=$(command -v fuzzel || echo AUSENTE)"
    echo "Noctalia: versão=$(noctalia --version 2>/dev/null | head -1 || echo -) | rpm=$(rpm -q noctalia 2>/dev/null || echo não) | config=$([[ -f $HOME/.config/noctalia/config.toml ]] && echo existe || echo ausente) | paleta=$([[ -f $HOME/.config/noctalia/palettes/Ultraviolet.json ]] && echo existe || echo ausente)"
    echo "Agenda: vdirsyncer=$(command -v vdirsyncer || echo AUSENTE) | khal=$(command -v khal || echo AUSENTE)"
    echo "Screenshot: satty=$(command -v satty || echo AUSENTE)"
    echo "Repositórios ativos:"; zypper lr -u 2>/dev/null | grep -Ei 'packman|wayland|noctalia' || echo "  (nenhum relevante)"
    echo "Pacotes NÃO instalados (${#MISSING_PKGS[@]}): ${MISSING_PKGS[*]:-nenhum}"
    echo "Etapas concluídas: ${#STEPS_OK[@]}"; printf '  ok  %s\n' "${STEPS_OK[@]:-}"
    echo "Avisos (${#WARNINGS[@]}):";  printf '  [!] %s\n' "${WARNINGS[@]:-nenhum}"
    echo "Erros  (${#ERRORS[@]}):";    printf '  [x] %s\n' "${ERRORS[@]:-nenhum}"
    echo "Log completo: $LOG"
    echo "Dica: grep -nEi 'erro|error|fail|falha|\\[!\\]' $LOG"
  } | tee "$SUMMARY"
  sleep 0.3   # deixa o tee do log descarregar
}
trap on_exit EXIT

# ----------------------------- helpers ---------------------------------------
C_RST=$'\e[0m'; C_P=$'\e[38;2;168;85;247m'; C_B=$'\e[38;2;56;189;248m'; C_Y=$'\e[33m'
log()  { STEPS_OK+=("$*"); printf '%s[%(%H:%M:%S)T] ==>%s %s\n' "$C_P" -1 "$C_RST" "$*"; }
info() { printf '%s  ->%s %s\n' "$C_B" "$C_RST" "$*"; }
warn() { WARNINGS+=("$*"); printf '%s [!]%s %s\n' "$C_Y" "$C_RST" "$*" >&2; }

[[ $EUID -ne 0 ]] || { echo "Não rode como root. O script usa sudo quando preciso."; exit 1; }

as_root() { sudo "$@"; }                       # >>> tudo que muda o sistema passa por aqui

# Instala pacotes um a um: se um nome não existir naquela versão do openSUSE
# (ex.: Leap 16 vs Tumbleweed) o script registra e segue em frente.
pkg_install() {
  local p
  for p in "$@"; do
    if rpm -q "$p" >/dev/null 2>&1; then continue; fi
    if out=$(as_root zypper --non-interactive install --no-recommends "$p" 2>&1); then
      info "instalado: $p"
    else
      MISSING_PKGS+=("$p"); warn "indisponível nos repos atuais: $p"
      { printf -- '--- zypper install %s (falhou) ---\n%s\n---\n' "$p" "$out"; } >>"$LOG" 2>/dev/null || true
    fi
  done
}

# Escreve stdin em $1 só se o conteúdo mudou (backup do arquivo anterior).
write_file() {
  local dest="$1" tmp; tmp="$(mktemp)"; cat >"$tmp"
  mkdir -p "$(dirname "$dest")"
  if [[ -f "$dest" ]] && cmp -s "$tmp" "$dest"; then rm -f "$tmp"; return 0; fi
  [[ -f "$dest" ]] && cp -a "$dest" "$dest.bak.$(date +%s)"
  mv "$tmp" "$dest"; info "escrito: $dest"
}

# Escreve somente se o arquivo NÃO existe (preserva ajustes feitos pela GUI).
write_once() {
  local dest="$1"
  if [[ -e "$dest" ]]; then cat >/dev/null; info "mantido (já existe): $dest"; return 0; fi
  write_file "$dest"
}

CFG="$HOME/.config"; BIN="$HOME/.local/bin"; SHARE="$HOME/.local/share"
mkdir -p "$CFG" "$BIN" "$SHARE"
export PATH="$BIN:$PATH"

# ----------------------------- detecção de distro ----------------------------
. /etc/os-release
case "${PRETTY_NAME}" in
  *Tumbleweed*) OBS_CANDIDATES="openSUSE_Factory openSUSE_Tumbleweed"; PM_DIST="openSUSE_Tumbleweed" ;;
  *Leap*16*)    OBS_CANDIDATES="16.0 openSUSE_Leap_16.0";               PM_DIST="openSUSE_Leap_16.0"  ;;
  *)            OBS_CANDIDATES="openSUSE_Factory openSUSE_Tumbleweed";  PM_DIST="openSUSE_Tumbleweed"
                warn "Distro não reconhecida (${PRETTY_NAME}); assumindo Tumbleweed." ;;
esac
# NOTA: confirme em https://download.opensuse.org/repositories/X11:/Wayland/ qual
# sufixo de distro existe para o seu Leap 16.x e ajuste OBS_DIST se necessário.

# =============================================================================
#  PARTE A — NÍVEL DE SISTEMA (sudo zypper)
# =============================================================================
log "A1. Repositórios (OSS já vem por padrão; adicionamos OBS + Packman)"

add_repo() {  # add_repo <alias> <baseurl>  — só adiciona se o repomd.xml existir
  if zypper lr "$1" >/dev/null 2>&1; then info "repo já presente: $1"; return 0; fi
  if ! curl -fsI "${2%/}/repodata/repomd.xml" >/dev/null 2>&1; then
    warn "URL sem repodata válido: $2"; return 1
  fi
  as_root zypper --non-interactive --gpg-auto-import-keys addrepo --refresh "$2" "$1"
}

# Remove repo quebrado de execuções anteriores (URL .repo inválida)
if zypper lr -u 2>/dev/null | grep -q 'X11:Wayland.repo'; then
  as_root zypper --non-interactive removerepo obs-x11-wayland || true
fi

# OBS X11:Wayland — hospeda utilitários Wayland ausentes/atrasados no OSS
# (satty, nwg-look, mpvpaper, swww/awww, cliphist, hyprland-extras, quickshell...).
# Testa vários alvos de build (Factory vs Tumbleweed vs Leap) até achar um válido.
OBS_OK=0
for d in $OBS_CANDIDATES; do
  if add_repo "obs-x11-wayland" "https://download.opensuse.org/repositories/X11:/Wayland/${d}/"; then
    OBS_OK=1; info "X11:Wayland → alvo ${d}"; break
  fi
done
(( OBS_OK )) || warn "X11:Wayland indisponível; satty/nwg-look/mpvpaper podem faltar (veja o resumo final)."

# Packman — codecs multimídia completos (ffmpeg, vlc-codecs, gstreamer-plugins-*).
# Prioridade 90 (menor que OSS=99) + vendor change só para pacotes multimídia.
add_repo "packman" "https://ftp.gwdg.de/pub/linux/misc/packman/suse/${PM_DIST}/"
as_root zypper --non-interactive modifyrepo --priority 90 packman >/dev/null || true
as_root zypper --non-interactive --gpg-auto-import-keys refresh || warn "refresh com avisos (algum repo falhou); seguindo."

log "A2. Troca de vendor para codecs (Packman, --allow-vendor-change)"
as_root zypper --non-interactive dist-upgrade --from packman --allow-vendor-change \
  || warn "dist-upgrade --from packman falhou/sem mudanças (ok)."

log "A3. Pacotes base (OSS)"
# Compositor, portais, integração Qt/Wayland, Polkit
pkg_install hyprland xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
  libqt5-qtwayland qt6-wayland hyprpolkitagent hyprlock hypridle hyprpicker
# Fallback de Polkit gráfico caso hyprpolkitagent não exista na sua versão
rpm -q hyprpolkitagent >/dev/null 2>&1 || pkg_install lxqt-policykit

# Áudio/rede/energia (base de qualquer DE)
pkg_install pipewire pipewire-pulseaudio wireplumber NetworkManager bluez \
  brightnessctl playerctl upower power-profiles-daemon polkit

log "A4. Desktop Shell — Noctalia v5 (nativo C++/OpenGL ES, config em TOML)"
# IMPORTANTE: a v5 NÃO usa Quickshell/QML nem settings.json. O pacote se chama 'noctalia'
# (Tumbleweed/Slowroll: repo oficial; Leap 16: repo OBS home:neifua:Noctalia).
# 'noctalia-shell' + 'quickshell' é a linha v4, outro produto, e não é instalado aqui.
if [[ "$PM_DIST" == openSUSE_Leap_16.0 ]]; then
  add_repo "noctalia-obs" "https://download.opensuse.org/repositories/home:/neifua:/Noctalia/16.0/" || true
  as_root zypper --non-interactive --gpg-auto-import-keys refresh || warn "refresh com avisos (repo Noctalia?)"
fi
pkg_install noctalia
if rpm -q noctalia-shell >/dev/null 2>&1; then
  warn "noctalia-shell (v4, Quickshell) está instalado e NÃO é usado. Se quiser remover: sudo zypper rm noctalia-shell"
fi

log "A5. Terminal, shell e CLI"
pkg_install alacritty zsh git curl fzf tmux btop jq socat unzip xz tar \
  fontconfig fastfetch

log "A6. Launcher, wallpapers animados, clipboard, screenshot"
pkg_install fuzzel                      # launcher Wayland-nativo (OSS)
pkg_install mpvpaper mpv                 # vídeo-wallpaper (OBS)
pkg_install swww awww                   # GIF/WebP animado (swww foi renomeado awww; um dos dois existirá)
pkg_install wl-clipboard cliphist       # histórico de clipboard
pkg_install grim slurp satty            # captura + anotação (satty: OBS)

log "A6b. ffmpeg (nome versionado no openSUSE: ffmpeg-7, ffmpeg-8...) via Packman"
# O pacote 'ffmpeg' puro não existe; descobrimos a maior versão disponível.
FFPKG="$(zypper -q search -t package 'ffmpeg-*' 2>/dev/null \
  | awk -F'|' 'NF>2 {gsub(/ /,"",$2); print $2}' | grep -E '^ffmpeg-[0-9]+$' | sort -V | tail -1 || true)"
if [[ -n "$FFPKG" ]]; then
  info "usando $FFPKG"
  as_root zypper --non-interactive install --allow-vendor-change "$FFPKG" \
    || { MISSING_PKGS+=("$FFPKG"); warn "falha ao instalar $FFPKG"; }
else
  MISSING_PKGS+=("ffmpeg-N"); warn "nenhum pacote ffmpeg-N encontrado (Packman ativo?)"
fi

log "A7. Ferramentas de usuário (paridade com KDE/GNOME)"
pkg_install thunar thunar-archive-plugin thunar-volman file-roller gvfs gvfs-backends udiskie
pkg_install vlc vlc-codecs             # aceleração VA-API/VDPAU já vem embutida nos plugins do vlc
pkg_install pavucontrol NetworkManager-applet blueman
pkg_install nwg-look qt6ct papirus-icon-theme adwaita-icon-theme gtk3-metatheme-adwaita
pkg_install nwg-dock-hyprland           # fallback de dock (OBS), caso o dock do Noctalia não sirva
# Fontes de sistema + dconf: sem uma fonte sans instalada o Noctalia (que usa a fonte do GTK) fica sem texto
pkg_install google-noto-sans-fonts google-noto-fonts dejavu-fonts google-noto-coloremoji-fonts dconf gsettings-desktop-schemas
pkg_install python3 python3-pip flatpak   # khal não existe no zypper → instalado via pip (C11)

log "A8. Flatpak/Flathub — Mission Center"
as_root flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
as_root flatpak install -y --noninteractive flathub io.missioncenter.MissionCenter || \
  warn "Falha ao instalar Mission Center (rede/flathub?)."

log "A9. Serviços de sistema"
as_root systemctl enable --now NetworkManager bluetooth upower power-profiles-daemon 2>/dev/null || true

# =============================================================================
#  PARTE B — NÍVEL DE USUÁRIO ($USER) — sem sudo daqui para baixo
# =============================================================================
log "B1. Fontes: JetBrainsMono Nerd Font + MesloLGS NF (direto em ~/.local/share/fonts)"
FONTS="$SHARE/fonts"; mkdir -p "$FONTS/JetBrainsMonoNF" "$FONTS/MesloLGS"
if ! ls "$FONTS/JetBrainsMonoNF"/*.ttf >/dev/null 2>&1; then
  curl -fsSL "https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz" \
    | tar -xJ -C "$FONTS/JetBrainsMonoNF"
fi
for f in "MesloLGS NF Regular" "MesloLGS NF Bold" "MesloLGS NF Italic" "MesloLGS NF Bold Italic"; do
  [[ -f "$FONTS/MesloLGS/$f.ttf" ]] || curl -fsSL -o "$FONTS/MesloLGS/$f.ttf" \
    "https://github.com/romkatv/powerlevel10k-media/raw/master/${f// /%20}.ttf"
done
fc-cache -f >/dev/null && info "fc-cache atualizado"

# -----------------------------------------------------------------------------
log "B2. Oh My Zsh + Powerlevel10k + plugins"
if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -c \
    "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
fi
ZC="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"
clone_once() { [[ -d "$2/.git" ]] && git -C "$2" pull -q --ff-only || git clone -q --depth=1 "$1" "$2"; }
clone_once https://github.com/romkatv/powerlevel10k.git            "$ZC/themes/powerlevel10k"
clone_once https://github.com/zsh-users/zsh-autosuggestions.git    "$ZC/plugins/zsh-autosuggestions"
clone_once https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZC/plugins/zsh-syntax-highlighting"
[[ "$(getent passwd "$USER" | cut -d: -f7)" == */zsh ]] || { info "definindo zsh como shell"; chsh -s "$(command -v zsh)" || warn "chsh falhou: rode 'chsh -s \$(which zsh)' manualmente"; }

# -----------------------------------------------------------------------------
log "B3. Noctalia v5 — verificar binário/assets (fallback: compilar do código-fonte)"
if ! command -v noctalia >/dev/null 2>&1; then
  warn "binário 'noctalia' ausente após o zypper; compilando do código-fonte em ~/.local (demora alguns minutos)"
  pkg_install meson gcc-c++ just git \
    wayland-devel wayland-protocols-devel Mesa-libEGL-devel Mesa-libGLESv2-devel \
    freetype2-devel fontconfig-devel cairo-devel pango-devel harfbuzz-devel \
    libxkbcommon-devel glib2-devel libsecret-devel libsodium-devel \
    sdbus-cpp-devel pipewire-devel wireplumber-devel pam-devel polkit-devel \
    libcurl-devel libwebp-devel libjxl-devel libsndfile-devel librsvg-devel \
    libqalculate-devel libxml2-devel md4c-devel tomlplusplus-devel libical-devel \
    nlohmann_json-devel stb-devel jemalloc-devel
  NSRC="$SHARE/src/noctalia"; mkdir -p "$(dirname "$NSRC")"
  clone_once https://github.com/noctalia-dev/noctalia-shell.git "$NSRC" || warn "falha ao clonar o Noctalia"
  if [[ -d "$NSRC" ]]; then
    ( cd "$NSRC" && just configure release "$HOME/.local" && just build release && just install release ) \
      || warn "build do Noctalia falhou (veja o log); instale o pacote 'noctalia' manualmente."
  fi
fi
if command -v noctalia >/dev/null 2>&1; then
  info "noctalia OK: $(noctalia --version 2>&1 | head -1)"
else
  warn "Noctalia NÃO instalado: a barra/painéis não vão aparecer."
fi

# Limpeza de restos da linha v4 (não afetam a v5, mas confundem)
rm -f "$BIN/start-noctalia"
if [[ -f "$CFG/noctalia/settings.json" ]]; then info "settings.json é da v4 e é ignorado pela v5 (pode apagar: $CFG/noctalia/settings.json)"; fi

# -----------------------------------------------------------------------------
log "B4. satty — não está em OSS/X11:Wayland nem no Flathub: release GitHub → cargo"
# Libs de runtime do Satty (GTK4 + libadwaita + epoxy); tolerante a nomes
as_root zypper --non-interactive install --no-recommends libadwaita-1-0 libgtk-4-1 libepoxy0 fontconfig \
  >/dev/null 2>&1 || true
if ! command -v satty >/dev/null 2>&1; then
  asset="$(curl -fsSL https://api.github.com/repos/gabm/satty/releases/latest 2>/dev/null \
    | jq -r '.assets[].browser_download_url' 2>/dev/null \
    | grep -Ei 'x86[_-]?64|amd64' | grep -Evi 'flatpak|\.sha|\.sig|\.deb|\.rpm' | head -1 || true)"
  if [[ -n "$asset" ]]; then
    info "baixando $asset"
    tmpd="$(mktemp -d)"
    if curl -fsSL -o "$tmpd/dl" "$asset"; then
      if tar -tzf "$tmpd/dl" >/dev/null 2>&1; then
        tar -xzf "$tmpd/dl" -C "$tmpd"
        bin="$(find "$tmpd" -type f -name satty -print -quit)"
      else bin="$tmpd/dl"; fi
      [[ -n "${bin:-}" ]] && install -Dm755 "$bin" "$BIN/satty"
    fi
    rm -rf "$tmpd"
  fi
  # a binário baixado precisa executar (libs ok); senão compila
  if ! "$BIN/satty" --version >/dev/null 2>&1; then
    rm -f "$BIN/satty"
    info "release indisponível/incompatível → cargo install satty (compila, ~5-10 min)"
    pkg_install cargo rust gcc pkg-config gtk4-devel libadwaita-devel libepoxy-devel fontconfig-devel glib2-devel
    if cargo install --locked satty; then ln -sf "$HOME/.cargo/bin/satty" "$BIN/satty"
    else warn "cargo install satty falhou (ver log); screenshot usará grim+wl-copy sem anotação."; fi
  fi
fi
if "$BIN/satty" --version >/dev/null 2>&1 || command -v satty >/dev/null 2>&1; then
  info "satty OK: $(satty --version 2>&1 | head -1)"
  _tmp=(); for x in "${MISSING_PKGS[@]}"; do [[ $x == satty ]] || _tmp+=("$x"); done; MISSING_PKGS=("${_tmp[@]}")
fi

# =============================================================================
#  PARTE C — GERAÇÃO DECLARATIVA DOS ARQUIVOS DE CONFIGURAÇÃO
# =============================================================================
log "C1. hyprland.lua (Hyprland >= 0.55 usa Lua; hyprland.conf deixa de ser lido)"
mkdir -p "$CFG/hypr"
# Config antiga em formato .conf: aposentada para não gerar confusão (fica como .old)
for f in hyprland.conf windowrules.conf keybinds.conf; do
  if [[ -f "$CFG/hypr/$f" ]]; then mv -f "$CFG/hypr/$f" "$CFG/hypr/$f.old"; info "aposentado: $f → $f.old"; fi
done
write_file "$CFG/hypr/hyprland.lua" <<'EOF'
-- ============================================================================
-- Hyprland — Ultravioleta (configuração em Lua, Hyprland >= 0.55)
-- Arquivo único: aparência, input, autostart, keybinds e regras de janela.
-- Shell: Noctalia v5 (binário nativo `noctalia`, config em ~/.config/noctalia/*.toml)
-- ============================================================================

---@module 'hl'

-- ---------------------------- MONITOR ---------------------------------------
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = 1,
})

-- ---------------------------- VARIÁVEIS -------------------------------------
local mod      = "SUPER"
local term     = "alacritty"
local launcher = "fuzzel"
local files    = "thunar"
local browser  = "firefox"
local ipc      = "noctalia msg "

-- ---------------------- VARIÁVEIS DE AMBIENTE -------------------------------
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_WAYLAND_DISABLE_WINDOWDECORATION", "1")
hl.env("GDK_BACKEND", "wayland,x11")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- ---------------------------- AUTOSTART -------------------------------------
hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
    hl.exec_cmd("systemctl --user start hyprpolkitagent || /usr/libexec/lxqt-policykit-agent")
    hl.exec_cmd("noctalia")                      -- barra + dock + notificações + painéis (v5)
    hl.exec_cmd("~/.local/bin/wallpaper-ctl auto")
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("udiskie --automount --notify --no-tray")
    hl.exec_cmd("hypridle")
end)

-- ---------------------------- APARÊNCIA -------------------------------------
hl.config({
    general = {
        gaps_in = 4,
        gaps_out = 6,
        border_size = 2,
        layout = "dwindle",
        resize_on_border = true,
        allow_tearing = false,
        col = {
            active_border = {
                colors = { "rgba(7c3aedff)", "rgba(a855f7ff)", "rgba(38bdf8ff)" },
                angle = 45,
            },
            inactive_border = "rgba(2a2d4580)",
        },
    },
})

hl.config({
    decoration = {
        rounding = 12,
        active_opacity = 0.96,
        inactive_opacity = 0.88,
        blur = {
            enabled = true,
            size = 8,
            passes = 3,
            noise = 0.02,
            contrast = 0.95,
            brightness = 0.9,
            vibrancy = 0.2,
            popups = true,
        },
        shadow = {
            enabled = true,
            range = 18,
            render_power = 3,
            color = "rgba(7c3aed55)",
        },
    },
})

-- ---------------------------- ANIMAÇÕES -------------------------------------
hl.config({ animations = { enabled = true } })

hl.curve("ease",   { type = "bezier", points = { { 0.22, 1 }, { 0.36, 1 } } })
hl.curve("smooth", { type = "bezier", points = { { 0.40, 0 }, { 0.20, 1 } } })

hl.animation({ leaf = "windows",     enabled = true, speed = 5,  bezier = "ease",    style = "popin 85%" })
hl.animation({ leaf = "fade",        enabled = true, speed = 5,  bezier = "smooth" })
hl.animation({ leaf = "workspaces",  enabled = true, speed = 6,  bezier = "ease",    style = "slide" })
hl.animation({ leaf = "border",      enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "borderangle", enabled = true, speed = 60, bezier = "linear",  style = "loop" })

-- ---------------------------- LAYOUTS ---------------------------------------
hl.config({
    dwindle = {
        preserve_split = true,
    },
})

hl.config({
    master = { new_status = "master" },
})

-- ---------------------------- MISC ------------------------------------------
hl.config({
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
    },
})

-- ---------------------------- LAYERS ----------------------------------------
hl.config({
    layers = {
        allow_new_top_layers_over_existing_fullscreen = true,
    },
})

-- ---------------------------- INPUT -----------------------------------------
hl.config({
    input = {
        kb_layout = "br",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        follow_mouse = 1,
        sensitivity = 0,
        touchpad = {
            natural_scroll = true,
            tap_to_click = true,
        },
    },
})

-- (workspace_swipe foi removido no Hyprland 0.57: o gesto agora é só o hl.gesture abaixo)
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

-- ---------------------------- WORKSPACES ------------------------------------
-- Persistentes: o indicador de workspaces do Noctalia mostra também as vazias.
for i = 1, 5 do
    hl.workspace_rule({ workspace = tostring(i), persistent = true })
end

-- ---------------------------- REGRAS DE JANELA ------------------------------
-- Vídeo sempre opaco (evita blur pesado atrás de vídeo)
hl.window_rule({
    name  = "opaque-media",
    match = { class = "^(vlc|mpv)$" },
    opaque = true,
})

hl.window_rule({
    name  = "opaque-browser-video",
    match = { class = "^org\\.mozilla\\.firefox$", title = ".*(Video|YouTube|Twitch).*" },
    opaque = true,
})

-- Utilitários flutuantes e centralizados
hl.window_rule({
    name  = "float-utils",
    match = { class = "^(pavucontrol|blueman-manager|nm-connection-editor|org\\.gnome\\.FileRoller|satty)$" },
    float = true,
    center = true,
})

-- Janela de Settings do Noctalia
hl.window_rule({
    name  = "noctalia-settings",
    match = { class = "^dev\\.noctalia\\.Noctalia$" },
    float = true,
    size  = "monitor_w*0.5625 monitor_h*0.85",
})

-- ---------------------------- REGRAS DE LAYER -------------------------------
-- Noctalia v5 anima as próprias superfícies: desliga as animações de layer do Hyprland
hl.layer_rule({
    name  = "noctalia-no-anim",
    match = { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$" },
    no_anim = true,
})

-- Blur na barra, dock, painéis e notificações do Noctalia
hl.layer_rule({
    name  = "noctalia-blur",
    match = { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$" },
    blur = true,
    blur_popups = true,
    ignore_alpha = 0.5,
})

-- Blur no fuzzel
hl.layer_rule({
    name  = "blur-fuzzel",
    match = { namespace = "^(fuzzel|launcher)$" },
    blur = true,
    ignore_alpha = 0.25,
})

-- ---------------------------- KEYBINDS --------------------------------------
-- Apps
hl.bind(mod .. " + Return", hl.dsp.exec_cmd(term))
hl.bind(mod .. " + D",      hl.dsp.exec_cmd(launcher))
hl.bind(mod .. " + E",      hl.dsp.exec_cmd(files))
hl.bind(mod .. " + B",      hl.dsp.exec_cmd(browser))
hl.bind(mod .. " + A",      hl.dsp.exec_cmd("~/.local/bin/agenda-popup"))
hl.bind(mod .. " + V",      hl.dsp.exec_cmd("cliphist list | fuzzel --dmenu --prompt 'clip ❯ ' | cliphist decode | wl-copy"))
hl.bind(mod .. " + L",      hl.dsp.exec_cmd("loginctl lock-session"))
hl.bind(mod .. " + SHIFT + W", hl.dsp.exec_cmd("~/.local/bin/wallpaper-ctl next"))

-- Noctalia (painéis via IPC)
hl.bind(mod .. " + S",     hl.dsp.exec_cmd(ipc .. "panel-toggle control-center"))
hl.bind(mod .. " + comma", hl.dsp.exec_cmd(ipc .. "settings-toggle"))
hl.bind(mod .. " + N",     hl.dsp.exec_cmd(ipc .. "panel-toggle launcher"))
hl.bind("ALT + Tab",         hl.dsp.exec_cmd(ipc .. "window-switcher hold"))
hl.bind("ALT + SHIFT + Tab", hl.dsp.exec_cmd(ipc .. "window-switcher hold reverse"))

-- Janela
hl.bind(mod .. " + SHIFT + Q", hl.dsp.window.close())
hl.bind(mod .. " + F",         hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind(mod .. " + SHIFT + F", hl.dsp.window.fullscreen({ action = "toggle", mode = 1 }))
hl.bind(mod .. " + SHIFT + Space", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mod .. " + Space",     hl.dsp.window.cycle_next())
hl.bind(mod .. " + T",         hl.dsp.layout("togglesplit"))
hl.bind(mod .. " + P",         hl.dsp.window.pseudo())

-- Foco (vim + setas)
hl.bind(mod .. " + H", hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + J", hl.dsp.focus({ direction = "down" }))
hl.bind(mod .. " + K", hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + semicolon", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + left",  hl.dsp.focus({ direction = "left" }))
hl.bind(mod .. " + right", hl.dsp.focus({ direction = "right" }))
hl.bind(mod .. " + up",    hl.dsp.focus({ direction = "up" }))
hl.bind(mod .. " + down",  hl.dsp.focus({ direction = "down" }))

-- Mover janela
hl.bind(mod .. " + SHIFT + H", hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + J", hl.dsp.window.move({ direction = "down" }))
hl.bind(mod .. " + SHIFT + K", hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + semicolon", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }))
hl.bind(mod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }))
hl.bind(mod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }))
hl.bind(mod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }))

-- Submap resize
hl.bind(mod .. " + R", hl.dsp.submap("resize"))

hl.define_submap("resize", function()
    hl.bind("H",         hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
    hl.bind("J",         hl.dsp.window.resize({ x = 0, y = 30, relative = true }),  { repeating = true })
    hl.bind("K",         hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
    hl.bind("semicolon", hl.dsp.window.resize({ x = 30, y = 0, relative = true }),  { repeating = true })
    hl.bind("left",      hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
    hl.bind("right",     hl.dsp.window.resize({ x = 30, y = 0, relative = true }),  { repeating = true })
    hl.bind("up",        hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
    hl.bind("down",      hl.dsp.window.resize({ x = 0, y = 30, relative = true }),  { repeating = true })
    hl.bind("Return", hl.dsp.submap("reset"))
    hl.bind("Escape", hl.dsp.submap("reset"))
end)

-- Scratchpad
hl.bind(mod .. " + SHIFT + minus", hl.dsp.window.move({ workspace = "special:scratchpad" }))
hl.bind(mod .. " + minus",         hl.dsp.workspace.toggle_special("scratchpad"))

-- Sessão
hl.bind(mod .. " + SHIFT + R", hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mod .. " + SHIFT + E", hl.dsp.exit())

-- Screenshot
hl.bind("Print",         hl.dsp.exec_cmd("~/.local/bin/screenshot area"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("~/.local/bin/screenshot full"))
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd("~/.local/bin/screenshot area"))

-- Áudio / brilho / mídia
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),       { locked = true, repeating = true })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),      { locked = true })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),    { locked = true })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl set 5%+"),                           { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"),                           { locked = true, repeating = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"),       { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"),   { locked = true })

-- Mouse
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Workspaces 1..10
for i = 1, 10 do
    local key = i % 10
    hl.bind(mod .. " + " .. key,         hl.dsp.focus({ workspace = i }))
    hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end

-- Scroll para trocar de workspace
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }))
EOF

# -----------------------------------------------------------------------------
log "C3b. Wrapper de screenshot (satty nativo → satty flatpak → grim+wl-copy)"
write_file "$BIN/screenshot" <<'EOF'
#!/usr/bin/env bash
# screenshot [area|full]
mode="${1:-area}"; dir="$HOME/Pictures/Screenshots"; mkdir -p "$dir"
out="$dir/shot-$(date +%Y%m%d-%H%M%S).png"
if [[ $mode == area ]]; then
  geom="$(slurp -b 0b0d17aa -c 7c3aedff)" || exit 0
  shot=(grim -g "$geom" -t ppm -)
else
  shot=(grim -t ppm -)
fi
if command -v satty >/dev/null 2>&1; then
  "${shot[@]}" | satty -f - --early-exit --copy-command wl-copy --output-filename "$out"
elif flatpak info com.gabm.satty >/dev/null 2>&1; then
  "${shot[@]}" | flatpak run com.gabm.satty -f - --early-exit --output-filename "$out"
else
  if [[ $mode == area ]]; then grim -g "$geom" "$out"; else grim "$out"; fi
  wl-copy --type image/png <"$out" 2>/dev/null || true
  command -v notify-send >/dev/null && notify-send "Screenshot salvo" "$out"
fi
EOF
chmod +x "$BIN/screenshot"

log "C4. hypridle / hyprlock / portais"
write_file "$CFG/hypr/hypridle.conf" <<'EOF'
general {
    lock_cmd = pidof hyprlock || hyprlock
    before_sleep_cmd = loginctl lock-session
    after_sleep_cmd = hyprctl dispatch dpms on
}
listener { timeout = 300  on-timeout = loginctl lock-session }
listener { timeout = 330  on-timeout = hyprctl dispatch dpms off  on-resume = hyprctl dispatch dpms on }
EOF
write_file "$CFG/hypr/hyprlock.conf" <<'EOF'
background { monitor = ; path = screenshot; blur_passes = 3; blur_size = 8; color = rgba(11,13,23,1.0) }
input-field {
    monitor = ; size = 320, 52; outline_thickness = 2
    outer_color = rgb(7c3aed); inner_color = rgb(0f111a); font_color = rgb(d8d4ff)
    placeholder_text = <i>Senha…</i>; rounding = 14; position = 0, -80; halign = center; valign = center
}
label { monitor = ; text = $TIME; font_size = 64; color = rgb(a855f7); position = 0, 120; halign = center; valign = center }
EOF
write_file "$CFG/xdg-desktop-portal/hyprland-portals.conf" <<'EOF'
[preferred]
default = hyprland;gtk
EOF

# -----------------------------------------------------------------------------
log "C5. Noctalia v5 — config.toml + paleta Ultraviolet (formato v2)"
NCFG="$CFG/noctalia"; mkdir -p "$NCFG/palettes"
# Paleta custom (JSON versão 2: chaves = nomes dos papéis de cor). As 16 chaves abaixo são todas
# as que a paleta define; o resto é derivado. on_* sempre legível sobre o seu par.
write_file "$NCFG/palettes/Ultraviolet.json" <<'EOF'
{
  "version": 2,
  "base": "Ultraviolet",
  "dark": {
    "primary": "#a855f7",
    "on_primary": "#0b0d17",
    "secondary": "#7c3aed",
    "on_secondary": "#ffffff",
    "tertiary": "#38bdf8",
    "on_tertiary": "#0b0d17",
    "error": "#f87171",
    "on_error": "#0b0d17",
    "surface": "#0b0d17",
    "on_surface": "#d8d4ff",
    "surface_container": "#141733",
    "on_surface_variant": "#a9a4d6",
    "outline_variant": "#3b2a73",
    "shadow": "#000000",
    "hover": "#2a2160",
    "on_hover": "#ffffff",
    "terminal": {
      "background": "#0b0d17",
      "foreground": "#d8d4ff",
      "cursor": "#a855f7",
      "cursor_text": "#0b0d17",
      "selection_bg": "#7c3aed",
      "selection_fg": "#ffffff",
      "normal": {
        "black": "#141733", "red": "#f87171", "green": "#34d399", "yellow": "#fbbf24",
        "blue": "#38bdf8", "magenta": "#a855f7", "cyan": "#22d3ee", "white": "#d8d4ff"
      },
      "bright": {
        "black": "#3b2a73", "red": "#fca5a5", "green": "#6ee7b7", "yellow": "#fde68a",
        "blue": "#7dd3fc", "magenta": "#c084fc", "cyan": "#67e8f9", "white": "#ffffff"
      }
    }
  },
  "light": {
    "primary": "#7c3aed",
    "on_primary": "#ffffff",
    "secondary": "#a855f7",
    "on_secondary": "#ffffff",
    "tertiary": "#0284c7",
    "on_tertiary": "#ffffff",
    "error": "#dc2626",
    "on_error": "#ffffff",
    "surface": "#f5f3ff",
    "on_surface": "#1e1b4b",
    "surface_container": "#ede9fe",
    "on_surface_variant": "#4c1d95",
    "outline_variant": "#c4b5fd",
    "shadow": "#9d8fd1",
    "hover": "#ddd6fe",
    "on_hover": "#1e1b4b",
    "terminal": {
      "background": "#f5f3ff",
      "foreground": "#1e1b4b",
      "cursor": "#7c3aed",
      "cursor_text": "#f5f3ff",
      "selection_bg": "#7c3aed",
      "selection_fg": "#ffffff",
      "normal": {
        "black": "#f5f3ff", "red": "#dc2626", "green": "#059669", "yellow": "#b45309",
        "blue": "#0284c7", "magenta": "#7c3aed", "cyan": "#0e7490", "white": "#1e1b4b"
      },
      "bright": {
        "black": "#c4b5fd", "red": "#ef4444", "green": "#10b981", "yellow": "#d97706",
        "blue": "#0ea5e9", "magenta": "#a855f7", "cyan": "#06b6d4", "white": "#0b0d17"
      }
    }
  }
}
EOF

# O Noctalia lê TODOS os *.toml de ~/.config/noctalia/ (ordem alfabética) e o app Settings grava
# em ~/.local/state/noctalia/settings.toml (esse vence). Este arquivo é a base declarativa do rice.
write_file "$NCFG/config.toml" <<'EOF'
# Noctalia v5 — Ultravioleta (gerado pelo install-rice-opensuse.sh)
# Referência completa: https://github.com/noctalia-dev/noctalia-shell/blob/main/example.toml

[shell]
# GPU Nouveau (NVIDIA open-source): contextos GL compartilhados corrompem texturas, e é
# justamente isso que apaga texto/ícones (glifos e fontes são texturas). Isolar resolve.
shared_gl_context = false
polkit_agent      = false          # o Hyprland já sobe o hyprpolkitagent

[shell.panel]
transparency_mode = "soft"         # solid | soft | glass

[theme]
mode              = "dark"
source            = "custom"
custom_palette    = "Ultraviolet"  # ~/.config/noctalia/palettes/Ultraviolet.json
sync_color_scheme = true

[wallpaper]
enabled = false                    # o wallpaper (vídeo/GIF) fica com mpvpaper/awww via wallpaper-ctl

[bar.main]
position           = "top"
thickness          = 34
background_opacity = 0.80
compositor_blur    = true
start  = ["launcher", "workspaces"]
center = ["clock"]
end    = ["media", "tray", "notifications", "clipboard", "network", "bluetooth", "volume", "brightness", "battery", "control-center", "session"]

[widget.clock]
format = "{:%a, %d/%m  %H:%M}"

[dock]
enabled           = true
position          = "bottom"
smart_auto_hide   = true    # esconde sozinho quando a workspace tem janelas; aparece na workspace vazia
auto_hide         = false   # (smart e auto_hide são modos excludentes; smart vence se ambos)
reserve_space     = false   # NÃO reserva faixa no compositor: a dock sobrepõe a janela em vez de roubar espaço
pinned            = ["firefox", "Alacritty", "thunar", "vlc"]

[location]
address = "Natal, RN"

[weather]
enabled = true
unit    = "celsius"
EOF
info "Se ainda houver artefatos/estrias em ícones: acrescente  disable_mipmaps = true  em [shell]."

# Menu suspenso de apps → fuzzel com categorias
write_file "$BIN/apps-menu" <<'EOF'
#!/usr/bin/env bash
# Menu "Terminal / Navegador / Arquivos / Música / Mensagens / Jogos / Configurações"
choice=$(printf '%s\n' \
  " Terminal" " Navegador" " Arquivos" " Música" " Mensagens" " Jogos" " Configurações" " Todos os apps…" \
  | fuzzel --dmenu --prompt "apps ❯ " --lines 8 --width 28)
case "$choice" in
  *Terminal)      exec alacritty ;;
  *Navegador)     exec firefox ;;
  *Arquivos)      exec thunar ;;
  *Música)        exec sh -c 'command -v spotify >/dev/null && spotify || vlc' ;;
  *Mensagens)     exec sh -c 'command -v discord >/dev/null && discord || xdg-open https://web.whatsapp.com' ;;
  *Jogos)         exec sh -c 'command -v steam >/dev/null && steam || fuzzel' ;;
  *Configurações) exec sh -c 'noctalia msg settings-toggle 2>/dev/null || nwg-look' ;;
  *Todos*)        exec fuzzel ;;
esac
EOF
chmod +x "$BIN/apps-menu"

# -----------------------------------------------------------------------------
log "C6. Wallpapers animados (mpvpaper + swww/awww)"
WPDIR="$SHARE/wallpapers/animated"; mkdir -p "$WPDIR"
write_file "$BIN/wallpaper-ctl" <<'EOF'
#!/usr/bin/env bash
# wallpaper-ctl [auto|next|stop|<arquivo>]
# Vídeos (mp4/webm/mkv) → mpvpaper (GPU, hwdec).  GIF/WebP/PNG/JPG → swww/awww.
set -euo pipefail
DIR="$HOME/.local/share/wallpapers/animated"
SW="$(command -v awww || command -v swww || true)"
STATE="$HOME/.cache/wallpaper-ctl.last"; mkdir -p "$(dirname "$STATE")"

pick() { find "$DIR" -maxdepth 1 -type f \( -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' \
  -o -iname '*.gif' -o -iname '*.webp' -o -iname '*.png' -o -iname '*.jpg' \) | sort | shuf -n1; }

apply() {
  local f="$1"; echo "$f" >"$STATE"
  case "${f,,}" in
    *.mp4|*.webm|*.mkv)
      pkill -x mpvpaper 2>/dev/null || true
      mpvpaper -f -p -o "no-audio loop hwdec=auto panscan=1.0" '*' "$f" ;;
    *)
      pkill -x mpvpaper 2>/dev/null || true
      [[ -n "$SW" ]] || { echo "swww/awww ausente" >&2; exit 1; }
      pgrep -x "$(basename "$SW")-daemon" >/dev/null || { "${SW}-daemon" & sleep 1; }
      "$SW" img "$f" --transition-type grow --transition-duration 1.6 --transition-fps 60 ;;
  esac
}

case "${1:-auto}" in
  auto|next) f="$(pick)"; [[ -n "$f" ]] && apply "$f" || echo "Coloque arquivos em $DIR" >&2 ;;
  stop)      pkill -x mpvpaper 2>/dev/null || true ;;
  *)         apply "$1" ;;
esac
EOF
chmod +x "$BIN/wallpaper-ctl"

# Gera um loop abstrato ultravioleta de placeholder (substitua pelos seus vídeos 4K/HD)
if [[ -z "$(ls -A "$WPDIR" 2>/dev/null)" ]] && command -v ffmpeg >/dev/null; then
  info "gerando wallpaper animado de exemplo (ffmpeg gradients)…"
  ffmpeg -loglevel error -y -f lavfi \
    -i "gradients=s=1920x1080:r=30:d=20:c0=0b0d17:c1=7c3aed:c2=38bdf8:c3=a855f7:nb_colors=4:speed=0.015" \
    -c:v libx264 -pix_fmt yuv420p -crf 22 "$WPDIR/ultraviolet-flow.mp4" \
    || warn "ffmpeg não gerou o exemplo (codec x264 requer Packman). Coloque seus vídeos em $WPDIR"
fi

# -----------------------------------------------------------------------------
log "C7. Alacritty"
write_file "$CFG/alacritty/alacritty.toml" <<'EOF'
[window]
opacity = 0.86
decorations = "None"
dynamic_padding = true
[window.padding]
x = 8
y = 6

[font]
size = 11.0
[font.normal]
family = "JetBrainsMono Nerd Font"
style = "Regular"
[font.bold]
family = "JetBrainsMono Nerd Font"
style = "Bold"

[cursor.style]
shape = "Beam"
blinking = "On"

[colors.primary]
background = "#0b0d17"
foreground = "#d8d4ff"
[colors.cursor]
text = "#0b0d17"
cursor = "#a855f7"
[colors.selection]
text = "#ffffff"
background = "#7c3aed"
[colors.normal]
black = "#141733"
red = "#f87171"
green = "#34d399"
yellow = "#fbbf24"
blue = "#38bdf8"
magenta = "#a855f7"
cyan = "#22d3ee"
white = "#d8d4ff"
[colors.bright]
black = "#3b2a73"
red = "#fca5a5"
green = "#6ee7b7"
yellow = "#fde68a"
blue = "#7dd3fc"
magenta = "#c084fc"
cyan = "#67e8f9"
white = "#ffffff"
EOF

# -----------------------------------------------------------------------------
log "C8. Fuzzel (launcher ultravioleta translúcido)"
write_file "$CFG/fuzzel/fuzzel.ini" <<'EOF'
[main]
font=JetBrainsMono Nerd Font:size=12
prompt="❯ "
icon-theme=Papirus-Dark
terminal=alacritty -e
width=40
lines=12
horizontal-pad=20
vertical-pad=14
inner-pad=8
layer=overlay

[colors]
background=0b0d17e6
text=d8d4ffff
prompt=a855f7ff
input=ffffffff
match=38bdf8ff
selection=7c3aed99
selection-text=ffffffff
selection-match=38bdf8ff
border=7c3aedff

[border]
width=2
radius=14
EOF

# -----------------------------------------------------------------------------
log "C9. Zsh (.zshrc + .p10k.zsh) e Tmux (.tmux.conf)"
write_file "$HOME/.zshrc" <<'EOF'
# Powerlevel10k instant prompt (deve ficar no topo)
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

export ZSH="$HOME/.oh-my-zsh"
export PATH="$HOME/.local/bin:$PATH"
ZSH_THEME="powerlevel10k/powerlevel10k"
plugins=(git zsh-autosuggestions fzf extract zsh-syntax-highlighting)  # highlighting por último
source $ZSH/oh-my-zsh.sh

[[ -f ~/.p10k.zsh ]] && source ~/.p10k.zsh

export EDITOR=nvim
export FZF_DEFAULT_OPTS='--height 40% --layout=reverse --border --color=bg+:#141733,fg+:#d8d4ff,hl:#a855f7,hl+:#38bdf8,pointer:#a855f7,prompt:#7c3aed,border:#3b2a73'
alias ll='ls -lah --color=auto'
alias gs='git status'
alias ff='fastfetch'
alias wp='wallpaper-ctl next'
alias agenda='khal list today 14d'

# Auto-start do Hyprland em TTY1 (descomente se NÃO usar SDDM/GDM):
# if [[ -z $WAYLAND_DISPLAY && $XDG_VTNR -eq 1 ]]; then
#   command -v start-hyprland >/dev/null && exec start-hyprland || exec Hyprland
# fi
EOF

write_file "$HOME/.p10k.zsh" <<'EOF'
# Configuração enxuta do Powerlevel10k — paleta ultravioleta/azul.
'builtin' 'emulate' '-L' 'zsh'
typeset -g POWERLEVEL9K_DISABLE_CONFIGURATION_WIZARD=true
typeset -g POWERLEVEL9K_MODE=nerdfont-v3
typeset -g POWERLEVEL9K_ICON_PADDING=none
typeset -g POWERLEVEL9K_PROMPT_ADD_NEWLINE=true
typeset -g POWERLEVEL9K_INSTANT_PROMPT=quiet

typeset -g POWERLEVEL9K_LEFT_PROMPT_ELEMENTS=(os_icon dir vcs newline prompt_char)
typeset -g POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(status command_execution_time background_jobs time)

typeset -g POWERLEVEL9K_BACKGROUND=
typeset -g POWERLEVEL9K_LEFT_SEGMENT_SEPARATOR=$'\uE0B0'
typeset -g POWERLEVEL9K_RIGHT_SEGMENT_SEPARATOR=$'\uE0B2'
typeset -g POWERLEVEL9K_LEFT_SUBSEGMENT_SEPARATOR=$'\uE0B1'
typeset -g POWERLEVEL9K_RIGHT_SUBSEGMENT_SEPARATOR=$'\uE0B3'

typeset -g POWERLEVEL9K_OS_ICON_BACKGROUND='#7c3aed'
typeset -g POWERLEVEL9K_OS_ICON_FOREGROUND='#ffffff'
typeset -g POWERLEVEL9K_DIR_BACKGROUND='#a855f7'
typeset -g POWERLEVEL9K_DIR_FOREGROUND='#0b0d17'
typeset -g POWERLEVEL9K_DIR_ANCHOR_FOREGROUND='#0b0d17'
typeset -g POWERLEVEL9K_SHORTEN_STRATEGY=truncate_to_unique
typeset -g POWERLEVEL9K_VCS_BACKGROUND='#38bdf8'
typeset -g POWERLEVEL9K_VCS_FOREGROUND='#0b0d17'
typeset -g POWERLEVEL9K_STATUS_ERROR_BACKGROUND='#f87171'
typeset -g POWERLEVEL9K_STATUS_ERROR_FOREGROUND='#0b0d17'
typeset -g POWERLEVEL9K_STATUS_OK=false
typeset -g POWERLEVEL9K_COMMAND_EXECUTION_TIME_BACKGROUND='#3b2a73'
typeset -g POWERLEVEL9K_COMMAND_EXECUTION_TIME_FOREGROUND='#d8d4ff'
typeset -g POWERLEVEL9K_TIME_BACKGROUND='#141733'
typeset -g POWERLEVEL9K_TIME_FOREGROUND='#a9a4d6'
typeset -g POWERLEVEL9K_TIME_FORMAT='%D{%H:%M}'

typeset -g POWERLEVEL9K_PROMPT_CHAR_OK_{VIINS,VICMD,VIVIS,VIOWR}_FOREGROUND='#a855f7'
typeset -g POWERLEVEL9K_PROMPT_CHAR_ERROR_{VIINS,VICMD,VIVIS,VIOWR}_FOREGROUND='#f87171'
typeset -g POWERLEVEL9K_PROMPT_CHAR_{OK,ERROR}_VIINS_CONTENT_EXPANSION='❯'
EOF

write_file "$HOME/.tmux.conf" <<'EOF'
# Prefixo ergonômico
unbind C-b
set -g prefix C-a
bind C-a send-prefix

set -g mouse on
set -g base-index 1
setw -g pane-base-index 1
set -g renumber-windows on
set -g history-limit 50000
set -sg escape-time 0
set -g default-terminal "tmux-256color"
set -ag terminal-overrides ",*:RGB"
setw -g mode-keys vi

# Navegação estilo Vim entre painéis
bind h select-pane -L
bind j select-pane -D
bind k select-pane -U
bind l select-pane -R
bind -r H resize-pane -L 5
bind -r J resize-pane -D 5
bind -r K resize-pane -U 5
bind -r L resize-pane -R 5
bind | split-window -h -c "#{pane_current_path}"
bind - split-window -v -c "#{pane_current_path}"
bind r source-file ~/.tmux.conf \; display "recarregado"

# Tema ultravioleta
set -g status-position bottom
set -g status-style "bg=#0b0d17,fg=#d8d4ff"
set -g status-left  "#[bg=#7c3aed,fg=#ffffff,bold]  #S #[bg=#0b0d17,fg=#7c3aed]"
set -g status-right "#[fg=#3b2a73]#[bg=#3b2a73,fg=#d8d4ff]  %d/%m  #[bg=#a855f7,fg=#0b0d17,bold]  %H:%M "
setw -g window-status-format         " #I:#W "
setw -g window-status-current-format "#[bg=#a855f7,fg=#0b0d17,bold] #I:#W "
set -g pane-border-style        "fg=#3b2a73"
set -g pane-active-border-style "fg=#a855f7"
set -g message-style "bg=#141733,fg=#38bdf8"
EOF

# -----------------------------------------------------------------------------
log "C10. Consistência GTK/Qt (tema escuro, Papirus, qt6ct)"
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
gsettings set org.gnome.desktop.interface icon-theme   'Papirus-Dark' 2>/dev/null || true
gsettings set org.gnome.desktop.interface gtk-theme    'Adwaita-dark' 2>/dev/null || true
gsettings set org.gnome.desktop.interface font-name    'Noto Sans 10' 2>/dev/null || true
# O Noctalia v5 resolve ícones de apps pelo tema de ícones do GTK (não do Qt).
# Sem isso (ou sem dconf/gsettings na sessão) a barra, dock e launcher ficam sem ícones.
for g in gtk-3.0 gtk-4.0; do
  write_file "$CFG/$g/settings.ini" <<'EOF'
[Settings]
gtk-icon-theme-name=Papirus-Dark
gtk-theme-name=Adwaita-dark
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
gtk-cursor-theme-size=24
EOF
done
write_once "$CFG/qt6ct/qt6ct.conf" <<'EOF'
[Appearance]
color_scheme_path=
custom_palette=false
icon_theme=Papirus-Dark
style=Fusion
standard_dialogs=default
EOF

# -----------------------------------------------------------------------------
log "C11. Google Agenda — vdirsyncer (OAuth) + khal + timer systemd --user"
VENV="$SHARE/vdirsyncer-venv"
if [[ ! -x "$VENV/bin/vdirsyncer" ]]; then
  python3 -m venv "$VENV"
  "$VENV/bin/pip" install --quiet --upgrade pip
  "$VENV/bin/pip" install --quiet "vdirsyncer[google]" aiohttp-oauthlib
fi
[[ -x "$VENV/bin/khal" ]] || "$VENV/bin/pip" install --quiet khal || warn "falha ao instalar khal via pip (ver log)"
ln -sf "$VENV/bin/vdirsyncer" "$BIN/vdirsyncer"
[[ -x "$VENV/bin/khal" ]] && ln -sf "$VENV/bin/khal" "$BIN/khal"

mkdir -p "$CFG/vdirsyncer" "$SHARE/vdirsyncer/status" "$SHARE/calendars/google"
chmod 700 "$CFG/vdirsyncer"
[[ -f "$CFG/vdirsyncer/client_id"     ]] || echo "COLE_SEU_CLIENT_ID.apps.googleusercontent.com" >"$CFG/vdirsyncer/client_id"
[[ -f "$CFG/vdirsyncer/client_secret" ]] || echo "COLE_SEU_CLIENT_SECRET"                         >"$CFG/vdirsyncer/client_secret"
chmod 600 "$CFG/vdirsyncer/client_id" "$CFG/vdirsyncer/client_secret"

# (heredoc SEM aspas: expande ${HOME}; não há outros $ neste bloco)
write_file "$CFG/vdirsyncer/config" <<EOF
[general]
status_path = "${HOME}/.local/share/vdirsyncer/status/"

[pair google_cal]
a = "google_local"
b = "google_remote"
collections = ["from b"]
conflict_resolution = "b wins"
metadata = ["color", "displayname"]

[storage google_local]
type = "filesystem"
path = "${HOME}/.local/share/calendars/google"
fileext = ".ics"

[storage google_remote]
type = "google_calendar"
token_file = "${HOME}/.local/share/vdirsyncer/google_token"
client_id.fetch = ["command", "cat", "${HOME}/.config/vdirsyncer/client_id"]
client_secret.fetch = ["command", "cat", "${HOME}/.config/vdirsyncer/client_secret"]
EOF

mkdir -p "$CFG/khal"
write_file "$CFG/khal/config" <<EOF
[calendars]
[[google]]
path = ${HOME}/.local/share/calendars/google/*
type = discover

[locale]
timeformat = %H:%M
dateformat = %d/%m/%Y
longdateformat = %d/%m/%Y
datetimeformat = %d/%m/%Y %H:%M
longdatetimeformat = %d/%m/%Y %H:%M
firstweekday = 6

[default]
highlight_event_days = True
EOF

write_file "$BIN/agenda-popup" <<'EOF'
#!/usr/bin/env bash
# Popup "Google Agenda": eventos dos próximos 14 dias (khal) em fuzzel translúcido.
# Atalho: SUPER+A. No Noctalia, aponte um botão custom da barra para este script.
out="$(khal list --day-format '── {name}, {date} ──' --format '{start-end-time-style}  {title}' today 14d 2>/dev/null)"
[[ -n "$out" ]] || out="Sem eventos (rode: vdirsyncer sync)"
printf '%s\n' "$out" | fuzzel --dmenu --prompt "󰃭 Agenda ❯ " --lines 16 --width 60 >/dev/null || true
EOF
chmod +x "$BIN/agenda-popup"

SYSD="$CFG/systemd/user"
write_file "$SYSD/vdirsyncer.service" <<'EOF'
[Unit]
Description=Sync Google Calendar (vdirsyncer)
After=network-online.target
[Service]
Type=oneshot
ExecStart=%h/.local/bin/vdirsyncer sync
EOF
write_file "$SYSD/vdirsyncer.timer" <<'EOF'
[Unit]
Description=Sync Google Calendar a cada 10 min
[Timer]
OnBootSec=2min
OnUnitActiveSec=10min
Persistent=true
[Install]
WantedBy=timers.target
EOF
systemctl --user daemon-reload || true

# =============================================================================
#  FINAL — resumo e próximos passos
# =============================================================================
if ((${#MISSING_PKGS[@]})); then
  warn "Pacotes não encontrados (podem ter outro nome na sua versão): ${MISSING_PKGS[*]}"
  warn "Procure com: zypper se -s <nome>  ou  https://software.opensuse.org"
fi

cat <<NEXT

${C_P}══════════════ PRÓXIMOS PASSOS ══════════════${C_RST}

0) Troca v4 → v5 (se você já estava logado com a barra antiga):
     pkill -x qs; pkill -x noctalia-shell; hyprctl reload; noctalia &

1) Serviços de usuário (systemd --user):
     systemctl --user enable --now pipewire pipewire-pulse wireplumber
     systemctl --user enable --now hyprpolkitagent.service   # se existir
     systemctl --user enable --now vdirsyncer.timer          # só DEPOIS do passo 2

2) Autenticar o Google Agenda (uma única vez):
     a. console.cloud.google.com → novo projeto → ativar "Google Calendar API"
        e "CalDAV API" → Tela de consentimento OAuth (Externo/Teste, adicione seu
        e-mail como usuário de teste) → Credenciais → ID do cliente OAuth → "App para computador".
     b. Cole os valores em:  ~/.config/vdirsyncer/client_id  e  client_secret
     c. vdirsyncer discover google_cal      # abre o navegador / mostra URL de login
     d. vdirsyncer sync
     e. khal list today 7d                  # teste; depois SUPER+A abre o popup

3) Validar a sessão:
     - SDDM/GDM: na tela de login escolha a sessão "Hyprland" e entre.
     - TTY: faça login no TTY1 e rode  start-hyprland  (ou  Hyprland).
     Dentro da sessão:
        hyprctl version && hyprctl monitors
        echo \$XDG_SESSION_TYPE                  # → wayland
        systemctl --user --failed
        pgrep -a noctalia      # log: ~/.cache/noctalia/noctalia.log
        wallpaper-ctl auto

4) Powerlevel10k: abra um novo terminal (a fonte do Alacritty já é Nerd Font).
   No GNOME Terminal/outros, selecione "MesloLGS NF".

5) Wallpapers: coloque MP4/WebM/GIF em  ~/.local/share/wallpapers/animated/
   e use  SUPER+SHIFT+W  para alternar.

Dica: SUPER+, abre o Settings do Noctalia v5; ele grava em ~/.local/state/noctalia/settings.toml
(vence o ~/.config/noctalia/config.toml gerado aqui). Se algum ajuste "não pega", olhe esse arquivo.

Sem texto/ícones na barra? Rode o comando noctalia num terminal e veja ~/.cache/noctalia/noctalia.log.
Se persistir, acrescente  disable_mipmaps = true  na seção [shell] do config.toml.
NEXT
