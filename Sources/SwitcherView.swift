import SwiftUI

struct SwitcherView: View {
    @ObservedObject var switcher: Switcher

    static let columns = 6, rows = 10

    static func size(count: Int, grid: Bool, searching: Bool) -> CGSize {
        let head: CGFloat = searching ? 44 : 0
        if grid {
            let lines = min(4, max(1, (count + columns - 1) / columns))
            return CGSize(width: CGFloat(columns) * 104 + 24, height: CGFloat(lines) * 104 + 52 + head)
        }
        return CGSize(width: 520, height: CGFloat(min(rows, max(1, count))) * 38 + 24 + head)
    }

    var body: some View {
        let grid = switcher.grid && !switcher.searching
        VStack(spacing: 8) {
            if switcher.searching {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    Text(switcher.query.isEmpty ? "Procurar janelas e apps" : switcher.query)
                        .foregroundColor(switcher.query.isEmpty ? .secondary : .primary)
                    Spacer()
                }
                .font(.system(size: 16)).padding(.horizontal, 10).frame(height: 36)
            }
            if switcher.shown.isEmpty {
                Text("Nada encontrado.").foregroundColor(.secondary).frame(maxHeight: .infinity)
            } else {
                ScrollViewReader { scroll in
                    ScrollView(.vertical, showsIndicators: false) {
                        if grid {
                            LazyVGrid(columns: Array(repeating: GridItem(.fixed(104), spacing: 0), count: Self.columns), spacing: 0) { items(grid) }
                        } else {
                            LazyVStack(spacing: 0) { items(grid) }
                        }
                    }
                    .onChange(of: switcher.selection) { _, new in
                        if switcher.shown.indices.contains(new) { scroll.scrollTo(switcher.shown[new].id) }
                    }
                }
                if grid, switcher.shown.indices.contains(switcher.selection) {
                    Text(switcher.shown[switcher.selection].title).font(.system(size: 12)).lineLimit(1).frame(height: 20)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
    }

    func items(_ grid: Bool) -> some View {
        ForEach(Array(switcher.shown.enumerated()), id: \.element.id) { index, entry in
            let selected = index == switcher.selection
            Group {
                if grid {
                    VStack(spacing: 4) {
                        icon(entry, 60)
                        Text(switcher.oneApp ? entry.title : entry.app).font(.system(size: 11)).lineLimit(1)
                    }
                    .frame(width: 104, height: 104)
                } else {
                    HStack(spacing: 10) {
                        icon(entry, 26)
                        Text(entry.title).lineLimit(1)
                        Spacer()
                        Text([entry.title == entry.app ? "" : entry.app, entry.note].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.system(size: 11)).foregroundColor(.secondary).lineLimit(1)
                    }
                    .padding(.horizontal, 10).frame(height: 38)
                }
            }
            .opacity(entry.kind == .closed || entry.minimized ? 0.55 : 1)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(selected ? 0.3 : 0)))
            .contentShape(Rectangle())
            .onContinuousHover { _ in
                // Só conta depois de mexeres o rato, para não mudar a escolha ao abrir.
                if NSEvent.mouseLocation != switcher.mouseAtOpen { switcher.selection = index }
            }
            .onTapGesture { switcher.selection = index; switcher.commit() }
            .id(entry.id)
        }
    }

    @ViewBuilder func icon(_ entry: Entry, _ size: CGFloat) -> some View {
        if let image = entry.icon { Image(nsImage: image).resizable().frame(width: size, height: size) }
    }
}

/// O separador "Janelas" do painel.
struct SwitcherSettings: View {
    @ObservedObject var model: Model
    @ObservedObject var switcher = Switcher.shared

    var body: some View {
        content.onAppear { switcher.update() }
    }

    var content: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Substituir o ⌘Tab").font(.system(size: 13, weight: .semibold))
                    Text(switcher.running ? "Ativo" : switcher.enabled ? "À espera de permissão" : "O ⌘Tab é o do macOS")
                        .font(.system(size: 11)).foregroundColor(switcher.running ? .green : switcher.enabled ? .orange : .secondary)
                }
                Spacer()
                Toggle("Substituir o ⌘Tab", isOn: $switcher.enabled).toggleStyle(.switch).labelsHidden()
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
            if switcher.enabled && !switcher.running {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Liga a Comuta em Privacidade e Segurança → Acessibilidade. Se já estiver ligada, desliga e volta a ligar.")
                        .font(.system(size: 11)).fixedSize(horizontal: false, vertical: true)
                    Button("Abrir Definições") { switcher.askPermission() }.controlSize(.small)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(0.14)))
            }
            HStack(spacing: 8) {
                look("Lista", "list.bullet", false)
                look("Grelha", "square.grid.2x2", true)
            }
            Button { model.showKeys.toggle() } label: {
                HStack {
                    Label("Teclas", systemImage: "keyboard")
                    Spacer()
                    Image(systemName: model.showKeys ? "chevron.up" : "chevron.down")
                }
                .font(.system(size: 12)).padding(.horizontal, 12).frame(height: 32)
            }
            .buttonStyle(Card())
            if model.showKeys {
                VStack(spacing: 6) {
                    ForEach([("⌘Tab", "janelas, pela ordem de uso"), ("⌘` ou ⌘<", "janelas da app à frente"),
                             ("F", "procurar e abrir apps"), ("letra", "saltar para a app"), ("W  M  H", "fechar, minimizar, esconder"),
                             ("Q  ⌥Q", "sair, forçar a saída"), ("⌃⌘ setas", "arrumar a janela"), ("Esc", "cancelar")], id: \.0) { keys, what in
                        HStack {
                            Text(keys).font(.system(size: 11, weight: .semibold, design: .monospaced)).frame(width: 80, alignment: .leading)
                            Text(what).font(.system(size: 11)).foregroundColor(.secondary)
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 12)
            }
        }
    }

    /// Escolher um aspeto mostra-o logo.
    func look(_ name: String, _ icon: String, _ grid: Bool) -> some View {
        Button {
            switcher.grid = grid
            switcher.preview()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 20))
                Text(name).font(.system(size: 11, weight: .medium))
            }
            .frame(maxWidth: .infinity).frame(height: 60)
        }
        .buttonStyle(Card(on: switcher.grid == grid))
        .help("Escolher e pré-visualizar")
        .accessibilityLabel(name)
    }
}
