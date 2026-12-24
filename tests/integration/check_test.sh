. /src/tests/lib/integra.sh
export DEVBOX_MODULES='base devtools optional'
F=/tmp/projeto

test_install_ok() {
    cp -r /src/tests/fixtures $F
    sh /src/devbox.sh --yes --with-pwsh || _falha "status $?"
}

# verifica STATUS ARQUIVO [TEXTO]
verifica() {
    status=0
    saida=$("$HOME/.devbox/bin/devbox" check "$2" 2>&1) || status=$?
    [ "$status" -eq "$1" ] || _falha "check $2: esperado $1, obtido $status" "$saida"
    [ -z "${3:-}" ] || assert_contains "$saida" "$3"
}

test_check_shell() { verifica 1 $F/bad.sh SC2086; verifica 0 $F/good.sh; }
test_check_python() { verifica 1 $F/bad.py F821; }
test_check_ansible() {
    verifica 0 $F/play.yml
    sed 's/- name: Responder/- ping_errado:/' $F/play.yml >$F/ruim.yml
    verifica 1 $F/ruim.yml
}
test_check_powershell() { verifica 1 $F/bad.ps1 PSAvoidUsingCmdletAliases; }
test_check_terraform() {
    verifica 0 $F/main.tf
    mkdir $F/ruim && echo 'output "x" { value = var.nada }' >$F/ruim/a.tf
    verifica 1 $F/ruim/a.tf
}

# Módulo local fora da pasta do arquivo, um arranjo comum.
test_check_terraform_with_local_module() {
    mkdir -p $F/infra/modules/nome $F/infra/envs/dev
    cp $F/main.tf $F/infra/modules/nome/
    printf 'module "nome" {\n  source = "../../modules/nome"\n}\n' >$F/infra/envs/dev/main.tf
    verifica 0 $F/infra/envs/dev/main.tf
    echo '# do usuário' >$F/infra/envs/dev/.terraform.lock.hcl
    verifica 0 $F/infra/envs/dev/main.tf
    assert_eq '# do usuário' "$(cat $F/infra/envs/dev/.terraform.lock.hcl)"
    assert_eq ".terraform.lock.hcl main.tf" "$(ls -A $F/infra/envs/dev | tr '\n' ' ' | sed 's/ $//')"
}

test_check_leaves_no_files() {
    rm -rf $F/ruim $F/ruim.yml $F/infra
    assert_eq "$(ls -A /src/tests/fixtures)" "$(ls -A $F)"
    assert_eq "" "$(ls -d /tmp/devbox* 2>/dev/null)"
}

executa test_install_ok test_check_shell test_check_python test_check_ansible test_check_powershell \
    test_check_terraform test_check_terraform_with_local_module test_check_leaves_no_files
