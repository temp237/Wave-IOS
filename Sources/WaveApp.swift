import SwiftUI

@main
struct WaveApp: App {
    @StateObject private var library: Library
    @StateObject private var player: Player
    @Environment(\.scenePhase) private var phase

    init() {
        let library = Library()
        _library = StateObject(wrappedValue: library)
        _player = StateObject(wrappedValue: Player(library: library))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(library)
                .environmentObject(player)
                .tint(.waveAccent)
                .preferredColorScheme(.dark)
                .onChange(of: phase, initial: true) { _, now in
                    if now == .active { library.appBecameActive() }
                }
        }
    }
}

extension ShapeStyle where Self == Color {
    static var waveAccent: Color { Color(red: 0.655, green: 0.482, blue: 1) }
    static var waveBackground: Color { Color(red: 0.043, green: 0.035, blue: 0.063) }
    static var wavePanel: Color { Color(red: 0.106, green: 0.09, blue: 0.141) }
}
