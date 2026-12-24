. /src/tests/lib/integra.sh
export DEVBOX_MODULES='base shell devtools editor'
NV="$HOME/.local/share/nvim"

# lua ARQUIVO CODIGO: abre o arquivo no Neovim, roda o código e imprime o resultado.
lua() {
    timeout 90 nvim --headless "$1" -c "lua io.write('\n@@' .. tostring((function() $2 end)()) .. '\n')" -c 'qa!' </dev/null >/tmp/nvim.saida 2>&1
    sed -n 's/^@@//p' /tmp/nvim.saida
}

test_install_ok() {
    mkdir -p "$HOME/.config/nvim"
    touch "$HOME/.config/nvim/ORIGINAL"
    sh /src/devbox.sh --yes || _falha "status $?"
    # Nenhum parser pode falhar por causa de processos concorrentes.
    assert_eq "" "$(grep -hE '^.nvim-treesitter.* error' "$HOME"/.local/state/devbox/*.log)"
}

versoes() { sed -n 's/^ *"\([^"]*\)": {.*"commit": "\([^"]*\)".*/\1 \2/p' "$1" | sort; }

# em_disco LOCKFILE: todos os plugins instalados estão no commit do lockfile.
em_disco() {
    versoes "$1" >/tmp/esperado
    [ "$(wc -l </tmp/esperado)" -gt 20 ] || _falha "lockfile não lido"
    while read -r nome _; do
        echo "$nome $(git -C "$NV/lazy/$nome" rev-parse HEAD)"
    done </tmp/esperado >/tmp/instalado
    diff /tmp/esperado /tmp/instalado || _falha "plugins fora da versão fixada"
}

test_plugins_match_lockfile() {
    em_disco /src/devbox/dotfiles/nvim/lazy-lock.json
    # O Lazy regrava o lockfile; se mudasse versões sozinho, pareceria escolha do usuário.
    assert_eq "$(versoes /src/devbox/dotfiles/nvim/lazy-lock.json)" "$(versoes "$HOME/.config/nvim/lazy-lock.json")"
}

test_parsers_installed() {
    . "$HOME/.devbox/env.sh"
    for p in bash python yaml json terraform hcl powershell lua markdown; do
        assert_eq true "$(lua '' "return vim.treesitter.language.add('$p')")"
    done
    assert_eq "" "$(ls "$HOME/.cache/tree-sitter/lock" 2>/dev/null)"
}

# diagnostico ARQUIVO SERVIDOR
diagnostico() {
    saida=$(lua "$1" "
        local function achou()
            for _, d in ipairs(vim.diagnostic.get(0)) do
                local ns = vim.diagnostic.get_namespace(d.namespace).name
                if ns:find('$2', 1, true) then return true end
            end
            return false
        end
        return vim.wait(30000, achou, 200)")
    [ "$saida" = true ] || _falha "sem diagnóstico de $2 em $1" "$(tail -n 15 /tmp/nvim.saida)"
}

test_lsp_diagnostics() {
    . "$HOME/.devbox/env.sh"
    mkdir -p /tmp/lsp
    cp /src/tests/fixtures/bad.sh /tmp/lsp/
    echo 'x: int = "a"' >/tmp/lsp/a.py
    printf 'a: [\nb: 1\n' >/tmp/lsp/a.yaml
    echo '{"a":}' >/tmp/lsp/a.json
    echo 'FROM' >/tmp/lsp/Dockerfile
    printf 'resource "x" {\n' >/tmp/lsp/main.tf
    cd /tmp/lsp || exit 1
    diagnostico bad.sh bashls
    diagnostico a.py pyright
    diagnostico a.yaml yamlls
    diagnostico a.json jsonls
    diagnostico Dockerfile dockerls
    diagnostico main.tf terraformls
}

test_copilot_is_inert() {
    . "$HOME/.devbox/env.sh"
    saida=$(lua /src/tests/fixtures/bad.sh "
        vim.api.nvim_exec_autocmds('InsertEnter', {})
        vim.wait(8000, function() return false end)
        return tostring(package.loaded['copilot'] ~= nil) .. ' ' .. vim.fn.exists(':Copilot')")
    assert_eq "false 2" "$saida"
    assert_not_contains "$(cat /tmp/nvim.saida)" "Copilot"
}

test_startup_is_clean() {
    . "$HOME/.devbox/env.sh"
    lua /src/tests/fixtures/bad.sh 'vim.wait(3000, function() return false end) return 1' >/dev/null
    assert_not_contains "$(cat /tmp/nvim.saida)" "Error"
    assert_not_contains "$(cat /tmp/nvim.saida)" "Failed"
}

test_existing_nvim_config_backed_up() {
    assert_eq 1 "$(ls -d "$HOME"/.config/nvim.devbox-bak.*/ORIGINAL | wc -l)"
    assert_no_file "$HOME/.config/nvim/ORIGINAL"
}

test_second_run_does_nothing() {
    rm -rf "$HOME/.local/state/devbox"
    sh /src/devbox.sh --yes || _falha "status $?"
    assert_not_contains "$(cat "$HOME"/.local/state/devbox/*.log)" '$ '
    assert_eq 1 "$(ls -d "$HOME"/.config/nvim.devbox-* | wc -l)"
}

# Versão nova do devbox: muda o commit de um plugin e traz outro que ainda não está na máquina.
test_upgrade_applies_new_pins() {
    cp -r /src /tmp/src2
    trava=/tmp/src2/devbox/dotfiles/nvim/lazy-lock.json
    novo=$(git -C "$NV/lazy/flash.nvim" rev-parse HEAD~1) || _falha "sem histórico do flash.nvim"
    sed -i "/\"flash.nvim\"/s/\"commit\": \"[0-9a-f]*\"/\"commit\": \"$novo\"/" $trava
    rm -rf "$NV/lazy/persistence.nvim"
    sh /tmp/src2/devbox.sh --yes || _falha "status $?"
    em_disco $trava
    assert_eq "$(versoes $trava)" "$(versoes "$HOME/.config/nvim/lazy-lock.json")"
    sh /src/devbox.sh --yes || _falha "status $? na volta"
    em_disco /src/devbox/dotfiles/nvim/lazy-lock.json
}

test_recovers_from_interrupted_parsers() {
    rm -rf "$NV/site/parser" "$NV/site/parser-info" "$NV/site/queries"
    mkdir -p "$HOME/.cache/tree-sitter/lock"
    touch "$HOME/.cache/tree-sitter/lock/bash-0.lock"
    timeout 240 sh /src/devbox.sh --yes || _falha "status $?"
    assert_file "$NV/site/parser/bash.so"
}

test_no_caches_left_behind() {
    assert_no_file "$HOME/.npm"
    assert_no_file "$HOME/.devbox/cache"
}

executa test_install_ok test_plugins_match_lockfile test_parsers_installed test_lsp_diagnostics \
    test_copilot_is_inert test_startup_is_clean test_existing_nvim_config_backed_up \
    test_second_run_does_nothing test_upgrade_applies_new_pins test_recovers_from_interrupted_parsers test_no_caches_left_behind
