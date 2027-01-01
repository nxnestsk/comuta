# Comuta

![Swift 6](https://img.shields.io/badge/swift-6-orange)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Sem dependências](https://img.shields.io/badge/depend%C3%AAncias-nenhuma-green)

Interruptores rápidos e um alternador de janelas na barra de menus do Mac, para mudar com um clique o que normalmente obriga a ir às Definições ou ao Terminal. É uma alternativa pessoal, gratuita e personalizável a aplicações deste género.

<img src="assets/painel.png" alt="Painel da Comuta com os interruptores em cartões e as ações em grelha" width="340">

## O painel

Quatro separadores:

| **Janelas** | **Copiados** | **Sistema** |
|:---:|:---:|:---:|
| <img src="assets/janelas.png" alt="Separador Janelas: substituir o ⌘Tab, lista ou grelha" width="250"> | <img src="assets/copiados.png" alt="Separador Copiados: textos fixados e recentes" width="250"> | <img src="assets/sistema.png" alt="Separador Sistema: processador, memória, disco, bateria e rede" width="250"> |

## Alternador de janelas

**Lista**, uma linha por janela:

<img src="assets/alternador-lista.png" alt="Alternador em lista, com uma linha por janela" width="520">

**Grelha**, um ícone por app:

<img src="assets/alternador-grelha.png" alt="Alternador em grelha, com um ícone por app" width="648">

## Controlos

| Nome | Tipo | O que faz | Como |
|---|---|---|---|
| Esconder ícones da secretária | Interruptor | Limpa a secretária | `defaults` + reinício do Finder |
| Modo escuro | Interruptor | Alterna o aspeto do sistema | AppleScript (System Events) |
| Manter acordado | Interruptor | Impede que o ecrã adormeça, até desligares ou durante 30 min, 1 h ou 2 h | IOKit (power assertion) |
| Silenciar microfone | Interruptor | Põe o volume de entrada a zero e repõe-no depois | AppleScript |
| Esconder a Dock | Interruptor | Liga a ocultação automática | AppleScript (System Events) |
| Mostrar ficheiros ocultos | Interruptor | Mostra os ficheiros ocultos no Finder | `defaults` + reinício do Finder |
| Capturar uma área ou janela | Botão | Copia a captura para a área de transferência | `screencapture` |
| Copiar texto de uma imagem | Botão | Selecionas uma área do ecrã e o texto fica copiado | Vision, no próprio Mac |
| Tirar uma cor do ecrã | Botão | Copia o código da cor (`#RRGGBB`) | `NSColorSampler` |
| Esconder todas as apps | Botão | Limpa o ecrã de janelas | AppKit |
| Retirar a formatação copiada | Botão | Deixa só o texto simples | AppKit |
| Ejetar discos externos | Botão | Ejeta discos externos e imagens de disco | AppKit |
| Proteção de ecrã | Botão | Inicia a proteção de ecrã | `ScreenSaverEngine` |
| Desligar o ecrã | Botão | Apaga o ecrã | `pmset displaysleepnow` |
| Limpar o ecrã | Botão | Ecrã preto para limpar; sai com um clique ou Esc | Janela AppKit |
| Esvaziar o lixo | Botão | Apaga definitivamente, depois de confirmar | AppleScript (Finder) |

### Teclas do alternador

No separador **Janelas**, **Substituir o ⌘Tab** troca o alternador do macOS por um próprio: a lista mostra cada janela e a grelha um ícone por app. Vem desligado e precisa da permissão de **Acessibilidade**.

| Tecla (com o alternador aberto) | O que faz |
|---|---|
| ⌘Tab / ⇧⌘Tab | Avança ou recua, pela ordem de uso. Largar o ⌘ troca |
| ⌘\` ou ⌘< | Só as janelas da app à frente |
| F ou / | Procura nas janelas e abre qualquer app instalada |
| Outra letra | Salta para a app começada por essa letra |
| W · M · H | Fechar, minimizar, esconder |
| Q · ⌥Q | Sair · forçar a saída |
| ⌃⌘ setas | Metade esquerda ou direita, ecrã inteiro, centrar |
| Esc | Cancelar |

Também mostra as apps fechadas há pouco. Não tem miniaturas, separadores de browser nem gestos do trackpad, e janelas noutros espaços podem aparecer só como a app.

### Área de transferência

O separador **Copiados** guarda os últimos 50 textos que copiaste, com pesquisa. Clica num para o copiar de novo.

- O histórico fica **só em memória** e apaga-se ao sair da app.
- Os textos **fixados** com o alfinete são gravados em `~/Library/Application Support/Comuta/fixados.json`, sem cifra. Não fixes palavras-passe.
- Ignora o que os gestores de palavras-passe marcam como confidencial. O que não vier marcado é guardado, por isso podes desligar em **Guardar o que copio** ou carregar em **Limpar**.

### Monitor do sistema

O separador **Sistema** mostra processador, memória, disco, rede e bateria, e pode pôr o processador ou a memória na barra de menus.

## Atalhos e avisos

| Atalho | O que faz |
|---|---|
| ⌃⌥P | Abre o painel |
| ⌃⌥M | Silencia ou liga o microfone |
| ⌃⌥V | Abre o que copiaste |

Com o microfone silenciado, aparece um microfone riscado junto ao ícone na barra de menus.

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

A app aparece na barra de menus, com um pequeno interruptor, e na Dock, com um ícone branco. Clicar no ícone da Dock abre o painel.

Para atualizar: **Sair** na app, `git pull`, `./build.sh` e copiar de novo para Aplicações.

## Utilização e personalização

Para escolher quanto tempo o Mac fica acordado, clica com o botão direito em **Acordado**.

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

Na primeira utilização do modo escuro, da Dock ou do lixo, o macOS pede autorização para a Comuta controlar o System Events ou o Finder. Se recusares, podes mudar em **Definições do Sistema → Privacidade e Segurança → Automação**. Com a assinatura anónima, o pedido repete-se depois de cada compilação. Para manter as permissões, cria no Acesso a Porta-chaves um certificado de assinatura de código chamado `Assinatura local (Comuta e Ilha)`; o `build.sh` usa-o se existir.

As capturas pedem a autorização **Gravação de Ecrã** na primeira utilização.

O alternador precisa de **Acessibilidade** para ouvir o ⌘Tab e mexer nas janelas. Não grava nem envia o que escreves.

A app não faz pedidos de rede nem recolhe dados. Os comandos personalizados fazem o que tu lhes pedires.

## Estrutura

```
Sources/App.swift        barra de menus e preferências
Sources/Views.swift      painel
Sources/Switches.swift   interruptores incluídos e personalizados
Sources/Clipboard.swift  histórico da área de transferência
Sources/Monitor.swift    leituras do sistema
Sources/Tools.swift      microfone, texto de imagens, formatação e discos
Sources/Shortcuts.swift  atalhos de teclado
Sources/Switcher*.swift  alternador de janelas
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

- Testada em macOS 26 com Apple Silicon. Os interruptores e as ações ainda não foram verificados um a um.
- Não inclui AirPods, Não Incomodar, Night Shift nem bloqueio de teclado, e os atalhos não são configuráveis.
- `./Comuta.app/Contents/MacOS/Comuta --test` verifica o histórico, as leituras, o temporizador e a lógica do alternador.

## Desinstalar

Desliga **Abrir ao iniciar sessão**, sai da app e apaga `/Applications/Comuta.app` e a pasta `~/Library/Application Support/Comuta`.
