import SwiftUI

/// The one `Store`. Opened once, on first use.
enum Shared {
    static let opened = Result { try Store() }
    /// The players' iPhones around it.
    static let tabletop = (try? opened.get()).map { Tabletop(store: $0) }
}

@main
struct IgraApp: App {
    @State private var opened = Shared.opened

    var body: some Scene {
        WindowGroup {
            switch opened {
            case .success(let store):
                // The lock reads the store: inside its environment.
                RootView()
                    .modifier(AppLock())
                    .environment(store)
                    .environment(Shared.tabletop)
                    .task { await finishPendingTips() }
            case .failure(let error):
                ContentUnavailableView(
                    "Can't open your data",
                    systemImage: "exclamationmark.triangle",
                    description: Text(verbatim: "\(error)"))
            }
        }
    }
}
