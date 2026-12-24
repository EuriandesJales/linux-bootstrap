# Funções de verificação dos testes. sh POSIX: também roda no ash do Alpine.
# Em falha, mostram o esperado e o obtido e saem com 1.

_falha() {
    printf '    %s\n' "$@" >&2
    exit 1
}

assert_eq() {
    [ "$1" = "$2" ] || _falha "esperado: [$1]" "obtido:   [$2]"
}

assert_contains() {
    case "$1" in
        *"$2"*) ;;
        *) _falha "deveria conter: [$2]" "obtido: [$1]" ;;
    esac
}

assert_not_contains() {
    case "$1" in
        *"$2"*) _falha "não deveria conter: [$2]" "obtido: [$1]" ;;
        *) ;;
    esac
}

# assert_status N CMD...
assert_status() {
    _esperado=$1
    shift
    _obtido=0
    ("$@") || _obtido=$?
    [ "$_obtido" -eq "$_esperado" ] || _falha "status esperado: $_esperado" "obtido: $_obtido" "comando: $*"
}

assert_file() {
    [ -e "$1" ] || _falha "deveria existir: $1"
}

assert_no_file() {
    if [ -e "$1" ] || [ -L "$1" ]; then _falha "não deveria existir: $1"; fi
}

# desfazer_do_readme RÓTULO: os comandos dessa linha da tabela "Desfazer" do README, como a pessoa os digita.
desfazer_do_readme() {
    # shellcheck disable=SC2016  # os acentos graves são do Markdown
    grep -F "| $1 |" "$RAIZ/README.md" | grep -o '`[^`]*`' | tr -d '`'
}
