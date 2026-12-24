import SwiftUI
import AppKit
import ServiceManagement

/// Sidebar sections of the main window.
enum MainSection: String, CaseIterable, Identifiable {
    case graphs, projects, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .graphs: return L10n.t("section.graphs")
        case .projects: return L10n.t("section.projects")
        case .settings: return L10n.t("settings.headline")
        }
    }
    var symbol: String {
        switch self {
        case .graphs: return "chart.bar"
        case .projects: return "folder"
        case .settings: return "slider.horizontal.3"
        }
    }
}

/// Liquid glass card on macOS 26+, material fallback before (same pattern as
/// kapitsa's NativeGlassCard). `.clear` is the most transparent glass variant
/// (Glass has no opacity knob in the macOS 26 SDK), so the card lets the
/// wallpaper through; before macOS 26 the thinnest material does the same.
struct GlassCard: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.clear, in: RoundedRectangle(cornerRadius: 18))
        } else {
            content.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        }
    }
}

/// Big stat card at the top of a section, like kapitsa's MetricCard.
struct MetricCard: View {
    let title: String
    let value: String
    let subtitle: String
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.callout).foregroundStyle(.secondary)
            Text(value).font(.system(.title, design: .rounded).weight(.semibold)).monospacedDigit()
            Text(subtitle).font(.caption).foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(GlassCard())
    }
}

/// Brings the main window forward after `openWindow(id: "main")`: opening an
/// existing SwiftUI scene need not make its NSWindow key while the menu bar
/// panel has focus (same pattern as kapitsa's DesktopWindowFocus).
enum MainWindowFocus {
    static let identifier = NSUserInterfaceItemIdentifier("miaou-main")

    @MainActor static func activate() {
        DispatchQueue.main.async {
            NSApplication.shared.windows.first { $0.identifier == identifier }?.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
        }
    }
}

/// Tags the hosting NSWindow with `MainWindowFocus.identifier`.
struct MainWindowMarker: NSViewRepresentable {
    final class Anchor: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.identifier = MainWindowFocus.identifier
        }
    }
    func makeNSView(context: Context) -> Anchor { Anchor() }
    func updateNSView(_ nsView: Anchor, context: Context) {}
}

/// The main window: native sidebar + detail with graphs (metric cards, chart,
/// tables) and settings. The menu bar panel keeps the budget, today and the
/// active sessions.
struct MainWindow: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("barMode") private var barModeRaw: String = BarMode.percent.rawValue
    @AppStorage("barIcon") private var barIconRaw: String = BarIconStyle.logo.rawValue
    @AppStorage("chatonColor") private var chatonColorRaw: String = ChatonColorMode.session.rawValue
    @AppStorage("barAnimation") private var barAnimationRaw: String = ChatonAnimationMode.session.rawValue
    @AppStorage("showInMenuBar") private var showInMenuBar = true
    @AppStorage("showInDock") private var showInDock: Bool = true
    @AppStorage("desktopPetEnabled") private var desktopPetEnabled = false
    @AppStorage("desktopPetScreens") private var desktopPetScreensRaw = DesktopPetScreenMode.primary.rawValue
    @AppStorage("desktopPetSize") private var desktopPetSizeRaw = DesktopPetSize.medium.rawValue
    @AppStorage("desktopPetPet") private var desktopPetPetRaw = BarPet.chaton.rawValue
    @AppStorage(DesktopPetLove.countKey) private var desktopPetLoveRecord = Data()
    @AppStorage(DesktopPetReminderFrequency.storageKey) private var desktopPetReminderRaw =
        DesktopPetReminderFrequency.daily.rawValue
    // Santa hat on the desktop cat, off by default.
    @AppStorage("desktopPetSantaHat") private var desktopPetSantaHat = false
    @AppStorage("desktopPetSpeechEnabled") private var desktopPetSpeechEnabled = false
    @AppStorage("desktopPetAnimation") private var desktopPetAnimationRaw = ChatonAnimationMode.session.rawValue
    @AppStorage("desktopPetColorMode") private var desktopPetColorModeRaw = ChatonColorMode.session.rawValue
    // Store transparency to preserve the existing appearance; the slider shows glass intensity.
    @AppStorage("desktopPetGlassTransparency") private var desktopPetGlassTransparency = 0.0
    // The speech bubble keeps its glass by default; this slider tunes it.
    @AppStorage("desktopPetSpeechGlassTransparency") private var desktopPetSpeechGlassTransparency = 0.0
    // Vertical offset from the screen's bottom edge, per screen kind;
    // negative sinks the cat.
    @AppStorage("desktopPetBottomOffsetBuiltIn") private var desktopPetBottomOffsetBuiltIn = 0.0
    @AppStorage("desktopPetBottomOffsetExternal") private var desktopPetBottomOffsetExternal = 0.0
    // Walking speed in points per second.
    @AppStorage("desktopPetSpeed") private var desktopPetSpeed = Double(DesktopPetMotion.walkingSpeed)
    // What the cat does when the last session ends.
    @AppStorage("desktopPetSleepMode") private var desktopPetSleepModeRaw = DesktopPetSleepMode.edge.rawValue
    // Snow over the whole screen, off by default.
    @AppStorage("snowEnabled") private var snowEnabled = false
    @AppStorage("snowIntensity") private var effectStep = EffectStep.default.rawValue
    @AppStorage("snowScreens") private var snowScreensRaw = DesktopPetScreenMode.primary.rawValue
    @AppStorage(SnowSettings.sleighEnabledKey) private var sleighEnabled = SnowSettings.defaultSleighEnabled
    @AppStorage("effectsOnFullScreen") private var effectsOnFullScreen = false
    // The snow counters, in real units as each screen converted them.
    // State fed by the store, not @AppStorage: the store writes a file and
    // posts its own notification, so the animation loop never touches
    // UserDefaults.
    @State private var snowStatCatMeters = 0.0
    @State private var snowStatPointerMeters = 0.0
    @State private var snowStatAutoMeters = 0.0
    @State private var snowStatFallenCm = 0.0
    @AppStorage("analyticsTab") private var analyticsTab: String = "daily"
    @AppStorage("language") private var languageRaw: String = "system"
    @AppStorage(UpdateChecker.automaticKey) private var checkForUpdates = true
    @ObservedObject private var updates = UpdateChecker.shared
    @State private var loginError: String?
    @State private var section: MainSection? = .graphs
    @State private var sessionSelection: String?
    @State private var season = Season.effective()

    private var barMode: BarMode {
        BarMode(rawValue: barModeRaw) ?? .percent
    }

    private var barIcon: BarIconStyle {
        BarIconStyle(rawValue: barIconRaw) ?? .logo
    }

    /// App version from the bundle plist, stamped by `make app` from the
    /// CLI's Cargo.toml version. "dev" when run via `swift run`.
    private var appVersion: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "dev"
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $section) {
                ForEach(MainSection.allCases, id: \.self) { item in
                    Button {
                        section = item
                    } label: {
                        Label(item.title, systemImage: item.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    .tag(Optional(item))
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 6) {
                    if let refreshed = model.lastRefresh {
                        Text(refreshed.formatted(date: .omitted, time: .standard))
                    }
                    Spacer()
                    Text(L10n.t("version.display", appVersion))
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(16)
            }
        } detail: {
            VStack(spacing: 0) {
                if let error = model.lastError {
                    VStack(alignment: .leading, spacing: 2) {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.red)
                        Text(L10n.t("installed.question"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.orange.opacity(0.12))
                }
                if let dashboard = model.dashboard {
                    content(dashboard)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationTitle((section ?? .graphs).title)
            .toolbar {
                ToolbarItemGroup {
                    Button(L10n.t("refresh.button"), systemImage: "arrow.clockwise") {
                        model.refresh()
                    }
                    .help(L10n.t("refresh.button"))
                }
            }
        }
        .frame(minWidth: 560, minHeight: 480)
        .background(MainWindowMarker())
        .onAppear {
            season = Season.effective()
            model.refresh()
            reloadSnowStats()
        }
        .onReceive(Season.calendarChanges.merge(with:
            NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
                .receive(on: RunLoop.main)
        )) { _ in
            season = Season.effective()
        }
        .onReceive(NotificationCenter.default.publisher(for: SnowStatsStore.didChange)) { _ in
            reloadSnowStats()
        }
        .onChange(of: languageRaw) { _ in model.publishWidget() }
    }

    @ViewBuilder private func content(_ dashboard: DashboardReport) -> some View {
        switch section ?? .graphs {
        case .graphs:
            graphsSection(dashboard)
        case .projects:
            projectsSection(dashboard)
        case .settings:
            // A Form scrolls itself.
            settingsForm
                .padding(20)
        }
    }

    // MARK: - Graphs

    private func graphsSection(_ dashboard: DashboardReport) -> some View {
        // No ScrollView around the tables: a Table needs a bounded height to
        // render rows and scrolls natively inside the detail pane.
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                MetricCard(
                    title: L10n.t("metric.month"),
                    value: dashboard.budgetStatus.usedUsd.map { String(format: "%.2f %@", $0, dashboard.currency) } ?? "—",
                    subtitle: dashboard.budgetStatus.budget.effectiveUsd.map {
                        L10n.t("metric.month.sub", $0, dashboard.currency)
                    } ?? L10n.t("metric.month.sub.none"),
                    symbol: "eurosign.circle")
                MetricCard(
                    title: L10n.t("today.headline"),
                    value: formatTokens(Double(dashboard.todayTotals.totalTokens)),
                    subtitle: L10n.t("metric.today.sub", dashboard.todayTotals.requests),
                    symbol: "bolt.circle")
                MetricCard(
                    title: L10n.t("metric.active"),
                    value: "\(dashboard.liveSessions.count)",
                    subtitle: L10n.t("metric.active.sub"),
                    symbol: "circle.fill")
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            if !dashboard.liveSessions.isEmpty {
                LiveSessionsFold(dashboard: dashboard)
                    .padding(.horizontal, 24)
            }

            Picker("", selection: $analyticsTab) {
                Text(L10n.t("tab.daily")).tag("daily")
                Text(L10n.t("tab.monthly")).tag("monthly")
                Text(L10n.t("tab.sessions")).tag("sessions")
                Text(L10n.t("tab.models")).tag("models")
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 24)

            Group {
                switch analyticsTab {
                case "monthly":
                    monthlyTable(dashboard)
                case "sessions":
                    sessionsTable(dashboard)
                case "models":
                    ModelsTabView(dashboard: dashboard)
                default:
                    ScrollView {
                        DailyChartView(days: dashboard.daily.suffix(14), height: 260)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func monthlyTable(_ dashboard: DashboardReport) -> some View {
        Table(dashboard.monthly.sorted { $0.key > $1.key }) {
            TableColumn(L10n.t("col.month")) { row in Text(row.key) }
            TableColumn(L10n.t("col.requests")) { row in Text("\(row.requests)") }
            TableColumn(L10n.t("col.tokens")) { row in Text(formatTokens(Double(row.totalTokens))).monospacedDigit() }
            TableColumn(L10n.t("col.cost")) { row in
                if let cost = row.costUsd {
                    Text(String(format: "%.2f %@", cost, dashboard.currency)).monospacedDigit()
                }
            }
        }
        .padding(8)
    }

    private func sessionsTable(_ dashboard: DashboardReport) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Table(dashboard.sessions, selection: $sessionSelection) {
                TableColumn(L10n.t("col.session")) { s in
                    Text(s.subagent ? "\(s.shortId)*" : s.shortId).monospaced()
                }.width(min: 90, ideal: 110)
                TableColumn(L10n.t("col.project")) { s in Text(s.project) }
                    .width(min: 140, ideal: 220)
                TableColumn(L10n.t("col.requests")) { s in Text("\(s.requests)") }
                TableColumn(L10n.t("col.tokens")) { s in
                    Text(formatTokens(Double(s.totalTokens))).monospacedDigit()
                }
                TableColumn(L10n.t("col.cost")) { s in
                    if let cost = s.costUsd {
                        Text(String(format: "%.2f %@", cost, dashboard.currency)).monospacedDigit()
                    }
                }
            }
            if let selected = dashboard.sessions.first(where: { $0.sessionId == sessionSelection }) {
                Divider()
                sessionInspector(selected, currency: dashboard.currency)
                    .padding(16)
            }
        }
        .padding(8)
    }

    /// Native inspector for the selected session row: full metadata and a
    /// copy button for the id.
    private func sessionInspector(_ row: SessionRow, currency: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title ?? row.shortId).font(.title3.weight(.semibold))
                    HStack(spacing: 4) {
                        Text(L10n.t("sessions.detail.id")).font(.caption).foregroundStyle(.secondary)
                        CopyIdButton(sessionId: row.sessionId)
                    }
                }
                Spacer()
                if row.isActive {
                    Label(L10n.t("sessions.detail.live"), systemImage: "circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
            sessionDetail(L10n.t("sessions.detail.project"), row.project)
            sessionDetail(L10n.t("sessions.detail.title_source"), row.titleSource ?? "auto")
            if let startedMs = row.startedMs {
                sessionDetail(L10n.t("sessions.detail.started"), sessionDateTime(startedMs))
            }
            sessionDetail(L10n.t("sessions.detail.usage"),
                          L10n.t("row.req_tok", row.requests, formatTokens(Double(row.totalTokens))))
            if let cost = row.costUsd {
                sessionDetail(L10n.t("sessions.detail.cost"), String(format: "%.2f %@", cost, currency))
            }
            if row.subagent {
                Text(L10n.t("sessions.detail.subagent")).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Projects

    private func projectsSection(_ dashboard: DashboardReport) -> some View {
        let total = dashboard.projects.map { $0.totalTokens }.reduce(0, +)
        // No ScrollView around the Table: it needs a bounded height and
        // scrolls natively inside the detail pane.
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                MetricCard(
                    title: L10n.t("section.projects"),
                    value: "\(dashboard.projects.count)",
                    subtitle: L10n.t("metric.projects.sub", formatTokens(Double(total))),
                    symbol: "folder")
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            Table(dashboard.projects.sorted { $0.totalTokens > $1.totalTokens }) {
                TableColumn(L10n.t("col.project")) { row in
                    Text(row.key).fontWeight(.medium)
                }.width(min: 200, ideal: 320)
                TableColumn(L10n.t("col.remote")) { row in
                    Text(row.remote ?? "")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }.width(min: 140, ideal: 220)
                TableColumn(L10n.t("col.worktree")) { row in
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(row.worktrees ?? [], id: \.self) { path in
                            Text((path as NSString).lastPathComponent).fontWeight(.medium)
                            Text(path).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }.width(min: 140, ideal: 220)
                TableColumn(L10n.t("col.share")) { row in
                    let share = total > 0 ? Double(row.totalTokens) / Double(total) * 100 : 0
                    Text(String(format: "%.0f%%", share)).monospacedDigit()
                }.width(min: 70, ideal: 90)
                TableColumn(L10n.t("col.tokens")) { row in
                    Text(formatTokens(Double(row.totalTokens))).monospacedDigit()
                }.width(min: 110, ideal: 140)
                TableColumn("") { row in
                    ProgressView(value: Double(row.totalTokens), total: Double(max(total, 1)))
                        .frame(width: 120)
                }.width(min: 130, ideal: 150)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    // MARK: - Settings

    /// Idiomatic settings, kapitsa style: a grouped Form with a header card,
    /// labeled rows (label left, control right) and a reset footer.
    private var settingsForm: some View {
        Form {
            Section {
                HStack {
                    Image(nsImage: MistralIcon.image(style: .logo, live: false, colorMode: .color))
                        .resizable().scaledToFit().frame(width: 28, height: 28)
                    Text("Miaou").font(.system(.title3, design: .rounded).weight(.bold))
                    Spacer()
                    Text(L10n.t("version.display", appVersion))
                        .font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Text(L10n.t("settings.tagline")).foregroundStyle(.secondary)
            }
            if model.hasForcedIdleSessions {
                Section(L10n.t("metric.active")) {
                    Button(L10n.t("sessions.restore_detection")) {
                        model.restoreAutomaticDetection()
                    }
                }
            }
            Section(L10n.t("settings.section.bar")) {
                Toggle(L10n.t("bar.toggle"), isOn: $showInMenuBar)
                Picker(L10n.t("bar.picker"), selection: Binding(
                    get: { barModeRaw },
                    set: { raw in
                        barModeRaw = raw
                        // A bar without text needs its icon.
                        if BarMode(rawValue: raw) == BarMode.none, barIcon == .none {
                            barIconRaw = BarIconStyle.logo.rawValue
                        }
                    }
                )) {
                    ForEach(BarMode.allCases) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("barMode-\(languageRaw)")
                .disabled(!showInMenuBar)
                // The icon style covers "no icon": no separate switch.
                Toggle(L10n.t("dock.toggle"), isOn: $showInDock)
                Toggle(L10n.t("login.toggle"), isOn: Binding(
                    get: { SMAppService.mainApp.status == .enabled },
                    set: { enabled in
                        do {
                            if enabled {
                                try SMAppService.mainApp.register()
                            } else {
                                try SMAppService.mainApp.unregister()
                            }
                            loginError = nil
                        } catch {
                            loginError = error.localizedDescription
                        }
                    }
                ))
                Picker(L10n.t("settings.language"), selection: $languageRaw) {
                    Text(L10n.t("language.system")).tag("system")
                    Text(L10n.t("language.french")).tag("fr")
                    Text(L10n.t("language.english")).tag("en")
                }
                .pickerStyle(.menu)
                if let loginError {
                    Text(loginError).foregroundStyle(.red)
                }
            }
            Section(L10n.t("icon.headline")) {
                Picker(L10n.t("icon.style"), selection: $barIconRaw) {
                    ForEach(BarIconStyle.allCases) { style in
                        Text(style.label).tag(style.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("iconStyle-\(languageRaw)")
                Picker(L10n.t("colorMode.picker"), selection: $chatonColorRaw) {
                    ForEach(ChatonColorMode.allCases) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("colorMode-\(languageRaw)")
                // When the menu bar pet animates: always, or only while a
                // Vibe session is live. Only meaningful with a pet icon.
                Picker(L10n.t("widget.chaton.mode"), selection: $barAnimationRaw) {
                    ForEach(ChatonAnimationMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("barAnimation-\(languageRaw)")
                .disabled(barIcon == .logo || barIcon == .none)
            }
            Section(L10n.t("desktopPet.headline")) {
                Toggle(L10n.t("desktopPet.toggle"), isOn: $desktopPetEnabled)
                desktopPetLoveSettings
                Picker(L10n.t("desktopPet.screen"), selection: $desktopPetScreensRaw) {
                    ForEach(DesktopPetScreenMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("desktopPetScreens-\(languageRaw)")
                .disabled(!desktopPetEnabled)
                Picker(L10n.t("desktopPet.size"), selection: $desktopPetSizeRaw) {
                    ForEach(DesktopPetSize.allCases, id: \.rawValue) { size in
                        Text(size.label).tag(size.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("desktopPetSize-\(languageRaw)")
                .disabled(!desktopPetEnabled)
                Picker(L10n.t("desktopPet.pet"), selection: $desktopPetPetRaw) {
                    ForEach(BarPet.allCases) { pet in
                        Text(pet.label).tag(pet.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("desktopPetPet-\(languageRaw)")
                .disabled(!desktopPetEnabled)
                if let accessory = season.accessoryToggle {
                    Toggle(accessory, isOn: $desktopPetSantaHat)
                        .disabled(!desktopPetEnabled)
                }
                Picker(L10n.t("widget.chaton.mode"), selection: $desktopPetAnimationRaw) {
                    ForEach(ChatonAnimationMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("desktopPetAnimation-\(languageRaw)")
                .disabled(!desktopPetEnabled)
                Picker(L10n.t("desktopPet.sleepMode"), selection: $desktopPetSleepModeRaw) {
                    ForEach(DesktopPetSleepMode.allCases, id: \.rawValue) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("desktopPetSleepMode-\(languageRaw)")
                .disabled(!desktopPetEnabled)
                Picker(L10n.t("colorMode.picker"), selection: $desktopPetColorModeRaw) {
                    ForEach(ChatonColorMode.allCases) { mode in
                        Text(mode.label).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.menu)
                .id("desktopPetColorMode-\(languageRaw)")
                .disabled(!desktopPetEnabled)
                Toggle(L10n.t("desktopPet.speech"), isOn: $desktopPetSpeechEnabled)
                    .disabled(!desktopPetEnabled)
                Text(L10n.t("desktopPet.speech.description"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("desktopPet.speechGlassIntensity"))
                        Spacer()
                        Text(1 - desktopPetSpeechGlassTransparency,
                             format: .percent.precision(.fractionLength(0)).locale(L10n.locale))
                            .monospacedDigit()
                    }
                    Slider(value: Binding(
                        get: { 1 - desktopPetSpeechGlassTransparency },
                        set: { desktopPetSpeechGlassTransparency = 1 - $0 }
                    ), in: 0...1, step: 0.01) {
                        Text(L10n.t("desktopPet.speechGlassIntensity"))
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(1 - desktopPetSpeechGlassTransparency,
                                             format: .percent.precision(.fractionLength(0)).locale(L10n.locale)))
                    HStack {
                        Text(L10n.t("desktopPet.glassHidden"))
                        Spacer()
                        Text(L10n.t("desktopPet.glassMaximum"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .disabled(!desktopPetEnabled || !desktopPetSpeechEnabled)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("desktopPet.glassIntensity"))
                        Spacer()
                        Text(1 - desktopPetGlassTransparency,
                             format: .percent.precision(.fractionLength(0)).locale(L10n.locale))
                            .monospacedDigit()
                    }
                    Slider(value: Binding(
                        get: { 1 - desktopPetGlassTransparency },
                        set: { desktopPetGlassTransparency = 1 - $0 }
                    ), in: 0...1, step: 0.01) {
                        Text(L10n.t("desktopPet.glassIntensity"))
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(1 - desktopPetGlassTransparency,
                                             format: .percent.precision(.fractionLength(0)).locale(L10n.locale)))
                    HStack {
                        Text(L10n.t("desktopPet.glassHidden"))
                        Spacer()
                        Text(L10n.t("desktopPet.glassMaximum"))
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .disabled(!desktopPetEnabled)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("desktopPet.bottomOffsetBuiltIn"))
                        Spacer()
                        Text(desktopPetBottomOffsetBuiltIn,
                             format: .number.precision(.fractionLength(0...1)).locale(L10n.locale))
                            .monospacedDigit()
                    }
                    Slider(value: $desktopPetBottomOffsetBuiltIn, in: -10...10, step: 0.5) {
                        Text(L10n.t("desktopPet.bottomOffsetBuiltIn"))
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(desktopPetBottomOffsetBuiltIn,
                                             format: .number.precision(.fractionLength(0...1)).locale(L10n.locale)))
                    HStack {
                        Text("-10")
                        Spacer()
                        Text("+10")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .disabled(!desktopPetEnabled)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("desktopPet.bottomOffsetExternal"))
                        Spacer()
                        Text(desktopPetBottomOffsetExternal,
                             format: .number.precision(.fractionLength(0...1)).locale(L10n.locale))
                            .monospacedDigit()
                    }
                    Slider(value: $desktopPetBottomOffsetExternal, in: -10...10, step: 0.5) {
                        Text(L10n.t("desktopPet.bottomOffsetExternal"))
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(desktopPetBottomOffsetExternal,
                                             format: .number.precision(.fractionLength(0...1)).locale(L10n.locale)))
                    HStack {
                        Text("-10")
                        Spacer()
                        Text("+10")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .disabled(!desktopPetEnabled)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(L10n.t("desktopPet.speed"))
                        Spacer()
                        Text(desktopPetSpeed,
                             format: .number.precision(.fractionLength(0)).locale(L10n.locale))
                            .monospacedDigit()
                    }
                    Slider(value: $desktopPetSpeed, in: 10...120, step: 1) {
                        Text(L10n.t("desktopPet.speed"))
                    }
                    .labelsHidden()
                    .accessibilityValue(Text(desktopPetSpeed,
                                             format: .number.precision(.fractionLength(0)).locale(L10n.locale)))
                    HStack {
                        Text("10")
                        Spacer()
                        Text("120")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .disabled(!desktopPetEnabled)
                Text(L10n.t("desktopPet.description"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if season.hasVisibleEffect {
                Section(season.title) {
                    Toggle(season.toggle, isOn: $snowEnabled)
                    Picker(L10n.t("season.intensity"), selection: $effectStep) {
                        ForEach(EffectStep.allCases) { step in
                            Text(step.label).tag(step.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .id("snowIntensity-\(languageRaw)")
                    .disabled(!snowEnabled)
                    Picker(L10n.t("desktopPet.screen"), selection: $snowScreensRaw) {
                        ForEach(DesktopPetScreenMode.allCases, id: \.rawValue) { mode in
                            Text(mode.label).tag(mode.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .id("snowScreens-\(languageRaw)")
                    .disabled(!snowEnabled)
                    if season.effects.sleigh {
                        Toggle(L10n.t("season.sleigh"), isOn: $sleighEnabled)
                            .disabled(!snowEnabled)
                    }
                    // The take over stand-down covers the cat as well: the
                    // toggle sits with the effects, but it speaks for both.
                    Toggle(L10n.t("season.fullscreen"), isOn: $effectsOnFullScreen)
                    Text(season.description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    // The counters only speak about snow: the other seasons
                    // keep their section to themselves.
                    if season.effects.weather == .snow {
                        snowStatRow(L10n.t("snow.stats.cat"),
                                    value: snowStatCatMeters, unit: "m")
                        snowStatRow(L10n.t("snow.stats.pointer"),
                                    value: snowStatPointerMeters, unit: "m")
                        snowStatRow(L10n.t("snow.stats.auto"),
                                    value: snowStatAutoMeters, unit: "m")
                        snowStatRow(L10n.t("snow.stats.fallen"),
                                    value: snowStatFallenCm, unit: "cm", decimals: 1)
                        Button(L10n.t("snow.stats.reset")) {
                            SnowStatsStore.shared.reset()
                        }
                        .font(.caption)
                        Text(L10n.t("snow.stats.auto.hint"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Section(L10n.t("update.headline")) {
                Toggle(L10n.t("update.automatic"), isOn: $checkForUpdates)
                    .onChange(of: checkForUpdates) { enabled in
                        // Turning the setting back on catches up at once
                        // instead of waiting for the next launch.
                        if enabled { updates.checkIfDue() }
                    }
                HStack(spacing: 8) {
                    Button(L10n.t("update.check")) { updates.check() }
                        .disabled(updates.isChecking)
                    if updates.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    }
                    Spacer()
                }
                updateStatus
                Text(L10n.t("update.footnote"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Button(L10n.t("settings.reset")) { resetSettings() }
            }
        }
        .formStyle(.grouped)
    }

    /// Pulls the counters from the store into the state, on appear and on
    /// every store notification.
    private func reloadSnowStats() {
        let totals = SnowStatsStore.shared.totals
        snowStatCatMeters = totals.catMeters
        snowStatPointerMeters = totals.pointerMeters
        snowStatAutoMeters = totals.autoMeters
        snowStatFallenCm = totals.fallenCm
    }

    /// One snow counter row: the label on the left, the value and its unit
    /// on the right, in the same shape as the slider headers above.
    private func snowStatRow(_ label: String, value: Double, unit: String,
                             decimals: Int = 2) -> some View {
        HStack {
            Text(label)
            Spacer()
            Text(value,
                 format: .number.precision(.fractionLength(decimals...decimals)).locale(L10n.locale))
                .monospacedDigit()
            Text(unit)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var desktopPetLoveSettings: some View {
        LabeledContent(L10n.t("desktopPet.love.total")) {
            TimelineView(.everyMinute) { context in
                Text(DesktopPetLove.total(in: desktopPetLoveRecord, at: context.date),
                     format: .number.locale(L10n.locale))
                    .monospacedDigit()
            }
        }
        Picker(L10n.t("desktopPet.love.reminder"), selection: $desktopPetReminderRaw) {
            ForEach(DesktopPetReminderFrequency.allCases, id: \.rawValue) { frequency in
                Text(L10n.t("desktopPet.love.reminder.\(frequency.rawValue)")).tag(frequency.rawValue)
            }
        }
        .pickerStyle(.menu)
        .id("desktopPetLoveReminder-\(languageRaw)")
        .disabled(!desktopPetEnabled)
    }

    private func resetSettings() {
        barModeRaw = BarMode.percent.rawValue
        barIconRaw = BarIconStyle.logo.rawValue
        chatonColorRaw = ChatonColorMode.session.rawValue
        barAnimationRaw = ChatonAnimationMode.session.rawValue
        showInMenuBar = true
        showInDock = true
        desktopPetEnabled = false
        desktopPetScreensRaw = DesktopPetScreenMode.primary.rawValue
        desktopPetSizeRaw = DesktopPetSize.medium.rawValue
        desktopPetPetRaw = BarPet.chaton.rawValue
        desktopPetReminderRaw = DesktopPetReminderFrequency.daily.rawValue
        desktopPetSantaHat = false
        snowEnabled = false
        effectStep = EffectStep.default.rawValue
        snowScreensRaw = DesktopPetScreenMode.primary.rawValue
        sleighEnabled = SnowSettings.defaultSleighEnabled
        desktopPetSpeechEnabled = false
        desktopPetAnimationRaw = ChatonAnimationMode.session.rawValue
        desktopPetColorModeRaw = ChatonColorMode.session.rawValue
        UserDefaults.standard.removeObject(forKey: "desktopPetColorDuringSession")
        desktopPetGlassTransparency = 0
        desktopPetSpeechGlassTransparency = 0
        desktopPetBottomOffsetBuiltIn = 0
        desktopPetBottomOffsetExternal = 0
        desktopPetSpeed = Double(DesktopPetMotion.walkingSpeed)
        desktopPetSleepModeRaw = DesktopPetSleepMode.edge.rawValue
        languageRaw = "system"
    }

    /// Result of the last check. Only the settings explain the outcome:
    /// the menu bar just announces an available release.
    @ViewBuilder private var updateStatus: some View {
        switch updates.state {
        case .idle:
            Text(updates.lastCheck.map { L10n.t("update.last_check", checkDate($0)) }
                 ?? L10n.t("update.never"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .checking:
            Text(L10n.t("update.checking"))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .done(.upToDate(let installed)):
            Text(L10n.t("update.up_to_date", installed))
                .font(.caption)
                .foregroundStyle(.secondary)
            lastCheckLine
        case .done(.available(_, let release)):
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(L10n.t("update.available", release.version))
                        .font(.caption)
                    Button(L10n.t("update.install")) { updates.installUpdate() }
                        .font(.caption)
                        .disabled(updates.install.isRunning)
                    if updates.install.isRunning {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
                installStatus(release)
                Button(L10n.t("update.release_page")) {
                    NSWorkspace.shared.open(release.url)
                }
                .buttonStyle(.link)
                .font(.caption2)
            }
            lastCheckLine
        case .done(.unknown(let installed)):
            Text(L10n.t("update.dev", installed))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .failed(let failure):
            Text(L10n.t("update.failed", failureText(failure)))
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    /// Only a running or failed install needs a word here: the button and
    /// the version line say the rest.
    @ViewBuilder private func installStatus(_ release: UpdateRelease) -> some View {
        switch updates.install {
        case .running:
            Text(L10n.t("update.installing", release.version))
                .font(.caption2)
                .foregroundStyle(.secondary)
        case .failed(let failure):
            Text(L10n.t("update.install.failed", failure.message))
                .font(.caption2)
                .foregroundStyle(.red)
        case .idle:
            EmptyView()
        }
    }

    @ViewBuilder private var lastCheckLine: some View {
        if let last = updates.lastCheck {
            Text(L10n.t("update.last_check", checkDate(last)))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private func failureText(_ failure: UpdateFailure) -> String {
        switch failure {
        case .httpStatus(let status): return L10n.t("update.failure.http", status)
        case .malformedPayload: return L10n.t("update.failure.payload")
        case .transport(let message): return message
        }
    }

    private func checkDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = L10n.locale
        formatter.setLocalizedDateFormatFromTemplate("d MMM HH:mm")
        return formatter.string(from: date)
    }
}
