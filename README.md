# Comuta

Interruptores rápidos na barra de menus do Mac.

## Compilar
    ./build.sh

## Personalizar
- **Personalizar** no painel: escolher o que aparece e ligar o arranque automático.
- **Editar interruptores personalizados…**: abre o `personalizados.json`. Fecha e reabre o painel para aplicar.

Campos: `nome`, `icone` (nome de um SF Symbol), `ligar`, e opcionalmente `desligar` e `estado`
(comando que termina com sucesso quando está ligado). Sem `desligar` e `estado`, é um botão.

Exemplo (mostrar/esconder as extensões dos ficheiros):

    [
      {
        "nome": "Mostrar extensões",
        "icone": "doc.badge.gearshape",
        "ligar": "defaults write -g AppleShowAllExtensions -bool true; killall Finder",
        "desligar": "defaults write -g AppleShowAllExtensions -bool false; killall Finder",
        "estado": "[ \"$(defaults read -g AppleShowAllExtensions)\" = 1 ]"
      }
    ]

Os comandos correm com as tuas permissões: só acrescenta comandos que percebas.

Para mudar os interruptores incluídos, edita `Sources/Switches.swift` e volta a compilar.
