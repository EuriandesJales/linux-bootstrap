# Extras pedidos por flag: nmap, byobu, PowerShell e Antigravity CLI.
# shellcheck shell=bash

_nmap_ok() { pkg_ready nmap; }
_nmap() { pkg_install nmap; }

# _opcional_ok NOME: já instalado, ou já avisamos que não entrou.
_opcional_ok() { [[ " $MISSING_OPTIONAL " == *" $1 "* ]]; }

_arp_scan_ok() { pkg_ready arp-scan || _opcional_ok arp-scan; }
_arp_scan() { pkg_install_optional arp-scan; }
_byobu_ok() { pkg_ready byobu || _opcional_ok byobu; }
_byobu() { pkg_install_optional byobu; }

_pwsh_ok() { ja_existe pwsh opt/pwsh || { archive_current pwsh "$PWSH_VERSION" && [ -x "$(devbox_home)/bin/pwsh" ]; }; }
_pwsh() {
    local casa plataforma=linux-x64 sha=$PWSH_SHA256_GLIBC
    casa=$(devbox_home)
    if [ "$(detect_libc)" = musl ]; then
        plataforma=linux-musl-x64 sha=$PWSH_SHA256_MUSL
        pkg_install libgcc libstdc++ || return 1
    fi
    install_archive pwsh "$PWSH_VERSION" \
        "https://github.com/PowerShell/PowerShell/releases/download/v$PWSH_VERSION/powershell-$PWSH_VERSION-$plataforma.tar.gz" \
        "$sha" 0 &&
        chmod +x "$casa/opt/pwsh/pwsh" &&
        mkdir -p "$casa/bin" || return 1
    rm -f "$casa/bin/pwsh"
    # Sem a biblioteca ICU, o .NET só roda no modo de globalização invariante.
    cat >"$casa/bin/pwsh" <<EOF &&
#!/bin/sh
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 POWERSHELL_TELEMETRY_OPTOUT=1
export PSModulePath="$casa/pwsh-modules\${PSModulePath:+:\$PSModulePath}"
exec "$casa/opt/pwsh/pwsh" "\$@"
EOF
        chmod +x "$casa/bin/pwsh"
}

_pssa_ok() { archive_current pssa "$PSSA_VERSION" && [ -e "$(_pssa_link)/PSScriptAnalyzer.psd1" ]; }
_pssa_link() { echo "$(devbox_home)/pwsh-modules/PSScriptAnalyzer/$PSSA_VERSION"; }
_pssa() {
    install_archive pssa "$PSSA_VERSION" \
        "https://github.com/PowerShell/PSScriptAnalyzer/releases/download/$PSSA_VERSION/PSScriptAnalyzer.$PSSA_VERSION.nupkg" \
        "$PSSA_SHA256" 0 || return 1
    manifest_add dir "$(devbox_home)/pwsh-modules"
    rm -rf "$(devbox_home)/pwsh-modules"
    mkdir -p "$(dirname "$(_pssa_link)")" && ln -s "$(devbox_home)/opt/pssa" "$(_pssa_link)"
}

# O instalador oficial não publica checksum: é o único download do devbox sem essa conferência.
baixa_instalador_agy() { roda curl -fsSL --retry 3 -o "$1" https://antigravity.google/cli/install.sh; }

_agy_ok() { tem agy || _opcional_ok agy; }
_agy() {
    local pasta destino="$HOME/.local/bin/agy" status=0
    pasta="$(devbox_home)/agy-novo"
    if [ "$(detect_libc)" = musl ]; then
        warn "agy exige glibc: não funciona no Alpine"
        status=1
    else
        warn "agy: o instalador oficial é executado sem checksum, porque o Google não publica um"
        rm -rf "$pasta"
        mkdir -p "$pasta"
        # Um agy que já estivesse aqui não é nosso para remover depois.
        [ -e "$destino" ] || manifest_add file "$destino"
        baixa_instalador_agy "$pasta/install.sh" && roda bash "$pasta/install.sh" && [ -e "$destino" ] || status=1
        rm -rf "$pasta"
        [ -e "$destino" ] || manifest_remove file "$destino"
    fi
    if [ $status -ne 0 ]; then
        warn "opcional não instalado: agy"
        MISSING_OPTIONAL="${MISSING_OPTIONAL:+$MISSING_OPTIONAL }agy"
    fi
    return 0
}

module_optional_install() {
    if [ "$OPT_WITH_NMAP" -eq 1 ]; then
        passo nmap "nmap" _nmap_ok _nmap
        passo arp-scan "arp-scan" _arp_scan_ok _arp_scan
    fi
    if [ "$OPT_WITH_BYOBU" -eq 1 ]; then passo byobu "byobu" _byobu_ok _byobu; fi
    if [ "$OPT_WITH_PWSH" -eq 1 ]; then
        passo pwsh "PowerShell $PWSH_VERSION" _pwsh_ok _pwsh
        passo psscriptanalyzer "PSScriptAnalyzer $PSSA_VERSION" _pssa_ok _pssa
    fi
    if [ "$OPT_WITH_AI" -eq 1 ]; then passo agy "Antigravity CLI (agy)" _agy_ok _agy; fi
}
