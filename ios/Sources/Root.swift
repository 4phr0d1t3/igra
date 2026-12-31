import SwiftUI
import UIKit

enum Tab: Hashable, CaseIterable {
    /// The game going on.
    case game
    case history, settings

    var title: LocalizedStringKey {
        switch self {
        case .game: "Game"
        case .history: "History"
        case .settings: "Settings"
        }
    }

    var icon: String {
        switch self {
        case .game: "die.face.3"
        case .history: "clock"
        case .settings: "gearshape"
        }
    }
}

/// Pages pushed inside a tab.
enum Page: Hashable {
    /// A finished game, play by play.
    case past(UInt32)
    /// The classic board.
    case places
    /// What another player of the game has.
    case player(UInt8)
    case appColor
    case data
}

/// What opens as a sheet.
enum Sheet: Identifiable, Hashable {
    case newGame(GameKind)
    /// Moves money or resources, from that player if one was touched.
    case transfer(UInt32, UInt8?)
    case note(UInt32)
    /// What someone asks for in a detective's game.
    case rumor(UInt32)
    /// Money or resources with another player, or with the bank. From the
    /// bank's list, `by` is whose it is.
    case deal(Deal, with: UInt8? = nil, by: UInt8? = nil)
    /// A place of the board, and its cards to get out of jail.
    case place(UInt8)
    case jail
    /// Charges or pays the rent of a place.
    case rent(UInt8)
    /// What the bank has for sale, for a player.
    case buy(UInt8)
    /// What a card charges a player for their buildings.
    case repairs(UInt8)
    /// Something ready to propose, as an auction's end.
    case pitch(Pitch)
    /// What is done with resources.
    case give, robber
    case points(UInt8)
    case swap(UInt8)
    case bankrupt
    /// Comes in the game of another iPhone.
    case join
    /// The tip jar.
    case tips

    var id: Self { self }
}

/// Something done with one touch that matters: it is asked first. Nothing
/// else confirms it, as bringing the iPhones close does.
struct Ask {
    let title: String
    var message = ""
    /// What it takes away doesn't come back.
    var removes = false
    /// Where the title itself says to cancel, or to undo, another word.
    var no: LocalizedStringKey = "Cancel"
    let action: () -> Void
}

/// Where the user is: the tab, the pages pushed, the open sheet.
@Observable
final class Nav {
    var tab: Tab = .game
    /// Bumped when a tab is left: it is built again, so it opens at the top.
    var builds: [Tab: Int] = [:]
    private var paths: [Tab: [Page]] = [:]
    var sheet: Sheet?
    /// Asks before finishing the game.
    var finishing = false
    /// What waits for a yes.
    var ask: Ask?
    /// A question of ours is on screen: the other iPhones' wait.
    var asking: Bool { finishing || ask != nil }
    /// The robber's page has been open: it doesn't open again by itself.
    var robberSeen = false
    /// There is room for two columns: a Duo unfolded, or an iPhone lying down.
    var wide = false
    /// iPhone Duo: the system's bars stand on the right, and ours join them
    /// in that column.
    var rail = false
    /// Where its first button starts: under the system's indicators.
    var railTop: CGFloat = 0
    /// Split View on the Duo's left: no column from the system, so one of
    /// our own this wide is kept clear, mirrored on the left (0 otherwise).
    var reserved: CGFloat = 0
    var railOnLeft: Bool { reserved > 0 }

    /// What is on top in the current tab, over its first page.
    var page: Page? { paths[tab]?.last }
    var canGoBack: Bool { page != nil }

    func path(_ tab: Tab) -> Binding<[Page]> {
        // Read here, so the screen that asks is drawn again when it changes.
        let now = paths[tab] ?? []
        return Binding(
            get: { self.paths[tab] ?? now },
            set: { self.paths[tab] = $0 })
    }

    func open(_ page: Page) { paths[tab, default: []].append(page) }

    func back() {
        guard canGoBack else { return }
        paths[tab]?.removeLast()
    }

    func close(_ tab: Tab) { paths[tab] = [] }

    /// Takes back the last play, saying which one it is: it can't be done
    /// again. A detective's sheet is only marked, and touched again.
    func undo(_ game: GameInfo, _ store: Store) {
        let plays = store.plays(game.index)
        guard game.kind != .detective, let last = plays.last else { return store.undo(game.index) }
        ask = Ask(
            title: String(localized: "Undo"), message: last.text(game, store.placeNames), removes: true, no: "Back"
        ) {
            if store.plays(game.index).count == plays.count {
                store.undo(game.index)
            } else {
                // Another iPhone did something meanwhile: it would be that.
                self.askAgain { self.undo(game, store) }
            }
        }
    }

    /// Once the question on screen has gone.
    func askAgain(_ ask: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: ask)
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(\.scenePhase) private var phase
    @State private var nav = Nav()
    @State private var railWidth: CGFloat = 0
    /// The column's width the last time the system gave one: what Split
    /// View on the left keeps clear.
    @AppStorage("railWidth") private var learnedRailWidth: Double = 0
    static let statusShift: CGFloat = 6.5
    /// How far left of the column's middle the system centers its status;
    /// none where there is no status to line up with.
    private var shift: CGFloat { nav.reserved > 0 ? 0 : Self.statusShift }

    var body: some View {
        Group {
            if nav.rail {
                // Every page stays built, and only the current one shows, as
                // in Apple's TabView: switching costs nothing (building a page
                // on release made the rail's animation stutter). A tab left
                // behind is built again, hidden, to open at the top.
                ZStack {
                    ForEach(Tab.allCases, id: \.self) { tab in
                        let shown = tab == nav.tab
                        TabPage(tab: tab)
                            .id(nav.builds[tab, default: 0])
                            .opacity(shown ? 1 : 0)
                            // At once: a fade showed both pages half
                            // transparent, which looked like the app dimming.
                            .animation(nil, value: nav.tab)
                            .allowsHitTesting(shown)
                            .accessibilityHidden(!shown)
                    }
                }
                .safeAreaPadding(.leading, nav.reserved)
                .overlay {
                    // Placed in screen coordinates, centered under the
                    // system's time and indicators, which sit a little left
                    // of the column's middle (measured on the device; iOS
                    // does not report it).
                    GeometryReader { screen in
                        Rail(top: nav.railTop)
                            .frame(width: railWidth, height: screen.size.height)
                            .position(
                                x: nav.railOnLeft ? railWidth / 2 : screen.size.width - railWidth / 2 - shift,
                                y: screen.size.height / 2)
                    }
                    .ignoresSafeArea()
                }
            } else {
                TabLayout()
            }
        }
        .environment(nav)
        .onChange(of: phase, initial: true) { _, now in
            switch now {
            case .active: table.wake()
            case .background: table.pause()
            default: break
            }
        }
        .onChange(of: nav.tab) { left, _ in
            // Once the switch has drawn, so building it again, hidden,
            // does not stutter the rail; not if the user came back already.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                if nav.tab != left {
                    nav.builds[left, default: 0] += 1
                    nav.close(left)
                }
            }
        }
        // Read here, where a change of color redraws the screen.
        .tint(store.accent)
        .background {
            GeometryReader { g in
                Color.clear
                    .onAppear { measure(g.safeAreaInsets, size: g.size) }
                    .onChange(of: g.safeAreaInsets) { _, new in measure(new, size: g.size) }
                    .onChange(of: g.size) { _, new in measure(g.safeAreaInsets, size: new) }
            }
        }
        // With a sheet open, its form says it.
        .modifier(ErrorAlert(active: nav.sheet == nil))
        .modifier(AskAlert(nav: nav, active: nav.sheet == nil))
        .modifier(QuestionAlert(active: nav.sheet == nil && !nav.asking))
        .modifier(KnockAlert(active: nav.sheet == nil && !nav.asking))
        // Who has cards to give back finds out on their iPhone.
        .onChange(of: table.owing && nav.sheet == nil && !nav.robberSeen, initial: true) { _, now in
            guard now else { return }
            Task {
                // Once a sheet that was open has gone.
                try? await Task.sleep(for: .milliseconds(600))
                if table.owing && nav.sheet == nil && !nav.robberSeen { nav.sheet = .robber }
            }
        }
        .onChange(of: table.robber == nil) { _, now in if now { nav.robberSeen = false } }
        .sheet(item: $nav.sheet) { sheet in
            SheetView(sheet: sheet)
                .modifier(AskAlert(nav: nav))
                .modifier(QuestionAlert(active: !nav.asking))
                .modifier(KnockAlert(active: !nav.asking))
                .safeAreaPadding(.leading, nav.reserved)
                .environment(nav)
                .tint(store.accent)
        }
    }

    /// Where the system's time and indicators end in the column, from the
    /// top of the screen: the lower of what iOS reports for its status bar
    /// and the bottom measured on the device (unfolded, the column has no
    /// Dynamic Island above them). Unfolded, iOS reports a bar that ends
    /// above the wifi, so its value alone is not enough.
    private static func statusBottom(screenWidth: CGFloat) -> CGFloat {
        // Unfolded screenshots are at about 2x, folded ones at 3x.
        let measured: CGFloat = screenWidth >= 600 ? 112 : 157
        let scene = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
        if let frame = scene?.statusBarManager?.statusBarFrame,
           frame.height > 0, frame.width > 0, frame.width < screenWidth / 3 {
            return max(frame.maxY, measured)
        }
        return measured
    }

    /// The rail goes where the safe area is wider on the right than on the
    /// left: the Dynamic Island standing on the right side.
    ///
    /// In Split View on the left of the Duo the system gives no column (its
    /// status is on the other app's side): the app keeps one as wide as the
    /// last it had, and the same layout as on the right.
    private func measure(_ insets: EdgeInsets, size: CGSize) {
        let window = size.width + insets.leading + insets.trailing
        let systemColumn = insets.trailing > insets.leading + 8
        let leftSplit = !systemColumn && learnedRailWidth > 0 && Self.windowEndsBeforeScreen()
        if systemColumn { learnedRailWidth = Double(insets.trailing) }
        nav.wide = window >= 600
        railWidth = systemColumn ? insets.trailing : leftSplit ? CGFloat(learnedRailWidth) : 0
        nav.reserved = leftSplit ? railWidth : 0
        nav.rail = systemColumn || leftSplit
        // As on the right: the whole screen's width tells folded from not.
        nav.railTop = Self.statusBottom(screenWidth: Self.screenWidth ?? window) + 14
    }

    private static var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first
    }

    private static var screenWidth: CGFloat? { scene?.screen.bounds.width }

    /// The app's window stops short of the screen's right edge: Split View,
    /// with the app on the left.
    private static func windowEndsBeforeScreen() -> Bool {
        guard let scene, let window = scene.windows.first else { return false }
        let frame = window.convert(window.bounds, to: scene.screen.coordinateSpace)
        return frame.maxX < scene.screen.bounds.width - 1
    }
}

/// Apple's tab bar, at the bottom.
struct TabLayout: View {
    @Environment(Nav.self) private var nav

    var body: some View {
        @Bindable var nav = nav
        TabView(selection: $nav.tab) {
            ForEach(Tab.allCases, id: \.self) { tab in
                TabPage(tab: tab)
                    .id(nav.builds[tab, default: 0])
                    .tabItem { Label(tab.title, systemImage: tab.icon) }
                    .tag(tab)
            }
        }
    }
}

struct TabPage: View {
    let tab: Tab

    var body: some View {
        switch tab {
        case .game: GameView()
        case .history: HistoryView()
        case .settings: SettingsView()
        }
    }
}

/// The right column on iPhone Duo: what applies to the page, right under
/// the system's indicators, and the tabs at the bottom. Sizes match the
/// system's own buttons in that column.
struct Rail: View {
    @Environment(Store.self) private var store
    @Environment(Tabletop.self) private var table
    @Environment(Nav.self) private var nav
    /// Where the first button starts, from the top of the screen.
    let top: CGFloat

    var body: some View {
        VStack(spacing: 12) {
            if nav.tab == .settings && nav.page == nil {
                RoundButton(systemImage: "heart.fill", label: "Support Igra", tint: Look.pink) { nav.sheet = .tips }
            }
            if nav.canGoBack {
                RoundButton(systemImage: "chevron.left", label: "Back") { nav.back() }
            }
            page
            Spacer(minLength: 0)
            RailTabs()
        }
        // From the screen's edges.
        .padding(.top, top)
        .padding(.bottom, 38)
        .animation(.default, value: nav.page)
        // The page's own buttons, as it changes.
        .animation(.default, value: nav.tab)
    }

    /// What the page on screen adds or changes.
    @ViewBuilder
    private var page: some View {
        if nav.tab == .game && nav.page == nil {
            if let game = store.current {
                if game.kind == .detective {
                    RoundButton(systemImage: "questionmark.bubble", label: "Rumor") { nav.sheet = .rumor(game.index) }
                }
                RoundButton(systemImage: "arrow.uturn.backward", label: "Undo") { nav.undo(game, store) }
                    .disabled(store.plays(game.index).isEmpty)
                RoundMenu(systemImage: "ellipsis", label: "More") { GameMenu(game: game) }
            } else if let game = table.joined {
                if !game.over { RoundMenu(systemImage: "ellipsis", label: "More") { GuestMenu() } }
            }
        }
    }
}

/// The tabs, as icons. A tap picks one. Holding the thumb on them lifts the
/// bar and a glass lens follows the finger, picking where it is let go;
/// held still for most of a second, each name shows under its icon.
///
/// The selection is a circle with the same margin on every side, so the
/// bar's round ends are concentric with it.
struct RailTabs: View {
    @Environment(Store.self) private var store
    @Environment(Nav.self) private var nav
    @State private var pressing = false
    @State private var hovered: Tab?
    @State private var showLabels = false
    @State private var hold: Task<Void, Never>?
    /// One tick per haptic: the touch, then each tab the finger moves to.
    @State private var ticks = 0

    /// The selection circle; the bar is this plus the margin on each side:
    /// as wide as the system's buttons in this column.
    private let item: CGFloat = 42
    private let margin: CGFloat = 3
    private let gap: CGFloat = 8
    private let tabs = Tab.allCases
    private let spring = Animation.spring(response: 0.35, dampingFraction: 0.75)

    private var itemHeight: CGFloat { showLabels ? 58 : item }
    private var pitch: CGFloat { itemHeight + gap }

    var body: some View {
        let current = hovered ?? nav.tab
        let y = CGFloat(tabs.firstIndex(of: current) ?? 0) * pitch
        ZStack(alignment: .top) {
            if !pressing {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: item, height: itemHeight)
                    .offset(y: y)
                    .transition(.opacity)
            }
            VStack(spacing: gap) {
                ForEach(tabs, id: \.self) { tab in
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .symbolVariant(tab == nav.tab ? .fill : .none)
                            .font(.title3)
                        if showLabels {
                            Text(tab.title)
                                .font(.caption2.weight(.semibold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                                .transition(.opacity.combined(with: .scale(scale: 0.6, anchor: .top)))
                        }
                    }
                    .foregroundStyle(tab == current ? store.accent : Color.primary)
                    .frame(width: item, height: itemHeight)
                }
            }
            if pressing {
                // Past the selection by the same amount on every side.
                Lens()
                    .frame(width: item + 12, height: itemHeight + 12)
                    .offset(y: y - 6)
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.8)))
            }
        }
        .padding(margin)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if !pressing {
                        ticks += 1
                        withAnimation(spring) { pressing = true }
                        hold = Task {
                            try? await Task.sleep(for: .milliseconds(800))
                            if !Task.isCancelled && pressing {
                                withAnimation(spring) { showLabels = true }
                            }
                        }
                    }
                    let under = tab(at: drag.location.y)
                    if under != hovered {
                        if hovered != nil { ticks += 1 }
                        withAnimation(spring) { hovered = under }
                    }
                }
                .onEnded { drag in
                    hold?.cancel()
                    // Let go far to the left: changed their mind.
                    let picked = drag.location.x > -item ? tab(at: drag.location.y) : nav.tab
                    // The page switches at once; the rail springs back.
                    var now = Transaction()
                    now.disablesAnimations = true
                    withTransaction(now) { nav.tab = picked }
                    withAnimation(spring) {
                        pressing = false
                        hovered = nil
                        showLabels = false
                    }
                })
        // Not interactive: the press is handled here, and the system's own
        // bounce fought with it on release.
        .glass(Capsule(), interactive: false)
        .scaleEffect(pressing ? 1.06 : 1)
        .sensoryFeedback(.selection, trigger: ticks)
        .accessibilityElement(children: .ignore)
        .accessibilityRepresentation {
            VStack {
                ForEach(tabs, id: \.self) { tab in
                    Button(tab.title) { nav.tab = tab }
                        .accessibilityAddTraits(tab == nav.tab ? .isSelected : [])
                }
            }
        }
    }

    private func tab(at y: CGFloat) -> Tab {
        let i = Int(((y - margin + gap / 2) / pitch).rounded(.down))
        return tabs[min(max(i, 0), tabs.count - 1)]
    }
}

/// The selection while the thumb is down: clear glass over the icons.
struct Lens: View {
    var body: some View {
        if #available(iOS 26, *) {
            Color.clear.glassEffect(.clear, in: Capsule())
        } else {
            Capsule().fill(.ultraThinMaterial)
        }
    }
}

/// A round glass button, as big as the system's own in the Duo's column.
struct RoundButton: View {
    static let size: CGFloat = 48

    let systemImage: String
    let label: LocalizedStringKey
    /// Filled with this color and a white icon: green saves, red removes.
    var tint: Color?
    /// The icon's color, if not the usual one.
    var ink: Color?
    /// The system's by default; bigger for what is done most.
    var size: CGFloat = RoundButton.size
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Glyph(name: systemImage, size: size)
                .foregroundStyle(ink ?? (tint == nil ? Color.primary : Color.white))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glass(Circle(), tint: tint)
        .accessibilityLabel(Text(label))
    }
}

/// A menu, looking as a `RoundButton`.
struct RoundMenu<Items: View>: View {
    let systemImage: String
    let label: LocalizedStringKey
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Glyph(name: systemImage, size: RoundButton.size)
                .foregroundStyle(Color.primary)
                .frame(width: RoundButton.size, height: RoundButton.size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glass(Circle())
        .accessibilityLabel(Text(label))
    }
}

extension View {
    /// Liquid Glass on iOS 26, a blurred material before it.
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, interactive: Bool = true, tint: Color? = nil) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(tint).interactive(interactive), in: shape)
        } else if let tint {
            background(tint, in: shape)
        } else {
            background(.regularMaterial, in: shape)
        }
    }
}

/// A page pushed over a tab's first one.
struct PageView: View {
    @Environment(Nav.self) private var nav
    let page: Page

    var body: some View {
        Group {
            switch page {
            case .past(let game): PastGamePage(index: game)
            case .places: PlacesPage()
            case .player(let seat): PlayerPage(seat: seat)
            case .appColor: AccentPage()
            case .data: DataPage()
            }
        }
        // On the Duo it is in the column.
        .navigationBarBackButtonHidden(nav.rail)
    }
}

extension View {
    /// The pages any tab can push.
    func pages() -> some View {
        navigationDestination(for: Page.self) { PageView(page: $0) }
    }
}

struct SheetView: View {
    @Environment(Nav.self) private var nav
    let sheet: Sheet

    var body: some View {
        NavigationStack {
            switch sheet {
            case .newGame(let kind): NewGameForm(kind: kind)
            case .transfer(let game, let from): TransferForm(index: game, from: from)
            case .note(let game): NoteForm(index: game)
            case .rumor(let game): RumorForm(index: game)
            case .deal(let deal, let with, let by): DealForm(deal: deal, with: with, by: by)
            case .place(let place): PlaceView(place: place)
            case .jail: JailView()
            case .rent(let place): RentView(place: place).closeButton { nav.sheet = nil }
            case .buy(let seat): BuyView(seat: seat)
            case .repairs(let seat): RepairsView(seat: seat)
            case .pitch(let pitch): WhoPage(pitch: pitch).closeButton { nav.sheet = nil }
            case .give: GiveView()
            case .points(let seat): PointsView(seat: seat)
            case .swap(let seat): SwapView(seat: seat)
            case .robber: RobberView()
            case .bankrupt: BankruptView()
            case .join: JoinView()
            case .tips: TipsView()
            }
        }
    }
}

/// What is asked before doing it (`Nav.ask`).
struct AskAlert: ViewModifier {
    let nav: Nav
    var active = true

    func body(content: Content) -> some View {
        content.alert(
            Text(verbatim: nav.ask?.title ?? ""),
            isPresented: Binding(get: { active && nav.ask != nil }, set: { if !$0 && active { nav.ask = nil } }),
            presenting: nav.ask
        ) { ask in
            Button(ask.no, role: .cancel) {}
            Button("Confirm", role: ask.removes ? .destructive : nil, action: ask.action)
        } message: { ask in
            if !ask.message.isEmpty { Text(verbatim: ask.message) }
        }
    }
}

/// What could not be saved or deleted, said once for the whole app.
struct ErrorAlert: ViewModifier {
    @Environment(Store.self) private var store
    var active = true

    func body(content: Content) -> some View {
        content.alert(
            "Can't save",
            isPresented: Binding(
                get: { active && store.error != nil },
                set: { if !$0 && active { store.error = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.error ?? "")
        }
    }
}
