import AppKit
import SwiftUI
import ServiceManagement

final class Model: ObservableObject {
    @Published var items: [Item] = []
    @Published var states: [String: Bool] = [:]
    @Published var hidden = Set(UserDefaults.standard.stringArray(forKey: "hidden") ?? [])
    @Published var editing = false
    @Published var message: String?
    @Published var atLogin = false
    private let queue = DispatchQueue(label: "comuta.commands")

    var visible: [Item] { editing ? items : items.filter { !hidden.contains($0.id) } }

    func reload() {
        let custom = customItems()
        items = builtInItems() + custom.items
        message = custom.error
        atLogin = SMAppService.mainApp.status == .enabled
        refresh()
    }

    func refresh() {
        let list = items
        queue.async {
            var result: [String: Bool] = [:]
            for i in list { if let s = i.state { result[i.id] = s() } }
            DispatchQueue.main.async { self.states = result }
        }
    }

    func apply(_ item: Item, _ on: Bool) {
        message = nil
        if item.state != nil { states[item.id] = on }
        queue.async {
            let error = item.apply(on)
            DispatchQueue.main.async {
                if let error { self.message = error }
                // O Finder e a Dock demoram um instante a gravar o novo estado.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.refresh() }
            }
        }
    }

    func setVisible(_ item: Item, _ show: Bool) {
        if show { hidden.remove(item.id) } else { hidden.insert(item.id) }
        UserDefaults.standard.set(Array(hidden), forKey: "hidden")
    }

    func setAtLogin(_ on: Bool) {
        do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
        catch { message = "Arranque automático: \(error.localizedDescription)" }
        atLogin = SMAppService.mainApp.status == .enabled
    }

    func editCustom() {
        do {
            if !FileManager.default.fileExists(atPath: customURL.path) {
                try FileManager.default.createDirectory(at: customURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try sampleJSON.write(to: customURL, atomically: true, encoding: .utf8)
            }
            run("/usr/bin/open", ["-t", customURL.path])
        } catch { message = error.localizedDescription }
    }
}

struct Panel: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(model.visible) { row($0) }
            if let m = model.message {
                Text(m).font(.caption).foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
            }
            Divider().padding(.vertical, 6)
            if model.editing {
                Toggle("Abrir ao iniciar sessão", isOn: Binding(get: { model.atLogin }, set: { model.setAtLogin($0) }))
                    .padding(.bottom, 6)
                Button("Editar interruptores personalizados…") { model.editCustom() }
                    .padding(.bottom, 6)
            }
            HStack {
                Button(model.editing ? "Concluído" : "Personalizar") {
                    model.editing.toggle()
                    if !model.editing { model.reload() }
                }
                Spacer()
                Button("Sair") { NSApp.terminate(nil) }
            }
        }
        .padding(12)
        .frame(width: 340)
    }

    func row(_ item: Item) -> some View {
        HStack(spacing: 10) {
            Image(systemName: item.icon).frame(width: 22)
            Text(item.title)
            Spacer()
            if model.editing {
                Toggle("", isOn: Binding(get: { !model.hidden.contains(item.id) }, set: { model.setVisible(item, $0) }))
                    .toggleStyle(.checkbox).labelsHidden()
            } else if item.state != nil {
                Toggle("", isOn: Binding(get: { model.states[item.id] ?? false }, set: { model.apply(item, $0) }))
                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
            } else {
                Button("Executar") { model.apply(item, true) }.controlSize(.small)
            }
        }
        .frame(height: 30)
    }
}

/// O interruptor do logótipo, em versão de uma só cor: o macOS adapta-o à barra clara ou escura.
func menuBarIcon() -> NSImage {
    let image = NSImage(size: NSSize(width: 24, height: 14), flipped: false) { _ in
        NSColor.black.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 24, height: 14), xRadius: 7, yRadius: 7).fill()
        // Botão à direita, recortado da pista.
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        NSBezierPath(ovalIn: NSRect(x: 11, y: 1.5, width: 11, height: 11)).fill()
        NSGraphicsContext.current?.compositingOperation = .sourceOver
        let bolt = NSBezierPath()
        bolt.move(to: NSPoint(x: 17.6, y: 11.6))
        for (x, y) in [(13.6, 6.2), (16.2, 6.2), (15.4, 2.4), (19.4, 7.8), (16.8, 7.8)] { bolt.line(to: NSPoint(x: x, y: y)) }
        bolt.close()
        bolt.fill()
        return true
    }
    image.isTemplate = true
    image.accessibilityDescription = "Comuta"
    return image
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    let popover = NSPopover()
    var statusItem: NSStatusItem!

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = menuBarIcon()
        statusItem.button?.target = self
        statusItem.button?.action = #selector(toggle)
        let host = NSHostingController(rootView: Panel(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        model.reload()
    }

    // Clique no ícone da Dock.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !popover.isShown { toggle() }
        return false
    }

    @objc func toggle() {
        guard let button = statusItem.button else { return }
        if popover.isShown { popover.performClose(nil); return }
        model.editing = false
        model.reload()
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }
}

/// Verificação só de leitura: mostra o estado atual e desenha o painel num PNG. Não altera nada.
func selfCheck(_ path: String) {
    _ = NSApplication.shared
    let model = Model()
    model.items = builtInItems()
    for i in model.items {
        let s = i.state.map { $0() }
        if let s { model.states[i.id] = s }
        print(i.id, s.map { $0 ? "ligado" : "desligado" } ?? "ação")
    }
    let view = NSHostingView(rootView: Panel(model: model).background(Color(nsColor: .windowBackgroundColor)))
    view.frame = NSRect(origin: .zero, size: view.fittingSize)
    let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
    window.backgroundColor = .windowBackgroundColor
    window.contentView = view
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
    view.cacheDisplay(in: view.bounds, to: rep)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

@main
struct Main {
    static func main() {
        // Desenha o ícone da barra, ampliado, para o verificar.
        if let i = CommandLine.arguments.firstIndex(of: "--menu-icon"), CommandLine.arguments.count > i + 1 {
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 240, pixelsHigh: 140, bitsPerSample: 8, samplesPerPixel: 4,
                                       hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            menuBarIcon().draw(in: NSRect(x: 0, y: 0, width: 240, height: 140))
            try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[i + 1]))
            return
        }
        if let i = CommandLine.arguments.firstIndex(of: "--check"), CommandLine.arguments.count > i + 1 {
            selfCheck(CommandLine.arguments[i + 1])
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // Define o ícone da Dock diretamente, sem depender da cache do macOS.
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"), let icon = NSImage(contentsOf: url) {
            app.applicationIconImage = icon
        }
        app.setActivationPolicy(.regular)
        app.run()
    }
}
