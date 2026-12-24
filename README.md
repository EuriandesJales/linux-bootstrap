# linux-bootstrap

Scripts em Bash para preparar computadores e levar o terminal de trabalho para containers, VMs e WSL.

> **Leia antes de rodar.** Os scripts instalam pacotes e mudam configurações do sistema.

O projeto está sendo reorganizado. O plano está em
[`docs/superpowers/specs/2026-12-23-linux-bootstrap.md`](docs/superpowers/specs/2026-12-23-linux-bootstrap.md).

## Pastas

| Pasta | Conteúdo |
| --- | --- |
| `legado/` | Scripts antigos de pós-instalação (openSUSE, Arch/CachyOS, Pop!\_OS), até a troca terminar |
| `extras/` | Personalização do desktop: rice do openSUSE e configuração do i3 |
| `tests/` | Testes automáticos: `bash tests/run-unit.sh` |
| `docs/` | Design e planos |

Os scripts de `legado/`, sobretudo os de Arch e Pop!\_OS, têm problemas conhecidos, listados em
"Problemas a não levar adiante" no plano acima.

```bash
bash legado/post-install-opensuse.sh
```
