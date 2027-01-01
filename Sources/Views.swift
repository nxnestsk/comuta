import SwiftUI

// MARK: - Peças comuns

private let surface = Color.primary.opacity(0.06)

private final class Hover: ObservableObject { @Published var inside = false }

/// Fundo suave que realça com o rato por cima; `on` pinta com a cor de destaque.
struct Card: ButtonStyle {
    var on = false
    var radius: CGFloat = 12
    func makeBody(configuration: Configuration) -> some View { Content(configuration: configuration, on: on, radius: radius) }

    struct Content: View {
        let configuration: ButtonStyleConfiguration
        let on: Bool
        let radius: CGFloat
        @StateObject private var hover = Hover()
        var body: some View {
            let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
            configuration.label
                .background(shape.fill(on ? Color.accentColor.opacity(hover.inside ? 0.85 : 1) : Color.primary.opacity(hover.inside ? 0.12 : 0.06)))
                .foregroundColor(on ? .white : .primary)
                .contentShape(shape)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: hover.inside)
                .onHover { hover.inside = $0 }
        }
    }
}

private struct Heading: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11, weight: .semibold)).foregroundColor(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private let shortNames = [
    "desktop": "Secretária limpa", "dark": "Modo escuro", "awake": "Acordado", "mic": "Microfone mudo",
    "dock": "Esconder Dock", "hidden": "Ficheiros ocultos",
    "shot-area": "Área", "shot-window": "Janela", "ocr": "Ler texto", "color": "Cor", "plain": "Sem formato",
    "others": "Esconder apps", "eject": "Ejetar", "saver": "Proteção", "sleep": "Apagar ecrã", "clean": "Limpar ecrã", "trash": "Lixo",
]

// MARK: - Painel

struct Panel: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(spacing: 12) {
            tabs
            switch model.tab {
            case 1: ClipboardView(model: model, clipboard: model.demoClipboard ?? model.clipboard)
            case 2: MonitorView(model: model, monitor: model.monitor)
            case 3: SwitcherSettings(model: model)
            default: if model.editing { editor } else { switches }
            }
            if let n = model.notice {
                Label(n, systemImage: "checkmark.circle.fill").font(.system(size: 11)).foregroundColor(.secondary)
            }
            if let m = model.message {
                Text(m).font(.system(size: 11)).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
            }
            footer
        }
        .padding(14)
        .frame(width: 340)
    }

    var tabs: some View {
        HStack(spacing: 4) {
            ForEach([(0, "switch.2", "Controlos"), (3, "macwindow.on.rectangle", "Janelas"),
                     (1, "doc.on.clipboard", "Copiados"), (2, "gauge.with.needle", "Sistema")], id: \.0) { tag, icon, name in
                Button { model.tab = tag } label: {
                    VStack(spacing: 3) {
                        Image(systemName: icon).font(.system(size: 14, weight: .medium)).frame(height: 18)
                        Text(name).font(.system(size: 10, weight: .medium))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .foregroundColor(model.tab == tag ? .accentColor : .secondary)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(model.tab == tag ? Color.accentColor.opacity(0.14) : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name)
            }
        }
    }

    var switches: some View {
        let toggles = model.visible.filter { $0.state != nil }, actions = model.visible.filter { $0.state == nil }
        return VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                ForEach(toggles) { tile($0) }
            }
            if !actions.isEmpty {
                Heading(text: "Ações").padding(.top, 2)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(actions) { item in
                        Button { model.apply(item, true) } label: {
                            VStack(spacing: 5) {
                                Image(systemName: item.icon).font(.system(size: 16)).frame(height: 20)
                                Text(shortNames[item.id] ?? item.title).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.85)
                            }
                            .frame(maxWidth: .infinity).frame(height: 52)
                        }
                        .buttonStyle(Card())
                        .help(item.title)
                        .accessibilityLabel(item.title)
                    }
                }
            }
        }
    }

    func tile(_ item: Item) -> some View {
        let on = model.states[item.id] ?? false
        let until = item.id == "awake" && on ? model.awakeUntil?.formatted(date: .omitted, time: .shortened) : nil
        return Button { model.apply(item, !on) } label: {
            HStack(spacing: 8) {
                Image(systemName: item.icon).font(.system(size: 15)).frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(shortNames[item.id] ?? item.title).font(.system(size: 12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.85)
                    Text(until.map { "até \($0)" } ?? (on ? "Ligado" : "Desligado")).font(.system(size: 10)).opacity(0.65)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 46)
        }
        .buttonStyle(Card(on: on))
        .help(item.id == "awake" ? "\(item.title). Clica com o botão direito para escolher a duração." : item.title)
        .accessibilityLabel(item.title)
        .accessibilityValue(on ? "Ligado" : "Desligado")
        .contextMenu {
            if item.id == "awake" {
                Button("30 minutos") { model.keepAwake(minutes: 30) }
                Button("1 hora") { model.keepAwake(minutes: 60) }
                Button("2 horas") { model.keepAwake(minutes: 120) }
                Button("Até desligar") { model.keepAwake(minutes: 0) }
            }
        }
    }

    var editor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Heading(text: "O que aparece")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 2), alignment: .leading, spacing: 6) {
                ForEach(model.items) { item in
                    Toggle(shortNames[item.id] ?? item.title, isOn: Binding(get: { !model.hidden.contains(item.id) }, set: { model.setVisible(item, $0) }))
                        .toggleStyle(.checkbox).font(.system(size: 12)).help(item.title)
                }
            }
            Divider()
            Toggle("Abrir ao iniciar sessão", isOn: Binding(get: { model.atLogin }, set: { model.setAtLogin($0) }))
            Button("Editar interruptores personalizados…") { model.editCustom() }.controlSize(.small)
            Divider()
            ForEach(Shortcuts.list, id: \.keys) { s in
                Text("\(s.keys)  \(s.what)").font(.system(size: 11)).foregroundColor(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var footer: some View {
        HStack {
            if model.tab == 0 {
                Button {
                    model.editing.toggle()
                    if !model.editing { model.reload() }
                } label: {
                    Label(model.editing ? "Concluído" : "Personalizar", systemImage: model.editing ? "checkmark" : "slider.horizontal.3")
                }
            }
            Spacer()
            Button { NSApp.terminate(nil) } label: { Label("Sair", systemImage: "power") }
        }
        .buttonStyle(.plain).font(.system(size: 11)).foregroundColor(.secondary)
    }
}

// MARK: - Copiados

struct ClipboardView: View {
    @ObservedObject var model: Model
    @ObservedObject var clipboard: ClipboardHistory

    func matching(_ list: [String]) -> [String] {
        model.search.isEmpty ? list : list.filter { $0.localizedCaseInsensitiveContains(model.search) }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                TextField("Procurar", text: $model.search).textFieldStyle(.plain)
            }
            .padding(.horizontal, 10).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(surface))
            let pinned = matching(clipboard.pinned), recent = matching(clipboard.entries)
            if pinned.isEmpty && recent.isEmpty {
                Text(!model.search.isEmpty ? "Nada encontrado." : clipboard.enabled ? "Copia um texto e ele aparece aqui." : "O histórico está desligado.")
                    .font(.system(size: 12)).foregroundColor(.secondary).frame(maxWidth: .infinity, minHeight: 280)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        if !pinned.isEmpty { Heading(text: "Fixados") }
                        ForEach(pinned, id: \.self) { entry($0, pinned: true) }
                        if !recent.isEmpty { Heading(text: "Recentes").padding(.top, pinned.isEmpty ? 0 : 4) }
                        ForEach(recent, id: \.self) { entry($0, pinned: false) }
                    }
                }
                .frame(height: 280)
            }
            HStack {
                Toggle("Guardar o que copio", isOn: $clipboard.enabled).toggleStyle(.switch).controlSize(.mini)
                Spacer()
                Button("Limpar") { clipboard.clear() }.controlSize(.small).disabled(clipboard.entries.isEmpty)
            }
            .font(.system(size: 11))
            Text("Só os fixados ficam gravados no Mac.").font(.system(size: 10)).foregroundColor(.secondary)
        }
    }

    func entry(_ text: String, pinned: Bool) -> some View {
        HStack(spacing: 4) {
            Button {
                clipboard.copy(text)
                NotificationCenter.default.post(name: .closePanel, object: nil)
            } label: {
                Text(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
                    .font(.system(size: 12)).lineLimit(2).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10).padding(.vertical, 7)
            }
            .buttonStyle(Card(radius: 9))
            Button { pinned ? clipboard.unpin(text) : clipboard.pin(text) } label: {
                Image(systemName: pinned ? "pin.fill" : "pin").font(.system(size: 11))
                    .foregroundColor(pinned ? .accentColor : .secondary).frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help(pinned ? "Desafixar" : "Fixar (fica gravado no Mac)")
        }
        .contextMenu { if !pinned { Button("Tirar da lista") { clipboard.remove(text) } } }
    }
}

// MARK: - Sistema

struct MonitorView: View {
    @ObservedObject var model: Model
    @ObservedObject var monitor: Monitor

    var body: some View {
        VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) {
                gauge("Processador", "cpu", monitor.cpu, "\(Int((monitor.cpu * 100).rounded()))% em uso")
                gauge("Memória", "memorychip", monitor.memory, monitor.memoryText)
                gauge("Disco", "internaldrive", monitor.disk, monitor.diskText)
                if let level = monitor.battery {
                    gauge("Bateria", monitor.charging ? "bolt.fill" : "battery.75percent", Double(level) / 100,
                          monitor.charging ? "Ligado à corrente" : "A usar bateria")
                }
            }
            HStack {
                Label("Rede", systemImage: "network")
                Spacer()
                Text("↓ \(speed(monitor.down))   ↑ \(speed(monitor.up))").monospacedDigit().foregroundColor(.secondary)
            }
            .font(.system(size: 12)).padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(surface))
            Picker("Na barra de menus", selection: $model.barMetric) {
                Text("Só o ícone").tag("nada")
                Text("Processador").tag("cpu")
                Text("Memória").tag("memoria")
            }
            .font(.system(size: 12))
        }
    }

    func gauge(_ title: String, _ icon: String, _ fraction: Double, _ detail: String) -> some View {
        let value = min(1, max(0, fraction))
        return VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.1), lineWidth: 6)
                Circle().trim(from: 0, to: value).stroke(Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int((value * 100).rounded()))%").font(.system(size: 13, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            .frame(width: 58, height: 58)
            Label(title, systemImage: icon).font(.system(size: 11, weight: .medium))
            Text(detail).font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(surface))
        .accessibilityElement(children: .combine)
    }
}
