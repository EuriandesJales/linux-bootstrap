# Rice do openSUSE: arquivos que o script gera.
. "$RAIZ/tests/lib/falsos.sh"

RICE="$RAIZ/extras/install-rice-opensuse.sh"

# _gerado TRECHO: conteúdo do write_file cujo destino termina em TRECHO.
_gerado() {
    awk -v alvo="$1\" <<" '!dentro && index($0, "write_file") && index($0, alvo) { dentro = 1; next }
        dentro && $0 == "EOF" { exit } dentro' "$RICE"
}
# _roda TRECHO [ARG...]: executa o script que o rice instala com esse nome.
_roda() {
    _gerado "$1" >"$HOME/script"
    [ -s "$HOME/script" ] || _falha "não achei $1 no script do rice"
    shift
    bash "$HOME/script" "$@"
}

PAPEIS="$HOME/.local/share/wallpapers"
# _monitores NOME LARGURA ALTURA ROTACAO...: hyprctl com esses monitores e um Noctalia que guarda
# o papel de parede de cada um em $HOME/papel.NOME. Todos começam com o padrão do rice.
_monitores() {
    local json=
    while [ $# -gt 0 ]; do
        json="$json,{\"name\":\"$1\",\"width\":$2,\"height\":$3,\"transform\":$4}"
        echo "$PAPEIS/ultravioleta-16x9.webp" >"$HOME/papel.$1"
        shift 4
    done
    falso hyprctl 0 "[${json#,}]"
    falso_script noctalia <<'F'
case "$2" in
    wallpaper-get) cat "$HOME/papel.$3" ;;
    wallpaper-set) echo "$4" >"$HOME/papel.$3" ;;
esac
F
}

test_wallpaper_fits_each_monitor() {
    _monitores eDP-1 1920 1080 0 HDMI-A-1 2560 1080 0
    _roda /wallpaper-auto
    assert_eq "$PAPEIS/ultravioleta-16x9.webp" "$(cat "$HOME/papel.eDP-1")"
    assert_eq "$PAPEIS/ultravioleta-21x9.webp" "$(cat "$HOME/papel.HDMI-A-1")"
}

test_wallpaper_goes_back_to_normal_monitor() {
    _monitores HDMI-A-1 1920 1200 0
    echo "$PAPEIS/ultravioleta-21x9.webp" >"$HOME/papel.HDMI-A-1"
    _roda /wallpaper-auto
    assert_eq "$PAPEIS/ultravioleta-16x9.webp" "$(cat "$HOME/papel.HDMI-A-1")"
}

test_wallpaper_rotated_ultrawide_is_not_wide() {
    _monitores DP-1 2560 1080 1
    _roda /wallpaper-auto
    assert_eq "$PAPEIS/ultravioleta-16x9.webp" "$(cat "$HOME/papel.DP-1")"
}

test_wallpaper_chosen_by_user_stays() {
    _monitores HDMI-A-1 2560 1080 0
    echo "$HOME/Imagens/praia.jpg" >"$HOME/papel.HDMI-A-1"
    _roda /wallpaper-auto
    assert_eq "$HOME/Imagens/praia.jpg" "$(cat "$HOME/papel.HDMI-A-1")"
}

# No login e ao ligar um monitor, o Noctalia leva um instante para responder por ele.
test_wallpaper_waits_for_noctalia() {
    _monitores HDMI-A-1 2560 1080 0
    falso_script noctalia <<'F'
[ "$2" = wallpaper-set ] || [ "$(grep -c wallpaper-get "$CHAMADAS")" -ge 3 ]
F
    _roda /wallpaper-auto
    assert_contains "$(chamadas)" "noctalia msg wallpaper-set HDMI-A-1 $PAPEIS/ultravioleta-21x9.webp"
}

test_rice_wallpapers_are_in_repo() {
    local f nomes padrao
    nomes=$(sed -n 's/^for f in \(ultravioleta.*\); do$/\1/p' "$RICE")
    padrao=$(_gerado /config.toml | sed -n 's#^path = "~/.local/share/wallpapers/\(.*\)"#\1#p')
    assert_eq "ultravioleta-16x9.webp ultravioleta-21x9.webp" "$nomes"
    assert_eq ultravioleta-16x9.webp "$padrao"
    for f in $nomes; do assert_file "$RAIZ/extras/wallpapers/$f"; done
}

test_rice_dropped_programs_stay_out() {
    local p
    for p in thunar vlc mpvpaper awww swww nwg-dock; do
        ! grep -qi "$p" "$RICE" || _falha "o rice ainda cita $p"
    done
}

test_rice_has_no_dock() {
    assert_not_contains "$(_gerado /config.toml)" '[dock]'
}

test_agenda_without_account_shows_steps() {
    falso noctalia
    falso_script fuzzel <<<'cat >"$HOME/tela"'
    _roda /agenda-popup
    assert_contains "$(cat "$HOME/tela")" 'Salvar e Conectar'
    assert_contains "$(chamadas)" 'noctalia msg settings-open calendar'
}

test_agenda_cancelled_opens_nothing() {
    falso noctalia
    falso fuzzel 1
    _roda /agenda-popup
    assert_not_contains "$(chamadas)" 'settings-open'
}

test_agenda_with_account_opens_events() {
    falso noctalia 0 '[calendar.account.pessoal]'
    falso fuzzel
    _roda /agenda-popup
    assert_contains "$(chamadas)" 'noctalia msg panel-toggle control-center calendar'
    assert_not_contains "$(chamadas)" fuzzel
}

test_agenda_with_vdirsyncer_uses_khal() {
    mkdir -p "$HOME/.local/share/vdirsyncer"
    echo x >"$HOME/.local/share/vdirsyncer/google_token"
    falso khal 0 'Reunião'
    falso_script fuzzel <<<'cat >"$HOME/tela"'
    _roda /agenda-popup
    assert_eq 'Reunião' "$(cat "$HOME/tela")"
}

# Os painéis do Noctalia fecham quando a seleção abre: a tela tem que congelar antes.
test_screenshot_freezes_before_selecting() {
    falso hyprpicker
    falso hyprctl 0 'namespace: hyprpicker'
    falso_script slurp <<<'sleep 0.2; echo "0,0 10x10"'
    falso grim 0 foto
    falso_script satty <<<'cat >"$HOME/recebido"'
    _roda /screenshot area
    assert_eq foto "$(cat "$HOME/recebido")"
    assert_contains "$(chamadas)" 'grim -g 0,0 10x10'
    [ "$(chamadas | grep -nm1 '^hyprpicker' | cut -d: -f1)" -lt "$(chamadas | grep -nm1 '^grim' | cut -d: -f1)" ] ||
        _falha "a captura veio antes de congelar"
}
