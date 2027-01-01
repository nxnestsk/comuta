import AppKit
import IOKit.pwr_mgt

// MARK: - Comandos

struct ShellResult { let status: Int32; let output: String; let error: String }

@discardableResult
func run(_ path: String, _ args: [String]) -> ShellResult {
    let p = Process(), out = Pipe(), err = Pipe()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = out
    p.standardError = err
    do { try p.run() } catch { return ShellResult(status: -1, output: "", error: error.localizedDescription) }
    let o = out.fileHandleForReading.readDataToEndOfFile()
    let e = err.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    func text(_ d: Data) -> String { String(decoding: d, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }
    return ShellResult(status: p.terminationStatus, output: text(o), error: text(e))
}

func appleScript(_ s: String) -> ShellResult { run("/usr/bin/osascript", ["-e", s]) }
func shell(_ s: String) -> ShellResult { run("/bin/zsh", ["-c", s]) }

func readBool(_ key: String, _ domain: String, default def: Bool) -> Bool {
    CFPreferencesAppSynchronize(domain as CFString)
    guard let v = CFPreferencesCopyAppValue(key as CFString, domain as CFString) else { return def }
    if let n = v as? NSNumber { return n.boolValue }
    if let s = v as? String { return ["1", "true", "yes"].contains(s.lowercased()) }
    return def
}

func writeFinder(_ key: String, _ value: Bool) -> ShellResult {
    let r = run("/usr/bin/defaults", ["write", "com.apple.finder", key, "-bool", value ? "true" : "false"])
    if r.status == 0 { run("/usr/bin/killall", ["Finder"]) }
    return r
}

// MARK: - Modelo de um interruptor

struct Item: Identifiable {
    let id: String
    let title: String
    let icon: String
    /// nil = botão de ação; caso contrário é um interruptor que lê o estado atual.
    var state: (() -> Bool)? = nil
    /// Executa; devolve uma mensagem de erro ou nil.
    let apply: (Bool) -> String?
}

func failure(_ r: ShellResult) -> String? {
    r.status == 0 ? nil : (r.error.isEmpty ? "O comando falhou (\(r.status))." : r.error)
}

// MARK: - Manter acordado

final class KeepAwake {
    static let shared = KeepAwake()
    private var assertion: IOPMAssertionID = 0
    private(set) var active = false
    /// Hora a que se desliga sozinho; nil = até desligares.
    private(set) var until: Date?
    private var timeout: DispatchWorkItem?

    func set(_ on: Bool, minutes: Int = 0) -> String? {
        timeout?.cancel()
        timeout = nil
        until = nil
        if !on {
            if active { IOPMAssertionRelease(assertion); active = false }
            return nil
        }
        if !active {
            let r = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn), "Comuta: manter acordado" as CFString, &assertion)
            active = r == kIOReturnSuccess
            if !active { return "Não foi possível impedir a suspensão." }
        }
        if minutes > 0 {
            let work = DispatchWorkItem { [weak self] in
                _ = self?.set(false)
                NotificationCenter.default.post(name: .awakeEnded, object: nil)
            }
            timeout = work
            until = Date().addingTimeInterval(Double(minutes * 60))
            // Hora de relógio: o tempo passado com o Mac a dormir também conta.
            DispatchQueue.main.asyncAfter(wallDeadline: .now() + Double(minutes * 60), execute: work)
        }
        return nil
    }
}

extension Notification.Name {
    static let awakeEnded = Notification.Name("comuta.awakeEnded")
    static let closePanel = Notification.Name("comuta.closePanel")
}

// MARK: - Capturas de ecrã

/// Captura para a área de transferência com a ferramenta do próprio macOS. Esc cancela.
func capture(_ args: [String]) -> String? {
    DispatchQueue.main.sync { NotificationCenter.default.post(name: .closePanel, object: nil) }
    Thread.sleep(forTimeInterval: 0.35)   // deixa o painel desaparecer antes da captura
    let r = run("/usr/sbin/screencapture", args)
    return r.status == 0 || r.error.isEmpty ? nil : "Autoriza a Comuta em Privacidade e Segurança → Gravação de Ecrã."
}

// MARK: - Limpar ecrã

final class CleanScreen {
    static let shared = CleanScreen()
    private var windows: [NSWindow] = []
    private var monitor: Any?

    final class BlackWindow: NSWindow { override var canBecomeKey: Bool { true } }

    func start() {
        guard windows.isEmpty else { return }
        for screen in NSScreen.screens {
            let w = BlackWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.level = .screenSaver
            w.backgroundColor = .black
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let label = NSTextField(labelWithString: "Clica ou carrega em Esc para sair")
            label.textColor = NSColor(white: 0.35, alpha: 1)
            label.sizeToFit()
            label.setFrameOrigin(NSPoint(x: (screen.frame.width - label.frame.width) / 2, y: 60))
            w.contentView?.addSubview(label)
            w.setFrame(screen.frame, display: true)
            w.makeKeyAndOrderFront(nil)
            windows.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] e in
            if e.type != .keyDown || e.keyCode == 53 { self?.stop() }
            return nil
        }
    }

    func stop() {
        if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }
        windows.forEach { $0.close() }
        windows = []
    }
}

// MARK: - Interruptores incluídos

func builtInItems() -> [Item] {
    [
        Item(id: "desktop", title: "Esconder ícones da secretária", icon: "menubar.dock.rectangle",
             state: { !readBool("CreateDesktop", "com.apple.finder", default: true) },
             apply: { failure(writeFinder("CreateDesktop", !$0)) }),
        Item(id: "dark", title: "Modo escuro", icon: "moon.fill",
             state: {
                 CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
                 return CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication) as? String == "Dark"
             },
             apply: { failure(appleScript("tell application \"System Events\" to tell appearance preferences to set dark mode to \($0)")) }),
        Item(id: "awake", title: "Manter acordado", icon: "cup.and.saucer.fill",
             state: { KeepAwake.shared.active },
             apply: { KeepAwake.shared.set($0) }),
        Item(id: "mic", title: "Silenciar microfone", icon: "mic.slash.fill",
             state: { appleScript("input volume of (get volume settings)").output == "0" },
             apply: { on in
                 let key = "micVolume"
                 let current = appleScript("input volume of (get volume settings)").output
                 guard let level = Int(current) else { return "Este microfone não permite ajustar o volume." }
                 if on && level > 0 { UserDefaults.standard.set(level, forKey: key) }
                 let saved = UserDefaults.standard.integer(forKey: key)
                 return failure(appleScript("set volume input volume \(on ? 0 : (saved > 0 ? saved : 75))"))
             }),
        Item(id: "dock", title: "Esconder a Dock", icon: "dock.rectangle",
             state: { readBool("autohide", "com.apple.dock", default: false) },
             apply: { failure(appleScript("tell application \"System Events\" to set autohide of dock preferences to \($0)")) }),
        Item(id: "hidden", title: "Mostrar ficheiros ocultos", icon: "eye.fill",
             state: { readBool("AppleShowAllFiles", "com.apple.finder", default: false) },
             apply: { failure(writeFinder("AppleShowAllFiles", $0)) }),
        Item(id: "shot-area", title: "Capturar uma área", icon: "camera.viewfinder",
             apply: { _ in capture(["-i", "-c"]) }),
        Item(id: "shot-window", title: "Capturar uma janela", icon: "macwindow",
             apply: { _ in capture(["-i", "-W", "-c"]) }),
        Item(id: "ocr", title: "Copiar texto de uma imagem", icon: "text.viewfinder",
             apply: { _ in copyTextFromScreen() }),
        Item(id: "color", title: "Tirar uma cor do ecrã", icon: "eyedropper",
             apply: { _ in pickColor(); return nil }),
        Item(id: "others", title: "Esconder todas as apps", icon: "square.stack.3d.down.right",
             apply: { _ in
                 DispatchQueue.main.async {
                     NotificationCenter.default.post(name: .closePanel, object: nil)
                     let me = ProcessInfo.processInfo.processIdentifier
                     for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && app.processIdentifier != me { app.hide() }
                 }
                 return nil
             }),
        Item(id: "plain", title: "Retirar a formatação copiada", icon: "textformat",
             apply: { _ in
                 let ok = DispatchQueue.main.sync { stripFormatting(.general) }
                 notify(ok ? "Sem formatação" : "Não há texto copiado")
                 return nil
             }),
        Item(id: "eject", title: "Ejetar discos externos", icon: "eject.fill",
             apply: { _ in ejectAll() }),
        Item(id: "saver", title: "Proteção de ecrã", icon: "sparkles.tv",
             apply: { _ in failure(run("/usr/bin/open", ["-a", "ScreenSaverEngine"])) }),
        Item(id: "sleep", title: "Desligar o ecrã", icon: "display",
             apply: { _ in failure(run("/usr/bin/pmset", ["displaysleepnow"])) }),
        Item(id: "clean", title: "Limpar o ecrã", icon: "bubbles.and.sparkles",
             apply: { _ in DispatchQueue.main.async { CleanScreen.shared.start() }; return nil }),
        Item(id: "trash", title: "Esvaziar o lixo", icon: "trash.fill",
             apply: { _ in
                 let ok = DispatchQueue.main.sync { () -> Bool in
                     NSApp.activate(ignoringOtherApps: true)
                     let a = NSAlert()
                     a.messageText = "Esvaziar o lixo?"
                     a.informativeText = "Os itens são apagados definitivamente."
                     a.addButton(withTitle: "Cancelar")
                     a.addButton(withTitle: "Esvaziar")
                     return a.runModal() == .alertSecondButtonReturn
                 }
                 return ok ? failure(appleScript("tell application \"Finder\" to empty trash")) : nil
             }),
    ]
}

// MARK: - Interruptores personalizados (JSON)

struct CustomSwitch: Codable {
    let nome: String
    let icone: String?
    let ligar: String
    let desligar: String?
    let estado: String?   // sai com 0 quando está ligado
}

let customURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("Comuta/personalizados.json")

let sampleJSON = """
[
  {
    "nome": "Abrir Descargas",
    "icone": "folder.fill",
    "ligar": "open ~/Downloads"
  }
]
"""

func customItems() -> (items: [Item], error: String?) {
    guard let data = try? Data(contentsOf: customURL) else { return ([], nil) }
    do {
        let list = try JSONDecoder().decode([CustomSwitch].self, from: data)
        let items = list.enumerated().map { i, c -> Item in
            var item = Item(id: "custom-\(i)-\(c.nome)", title: c.nome, icon: c.icone ?? "star.fill",
                            apply: { on in failure(shell(on ? c.ligar : (c.desligar ?? c.ligar))) })
            if c.desligar != nil, let check = c.estado { item.state = { shell(check).status == 0 } }
            return item
        }
        return (items, nil)
    } catch {
        return ([], "Erro em personalizados.json: verifica a sintaxe.")
    }
}
