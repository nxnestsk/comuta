import AppKit
import Carbon.HIToolbox
import SwiftUI

/// Substituto do ⌘Tab. Só intercepta o teclado depois de o ligares e de dares a permissão de Acessibilidade.
final class Switcher: ObservableObject {
    static let shared = Switcher()

    @Published var enabled = UserDefaults.standard.bool(forKey: "switcher") {
        didSet { UserDefaults.standard.set(enabled, forKey: "switcher"); update() }
    }
    @Published var grid = UserDefaults.standard.bool(forKey: "switcherGrid") {
        didSet { UserDefaults.standard.set(grid, forKey: "switcherGrid") }
    }
    @Published private(set) var running = false
    @Published var shown: [Entry] = []
    @Published var selection = 0
    @Published var query = ""
    @Published var searching = false

    /// A mostrar só as janelas de uma app (⌘`): aí a grelha não as junta.
    @Published private(set) var oneApp = false
    private var all: [Entry] = []

    private var presented: [Entry] { grid && !searching && !oneApp ? onePerApp(all) : all }
    private var open = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var panel: NSPanel?
    private var outside: Any?
    private var recent: [pid_t] = []
    private var closed: [URL] = []
    private var installed: [Entry] = []
    private(set) var mouseAtOpen = CGPoint.zero

    // MARK: diagnóstico

    /// Quantas entradas de cada app há em lista e em grelha (sem títulos de janelas).
    func report() -> String {
        all = collect(onlyFront: false)
        func count(_ entries: [Entry]) -> String {
            Dictionary(grouping: entries, by: \.app).map { "\($0.key)=\($0.value.count)" }.sorted().joined(separator: ", ")
        }
        return "permissão: \(AXIsProcessTrusted())\nlista (\(all.count)): \(count(all))\ngrelha (\(onePerApp(all).count)): \(count(onePerApp(all)))\n"
    }

    // MARK: arranque

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { self?.used(app.processIdentifier) }
        }
        center.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.activationPolicy == .regular, let url = app.bundleURL else { return }
            self.closed = Array(([url] + self.closed.filter { $0 != url }).prefix(4))
        }
        // A ordem inicial vem das janelas que estão à frente (não precisa de permissões).
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        for w in windows.reversed() where w[kCGWindowLayer as String] as? Int == 0 {
            if let pid = w[kCGWindowOwnerPID as String] as? pid_t { used(pid) }
        }
        if let front = NSWorkspace.shared.frontmostApplication { used(front.processIdentifier) }
        update()
    }

    private func used(_ pid: pid_t) { recent = [pid] + recent.filter { $0 != pid } }

    private var frozen = false
    /// Só para desenhar as capturas: mostra o estado ativo sem tocar no teclado.
    func pretendRunning() { frozen = true; running = true }

    /// Liga ou desliga a escuta do teclado conforme a opção e a permissão.
    func update() {
        guard !frozen else { return }
        let wanted = enabled && AXIsProcessTrusted()
        if wanted && tap == nil {
            let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
            tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                    eventsOfInterest: CGEventMask(mask), callback: { _, type, event, info in
                let me = Unmanaged<Switcher>.fromOpaque(info!).takeUnretainedValue()
                return me.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
            if let tap {
                source = CFMachPortCreateRunLoopSource(nil, tap, 0)
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            }
        } else if !wanted, let tap {
            close()
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            CFMachPortInvalidate(tap)
            self.tap = nil
        }
        if running != (tap != nil) { running = tap != nil }
    }

    /// Pede a permissão; quem a dá és tu, nas Definições do Sistema.
    func askPermission() {
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // MARK: teclado

    /// true quando a tecla é para o alternador e não deve chegar à app.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            close()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        let flags = event.flags
        if type == .flagsChanged {
            if open && !searching && !flags.contains(.maskCommand) { commit() }
            return false
        }
        let key = Int(event.getIntegerValueField(.keyboardEventKeycode))
        let command = flags.contains(.maskCommand), shift = flags.contains(.maskShift)
        let option = flags.contains(.maskAlternate), control = flags.contains(.maskControl)
        // A tecla acima do Tab nos teclados americanos, ou ao lado do Z nos europeus.
        let windowKey = key == kVK_ANSI_Grave || key == kVK_ISO_Section

        if !open {
            guard command && !option && !control && (key == kVK_Tab || windowKey) else { return false }
            show(onlyFront: windowKey, backwards: shift)
            return true
        }
        // Se o largar do ⌘ se perdeu, o teclado não pode ficar preso.
        if !searching && !command { close(); return false }
        switch key {
        case kVK_Tab: move(shift ? -1 : 1)
        case kVK_Escape: close()
        case kVK_Return, kVK_ANSI_KeypadEnter: commit()
        case kVK_LeftArrow where control && command: tile(.left)
        case kVK_RightArrow where control && command: tile(.right)
        case kVK_UpArrow where control && command: tile(.full)
        case kVK_DownArrow where control && command: tile(.center)
        case kVK_UpArrow: move(grid && !searching ? -6 : -1)
        case kVK_DownArrow: move(grid && !searching ? 6 : 1)
        case kVK_LeftArrow: move(-1)
        case kVK_RightArrow: move(1)
        case kVK_Delete where searching: query = String(query.dropLast()); filter()
        default:
            if windowKey && !searching { move(shift ? -1 : 1); return true }
            let text = NSEvent(cgEvent: event)?.charactersIgnoringModifiers?.lowercased() ?? ""
            guard let c = text.first, c.isLetter || c.isNumber || c == " " || c == "/" else { return true }
            if searching {
                if command && c == "q" { quit(force: option) } else { query.append(c); filter() }
            } else if c == "f" || c == "/" { searching = true; filter(); reveal() }
            else if c == "q" { quit(force: option) }
            else if c == "w" { closeWindow() }
            else if c == "m" { minimize() }
            else if c == "h" { hide() }
            else { jump(to: c) }
        }
        return true
    }

    // MARK: lista

    private func windows(of app: NSRunningApplication) -> [Entry] {
        let element = AXUIElementCreateApplication(app.processIdentifier)
        // Apps de widgets só têm janelas coladas à secretária: contam como uma app, não como várias janelas.
        let list = desktopOnly.contains(app.processIdentifier) ? [] : ax(element, kAXWindowsAttribute) as? [AXUIElement] ?? []
        // Uma app bloqueada não pode prender o teclado.
        AXUIElementSetMessagingTimeout(element, 0.15)
        let name = app.localizedName ?? "App"
        var found: [Entry] = []
        for (i, window) in list.enumerated() {
            let subrole = ax(window, kAXSubroleAttribute) as? String
            let minimized = ax(window, kAXMinimizedAttribute) as? Bool ?? false
            guard minimized || subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { continue }
            let title = ax(window, kAXTitleAttribute) as? String ?? ""
            // Sem título nem botão de fechar: é um widget ou um painel, não uma janela para onde mudar.
            guard minimized || !title.isEmpty || ax(window, kAXCloseButtonAttribute) != nil else { continue }
            found.append(Entry(id: "\(app.processIdentifier)-\(i)", kind: .window, app: name, title: title.isEmpty ? name : title,
                               icon: app.icon, pid: app.processIdentifier, element: window, url: app.bundleURL,
                               minimized: minimized))
        }
        if found.isEmpty {
            found = [Entry(id: "\(app.processIdentifier)", kind: .app, app: name, title: name, icon: app.icon,
                           pid: app.processIdentifier, url: app.bundleURL)]
        }
        return found
    }

    private var desktopOnly = Set<pid_t>()

    /// Apps cujas janelas visíveis estão todas ao nível da secretária.
    private func desktopApps() -> Set<pid_t> {
        var low = Set<pid_t>(), normal = Set<pid_t>()
        for w in CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? [] {
            guard let pid = w[kCGWindowOwnerPID as String] as? pid_t, let layer = w[kCGWindowLayer as String] as? Int else { continue }
            if layer < 0 { low.insert(pid) } else if layer == 0 { normal.insert(pid) }
        }
        // O Finder desenha a secretária mas também tem janelas normais noutros espaços.
        if let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first { low.remove(finder.processIdentifier) }
        return low.subtracting(normal)
    }

    private func collect(onlyFront: Bool) -> [Entry] {
        desktopOnly = desktopApps()
        let me = ProcessInfo.processInfo.processIdentifier
        var apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != me }
        apps.sort { (recent.firstIndex(of: $0.processIdentifier) ?? .max) < (recent.firstIndex(of: $1.processIdentifier) ?? .max) }
        if onlyFront {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            return apps.first { $0.processIdentifier == front }.map { windows(of: $0) } ?? []
        }
        let open = Set(apps.compactMap(\.bundleURL))
        return arrange(apps.map { windows(of: $0) }) + closed.filter { !open.contains($0) }.map { appEntry($0, .closed) }
    }

    private func appEntry(_ url: URL, _ kind: Entry.Kind) -> Entry {
        let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        return Entry(id: "\(kind)-\(url.path)", kind: kind, app: name, title: name,
                     icon: NSWorkspace.shared.icon(forFile: url.path), url: url)
    }

    private func installedApps() -> [Entry] {
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        return folders.flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).filter { $0.hasSuffix(".app") }
                .map { appEntry(URL(fileURLWithPath: folder).appendingPathComponent($0), .launch) }
        }
    }

    private func filter() {
        if query.isEmpty { shown = presented }
        else {
            let running = Set(all.compactMap(\.url))
            shown = Array((search(query, in: all) + search(query, in: installed.filter { !running.contains($0.url!) })).prefix(40))
        }
        selection = 0
        layout()
    }

    private func move(_ step: Int) { selection = wrapped(selection + step, shown.count) }

    private func jump(to letter: Character) {
        let order = (1...max(shown.count, 1)).map { wrapped(selection + $0, shown.count) }
        if let i = order.first(where: { shown.indices.contains($0) && shown[$0].app.lowercased().first == letter }) { selection = i }
    }

    // MARK: janela

    private var previews = 0

    /// Mostra o alternador por uns segundos, só para veres o aspeto. Não mexe no teclado nem precisa de permissões.
    func preview() {
        guard !open else { return }
        searching = false
        oneApp = false
        all = collect(onlyFront: false)
        shown = presented
        guard !shown.isEmpty else { return }
        selection = wrapped(1, shown.count)
        mouseAtOpen = NSEvent.mouseLocation
        reveal()
        previews += 1
        let this = previews
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            if let self, this == self.previews, !self.open { self.close() }
        }
    }

    private func show(onlyFront: Bool, backwards: Bool) {
        all = collect(onlyFront: onlyFront)
        oneApp = onlyFront
        searching = false
        query = ""
        shown = presented
        guard !shown.isEmpty else { return }
        open = true
        selection = wrapped(backwards ? -1 : 1, shown.count)
        mouseAtOpen = NSEvent.mouseLocation
        // Um toque rápido troca logo, sem mostrar nada.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            if let self, self.open { self.reveal() }
        }
    }

    private func reveal() {
        if installed.isEmpty { installed = installedApps() }
        if panel == nil {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.level = .popUpMenu
            p.isOpaque = false
            p.backgroundColor = .clear
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            p.contentView = NSHostingView(rootView: SwitcherView(switcher: self))
            panel = p
        }
        layout()
        panel?.orderFrontRegardless()
        if outside == nil {
            outside = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.close() }
        }
    }

    private func layout() {
        guard let panel else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
        let size = SwitcherView.size(count: shown.count, grid: grid && !searching, searching: searching)
        panel.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: screen.frame.midY - size.height / 2,
                              width: size.width, height: size.height), display: true)
    }

    func close() {
        open = false
        searching = false
        panel?.orderOut(nil)
        if let outside { NSEvent.removeMonitor(outside) }
        outside = nil
    }

    // MARK: ações

    private var current: Entry? { shown.indices.contains(selection) ? shown[selection] : nil }
    private var currentApp: NSRunningApplication? { current.flatMap { $0.pid > 0 ? NSRunningApplication(processIdentifier: $0.pid) : nil } }

    func commit() {
        let entry = open ? current : nil
        close()
        guard let entry else { return }
        if entry.kind == .closed || entry.kind == .launch {
            NSWorkspace.shared.openApplication(at: entry.url!, configuration: NSWorkspace.OpenConfiguration())
            return
        }
        guard let app = NSRunningApplication(processIdentifier: entry.pid) else { return }
        app.unhide()
        if let window = entry.element {
            if entry.minimized { AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        } else if let url = entry.url {
            // Sem janelas: abrir de novo faz a app mostrar uma.
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        }
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(entry.pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        app.activate()
        used(entry.pid)
    }

    private func drop(_ matches: (Entry) -> Bool) {
        all.removeAll(where: matches)
        if query.isEmpty { shown = presented } else { shown.removeAll(where: matches) }
        selection = min(selection, max(shown.count - 1, 0))
        shown.isEmpty ? close() : layout()
    }

    private func quit(force: Bool) {
        guard let app = currentApp, app.bundleIdentifier != "com.apple.finder" else { return }
        if force { app.forceTerminate() } else { app.terminate() }
        drop { $0.pid == app.processIdentifier }
    }

    private func closeWindow() {
        guard let entry = current, let window = entry.element, let button = ax(window, kAXCloseButtonAttribute) else { return }
        AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString)
        drop { $0.id == entry.id }
    }

    private func minimize() {
        guard let window = current?.element else { return }
        let value = !(shown[selection].minimized)
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, value as CFBoolean)
        shown[selection].minimized = value
    }

    private func hide() {
        guard let app = currentApp else { return }
        if app.isHidden { app.unhide() } else { app.hide() }
    }

    private func tile(_ position: Tile) {
        guard let window = current?.element, let main = NSScreen.screens.first else { return }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? main
        let v = screen.visibleFrame
        let area = CGRect(x: v.minX, y: main.frame.maxY - v.maxY, width: v.width, height: v.height)
        var size = CGSize(width: area.width * 0.6, height: area.height * 0.7)
        if let value = ax(window, kAXSizeAttribute) { AXValueGetValue(value as! AXValue, .cgSize, &size) }
        let rect = tileRect(position, in: area, size: size)
        var origin = rect.origin, new = rect.size
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &origin)!)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &new)!)
        commit()
    }

    private func ax(_ element: AXUIElement, _ attribute: String) -> AnyObject? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}
