import SwiftUI
import CoreText

@main
struct SaizenApp: App {
    @State private var library = Library()

    init() {
        if CommandLine.arguments == [CommandLine.arguments[0], "--configure-anilist"] {
            let data = FileHandle.standardInput.readDataToEndOfFile()
            guard let value = String(data: data, encoding: .utf8), !value.isEmpty, value.count < 1024 else {
                exit(EXIT_FAILURE)
            }
            exit(SaizenKeychain.set(value, account: Authorization.credentialAccount) ? EXIT_SUCCESS : EXIT_FAILURE)
        }
        for font in ["Quando-Regular"] {
            if let url = Bundle.main.url(forResource: font, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }

    var body: some Scene {
        Window("Saizen", id: "main") {
            RootView(library: library)
                .environment(library.appearance)
                .frame(minWidth: 720, minHeight: 540)
                .preferredColorScheme(.dark)
                .tint(library.appearance.accent)
        }
        .defaultSize(width: 1180, height: 800)
        .defaultLaunchBehavior(.presented)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Home") { library.navigate(.home) }.keyboardShortcut("1")
                Button("Search") { library.navigate(.search) }.keyboardShortcut("f")
                Button("Schedule") { library.navigate(.schedule) }.keyboardShortcut("2")
                Button("Downloads") { library.navigate(.downloads) }.keyboardShortcut("d", modifiers: [.command, .shift])
                Button("Settings") { library.navigate(.settings) }.keyboardShortcut(",")
                Button("Modules") { library.navigate(.modules) }.keyboardShortcut("3")
                Toggle("Incognito", isOn: Binding(get: { library.incognito }, set: { library.incognito = $0 }))
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Back") { library.back() }.keyboardShortcut("[")
                    .disabled(!library.canGoBack)
            }
        }
    }
}

extension Font {
    /// Legacy body size mapped onto the system font. Prefer `Font.ui` in new code.
    static func bodyText(_ size: CGFloat) -> Font { .system(size: (size * 0.86).rounded()) }
}
