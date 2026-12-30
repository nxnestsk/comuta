import Carbon.HIToolbox

/// Atalhos globais com ⌃⌥⌘. Usam a API de atalhos do sistema: não precisam de permissões nem leem o teclado.
enum Shortcuts {
    static let list: [(keys: String, what: String)] = [
        ("⌃⌥⌘P", "abrir o painel"), ("⌃⌥⌘M", "silenciar o microfone"), ("⌃⌥⌘V", "ver o que copiaste"),
    ]
    private static var actions: [UInt32: () -> Void] = [:]
    private static var references: [EventHotKeyRef?] = []

    static func register(panel: @escaping () -> Void, mic: @escaping () -> Void, copied: @escaping () -> Void) {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            Shortcuts.actions[id.id]?()
            return noErr
        }, 1, &spec, nil, nil)
        for (i, (key, action)) in [(kVK_ANSI_P, panel), (kVK_ANSI_M, mic), (kVK_ANSI_V, copied)].enumerated() {
            var reference: EventHotKeyRef?
            actions[UInt32(i + 1)] = action
            RegisterEventHotKey(UInt32(key), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: OSType(0x434D5441), id: UInt32(i + 1)),
                                GetApplicationEventTarget(), 0, &reference)
            references.append(reference)
        }
    }
}
