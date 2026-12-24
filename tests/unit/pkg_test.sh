. "$RAIZ/devbox/lib/log.sh" || exit 1
. "$RAIZ/devbox/lib/ambiente.sh" || exit 1
. "$RAIZ/devbox/lib/manifest.sh" || exit 1
. "$RAIZ/devbox/lib/pkg.sh" || exit 1

# Gerenciador de pacotes falso: um arquivo com a lista de instalados.
_pm_falso() {
    printf '%s\n' "$@" | sort > instalados
    : > chamadas
    detect_family() { echo apt; }
    pm_list() { LC_ALL=C sort instalados; }
    pm_installed() { grep -qxF "$1" instalados; }
    pm_install() { echo "install $*" >> chamadas; printf '%s\n' "$@" >> instalados; }
    pm_remove() {
        echo "remove $*" >> chamadas
        local p
        for p in "$@"; do grep -vxF "$p" instalados > resto; mv resto instalados; done
    }
    pm_simulate_remove() { printf '%s\n' "$@"; }
    pm_orphans() { :; }
    pm_manual() { cat manuais 2> /dev/null; }
}

test_pkg_name() {
    detect_family() { echo apt; }
    assert_eq fd-find "$(pkg_name fd)"
    assert_eq openssh-client "$(pkg_name ssh)"
    assert_eq python3 "$(pkg_name python)"
    assert_eq xz-utils "$(pkg_name xz)"
    assert_eq "gcc libc6-dev make" "$(pkg_name compiler)"
    assert_eq tmux "$(pkg_name tmux)"
    assert_status 1 pkg_name neovim
    assert_status 1 pkg_name nodejs
    assert_status 1 pkg_name inexistente
    detect_family() { echo apk; }
    assert_eq fd "$(pkg_name fd)"
    assert_eq openssh-client-default "$(pkg_name ssh)"
    assert_eq xz "$(pkg_name xz)"
    assert_eq build-base "$(pkg_name compiler)"
    assert_eq tree-sitter-cli "$(pkg_name tree-sitter)"
    assert_eq neovim "$(pkg_name neovim)"
}

test_pkg_install_records_only_new() {
    _pm_falso git
    pkg_install git curl
    assert_eq "install curl" "$(cat chamadas)"
    assert_eq curl "$(manifest_list pkg)"
}

test_pkg_install_nothing_to_do() {
    _pm_falso git
    pkg_install git
    assert_eq "" "$(cat chamadas)"
}

test_pkg_install_records_dependencies() {
    _pm_falso git
    pm_install() { printf '%s\n' "$@" libcurl4 >> instalados; }
    pkg_install curl
    assert_eq curl "$(manifest_list pkg)"
    assert_eq libcurl4 "$(manifest_list dep)"
}

test_interrupted_install_is_recorded() {
    _pm_falso git
    pm_install() { printf '%s\n' tmux libevent >> instalados; kill -9 $BASHPID; }
    (pkg_install tmux) 2>/dev/null
    assert_eq tmux "$(manifest_list pkg)"
    # A execução seguinte recupera as dependências que ficaram sem registro.
    pm_install() { printf '%s\n' "$@" >> instalados; }
    pkg_install zsh
    assert_eq libevent "$(manifest_list dep)"
}

test_failed_install_leaves_no_record() {
    _pm_falso git
    pm_install() { return 1; }
    assert_status 1 pkg_install tmux 2>/dev/null
    assert_eq "" "$(manifest_list pkg)"
}

test_unknown_package_fails() {
    _pm_falso git
    assert_status 1 pkg_install inexistente 2>/dev/null
    assert_eq "" "$(cat chamadas)"
}

test_pkg_install_optional_missing_warns() {
    _pm_falso git
    pm_install() { return 1; }
    MISSING_OPTIONAL=''
    pkg_install_optional btop inexistente 2> avisos
    assert_eq 0 $?
    assert_contains "$(cat avisos)" "btop"
    assert_eq "btop inexistente" "$MISSING_OPTIONAL"
}

test_remove_drops_from_manifest() {
    _pm_falso tmux zsh
    manifest_add pkg tmux
    manifest_add pkg zsh
    pkg_remove_safe tmux
    assert_eq "remove tmux" "$(cat chamadas)"
    assert_eq zsh "$(manifest_list pkg)"
}

test_remove_keeps_package_with_foreign_dependents() {
    _pm_falso tmux zsh byobu
    manifest_add pkg tmux
    manifest_add pkg zsh
    pm_simulate_remove() {
        local p
        for p in "$@"; do echo "$p"; [ "$p" = tmux ] && echo byobu; done
        return 0
    }
    pkg_remove_safe tmux zsh 2> avisos
    assert_eq "remove zsh" "$(cat chamadas)"
    assert_contains "$(cat avisos)" "byobu"
    assert_contains "$(cat avisos)" "tmux"
}

test_remove_never_takes_protected_dependents() {
    _pm_falso libx git
    manifest_add dep git
    PKG_PROTEGIDOS='git'
    pm_simulate_remove() { echo libx; echo git; }
    pkg_remove_safe libx 2>/dev/null
    assert_eq "" "$(cat chamadas)"
}

test_orphans_only_from_manifest() {
    _pm_falso tmux liba libb git
    manifest_add pkg tmux
    manifest_add dep liba
    manifest_add dep git
    PKG_PROTEGIDOS='git'
    pm_orphans() { local p; for p in liba libb git; do pm_installed $p && echo $p; done; }
    pkg_remove_safe tmux
    assert_eq "remove tmux
remove liba" "$(cat chamadas)"
}

_apt_falso() {
    mkdir -p bin
    cat > bin/apt-get <<'F'
#!/bin/sh
echo "$DEBIAN_FRONTEND|$*|$(cat)" >> "$REGISTRO"
case "$*" in *autoremove*) echo "Remv liba [1.0]" ;; *' remove '*|'remove '*) echo "Remv tmux [3.5]" ;; esac
F
    chmod +x bin/apt-get
    export REGISTRO=$PWD/registro PATH=$PWD/bin:$PATH
    detect_family() { echo apt; }
    detect_privilege() { echo root; }
}

test_apt_noninteractive() {
    _apt_falso
    pm_install tmux <<<do-stdin
    local linha
    linha=$(grep '|.*install' registro)
    assert_contains "$linha" "noninteractive|"
    assert_contains "$linha" " -y "
    assert_contains "$linha" "--no-install-recommends"
    assert_not_contains "$linha" "do-stdin"
    pm_install zsh
    assert_eq 1 "$(grep -c ' update|' registro)"
}

test_never_real_autoremove() {
    _apt_falso
    assert_eq tmux "$(pm_simulate_remove tmux)"
    assert_eq liba "$(pm_orphans)"
    pm_remove tmux
    assert_eq 1 "$(grep -c autoremove registro)"
    assert_eq 1 "$(grep autoremove registro | grep -c -- '-s ')"
    assert_eq 0 "$(grep -c purge registro)"
    assert_contains "$(tail -n 1 registro)" "-y"
}

test_group_failure_installs_the_others() {
    _pm_falso git
    pm_install() {
        case " $* " in *' tmux '*) return 1 ;; esac
        printf '%s\n' "$@" >> instalados
    }
    assert_status 1 pkg_install tmux zsh htop
    assert_eq "zsh
htop" "$(manifest_list pkg)"
}

test_pkg_ready() {
    _pm_falso gcc make
    assert_status 1 pkg_ready compiler
    echo libc6-dev >> instalados
    assert_status 0 pkg_ready compiler
    assert_status 1 pkg_ready compiler tmux
    assert_status 1 pkg_ready inexistente
}

# Instalação morta antes de anotar as dependências; semanas depois o usuário instala outras coisas.
test_stale_snapshot_never_claims_user_packages() {
    _pm_falso git
    mkdir -p "$HOME/.devbox"
    echo git > "$HOME/.devbox/pacotes-antes"
    manifest_add pkg tmux
    printf '%s\n' tmux libevent byobu >> instalados
    echo byobu > manuais
    pkg_concilia || _falha "status $?"
    assert_eq libevent "$(manifest_list dep)"
    assert_no_file "$HOME/.devbox/pacotes-antes"
}

test_empty_package_list_is_refused() {
    _pm_falso git
    pm_list() { :; }
    assert_status 1 pkg_install tmux
    assert_eq "" "$(cat chamadas)"
    assert_eq "" "$(cat "$HOME/.devbox/manifest" 2> /dev/null)"
}

test_dep_later_chosen_by_user_protects_its_needs() {
    _pm_falso tmux byobu
    manifest_add pkg tmux
    manifest_add dep byobu
    echo byobu > manuais
    pm_simulate_remove() { printf '%s\n' tmux byobu; }
    pkg_remove_safe tmux 2> /dev/null
    assert_eq "" "$(cat chamadas)"
}

test_empty_simulation_is_not_safe() {
    _pm_falso tmux
    manifest_add pkg tmux
    pm_simulate_remove() { :; }
    pkg_remove_safe tmux > /dev/null 2>&1
    assert_eq "" "$(cat chamadas)"
}

# meuapp depende de "fzf | ripgrep": cada remoção sozinha é segura, as duas juntas não.
test_removal_is_simulated_as_a_group() {
    _pm_falso fzf ripgrep htop meuapp
    manifest_add pkg fzf
    manifest_add pkg ripgrep
    manifest_add pkg htop
    pm_simulate_remove() {
        printf '%s\n' "$@"
        [[ " $* " != *" fzf "* || " $* " != *" ripgrep "* ]] || echo meuapp
    }
    pkg_remove_safe fzf ripgrep htop > saida 2>&1
    assert_contains "$(cat instalados)" ripgrep
    assert_not_contains "$(cat instalados)" fzf
    assert_not_contains "$(cat instalados)" htop
    assert_contains "$(cat saida)" meuapp
}

test_apt_ignores_user_purge_and_autoremove_settings() {
    detect_family() { echo apt; }
    run_priv() { echo "$*" >> chamadas; case "$*" in *' -s '*) printf 'Purg tmux [3]\nRemv byobu [5]\n' ;; esac; }
    assert_eq "tmux
byobu" "$(pm_simulate_remove tmux)"
    pm_remove tmux
    assert_eq 2 "$(grep -c 'APT::Get::Purge=false.*APT::Get::AutomaticRemove=false' chamadas)"
}

test_apt_install_never_removes() {
    detect_family() { echo apt; }
    run_priv() { echo "$*" >> chamadas; }
    pm_install tmux
    assert_contains "$(grep ' install ' chamadas)" "--no-remove"
}
