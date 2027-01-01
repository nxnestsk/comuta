import AppKit
import CoreAudio
import Vision

extension Notification.Name {
    static let notice = Notification.Name("comuta.notice")
}

/// Aviso curto: aparece no painel e, se estiver fechado, na barra de menus.
func notify(_ text: String) {
    DispatchQueue.main.async { NotificationCenter.default.post(name: .notice, object: text) }
}

// MARK: microfone

/// Lê o estado pelo CoreAudio, que é leve o suficiente para repetir de poucos em poucos segundos. Não grava som.
func micMuted() -> Bool {
    var device = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice,
                                             mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr, device != 0 else { return false }
    address.mScope = kAudioDevicePropertyScopeInput
    var mute = UInt32(0)
    size = UInt32(MemoryLayout<UInt32>.size)
    address.mSelector = kAudioDevicePropertyMute
    if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &mute) == noErr, mute == 1 { return true }
    address.mSelector = kAudioDevicePropertyVolumeScalar
    for element in [kAudioObjectPropertyElementMain, 1] {
        address.mElement = element
        var volume = Float32(1)
        size = UInt32(MemoryLayout<Float32>.size)
        if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr { return volume < 0.005 }
    }
    return false
}

// MARK: texto de uma imagem

/// Reconhecimento feito no próprio Mac.
func recognizeText(_ image: CGImage) -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.recognitionLanguages = ["pt-PT", "en-US"]
    request.usesLanguageCorrection = true
    try? VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}

func copyTextFromScreen() -> String? {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("comuta-\(UUID().uuidString).png")
    defer { try? FileManager.default.removeItem(at: file) }
    if let error = capture(["-i", "-x", file.path]) { notify("Sem acesso ao ecrã"); return error }
    guard let image = NSImage(contentsOf: file)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }   // cancelado
    let text = recognizeText(image)
    guard !text.isEmpty else { notify("Sem texto na imagem"); return nil }
    DispatchQueue.main.sync {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
    notify("Texto copiado")
    return nil
}

// MARK: sem formatação

/// Deixa na área de transferência apenas o texto simples. Devolve false se não houver texto.
@discardableResult
func stripFormatting(_ board: NSPasteboard) -> Bool {
    let types = board.types?.map(\.rawValue) ?? []
    guard let text = board.string(forType: .string) else { return false }
    // Mantém a marca de confidencial, para o texto não passar a ser guardado no histórico.
    let marks = types.filter(ClipboardHistory.privateTypes.contains)
    board.clearContents()
    board.setString(text, forType: .string)
    for mark in marks { board.setData(Data(), forType: NSPasteboard.PasteboardType(mark)) }
    return true
}

// MARK: discos

/// Discos externos e imagens de disco montadas; nunca o disco interno nem pastas de rede.
func externalVolumes() -> [URL] {
    let keys: [URLResourceKey] = [.volumeIsInternalKey, .volumeIsEjectableKey, .volumeIsLocalKey]
    return (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) ?? []).filter { url in
        guard url.path != "/", let v = try? url.resourceValues(forKeys: Set(keys)), v.volumeIsLocal == true else { return false }
        return v.volumeIsInternal != true || v.volumeIsEjectable == true
    }
}

func ejectAll() -> String? {
    let volumes = externalVolumes()
    guard !volumes.isEmpty else { notify("Não há discos para ejetar"); return nil }
    var failed: [String] = []
    for url in volumes {
        // Um disco com várias partições sai de uma vez: as restantes já não estarão montadas.
        guard FileManager.default.fileExists(atPath: url.path) else { continue }
        do { try NSWorkspace.shared.unmountAndEjectDevice(at: url) } catch { failed.append(url.lastPathComponent) }
    }
    if failed.isEmpty { notify("Discos ejetados"); return nil }
    notify("Há discos em uso")
    return "Não foi possível ejetar: \(failed.joined(separator: ", ")). Fecha os ficheiros abertos."
}

// MARK: cor do ecrã

func hexColor(_ color: NSColor) -> String? {
    guard let c = color.usingColorSpace(.sRGB) else { return nil }
    func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
    return String(format: "#%02X%02X%02X", byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent))
}

/// Conta-gotas do macOS: a cor escolhida fica copiada. Esc cancela.
func pickColor() {
    DispatchQueue.main.async {
        NotificationCenter.default.post(name: .closePanel, object: nil)
        NSColorSampler().show { color in
            guard let color, let hex = hexColor(color) else { return }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(hex, forType: .string)
            notify("\(hex) copiado")
        }
    }
}
