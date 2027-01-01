import AppKit

/// Uma linha do alternador: uma janela, uma app sem janelas, uma app fechada há pouco ou uma app por abrir.
struct Entry: Identifiable {
    enum Kind { case window, app, closed, launch }
    let id: String
    var kind: Kind
    var app: String
    var title: String
    var icon: NSImage?
    var pid: pid_t = 0
    var element: AXUIElement?
    var url: URL?
    var minimized = false

    var note: String {
        switch kind {
        case .window: return minimized ? "minimizada" : ""
        case .app: return "sem janelas"
        case .closed: return "fechada há pouco"
        case .launch: return "abrir"
        }
    }
}

/// Quanto o texto procurado combina: letras pela ordem certa, sem ligar a maiúsculas nem acentos.
/// nil quando não combina; mais alto é melhor (inícios de palavra e letras seguidas valem mais).
func fuzzyScore(_ query: String, _ text: String) -> Int? {
    func fold(_ s: String) -> [Character] { Array(s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)) }
    let q = fold(query).filter { $0 != " " }, t = fold(text)
    var score = 0, next = 0, last = -2
    for c in q {
        guard let i = t[next...].firstIndex(of: c) else { return nil }
        if i == 0 || t[i - 1] == " " { score += 8 }
        if i == last + 1 { score += 5 }
        score += 1
        last = i
        next = i + 1
    }
    return score * 100 - t.count
}

/// Filtra e ordena pelo que melhor combina; em empate mantém a ordem de uso.
func search(_ query: String, in entries: [Entry]) -> [Entry] {
    entries.enumerated()
        .compactMap { i, e in fuzzyScore(query, e.app + " " + e.title).map { (e, $0, i) } }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
        .map(\.0)
}

/// Primeiro a janela principal de cada app (um toque volta à app anterior), depois as restantes.
func arrange<T>(_ groups: [[T]]) -> [T] {
    groups.compactMap(\.first) + groups.flatMap { $0.dropFirst() }
}

func wrapped(_ index: Int, _ count: Int) -> Int { count == 0 ? 0 : ((index % count) + count) % count }

/// Na grelha cada app aparece uma só vez, pela sua janela mais recente.
func onePerApp(_ entries: [Entry]) -> [Entry] {
    var seen = Set<pid_t>()
    return entries.filter { $0.pid == 0 || seen.insert($0.pid).inserted }
}

enum Tile { case left, right, full, center }

/// Retângulo para arrumar uma janela, dentro da área útil do ecrã (origem em cima à esquerda).
func tileRect(_ tile: Tile, in area: CGRect, size: CGSize) -> CGRect {
    let half = (area.width / 2).rounded()
    switch tile {
    case .left: return CGRect(x: area.minX, y: area.minY, width: half, height: area.height)
    case .right: return CGRect(x: area.minX + half, y: area.minY, width: area.width - half, height: area.height)
    case .full: return area
    case .center:
        let w = min(size.width, area.width), h = min(size.height, area.height)
        return CGRect(x: area.minX + ((area.width - w) / 2).rounded(), y: area.minY + ((area.height - h) / 2).rounded(), width: w, height: h)
    }
}

func testSwitcher() -> [(String, Bool)] {
    func e(_ app: String, _ title: String) -> Entry { Entry(id: app + title, kind: .window, app: app, title: title) }
    let list = [e("Safari", "Notícias"), e("Spotify", "Música"), e("Definições do Sistema", "Ecrãs")]
    let area = CGRect(x: 0, y: 30, width: 1000, height: 600)
    func w(_ id: String, _ pid: pid_t) -> Entry { Entry(id: id, kind: .window, app: "A", title: id, pid: pid) }
    return [
        ("a grelha não repete apps", onePerApp([w("1", 7), w("2", 8), w("3", 7), w("x", 0), w("y", 0)]).map(\.id) == ["1", "2", "x", "y"]),
        ("procura sem acentos nem maiúsculas", search("noticias", in: list).first?.app == "Safari"),
        ("procura pelas iniciais", search("dds", in: list).map(\.app) == ["Definições do Sistema"]),
        ("o que não existe não aparece", search("xyz", in: list).isEmpty),
        ("um toque volta à app anterior", arrange([["a1", "a2"], ["b1"], ["c1", "c2"]]) == ["a1", "b1", "c1", "a2", "c2"]),
        ("a seleção dá a volta", wrapped(-1, 5) == 4 && wrapped(5, 5) == 0 && wrapped(3, 0) == 0),
        ("metades cobrem o ecrã", tileRect(.left, in: area, size: .zero).maxX == tileRect(.right, in: area, size: .zero).minX),
        ("centrar não sai do ecrã", tileRect(.center, in: area, size: CGSize(width: 2000, height: 400)) == CGRect(x: 0, y: 130, width: 1000, height: 400)),
    ]
}
