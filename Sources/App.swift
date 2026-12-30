import AppKit
import SwiftUI
import ServiceManagement

final class Model: ObservableObject {
    @Published var items: [Item] = []
    @Published var states: [String: Bool] = [:]
    @Published var hidden = Set(UserDefaults.standard.stringArray(forKey: "hidden") ?? [])
    @Published var editing = false
    @Published var message: String?
    @Published var notice: String?
    @Published var atLogin = false
    @Published var tab = 0
    @Published var search = ""
    @Published var awakeUntil: Date?
    @Published var barMetric = UserDefaults.standard.string(forKey: "barMetric") ?? "nada" {
        didSet { UserDefaults.standard.set(barMetric, forKey: "barMetric") }
    }
    let clipboard = ClipboardHistory()
    var demoClipboard: ClipboardHistory?   // só para desenhar o painel com exemplos
    let monitor = Monitor()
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
            DispatchQueue.main.async { self.states = result; self.awakeUntil = KeepAwake.shared.until }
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

    func keepAwake(minutes: Int) {
        message = KeepAwake.shared.set(true, minutes: minutes)
        refresh()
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
            Picker("", selection: $model.tab) {
                Text("Interruptores").tag(0)
                Text("Copiados").tag(1)
                Text("Sistema").tag(2)
            }
            .pickerStyle(.segmented).labelsHidden().padding(.bottom, 8)
            switch model.tab {
            case 1: ClipboardView(model: model, clipboard: model.demoClipboard ?? model.clipboard)
            case 2: MonitorView(model: model, monitor: model.monitor)
            default: ForEach(model.visible) { row($0) }
            }
            if let n = model.notice {
                Text(n).font(.caption).foregroundColor(.secondary).padding(.vertical, 6)
            }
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
                ForEach(Shortcuts.list, id: \.keys) { s in
                    Text("\(s.keys)  \(s.what)").font(.caption).foregroundColor(.secondary)
                }
                .padding(.bottom, 2)
            }
            HStack {
                if model.tab == 0 {
                    Button(model.editing ? "Concluído" : "Personalizar") {
                        model.editing.toggle()
                        if !model.editing { model.reload() }
                    }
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
                if item.id == "awake" { awakeMenu }
                Toggle("", isOn: Binding(get: { model.states[item.id] ?? false }, set: { model.apply(item, $0) }))
                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
            } else {
                Button("Executar") { model.apply(item, true) }.controlSize(.small)
            }
        }
        .frame(height: 30)
    }

    var awakeMenu: some View {
        Menu {
            Button("30 minutos") { model.keepAwake(minutes: 30) }
            Button("1 hora") { model.keepAwake(minutes: 60) }
            Button("2 horas") { model.keepAwake(minutes: 120) }
            Button("Até desligar") { model.keepAwake(minutes: 0) }
        } label: {
            Text(model.awakeUntil.map { "até \($0.formatted(date: .omitted, time: .shortened))" } ?? "Duração")
                .font(.caption)
        }
        .menuStyle(.borderlessButton).fixedSize()
    }
}

struct ClipboardView: View {
    @ObservedObject var model: Model
    @ObservedObject var clipboard: ClipboardHistory

    func matching(_ list: [String]) -> [String] {
        model.search.isEmpty ? list : list.filter { $0.localizedCaseInsensitiveContains(model.search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Guardar o que copio", isOn: $clipboard.enabled)
            TextField("Procurar", text: $model.search).textFieldStyle(.roundedBorder)
            let pinned = matching(clipboard.pinned), recent = matching(clipboard.entries)
            if pinned.isEmpty && recent.isEmpty {
                Text(!model.search.isEmpty ? "Nada encontrado." : clipboard.enabled ? "Copia um texto e ele aparece aqui." : "O histórico está desligado.")
                    .font(.caption).foregroundColor(.secondary).frame(maxWidth: .infinity, minHeight: 280)
            } else {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(pinned, id: \.self) { entry($0, pinned: true) }
                        ForEach(recent, id: \.self) { entry($0, pinned: false) }
                    }
                }
                .frame(height: 280)
            }
            HStack {
                Text("Só os fixados ficam gravados no Mac.").font(.caption).foregroundColor(.secondary)
                Spacer()
                Button("Limpar") { clipboard.clear() }.controlSize(.small).disabled(clipboard.entries.isEmpty)
            }
        }
    }

    func entry(_ text: String, pinned: Bool) -> some View {
        HStack(spacing: 6) {
            Button {
                clipboard.copy(text)
                NotificationCenter.default.post(name: .closePanel, object: nil)
            } label: {
                Text(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { pinned ? clipboard.unpin(text) : clipboard.pin(text) } label: {
                Image(systemName: pinned ? "pin.fill" : "pin").foregroundColor(pinned ? .accentColor : .secondary)
            }
            .buttonStyle(.plain)
            .help(pinned ? "Desafixar" : "Fixar (fica gravado no Mac)")
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(pinned ? 0.12 : 0.07)))
        .contextMenu { if !pinned { Button("Tirar da lista") { clipboard.remove(text) } } }
    }
}

struct MonitorView: View {
    @ObservedObject var model: Model
    @ObservedObject var monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            bar("cpu", "Processador", "\(Int((monitor.cpu * 100).rounded()))%", monitor.cpu)
            bar("memorychip", "Memória", monitor.memoryText, monitor.memory)
            bar("internaldrive", "Disco", monitor.diskText, monitor.disk)
            line("network", "Rede", "↓ \(speed(monitor.down))   ↑ \(speed(monitor.up))")
            if let level = monitor.battery {
                line(monitor.charging ? "battery.100percent.bolt" : "battery.75percent", "Bateria", "\(level)%" + (monitor.charging ? " · ligado à corrente" : ""))
            }
            Picker("Na barra de menus", selection: $model.barMetric) {
                Text("Só o ícone").tag("nada")
                Text("Processador").tag("cpu")
                Text("Memória").tag("memoria")
            }
            .padding(.top, 4)
        }
    }

    func line(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).frame(width: 22)
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundColor(.secondary)
        }
    }

    func bar(_ icon: String, _ title: String, _ value: String, _ fraction: Double) -> some View {
        VStack(spacing: 3) {
            line(icon, title, value)
            ProgressView(value: min(1, max(0, fraction))).padding(.leading, 32)
        }
    }
}

/// O interruptor do logótipo, em versão de uma só cor: o macOS adapta-o à barra clara ou escura.
func menuBarIcon(micOff: Bool = false) -> NSImage {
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
    guard micOff else { return image }
    // Microfone riscado ao lado do interruptor.
    let symbol = NSImage(systemSymbolName: "mic.slash.fill", accessibilityDescription: nil)!
        .withSymbolConfiguration(.init(pointSize: 12, weight: .semibold))!
    let both = NSImage(size: NSSize(width: 28 + symbol.size.width, height: max(14, symbol.size.height)), flipped: false) { rect in
        image.draw(in: NSRect(x: 0, y: (rect.height - 14) / 2, width: 24, height: 14))
        symbol.draw(in: NSRect(x: 28, y: (rect.height - symbol.size.height) / 2, width: symbol.size.width, height: symbol.size.height))
        return true
    }
    both.isTemplate = true
    both.accessibilityDescription = "Comuta: microfone silenciado"
    return both
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = Model()
    let popover = NSPopover()
    var statusItem: NSStatusItem!
    var timer: Timer?
    private var micOff = false
    private var flash: String?

    /// Só lê o sistema quando o separador está à vista ou há um valor na barra de menus.
    func tick() {
        let wanted = model.barMetric != "nada" || (popover.isShown && model.tab == 2)
        if wanted { model.monitor.read() }
        updateBar()
    }

    func updateBar() {
        let muted = micMuted()
        if muted != micOff {
            micOff = muted
            statusItem.button?.image = menuBarIcon(micOff: muted)
        }
        let value = model.barMetric == "cpu" ? model.monitor.cpu : model.monitor.memory
        let title = flash.map { " \($0)" } ?? (model.barMetric == "nada" ? "" : " \(Int((value * 100).rounded()))%")
        statusItem.button?.title = title
        statusItem.button?.imagePosition = title.isEmpty ? .imageOnly : .imageLeading
    }

    func show(notice text: String) {
        model.notice = text
        if !popover.isShown { flash = text }
        updateBar()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.model.notice == text else { return }
            self.model.notice = nil
            self.flash = nil
            self.updateBar()
        }
    }

    func toggleMic() {
        guard let item = model.items.first(where: { $0.id == "mic" }) else { return }
        let on = !micMuted()
        model.apply(item, on)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            let now = micMuted()
            self?.show(notice: now == on ? (now ? "Microfone silenciado" : "Microfone ligado") : "Não foi possível mudar o microfone")
        }
    }

    func showCopied() {
        model.tab = 1
        if !popover.isShown { toggle() }
    }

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
        model.clipboard.start()
        Shortcuts.register(panel: { [weak self] in self?.toggle() }, mic: { [weak self] in self?.toggleMic() },
                           copied: { [weak self] in self?.showCopied() })
        NotificationCenter.default.addObserver(forName: .notice, object: nil, queue: .main) { [weak self] n in
            if let text = n.object as? String { self?.show(notice: text) }
        }
        let t = Timer(timeInterval: 2, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        NotificationCenter.default.addObserver(forName: .closePanel, object: nil, queue: nil) { [weak self] _ in self?.popover.performClose(nil) }
        NotificationCenter.default.addObserver(forName: .awakeEnded, object: nil, queue: .main) { [weak self] _ in self?.model.refresh() }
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
        model.search = ""
        model.reload()
        model.monitor.read()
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
    // --tab 1|2 desenha os outros separadores, com textos de exemplo.
    if let i = CommandLine.arguments.firstIndex(of: "--tab"), CommandLine.arguments.count > i + 1 {
        model.tab = Int(CommandLine.arguments[i + 1]) ?? 0
        let board = NSPasteboard.withUniqueName()
        let demo = ClipboardHistory(board: board, file: FileManager.default.temporaryDirectory.appendingPathComponent("comuta-demo-\(UUID().uuidString).json"))
        if model.tab == 1 {
            for text in ["https://github.com/nxnestsk/comuta", "Reunião na quinta às 10h", "brew install gh"] {
                board.clearContents(); board.setString(text, forType: .string); demo.check()
            }
            demo.pin("https://github.com/nxnestsk/comuta")
            board.releaseGlobally()
            model.demoClipboard = demo
        }
        model.monitor.read()
        Thread.sleep(forTimeInterval: 1)
        model.monitor.read()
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

/// Verifica o histórico numa área de transferência à parte (não toca na tua) e as leituras do sistema.
func runTests() -> Bool {
    let board = NSPasteboard.withUniqueName()
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("comuta-teste-\(UUID().uuidString).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let history = ClipboardHistory(board: board, file: file)
    history.enabled = true
    func put(_ text: String, extra: String? = nil) {
        board.clearContents()
        board.setString(text, forType: .string)
        if let extra { board.setData(Data(), forType: NSPasteboard.PasteboardType(extra)) }
        history.check()
    }
    var checks: [(String, Bool)] = []
    put("um"); put("dois"); put("um")
    checks.append(("guarda sem repetir, o mais recente primeiro", history.entries == ["um", "dois"]))
    put("segredo", extra: "org.nspasteboard.ConcealedType")
    checks.append(("ignora o que é confidencial", !history.entries.contains("segredo")))
    put("   ")
    checks.append(("ignora texto vazio", history.entries.count == 2))
    for i in 0..<60 { put("item \(i)") }
    checks.append(("limita a 50", history.entries.count == 50))
    history.clear()
    checks.append(("limpar esvazia", history.entries.isEmpty))
    put("fixo")
    history.pin("fixo")
    put("fixo")
    checks.append(("fixar tira do histórico e não duplica", history.pinned == ["fixo"] && history.entries.isEmpty))
    let permissions = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.posixPermissions] as? Int
    checks.append(("fixados sobrevivem e só o dono os lê", ClipboardHistory(board: board, file: file).pinned == ["fixo"] && permissions == 0o600))

    board.clearContents()
    board.setString("negrito", forType: .string)
    board.setData(Data("{\\rtf1 negrito}".utf8), forType: .rtf)
    checks.append(("retira a formatação", stripFormatting(board) && board.data(forType: .rtf) == nil && board.string(forType: .string) == "negrito"))

    // Desenha uma frase e volta a lê-la.
    let picture = NSImage(size: NSSize(width: 600, height: 100), flipped: false) { rect in
        NSColor.white.setFill(); rect.fill()
        ("Reunião amanhã às dez" as NSString).draw(at: NSPoint(x: 20, y: 30),
            withAttributes: [.font: NSFont.systemFont(ofSize: 36), .foregroundColor: NSColor.black])
        return true
    }
    let read = recognizeText(picture.cgImage(forProposedRect: nil, context: nil, hints: nil)!)
    checks.append(("lê texto de uma imagem: \(read)", read.contains("amanhã")))
    checks.append(("não considera o disco interno para ejetar", !externalVolumes().map(\.path).contains("/")))
    board.releaseGlobally()

    let monitor = Monitor()
    monitor.read()
    Thread.sleep(forTimeInterval: 1)
    monitor.read()
    checks.append(("processador entre 0 e 100%", monitor.cpu > 0 && monitor.cpu <= 1))
    checks.append(("memória plausível", monitor.memory > 0.05 && monitor.memory < 1))
    checks.append(("disco plausível", monitor.disk > 0 && monitor.disk < 1))

    _ = KeepAwake.shared.set(true, minutes: 30)
    let timed = KeepAwake.shared.active && KeepAwake.shared.until != nil
    _ = KeepAwake.shared.set(false)
    checks.append(("temporizador liga e desliga", timed && !KeepAwake.shared.active && KeepAwake.shared.until == nil))
    print(String(format: "cpu %.0f%% · memória %@ · %@", monitor.cpu * 100, monitor.memoryText, monitor.diskText))
    for (name, ok) in checks { print(ok ? "ok    " : "FALHA ", name) }
    return checks.allSatisfy { $0.1 }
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
        if CommandLine.arguments.contains("--test") { _ = NSApplication.shared; exit(runTests() ? 0 : 1) }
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
