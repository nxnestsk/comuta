# Comuta

![Swift 6](https://img.shields.io/badge/swift-6-orange)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Sem dependências](https://img.shields.io/badge/depend%C3%AAncias-nenhuma-green)

Interruptores rápidos na barra de menus do Mac, para mudar com um clique o que normalmente obriga a ir às Definições ou ao Terminal. É uma alternativa pessoal, gratuita e personalizável a aplicações deste género.

<img src="assets/painel.png" alt="Painel da Comuta com a lista de interruptores" width="340">

## Funcionalidades

| Nome | Tipo | O que faz | Como |
|---|---|---|---|
| Esconder ícones da secretária | Interruptor | Limpa a secretária | `defaults` + reinício do Finder |
| Modo escuro | Interruptor | Alterna o aspeto do sistema | AppleScript (System Events) |
| Manter acordado | Interruptor | Impede que o ecrã adormeça enquanto a app está aberta | IOKit (power assertion) |
| Silenciar microfone | Interruptor | Põe o volume de entrada a zero e repõe-no depois | AppleScript |
| Esconder a Dock | Interruptor | Liga a ocultação automática | AppleScript (System Events) |
| Mostrar ficheiros ocultos | Interruptor | Mostra os ficheiros ocultos no Finder | `defaults` + reinício do Finder |
| Proteção de ecrã | Botão | Inicia a proteção de ecrã | `ScreenSaverEngine` |
| Desligar o ecrã | Botão | Apaga o ecrã | `pmset displaysleepnow` |
| Limpar o ecrã | Botão | Ecrã preto para limpar; sai com um clique ou Esc | Janela AppKit |
| Esvaziar o lixo | Botão | Apaga definitivamente, depois de confirmar | AppleScript (Finder) |

## Instalação

Requer macOS 14 ou superior e as ferramentas de linha de comandos da Apple. **Não é preciso o Xcode.**

```bash
xcode-select --install   # só se ainda não as tiveres
git clone https://github.com/nxnestsk/comuta.git
cd comuta
./build.sh
cp -R Comuta.app /Applications/
open /Applications/Comuta.app
```

A app aparece na barra de menus, com um pequeno interruptor com um raio, e na Dock, com um ícone amarelo. Clicar no ícone da Dock abre o painel.

Para atualizar: **Sair** na app, `git pull`, `./build.sh` e copiar de novo para Aplicações.

## Utilização e personalização

No painel, **Personalizar** permite:

- escolher que linhas aparecem;
- ligar **Abrir ao iniciar sessão**;
- abrir o ficheiro dos interruptores personalizados.

### Interruptores personalizados

Ficam em `~/Library/Application Support/Comuta/personalizados.json`. Fecha e reabre o painel para aplicar alterações.

| Campo | Obrigatório | Descrição |
|---|---|---|
| `nome` | sim | Texto mostrado no painel |
| `icone` | não | Nome de um SF Symbol |
| `ligar` | sim | Comando a executar ao ligar (ou ao carregar no botão) |
| `desligar` | não | Comando a executar ao desligar |
| `estado` | não | Comando que termina com sucesso quando está ligado |

Com `desligar` e `estado` é um interruptor; caso contrário é um botão.

```json
[
  {
    "nome": "Mostrar extensões",
    "icone": "doc.badge.gearshape",
    "ligar": "defaults write -g AppleShowAllExtensions -bool true; killall Finder",
    "desligar": "defaults write -g AppleShowAllExtensions -bool false; killall Finder",
    "estado": "[ \"$(defaults read -g AppleShowAllExtensions)\" = 1 ]"
  }
]
```

> Os comandos correm em `zsh` com as tuas permissões. Só acrescenta comandos que percebas.

## Permissões

Na primeira utilização do modo escuro, da Dock ou do lixo, o macOS pede autorização para a Comuta controlar o System Events ou o Finder. Se recusares, podes mudar em **Definições do Sistema → Privacidade e Segurança → Automação**. Como a app tem uma assinatura local, o pedido pode repetir-se depois de recompilar.

A app não faz pedidos de rede nem recolhe dados. Os comandos personalizados fazem o que tu lhes pedires.

## Estrutura

```
Sources/App.swift        painel, barra de menus e preferências
Sources/Switches.swift   interruptores incluídos e personalizados
build.sh                 compila e cria Comuta.app
Package.swift            para abrir o projeto no Xcode
assets/                  capturas de ecrã
AppIcon.icns             ícone da app
```

Para acrescentar um interruptor no código, junta um `Item` à lista em `builtInItems()`.

## O que foi usado

**Para construir**

- **Swift** com **SwiftUI** (painel) e **AppKit** (barra de menus e janelas)
- **IOKit** (manter acordado) e **ServiceManagement** (arranque automático)
- **AppleScript** e ferramentas do macOS (`defaults`, `pmset`, `open`)
- `swiftc` e `codesign`, através do `build.sh`
- **SF Symbols** para os ícones

**Para publicar**

- **Git**, com o ramo `main`
- **GitHub CLI** (`gh`), instalado com **Homebrew**
- Email anónimo `noreply` do GitHub nos commits

Os passos para publicar um projeto da mesma forma:

```bash
brew install gh
gh auth login
git init -b main
git add -A
git commit -m "Primeira versão"
gh repo create NOME --public --source=. --push
```

## Limites

- Testada apenas a compilação, o arranque e o desenho do painel, em macOS 26 com Apple Silicon. Os interruptores ainda não foram verificados um a um.
- Não inclui AirPods, Não Incomodar, Night Shift, bloqueio de teclado nem atalhos de teclado.
- Não há testes automáticos.

## Desinstalar

Desliga **Abrir ao iniciar sessão**, sai da app e apaga `/Applications/Comuta.app` e a pasta `~/Library/Application Support/Comuta`.
