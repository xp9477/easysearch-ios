import SwiftUI

public struct DashboardView: View {
    public var isTabActive: Bool = true

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var registry: FeatureRegistry
    @EnvironmentObject private var statusCenter: FeatureStatusCenter
    @EnvironmentObject private var navigationState: AppNavigationState

    @StateObject private var hidden4KHDViewModel = HiddenSpaceViewModel()
    @StateObject private var hiddenJavDBViewModel = HiddenJavDBViewModel()
    @StateObject private var hiddenPresentationState = HiddenSpacePresentationState()
    @State private var path = NavigationPath()
    @State private var savedHiddenSpacePath = NavigationPath()
    @State private var hasSavedHiddenSpacePath = false
    @State private var navigationStackIdentity = UUID()
    @State private var dashboardTapCount = 0
    @State private var hiddenModulesUnlocked = false
    @State private var selectedFeatureID: String?
    @State private var snapshot = OrbitWorkbenchSnapshot.load()
    @State private var currencyPreviewText: String?
    @ObservedObject private var storage = WebDAVSettingsStore.shared

    public init(isTabActive: Bool = true) {
        self.isTabActive = isTabActive
    }

    public var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: ESUI.Space.md) {
                    orbitHeader

                    attentionBanner

                    utHeroBentoCard

                    expenseBentoCard

                    servicesBentoRow

                    currencyBentoStrip

                    if !unlockedHiddenFeatures.isEmpty {
                        privateBentoSection
                            .transition(ESMotion.appear)
                    }
                }
                .padding(.horizontal, ESUI.screenHorizontalPadding)
                .padding(.top, ESUI.Space.sm)
                .padding(.bottom, ESUI.Space.xxl)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .esScreenBackground()
            .navigationTitle("Orbit")
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { featureId in
                if let feature = resolvedFeature(for: featureId) {
                    feature.entryView
                        .environmentObject(hidden4KHDViewModel)
                        .environmentObject(hiddenJavDBViewModel)
                        .environmentObject(hiddenPresentationState)
                        .toolbarVisibility(.visible, for: .navigationBar)
                } else {
                    ESEmptyState(title: "模块不存在", systemImage: "questionmark.circle")
                }
            }
            .navigationDestination(for: HiddenSpaceRoute.self) { route in
                hiddenSpaceDestination(for: route)
            }
            .id(navigationStackIdentity)
            .onChange(of: path.count) { _, count in
                if count == 0 {
                    collapseHiddenSpaceAfterExitIfNeeded()
                }
            }
        }
        .overlay {
            if scenePhase != .active && shouldMaskHiddenFeatures {
                Color.black.opacity(0.95).ignoresSafeArea()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshSnapshot()
            } else {
                lockHiddenModulesForPrivacyIfNeeded()
            }
        }
        .onChange(of: isTabActive) { _, active in
            if active {
                refreshSnapshot()
            }
        }
        .task(id: isTabActive) {
            guard isTabActive else { return }
            consumePendingModuleRoute()
            refreshSnapshot()
            await statusCenter.refresh()
            await refreshCurrencyPreview()
        }
        .onChange(of: path.isEmpty) {
            if path.isEmpty && isTabActive {
                refreshSnapshot()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .utTrackerEntriesDidChange)) { _ in refreshSnapshot() }
        .onReceive(NotificationCenter.default.publisher(for: .expenseAssistantDataDidChange)) { _ in refreshSnapshot() }
        .onChange(of: navigationState.pendingModuleID) {
            consumePendingModuleRoute()
        }
    }

    // MARK: - Editorial Header & Selective Glass Chrome

    private var orbitHeader: some View {
        HStack(alignment: .center, spacing: ESUI.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.headerDateFormatter.string(from: .now))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack(spacing: ESUI.Space.xs) {
                    Button(action: unlockHiddenModulesIfNeeded) {
                        Text("Orbit")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("连续激活五次可解锁私密入口")

                    if hiddenModulesUnlocked {
                        Button {
                            ESHaptics.tap()
                            withAnimation(ESMotion.quick) {
                                dashboardTapCount = 0
                                hiddenModulesUnlocked = false
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "lock.open.fill")
                                    .font(.caption2.weight(.bold))
                                Text("已解锁")
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(ESUI.moduleColor(for: "hidden-space"))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(ESUI.moduleColor(for: "hidden-space").opacity(0.14))
                            )
                        }
                        .buttonStyle(.plain)
                        .transition(ESMotion.pop)
                        .accessibilityLabel("锁定私密入口")
                    }
                }
            }

            Spacer(minLength: ESUI.Space.sm)

            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 8) {
                    if showsCloudPill {
                        Button {
                            ESHaptics.tap()
                            navigationState.openSettings(.cloudSync)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: cloudStatusIcon)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(cloudIconColor)
                                Text(cloudPillLabel)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 38)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .accessibilityLabel("云端同步：\(statusCenter.cloudSummary.text)")
                    }

                    Button {
                        ESHaptics.tap()
                        navigationState.openSettings()
                    } label: {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                                .frame(width: 38, height: 38)

                            if settingsNeedsAttention {
                                Circle()
                                    .fill(ESUI.warning)
                                    .frame(width: 8, height: 8)
                                    .offset(x: -6, y: 6)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: .circle)
                    .accessibilityLabel("设置")
                }
            }
        }
        .padding(.top, ESUI.Space.xs)
        .padding(.bottom, ESUI.Space.xxs)
    }

    private var showsCloudPill: Bool {
        statusCenter.cloudSummary.kind != .empty
    }

    private var cloudStatusIcon: String {
        switch statusCenter.cloudSummary.kind {
        case .ready:
            return "checkmark.icloud.fill"
        case .recoverableFailure, .offlineOrUnavailable, .attentionNeeded:
            return "exclamationmark.icloud.fill"
        default:
            return "icloud"
        }
    }

    private var cloudIconColor: Color {
        switch statusCenter.cloudSummary.kind {
        case .ready:
            return ESUI.success
        case .recoverableFailure, .offlineOrUnavailable:
            return ESUI.danger
        case .attentionNeeded, .needsConfiguration:
            return ESUI.warning
        default:
            return .secondary
        }
    }

    private var cloudPillLabel: String {
        switch statusCenter.cloudSummary.kind {
        case .ready:
            return "已同步"
        case .attentionNeeded:
            return "待确认"
        case .needsConfiguration:
            return "未登录"
        case .recoverableFailure, .offlineOrUnavailable:
            return "异常"
        default:
            return statusCenter.cloudSummary.text
        }
    }

    private var settingsNeedsAttention: Bool {
        statusCenter.summaries.values.contains {
            $0.kind == .needsAuthorization || $0.kind == .recoverableFailure
        }
    }

    // MARK: - Bento Card 1: UT Tracker Hero

    private var utHeroBentoCard: some View {
        let accent = ESUI.moduleColor(for: "uttracker")
        let summary = snapshot.utSummary
        let rawProgress = max(summary.elapsedMonthProgress, 0)
        let ringProgress = min(rawProgress, 1.0)
        let ringColor: Color = summary.isTargetMet
            ? ESUI.success
            : (rawProgress >= UTTrackerMetrics.warningRatio ? accent : ESUI.warning)

        return Button {
            openFeatureID("uttracker")
        } label: {
            VStack(alignment: .leading, spacing: ESUI.Space.md) {
                HStack(alignment: .top, spacing: ESUI.Space.md) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: ESUI.Space.xs) {
                            ESFeatureIcon(systemName: "chart.bar.doc.horizontal", color: accent, size: 32)
                            Text("UT 记录")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        Text(rawProgress.formatted(.percent.precision(.fractionLength(0))))
                            .font(.system(size: 38, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())

                        Text(utTargetHeadline(summary: summary))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(summary.isTargetMet ? ESUI.success : .secondary)
                    }

                    Spacer(minLength: ESUI.Space.sm)

                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.08), lineWidth: 9)

                        Circle()
                            .trim(from: 0, to: ringProgress)
                            .stroke(
                                ringColor,
                                style: StrokeStyle(lineWidth: 9, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))

                        VStack(spacing: 1) {
                            Text(Self.hoursText(summary.totalHours))
                                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(.primary)
                            Text("本月工时")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 78, height: 78)
                    .padding(.top, 2)
                }

                Divider()
                    .opacity(0.5)

                HStack(spacing: ESUI.Space.xs) {
                    bentoMetricPill(
                        icon: snapshot.todayUTHours > 0 ? "checkmark.circle.fill" : "clock",
                        text: snapshot.todayUTHours > 0
                            ? "今日已记 \(Self.hoursText(snapshot.todayUTHours))"
                            : "今日待记录",
                        tint: snapshot.todayUTHours > 0 ? ESUI.success : .secondary
                    )

                    if !snapshot.lastMachine.isEmpty {
                        bentoMetricPill(
                            icon: "cpu",
                            text: snapshot.lastMachine,
                            tint: accent
                        )
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.tertiary)
                }
            }
            .orbitBentoCard(padding: ESUI.Space.lg, tint: accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(ESCardButtonStyle())
    }

    private func utTargetHeadline(summary: UTMonthSummary) -> String {
        if summary.elapsedWorkingDays == 0 {
            return "本月首个工作日，按节奏记录即可"
        }
        if summary.isTargetMet {
            let surplus = max(0, summary.totalHours - summary.targetHours)
            return surplus > 0.05
                ? "已达 70% 目标 · 超出 \(Self.hoursText(surplus))"
                : "已达成当月 70% 目标线"
        }
        return "距 70% 目标线还差 \(Self.hoursText(summary.remainingToTarget))"
    }

    // MARK: - Bento Card 2: Expense Assistant

    private var expenseBentoCard: some View {
        let accent = ESUI.moduleColor(for: "expense-assistant")
        let totalOverdue = snapshot.overdueMonthlyCount + snapshot.overdueTravelCount
        let hasOverdue = totalOverdue > 0

        return Button {
            openFeatureID("expense-assistant")
        } label: {
            VStack(alignment: .leading, spacing: ESUI.Space.sm) {
                HStack(spacing: ESUI.Space.sm) {
                    ESFeatureIcon(
                        systemName: "receipt",
                        color: hasOverdue ? ESUI.warning : accent,
                        size: 38
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text("报销助手")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(hasOverdue ? "存在逾期待处理单据" : snapshot.currentMonthExpenseSummary)
                            .font(.footnote)
                            .foregroundStyle(hasOverdue ? ESUI.warning : .secondary)
                    }

                    Spacer(minLength: ESUI.Space.xs)

                    if hasOverdue {
                        ESStatusBadge(text: "\(totalOverdue) 项逾期", tone: .warning)
                    } else {
                        ESStatusBadge(text: "节奏正常", tone: .success)
                    }

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }

                if hasOverdue || snapshot.pendingTravelCount > 0 {
                    HStack(spacing: ESUI.Space.xs) {
                        if snapshot.overdueMonthlyCount > 0 {
                            bentoMetricPill(
                                icon: "calendar.badge.exclamationmark",
                                text: "月单逾期 \(snapshot.overdueMonthlyCount)",
                                tint: ESUI.warning
                            )
                        }
                        if snapshot.overdueTravelCount > 0 {
                            bentoMetricPill(
                                icon: "airplane",
                                text: "出差逾期 \(snapshot.overdueTravelCount)",
                                tint: ESUI.warning
                            )
                        } else if snapshot.pendingTravelCount > 0 {
                            bentoMetricPill(
                                icon: "airplane",
                                text: "进行中出差 \(snapshot.pendingTravelCount)",
                                tint: accent
                            )
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
            .orbitBentoCard(
                padding: ESUI.Space.md + 2,
                tint: hasOverdue ? ESUI.warning : nil
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(ESCardButtonStyle())
    }

    // MARK: - Bento Row 3: External Storage & QingLong (2-Column Grid)

    private var servicesBentoRow: some View {
        let columns = dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [
                GridItem(.flexible(), spacing: ESUI.Space.md),
                GridItem(.flexible(), spacing: ESUI.Space.md)
            ]

        return LazyVGrid(columns: columns, spacing: ESUI.Space.md) {
            storageBentoTile
            qingLongBentoTile
        }
    }

    private var storageBentoTile: some View {
        let accent = ESUI.moduleColor(for: "webdav")
        let count = storage.locations.count
        let activeName = storage.selectedLocation?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let protocolLabel: String = {
            guard !storage.locations.isEmpty else { return "WebDAV · SMB" }
            let hasSMB = storage.locations.contains(where: \.isSMB)
            let hasWebDAV = storage.locations.contains(where: { !$0.isSMB })
            switch (hasWebDAV, hasSMB) {
            case (true, true): return "WebDAV + SMB"
            case (false, true): return "SMB 共享"
            default: return "WebDAV"
            }
        }()

        return Button {
            openFeatureID("webdav")
        } label: {
            VStack(alignment: .leading, spacing: ESUI.Space.md) {
                HStack {
                    ESFeatureIcon(systemName: "externaldrive.fill", color: accent, size: 40)
                    Spacer()
                    ESStatusBadge(
                        text: count == 0 ? "未挂载" : "\(count) 个位置",
                        tone: count == 0 ? .neutral : .accent
                    )
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 3) {
                    Text("外置存储")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(activeName.isEmpty ? protocolLabel : "\(activeName) · \(protocolLabel)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
            .orbitBentoCard(padding: ESUI.Space.md + 2, tint: accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(ESCardButtonStyle())
    }

    private var qingLongBentoTile: some View {
        let accent = ESUI.moduleColor(for: "qinglong-management")
        let profile = snapshot.qingLongProfile
        let isConfigured = profile != nil

        return Button {
            openFeatureID("qinglong-management")
        } label: {
            VStack(alignment: .leading, spacing: ESUI.Space.md) {
                HStack {
                    ESFeatureIcon(systemName: "server.rack", color: accent, size: 40)
                    Spacer()
                    ESStatusBadge(
                        text: isConfigured ? "已连接" : "未连接",
                        tone: isConfigured ? .success : .neutral
                    )
                }

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 3) {
                    Text("青龙管理")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(profile?.hostLabel ?? "定时任务与脚本运维")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
            .orbitBentoCard(padding: ESUI.Space.md + 2, tint: accent)
            .contentShape(Rectangle())
        }
        .buttonStyle(ESCardButtonStyle())
    }

    // MARK: - Bento Strip 4: Currency Converter

    private var currencyBentoStrip: some View {
        let accent = ESUI.moduleColor(for: "currency")

        return Button {
            openFeatureID("currency")
        } label: {
            HStack(spacing: ESUI.Space.sm) {
                ESFeatureIcon(systemName: "yensign.circle.fill", color: accent, size: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text("汇率换算")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(currencyPreviewText ?? "支持 32 种常用货币实时互换")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: ESUI.Space.xs)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .orbitBentoCard(padding: ESUI.Space.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(ESCardButtonStyle())
    }

    // MARK: - Bento Section 5: Hidden Space (5-Tap Unlocked)

    private var privateBentoSection: some View {
        let accent = ESUI.moduleColor(for: "hidden-space")

        return VStack(alignment: .leading, spacing: ESUI.Space.xs) {
            ForEach(unlockedHiddenFeatures, id: \.id) { feature in
                Button {
                    openFeature(feature)
                } label: {
                    HStack(spacing: ESUI.Space.sm) {
                        ESFeatureIcon(systemName: feature.iconName, color: accent, size: 40)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(feature.title)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("4KHD · JavDB · 离开自动隐私锁定")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: ESUI.Space.xs)

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .orbitBentoCard(padding: ESUI.Space.md, tint: accent)
                    .contentShape(Rectangle())
                }
                .buttonStyle(ESCardButtonStyle())
            }
        }
    }

    // MARK: - Shared Subviews

    private func bentoMetricPill(icon: String, text: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.caption.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(ESUI.elevated)
        )
    }

    // MARK: - Routing & Feature Resolution

    private func consumePendingModuleRoute() {
        guard let featureID = navigationState.pendingModuleID else { return }
        navigationState.pendingModuleID = nil
        path = NavigationPath()
        openFeatureID(featureID)
    }

    private var moduleFeatures: [any AppFeature] {
        registry.moduleListFeatures
    }

    private var unlockedHiddenFeatures: [any AppFeature] {
        hiddenModulesUnlocked ? registry.hiddenFeatures : []
    }

    private var hiddenFeatureIDs: Set<String> {
        Set(registry.hiddenFeatures.map(\.id))
    }

    private func resolvedFeature(for featureId: String) -> (any AppFeature)? {
        if let feature = (moduleFeatures + unlockedHiddenFeatures).first(where: { $0.id == featureId }) {
            return feature
        }
        if hiddenFeatureIDs.contains(featureId) {
            return registry.hiddenFeatures.first(where: { $0.id == featureId })
        }
        return nil
    }

    private var shouldMaskHiddenFeatures: Bool {
        hiddenModulesUnlocked || isInsideHiddenFeature
    }

    private var isInsideHiddenFeature: Bool {
        if let selectedFeatureID, hiddenFeatureIDs.contains(selectedFeatureID) {
            return true
        }
        return false
    }

    private func refreshSnapshot() {
        snapshot = OrbitWorkbenchSnapshot.load()
    }

    private func refreshCurrencyPreview() async {
        do {
            let rateResult = try await ExchangeRateService.shared.fetchRate(force: false)
            if let twd = rateResult.convert(amount: 1, from: .cny, to: .twd),
               let usd = rateResult.convert(amount: 1, from: .usd, to: .cny) {
                currencyPreviewText = String(format: "1 CNY ≈ %.2f TWD  ·  1 USD ≈ %.2f CNY", twd, usd)
            }
        } catch {
            // Keep default subtitle when offline without cached rates.
        }
    }

    // MARK: - Privacy & Navigation Actions

    private func unlockHiddenModulesIfNeeded() {
        dashboardTapCount += 1
        guard dashboardTapCount >= 5 else { return }
        dashboardTapCount = 0
        ESHaptics.impact(.light)
        withAnimation(ESMotion.content) {
            hiddenModulesUnlocked = true
        }
    }

    private func lockHiddenModulesForPrivacyIfNeeded() {
        guard shouldMaskHiddenFeatures else { return }
        saveHiddenSpaceSnapshotIfNeeded()
        dashboardTapCount = 0
        hiddenModulesUnlocked = false
        if isInsideHiddenFeature {
            selectedFeatureID = nil
            resetNavigationStack()
        }
    }

    private func collapseHiddenSpaceAfterExitIfNeeded() {
        if isInsideHiddenFeature {
            dashboardTapCount = 0
            hiddenModulesUnlocked = false
        }
        selectedFeatureID = nil
    }

    private func shouldRestoreHiddenSpacePath(for feature: any AppFeature) -> Bool {
        feature.placement == .hiddenModule && hasSavedHiddenSpacePath
    }

    private func openFeatureID(_ featureID: String) {
        guard let feature = moduleFeatures.first(where: { $0.id == featureID }) else { return }
        openFeature(feature)
    }

    private func openFeature(_ feature: any AppFeature) {
        selectedFeatureID = feature.id
        if shouldRestoreHiddenSpacePath(for: feature), restoreHiddenSpacePathIfPossible() {
            return
        }
        path.append(feature.id)
    }

    private func restoreHiddenSpacePathIfPossible() -> Bool {
        guard hasSavedHiddenSpacePath else { return false }
        path = savedHiddenSpacePath
        hasSavedHiddenSpacePath = false
        savedHiddenSpacePath = NavigationPath()
        return true
    }

    private func saveHiddenSpaceSnapshotIfNeeded() {
        guard isInsideHiddenFeature, !path.isEmpty else { return }
        savedHiddenSpacePath = path
        hasSavedHiddenSpacePath = true
    }

    private func resetNavigationStack() {
        path = NavigationPath()
        navigationStackIdentity = UUID()
    }

    @ViewBuilder
    private func hiddenSpaceDestination(for route: HiddenSpaceRoute) -> some View {
        switch route {
        case .javDBSettings:
            HiddenJavDBSettingsDetailView()
        case .fourKHD:
            Hidden4KHDFeatureView(viewModel: hidden4KHDViewModel)
        case .fourKHDFavorites:
            Hidden4KHDFavoritesView(viewModel: hidden4KHDViewModel, presentationState: hiddenPresentationState)
        case .fourKHDFavoriteImages:
            HiddenFavoriteImagesView(viewModel: hidden4KHDViewModel, presentationState: hiddenPresentationState)
        case .fourKHDFavoriteAlbums:
            HiddenFavoriteAlbumsView(viewModel: hidden4KHDViewModel)
        case let .fourKHDAlbum(album):
            HiddenAlbumDetailView(album: album, viewModel: hidden4KHDViewModel, presentationState: hiddenPresentationState)
        case .javDB:
            HiddenJavDBFeatureView(viewModel: hiddenJavDBViewModel)
        case .javDBFavorites:
            HiddenJavDBFavoriteMoviesView(viewModel: hiddenJavDBViewModel, presentationState: hiddenPresentationState)
        case let .javDBMovie(movie):
            HiddenJavDBMovieDetailView(movie: movie, viewModel: hiddenJavDBViewModel, presentationState: hiddenPresentationState)
        }
    }

    // MARK: - Formatting Helpers

    private static let headerDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEEE"
        return formatter
    }()

    private static func hoursText(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if abs(rounded.rounded() - rounded) < 0.01 {
            return "\(Int(rounded.rounded()))h"
        }
        return String(format: "%.1fh", rounded)
    }
}

// MARK: - Attention Banner

private extension DashboardView {
    @ViewBuilder
    var attentionBanner: some View {
        if statusCenter.cloudSummary.kind == .recoverableFailure
            || statusCenter.cloudSummary.kind == .offlineOrUnavailable {
            Button {
                navigationState.openSettings(.cloudSync)
            } label: {
                ESStatusBanner(
                    title: "云同步异常：\(statusCenter.cloudSummary.text)",
                    message: "轻点打开云端同步设置排查连接",
                    systemImage: "icloud.slash",
                    tone: .danger
                )
            }
            .buttonStyle(.plain)
            .transition(ESMotion.reduceMotionSafeTopBanner)
        }
    }
}

// MARK: - Orbit Home Snapshot

private struct OrbitWorkbenchSnapshot {
    let utSummary: UTMonthSummary
    let todayUTHours: Double
    let lastMachine: String
    let overdueMonthlyCount: Int
    let overdueTravelCount: Int
    let pendingTravelCount: Int
    let currentMonthExpenseSummary: String
    let qingLongProfile: QingLongPanelProfile?

    static func load(asOf now: Date = .now) -> Self {
        let calendar = Calendar.utTracker
        let utSummary = UTTrackerSnapshot.currentMonthSummary(calendar: calendar, now: now)
        let entries = UTTrackerLocalStore().loadEntries()
        let todayHours = entries
            .filter { calendar.isDate($0.date, inSameDayAs: now) }
            .reduce(0) { $0 + $1.hours }
        let lastMachine = UserDefaults.standard.string(forKey: UTTrackerStorage.lastMachineKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let expenses = ExpenseAssistantLocalStore().loadSnapshot()
        let overdueMonthly = ExpenseAssistantReminderEngine.overdueMonthlyClaims(in: expenses, asOf: now).count
        let overdueTravel = ExpenseAssistantReminderEngine.overdueTravelClaims(in: expenses, asOf: now).count
        let pendingTravel = expenses.travelClaims.filter { !$0.isCompleted }.count

        let currentMonthID = MonthlyExpenseClaim.makeID(for: now)
        let monthSummary: String
        if let currentClaim = expenses.monthlyClaims.first(where: { $0.id == currentMonthID }) {
            monthSummary = currentClaim.isCompleted
                ? "当月月单已全部结清"
                : "当月月单进度 \(currentClaim.completedItemCount)/4 项"
        } else {
            monthSummary = "当月月单与出差报销追踪"
        }

        let qingLong = QingLongPanelLocalStore().loadProfile()

        return Self(
            utSummary: utSummary,
            todayUTHours: todayHours,
            lastMachine: lastMachine,
            overdueMonthlyCount: overdueMonthly,
            overdueTravelCount: overdueTravel,
            pendingTravelCount: pendingTravel,
            currentMonthExpenseSummary: monthSummary,
            qingLongProfile: qingLong
        )
    }
}

// MARK: - Shared Preview Model (used by Hidden modules)

struct PreviewImage: Identifiable, Hashable {
    let index: Int
    let urls: [URL]
    var autoPlaySlideshow = false

    var id: String {
        guard !urls.isEmpty else { return "empty-\(index)" }
        let safeIndex = min(max(index, 0), urls.count - 1)
        return "\(safeIndex)-\(urls[safeIndex].absoluteString)-\(autoPlaySlideshow ? "slideshow" : "manual")"
    }
}
