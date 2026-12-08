import SwiftUI
import UIKit

public struct DashboardView: View {
    public var isTabActive: Bool = true

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var registry: FeatureRegistry
    @EnvironmentObject private var statusCenter: FeatureStatusCenter
    @EnvironmentObject private var navigationState: AppNavigationState
    @ObservedObject private var cloudViewModel = CloudSyncViewModel.shared
    @ObservedObject private var storage = WebDAVSettingsStore.shared

    @StateObject private var utViewModel = UTTrackerViewModel()
    @StateObject private var expenseViewModel = ExpenseAssistantViewModel()
    @StateObject private var hidden4KHDViewModel = HiddenSpaceViewModel()
    @StateObject private var hiddenJavDBViewModel = HiddenJavDBViewModel()
    @StateObject private var hiddenPresentationState = HiddenSpacePresentationState()

    @Namespace private var zoomNamespace
    @State private var path = NavigationPath()
    @State private var savedHiddenSpacePath = NavigationPath()
    @State private var hasSavedHiddenSpacePath = false
    @State private var navigationStackIdentity = UUID()
    @State private var dashboardTapCount = 0
    @State private var hiddenModulesUnlocked = false
    @State private var selectedFeatureID: String?

    @State private var scrollOffset: CGFloat = 0
    @State private var activeMachine: String = ""
    @State private var draftUTHours: Double = UTTrackerMetrics.dailyReferenceHours
    @State private var isDialDragging = false
    @State private var didJustLogUT = false
    @State private var undoCandidate: UTEntry?
    @State private var undoDismissTask: Task<Void, Never>?
    @State private var isExpenseExpandedWhenResolved = false

    public init(isTabActive: Bool = true) {
        self.isTabActive = isTabActive
    }

    private var isHeaderCollapsed: Bool {
        scrollOffset > 28
    }

    public var body: some View {
        NavigationStack(path: $path) {
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(alignment: .leading, spacing: ESUI.Space.lg) {
                        editorialHeader
                            .opacity(isHeaderCollapsed ? 0 : 1)
                            .animation(ESMotion.quick, value: isHeaderCollapsed)

                        attentionBanner

                        utHeroCard

                        expenseChecklistCard

                        if !gridFeatures.isEmpty {
                            servicesMonolithCard
                        }

                        if !unlockedHiddenFeatures.isEmpty {
                            privateAtelierSection
                                .transition(ESMotion.appear)
                        }

                        whisperFooter
                    }
                    .padding(.horizontal, ESUI.screenHorizontalPadding)
                    .padding(.top, ESUI.Space.xs)
                    .padding(.bottom, undoCandidate == nil ? ESUI.Space.xxl : 92)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
                }
                .refreshable {
                    await performPullToRefresh()
                }
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.y + geometry.contentInsets.top
                } action: { _, newValue in
                    scrollOffset = newValue
                }
                .esScreenBackground()

                if isHeaderCollapsed {
                    collapsedGlassHeader
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(10)
                }
            }
            .overlay(alignment: .bottom) {
                if let undoCandidate {
                    undoBanner(for: undoCandidate)
                        .padding(.horizontal, ESUI.screenHorizontalPadding)
                        .padding(.bottom, ESUI.Space.md)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(20)
                }
            }
            .navigationTitle("Orbit")
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { featureId in
                if let feature = resolvedFeature(for: featureId) {
                    feature.entryView
                        .environmentObject(hidden4KHDViewModel)
                        .environmentObject(hiddenJavDBViewModel)
                        .environmentObject(hiddenPresentationState)
                        .toolbarVisibility(.visible, for: .navigationBar)
                        .navigationTransition(.zoom(sourceID: featureId, in: zoomNamespace))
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
        .onAppear {
            syncActiveMachineIfNeeded()
            expenseViewModel.refreshIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                expenseViewModel.refreshIfNeeded()
                syncActiveMachineIfNeeded()
            } else {
                lockHiddenModulesForPrivacyIfNeeded()
            }
        }
        .onChange(of: isTabActive) { _, active in
            if active {
                expenseViewModel.refreshIfNeeded()
                syncActiveMachineIfNeeded()
            }
        }
        .task(id: isTabActive) {
            guard isTabActive else { return }
            consumePendingModuleRoute()
            syncActiveMachineIfNeeded()
            expenseViewModel.refreshIfNeeded()
            await statusCenter.refresh()
        }
        .onChange(of: path.isEmpty) {
            if path.isEmpty && isTabActive {
                expenseViewModel.refreshIfNeeded()
                syncActiveMachineIfNeeded()
            }
        }
        .onChange(of: navigationState.pendingModuleID) {
            consumePendingModuleRoute()
        }
    }

    // MARK: - Editorial & Floating Glass Headers

    private var editorialHeader: some View {
        HStack(alignment: .center, spacing: ESUI.Space.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.headerDateFormatter.string(from: .now))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(ESUI.inkSecondary)
                    .tracking(1.1)

                HStack(spacing: ESUI.Space.xs) {
                    Button(action: unlockHiddenModulesIfNeeded) {
                        Text("Orbit")
                            .font(.system(size: 32, weight: .bold))
                            .tracking(-0.8)
                            .foregroundStyle(ESUI.inkPrimary)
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
                                    .fill(ESUI.moduleColor(for: "hidden-space").opacity(0.12))
                            )
                        }
                        .buttonStyle(.plain)
                        .transition(ESMotion.pop)
                        .accessibilityLabel("锁定私密入口")
                    }
                }
            }

            Spacer(minLength: ESUI.Space.sm)

            unifiedHeaderCapsule
        }
        .padding(.top, ESUI.Space.xxs)
    }

    private var unifiedHeaderCapsule: some View {
        HStack(spacing: 10) {
            if showsCloudIndicator {
                Button {
                    ESHaptics.tap()
                    if statusCenter.cloudSummary.kind == .ready {
                        Task {
                            await cloudViewModel.syncNow()
                            await statusCenter.refresh()
                            ESHaptics.success()
                        }
                    } else {
                        navigationState.openSettings(.cloudSync)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(cloudIndicatorColor)
                            .frame(width: 6, height: 6)
                            .scaleEffect(cloudViewModel.isCloudBusy ? 1.25 : 1.0)
                            .animation(
                                cloudViewModel.isCloudBusy
                                    ? .easeInOut(duration: 0.65).repeatForever(autoreverses: true)
                                    : .default,
                                value: cloudViewModel.isCloudBusy
                            )

                        if cloudViewModel.isCloudBusy {
                            Text("同步中")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(ESUI.inkSecondary)
                        }
                    }
                    .frame(minWidth: 22, minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("云端同步：\(statusCenter.cloudSummary.text)")

                Rectangle()
                    .fill(ESUI.hairline)
                    .frame(width: 0.75, height: 14)
            }

            Button {
                ESHaptics.tap()
                navigationState.openSettings()
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(ESUI.inkPrimary)
                        .frame(width: 24, height: 28)

                    if settingsNeedsAttention {
                        Circle()
                            .fill(ESUI.terracotta)
                            .frame(width: 6, height: 6)
                            .offset(x: 1, y: 3)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(
            Capsule()
                .fill(ESUI.surface.opacity(0.92))
        )
        .overlay(
            Capsule()
                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
        )
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.25 : 0.04),
            radius: 12,
            x: 0,
            y: 4
        )
    }

    private var collapsedGlassHeader: some View {
        HStack(spacing: ESUI.Space.sm) {
            Button {
                ESHaptics.tap()
                navigationState.openSettings()
            } label: {
                Text("Orbit")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(ESUI.inkPrimary)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 0)

            if showsCloudIndicator {
                Button {
                    ESHaptics.tap()
                    if statusCenter.cloudSummary.kind == .ready {
                        Task {
                            await cloudViewModel.syncNow()
                            await statusCenter.refresh()
                        }
                    } else {
                        navigationState.openSettings(.cloudSync)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(cloudIndicatorColor)
                            .frame(width: 6, height: 6)
                        Text(cloudViewModel.isCloudBusy ? "同步中" : cloudCollapsedLabel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ESUI.inkSecondary)
                    }
                }
                .buttonStyle(.plain)
            }

            Button {
                ESHaptics.tap()
                navigationState.openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(ESUI.inkPrimary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, ESUI.screenHorizontalPadding)
        .padding(.top, ESUI.Space.xxs)
        .frame(maxWidth: 640)
    }

    private var showsCloudIndicator: Bool {
        statusCenter.cloudSummary.kind != .empty
    }

    private var cloudIndicatorColor: Color {
        switch statusCenter.cloudSummary.kind {
        case .ready: return ESUI.sage
        case .recoverableFailure, .offlineOrUnavailable: return ESUI.danger
        case .attentionNeeded, .needsConfiguration: return ESUI.terracotta
        default: return ESUI.inkTertiary
        }
    }

    private var cloudCollapsedLabel: String {
        switch statusCenter.cloudSummary.kind {
        case .ready: return "已同步"
        case .attentionNeeded: return "待确认"
        case .needsConfiguration: return "未登录"
        case .recoverableFailure, .offlineOrUnavailable: return "异常"
        default: return statusCenter.cloudSummary.text
        }
    }

    private var settingsNeedsAttention: Bool {
        statusCenter.summaries.values.contains {
            $0.kind == .needsAuthorization || $0.kind == .recoverableFailure
        }
    }

    // MARK: - Card 1: UT Horological Instrument Card

    private var isPreviewingUT: Bool {
        isDialDragging || abs(draftUTHours - UTTrackerMetrics.dailyReferenceHours) > 0.01
    }

    private var utHeroCard: some View {
        let summary = utViewModel.currentMonthSummary
        let currentProgress = max(summary.elapsedMonthProgress, 0)
        let projectedTotalHours = summary.totalHours + draftUTHours
        let projectedProgress = summary.elapsedMonthHours > 0
            ? projectedTotalHours / summary.elapsedMonthHours
            : 0
        let displayedProgress = isPreviewingUT ? projectedProgress : currentProgress
        let deltaPercentPoints = max(0, Int(((projectedProgress - currentProgress) * 100).rounded()))

        return VStack(alignment: .leading, spacing: ESUI.Space.md + 2) {
            HStack(alignment: .center, spacing: ESUI.Space.xs) {
                Button {
                    openFeatureID("uttracker")
                } label: {
                    Text(isPreviewingUT ? "滑动刻度预览" : "\(Self.monthLabel(for: summary.monthStart))工时")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isPreviewingUT ? ESUI.sage : ESUI.inkSecondary)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 8)

                machineSelectorMenu
            }

            Button {
                openFeatureID("uttracker")
            } label: {
                VStack(alignment: .leading, spacing: ESUI.Space.md + 2) {
                    HStack(alignment: .lastTextBaseline, spacing: ESUI.Space.sm) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(displayedProgress.formatted(.percent.precision(.fractionLength(0))))
                                .font(.system(size: 56, weight: .light).monospacedDigit())
                                .tracking(-2.2)
                                .foregroundStyle(isPreviewingUT ? ESUI.sage : ESUI.inkPrimary)
                                .contentTransition(.numericText())

                            if isPreviewingUT && deltaPercentPoints > 0 {
                                Text("+\(deltaPercentPoints)%")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(ESUI.sage)
                            }
                        }

                        Spacer(minLength: ESUI.Space.sm)

                        VStack(alignment: .trailing, spacing: 3) {
                            let shownHours = isPreviewingUT ? projectedTotalHours : summary.totalHours
                            Text("\(Self.hoursNumberText(shownHours)) / \(Self.hoursNumberText(summary.fullMonthHours))")
                                .font(.subheadline.weight(.medium).monospacedDigit())
                                .foregroundStyle(ESUI.inkPrimary)
                                .contentTransition(.numericText())

                            Text(utSubtitleText(summary: summary, isPreviewing: isPreviewingUT))
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(utSubtitleColor(summary: summary, isPreviewing: isPreviewingUT))
                        }
                    }

                    HorologicalScaleView(
                        currentProgress: currentProgress,
                        previewProgress: isPreviewingUT ? projectedProgress : nil,
                        targetRatio: UTTrackerMetrics.targetRatio
                    )
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Rectangle()
                .fill(ESUI.hairline)
                .frame(height: 0.75)

            HStack(spacing: ESUI.Space.sm) {
                UTTactileHourDial(
                    hours: $draftUTHours,
                    isDragging: $isDialDragging
                )

                Spacer(minLength: ESUI.Space.xs)

                Button(action: logDraftUTHours) {
                    HStack(spacing: 4) {
                        if didJustLogUT {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                            Text("已记入")
                                .font(.caption.weight(.semibold))
                        } else if isPreviewingUT {
                            Text("确认 \(Self.hoursNumberText(draftUTHours))")
                                .font(.caption.weight(.semibold).monospacedDigit())
                        } else {
                            Text("记入今日")
                                .font(.caption.weight(.semibold))
                        }
                    }
                    .foregroundStyle(isPreviewingUT || didJustLogUT ? Color.white : ESUI.surface)
                    .padding(.horizontal, 15)
                    .frame(height: 34)
                    .background(
                        Capsule()
                            .fill(isPreviewingUT || didJustLogUT ? ESUI.sage : ESUI.inkPrimary)
                    )
                    .animation(ESMotion.quick, value: isPreviewingUT)
                    .animation(ESMotion.quick, value: didJustLogUT)
                }
                .buttonStyle(.plain)
            }
        }
        .orbitBentoCard(padding: 22)
        .matchedTransitionSource(id: "uttracker", in: zoomNamespace) { source in
            source.clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
        }
    }

    private var machineSelectorMenu: some View {
        let machines = utViewModel.machines
        let labelText = activeMachineLabel

        return Group {
            if machines.isEmpty {
                Button {
                    openFeatureID("uttracker")
                } label: {
                    Text("设置机台")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(ESUI.inkSecondary)
                }
                .buttonStyle(.plain)
            } else {
                Menu {
                    ForEach(machines, id: \.self) { machine in
                        let factory = utViewModel.factoryByMachine[machine]
                        let display = factory.map { "\(machine) · \($0)" } ?? machine
                        Button {
                            ESHaptics.selection()
                            activeMachine = machine
                            UserDefaults.standard.set(machine, forKey: UTTrackerStorage.lastMachineKey)
                        } label: {
                            if machine == activeMachine {
                                Label(display, systemImage: "checkmark")
                            } else {
                                Text(display)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(labelText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ESUI.inkSecondary)
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(ESUI.inkTertiary)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
            }
        }
    }

    private var activeMachineLabel: String {
        guard !activeMachine.isEmpty else { return "未选机台" }
        if let factory = utViewModel.factoryByMachine[activeMachine], !factory.isEmpty {
            return "\(activeMachine) · \(factory)"
        }
        return activeMachine
    }

    private func utSubtitleText(summary: UTMonthSummary, isPreviewing: Bool) -> String {
        if isPreviewing {
            return "实时预览 · 含 +\(Self.hoursNumberText(draftUTHours))"
        }
        if summary.elapsedWorkingDays == 0 {
            return "本月首个工作日"
        }
        if summary.isTargetMet {
            let surplus = max(0, summary.totalHours - summary.targetHours)
            return surplus > 0.05
                ? "已越过目标 +\(Self.hoursNumberText(surplus))"
                : "已达成 70% 目标线"
        }
        return "距 70% 目标差 \(Self.hoursNumberText(summary.remainingToTarget))"
    }

    private func utSubtitleColor(summary: UTMonthSummary, isPreviewing: Bool) -> Color {
        if isPreviewing { return ESUI.sage }
        if summary.isTargetMet { return ESUI.sage }
        if summary.elapsedWorkingDays > 0 && summary.elapsedMonthProgress < UTTrackerMetrics.warningRatio {
            return ESUI.terracotta
        }
        return ESUI.inkSecondary
    }

    private func logDraftUTHours() {
        let loggedHours = draftUTHours
        let entry = utViewModel.addEntry(
            date: Date(),
            hours: loggedHours,
            note: "",
            machine: activeMachine
        )
        ESHaptics.success()

        withAnimation(ESMotion.quick) {
            didJustLogUT = true
            isDialDragging = false
            draftUTHours = UTTrackerMetrics.dailyReferenceHours
            undoCandidate = entry
        }

        undoDismissTask?.cancel()
        undoDismissTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1200))
            withAnimation(ESMotion.quick) {
                didJustLogUT = false
            }
            try? await Task.sleep(for: .seconds(3))
            withAnimation(ESMotion.content) {
                if undoCandidate?.id == entry.id {
                    undoCandidate = nil
                }
            }
        }
    }

    private func undoBanner(for entry: UTEntry) -> some View {
        let machineText = entry.machine.isEmpty ? "今日工时" : entry.machine
        return HStack(spacing: ESUI.Space.sm) {
            Image(systemName: "checkmark.circle.fill")
                .font(.subheadline)
                .foregroundStyle(ESUI.sage)

            Text("已为 \(machineText) 记入 \(Self.hoursNumberText(entry.hours))")
                .font(.footnote.weight(.medium))
                .foregroundStyle(ESUI.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                ESHaptics.impact(.light)
                undoDismissTask?.cancel()
                utViewModel.deleteEntry(entry)
                withAnimation(ESMotion.quick) {
                    undoCandidate = nil
                }
            } label: {
                Text("撤销")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ESUI.terracotta)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive(), in: .capsule)
        .shadow(color: .black.opacity(0.08), radius: 16, x: 0, y: 8)
    }

    // MARK: - Card 2: Open Things-Inspired Expense Checklist

    private var currentMonthClaim: MonthlyExpenseClaim? {
        let currentID = MonthlyExpenseClaim.makeID(for: Date())
        return expenseViewModel.monthlyClaims.first(where: { $0.id == currentID })
            ?? expenseViewModel.monthlyClaims.first
    }

    private var activeTravelClaim: TravelExpenseClaim? {
        expenseViewModel.overdueTravelClaims.first
            ?? expenseViewModel.travelClaims.first(where: { !$0.isCompleted })
    }

    private var expenseChecklistCard: some View {
        let claim = currentMonthClaim
        let overdueCount = expenseViewModel.overdueMonthlyClaims.count + expenseViewModel.overdueTravelClaims.count
        let pendingTravelCount = expenseViewModel.travelClaims.filter { !$0.isCompleted }.count
        let isAllDone = (claim?.isCompleted ?? true) && pendingTravelCount == 0 && overdueCount == 0
        let shouldShowBody = !isAllDone || isExpenseExpandedWhenResolved

        return VStack(alignment: .leading, spacing: ESUI.Space.md) {
            HStack(alignment: .center, spacing: ESUI.Space.xs) {
                Button {
                    openFeatureID("expense-assistant")
                } label: {
                    HStack(spacing: 8) {
                        Text(claim.map { "\(Self.monthLabel(for: $0.monthStart))报销" } ?? "报销助手")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(ESUI.inkPrimary)

                        if let claim {
                            Text("\(claim.completedItemCount)/4")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(claim.isCompleted ? ESUI.sage : ESUI.inkTertiary)
                                .contentTransition(.numericText())
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 8)

                if pendingTravelCount > 0 || overdueCount > 0 {
                    Button {
                        openFeatureID("expense-assistant")
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(ESUI.terracotta)
                                .frame(width: 5, height: 5)
                            Text(overdueCount > 0 ? "\(overdueCount) 项逾期" : "\(pendingTravelCount) 笔出差待提")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(ESUI.terracotta)
                        }
                    }
                    .buttonStyle(.plain)
                } else if isAllDone {
                    Button {
                        ESHaptics.selection()
                        withAnimation(ESMotion.content) {
                            isExpenseExpandedWhenResolved.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text("已结清")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(ESUI.sage)
                            Image(systemName: isExpenseExpandedWhenResolved ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(ESUI.inkTertiary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }

            if shouldShowBody, let claim {
                let fields = MonthlyExpenseField.allCases
                VStack(alignment: .leading, spacing: 13) {
                    HStack(spacing: ESUI.Space.md) {
                        expenseCheckItem(claim: claim, field: fields[0])
                        expenseCheckItem(claim: claim, field: fields[1])
                    }
                    HStack(spacing: ESUI.Space.md) {
                        expenseCheckItem(claim: claim, field: fields[2])
                        expenseCheckItem(claim: claim, field: fields[3])
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
            }

            if let travel = activeTravelClaim {
                Rectangle()
                    .fill(ESUI.hairline)
                    .frame(height: 0.75)

                Button {
                    openFeatureID("expense-assistant")
                } label: {
                    HStack(spacing: ESUI.Space.xs) {
                        Text(travel.resolvedTitle())
                            .font(.caption)
                            .foregroundStyle(ESUI.inkSecondary)
                            .lineLimit(1)

                        Spacer(minLength: 8)

                        Text(travelPendingStepText(travel))
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ESUI.terracotta)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .orbitBentoCard(padding: 22)
        .matchedTransitionSource(id: "expense-assistant", in: zoomNamespace) { source in
            source.clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
        }
    }

    private func expenseCheckItem(claim: MonthlyExpenseClaim, field: MonthlyExpenseField) -> some View {
        let status = claim.status(for: field)
        let isResolved = status.isResolved

        return Button {
            let next: ExpenseClaimItemStatus = isResolved ? .pending : .completed
            withAnimation(ESMotion.quick) {
                expenseViewModel.updateMonthlyStatus(claimID: claim.id, field: field, status: next)
            }
            if next == .completed && claim.completedItemCount + 1 == 4 {
                ESHaptics.success()
            } else {
                ESHaptics.selection()
            }
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    if isResolved {
                        Circle()
                            .fill(status == .completed ? ESUI.sage : ESUI.inkTertiary)
                            .frame(width: 18, height: 18)

                        Image(systemName: status == .completed ? "checkmark" : "minus")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(ESUI.surface)
                    } else {
                        Circle()
                            .strokeBorder(ESUI.inkTertiary.opacity(0.65), lineWidth: 1.25)
                            .frame(width: 18, height: 18)
                    }
                }
                .animation(.spring(duration: 0.22, bounce: 0.25), value: status)

                Text(field.title)
                    .font(.subheadline)
                    .foregroundStyle(isResolved ? ESUI.inkTertiary : ESUI.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("已完成", systemImage: "checkmark.circle") {
                expenseViewModel.updateMonthlyStatus(claimID: claim.id, field: field, status: .completed)
            }
            Button("不需要", systemImage: "minus.circle") {
                expenseViewModel.updateMonthlyStatus(claimID: claim.id, field: field, status: .notNeeded)
            }
            Button("重置为未开始", systemImage: "circle") {
                expenseViewModel.updateMonthlyStatus(claimID: claim.id, field: field, status: .pending)
            }
        }
    }

    private func travelPendingStepText(_ travel: TravelExpenseClaim) -> String {
        if !travel.travelApprovalStatus.isResolved {
            return travel.travelApprovalStatus == .submitted ? "审批待通过" : "审批待提交"
        }
        if !travel.perDiemStatus.isResolved {
            return "Per Diem 待提"
        }
        if !travel.expenseStatus.isResolved {
            return "Expense 待提"
        }
        return "待处理"
    }

    // MARK: - Card 3: Scalable Swiss Hairline Grid (OrbitHomeSlot == .grid)

    private var gridFeatures: [any AppFeature] {
        registry.moduleListFeatures.filter { $0.homeSlot == .grid }
    }

    private var gridRows: [[any AppFeature]] {
        stride(from: 0, to: gridFeatures.count, by: 2).map { index in
            Array(gridFeatures[index..<min(index + 2, gridFeatures.count)])
        }
    }

    private var servicesMonolithCard: some View {
        VStack(spacing: 0) {
            ForEach(Array(gridRows.enumerated()), id: \.offset) { rowIndex, rowFeatures in
                if rowIndex != 0 {
                    Rectangle()
                        .fill(ESUI.hairline)
                        .frame(height: 0.75)
                }

                HStack(spacing: 0) {
                    ForEach(Array(rowFeatures.enumerated()), id: \.element.id) { colIndex, feature in
                        if colIndex != 0 {
                            Rectangle()
                                .fill(ESUI.hairline)
                                .frame(width: 0.75)
                        }

                        monolithCell(
                            for: feature,
                            isFullWidth: rowFeatures.count == 1
                        )
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                .fill(ESUI.surface)
                .shadow(
                    color: .black.opacity(colorScheme == .dark ? 0.28 : 0.045),
                    radius: colorScheme == .dark ? 22 : 28,
                    x: 0,
                    y: 12
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
        )
    }

    private func monolithCell(for feature: any AppFeature, isFullWidth: Bool) -> some View {
        let meta = gridCellMeta(for: feature)
        let globalIndex = gridFeatures.firstIndex(where: { $0.id == feature.id }) ?? 0

        return Button {
            openFeature(feature)
        } label: {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center) {
                    Image(systemName: feature.iconName)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(ESUI.inkSecondary)

                    Spacer(minLength: 8)

                    Circle()
                        .fill(meta.isActive ? ESUI.sage : ESUI.inkTertiary.opacity(0.45))
                        .frame(width: 5, height: 5)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(feature.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(ESUI.inkPrimary)
                        .lineLimit(1)

                    Text(meta.subtitle)
                        .font(.caption)
                        .foregroundStyle(ESUI.inkSecondary)
                        .lineLimit(1)

                    Text(meta.footnote)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(meta.footnoteColor)
                        .lineLimit(1)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, minHeight: isFullWidth ? 104 : 126, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(AtelierCardPressStyle())
        .matchedTransitionSource(id: feature.id, in: zoomNamespace) { source in
            source.clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
        }
        .contextMenu {
            if globalIndex > 0 {
                Button("上移", systemImage: "arrow.up") {
                    moveGridFeature(at: globalIndex, by: -1)
                }
            }
            if globalIndex + 1 < gridFeatures.count {
                Button("下移", systemImage: "arrow.down") {
                    moveGridFeature(at: globalIndex, by: 1)
                }
            }
        }
    }

    private func gridCellMeta(for feature: any AppFeature) -> (subtitle: String, footnote: String, footnoteColor: Color, isActive: Bool) {
        switch feature.id {
        case "webdav":
            let count = storage.locations.count
            let activeName = storage.selectedLocation?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let protocolLabel: String = {
                guard !storage.locations.isEmpty else { return "WebDAV · SMB" }
                let hasSMB = storage.locations.contains(where: \.isSMB)
                let hasWebDAV = storage.locations.contains(where: { !$0.isSMB })
                switch (hasWebDAV, hasSMB) {
                case (true, true): return "WebDAV + SMB"
                case (false, true): return "SMB"
                default: return "WebDAV"
                }
            }()
            return (
                subtitle: activeName.isEmpty ? "外部存储服务器" : activeName,
                footnote: count == 0 ? "轻点配置连接" : "\(protocolLabel) · \(count) 个挂载",
                footnoteColor: count == 0 ? ESUI.inkTertiary : ESUI.inkTertiary,
                isActive: count > 0
            )
        case "qinglong-management":
            let profile = QingLongPanelLocalStore().loadProfile()
            if let profile {
                return (
                    subtitle: profile.hostLabel,
                    footnote: "已连接 · 定时运维",
                    footnoteColor: ESUI.sage,
                    isActive: true
                )
            }
            return (
                subtitle: "定时任务面板",
                footnote: "未连接面板",
                footnoteColor: ESUI.inkTertiary,
                isActive: false
            )
        default:
            let status = statusCenter.summary(for: feature.id)
            return (
                subtitle: feature.summary,
                footnote: status.text,
                footnoteColor: status.kind == .ready ? ESUI.sage : ESUI.inkSecondary,
                isActive: status.kind == .ready
            )
        }
    }

    // MARK: - Private Section & Whisper Footer

    private var privateAtelierSection: some View {
        let accent = ESUI.moduleColor(for: "hidden-space")

        return VStack(alignment: .leading, spacing: ESUI.Space.xs) {
            ForEach(unlockedHiddenFeatures, id: \.id) { feature in
                Button {
                    openFeature(feature)
                } label: {
                    HStack(spacing: ESUI.Space.sm) {
                        Image(systemName: feature.iconName)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(accent)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(feature.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(ESUI.inkPrimary)
                            Text("4KHD · JavDB · 离开自动隐私锁定")
                                .font(.caption2)
                                .foregroundStyle(ESUI.inkSecondary)
                        }

                        Spacer(minLength: ESUI.Space.xs)

                        Circle()
                            .fill(accent)
                            .frame(width: 5, height: 5)
                    }
                    .orbitBentoCard(padding: 20, tint: accent)
                    .contentShape(Rectangle())
                }
                .buttonStyle(AtelierCardPressStyle())
                .matchedTransitionSource(id: feature.id, in: zoomNamespace) { source in
                    source.clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
                }
            }
        }
    }

    private var whisperFooter: some View {
        Text("下拉同步云端 · 轻触卡片流畅展开")
            .font(.caption2)
            .foregroundStyle(ESUI.inkTertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, ESUI.Space.xs)
    }

    // MARK: - Routing & Feature Resolution

    private func syncActiveMachineIfNeeded() {
        let saved = utViewModel.lastMachine.trimmingCharacters(in: .whitespacesAndNewlines)
        if !saved.isEmpty && utViewModel.machines.contains(saved) {
            activeMachine = saved
        } else if activeMachine.isEmpty || !utViewModel.machines.contains(activeMachine) {
            activeMachine = utViewModel.machines.first ?? ""
        }
    }

    private func performPullToRefresh() async {
        ESHaptics.impact(.light)
        await cloudViewModel.syncIfPossible()
        expenseViewModel.refreshIfNeeded()
        syncActiveMachineIfNeeded()
        await statusCenter.refresh()
        ESHaptics.success()
    }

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

    // MARK: - Privacy & Navigation Actions

    private func unlockHiddenModulesIfNeeded() {
        dashboardTapCount += 1
        guard dashboardTapCount >= 5 else { return }
        dashboardTapCount = 0
        ESHaptics.impact(.soft)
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

    private func moveGridFeature(at index: Int, by offset: Int) {
        let target = index + offset
        guard gridFeatures.indices.contains(target) else { return }
        registry.moveModuleFeatures(
            ids: gridFeatures.map(\.id),
            fromOffsets: IndexSet(integer: index),
            toOffset: offset > 0 ? target + 1 : target
        )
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
        formatter.dateFormat = "M月d日 · EEEE"
        return formatter
    }()

    private static let monthFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月"
        return formatter
    }()

    private static func monthLabel(for date: Date) -> String {
        monthFormatter.string(from: date)
    }

    private static func hoursNumberText(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if abs(rounded.rounded() - rounded) < 0.01 {
            return "\(Int(rounded.rounded()))h"
        }
        return String(format: "%.1fh", rounded)
    }
}

// MARK: - 40-Tick Horological Scale

private struct HorologicalScaleView: View {
    let currentProgress: Double
    let previewProgress: Double?
    let targetRatio: Double

    private let totalTicks = 40

    var body: some View {
        let clampedCurrent = min(max(currentProgress, 0), 1)
        let currentIndex = Int((clampedCurrent * Double(totalTicks - 1)).rounded())
        let previewIndex = previewProgress.map {
            Int((min(max($0, 0), 1) * Double(totalTicks - 1)).rounded())
        } ?? currentIndex
        let targetIndex = Int((targetRatio * Double(totalTicks - 1)).rounded())

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(0..<totalTicks, id: \.self) { index in
                    let isTarget = index == targetIndex
                    let isLogged = index <= currentIndex
                    let isPreviewDelta = index > currentIndex && index <= previewIndex
                    let height: CGFloat = isTarget ? 26 : (index % 5 == 0 ? 16 : 11)

                    RoundedRectangle(cornerRadius: 1, style: .continuous)
                        .fill(tickColor(isTarget: isTarget, isLogged: isLogged, isPreviewDelta: isPreviewDelta))
                        .frame(width: isTarget ? 2 : 1.5, height: height)

                    if index < totalTicks - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
            .frame(height: 26, alignment: .bottom)
            .animation(ESMotion.quick, value: previewIndex)
            .animation(ESMotion.value, value: currentIndex)

            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .topLeading) {
                    Text("0%")
                        .font(.system(size: 10))
                        .foregroundStyle(ESUI.inkTertiary)
                        .position(x: 10, y: 6)

                    Text("70% 目标线")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(ESUI.sage)
                        .position(x: width * targetRatio, y: 6)

                    Text("100%")
                        .font(.system(size: 10))
                        .foregroundStyle(ESUI.inkTertiary)
                        .position(x: max(18, width - 14), y: 6)
                }
            }
            .frame(height: 14)
        }
    }

    private func tickColor(isTarget: Bool, isLogged: Bool, isPreviewDelta: Bool) -> Color {
        if isPreviewDelta { return ESUI.sage }
        if isTarget { return ESUI.sage }
        if isLogged { return ESUI.inkPrimary }
        return ESUI.inkTertiary.opacity(0.32)
    }
}

// MARK: - Open Tactile Hour Dial (Horizontal Drag + 1-Tap Step)

private struct UTTactileHourDial: View {
    @Binding var hours: Double
    @Binding var isDragging: Bool

    @State private var dragBaseHours: Double?

    private let minHours: Double = 0.5
    private let maxHours: Double = 16.0
    private let step: Double = 0.5
    private let pointsPerStep: CGFloat = 24

    var body: some View {
        let offsets = [-1.0, -0.5, 0.0, 0.5, 1.0]

        HStack(spacing: 12) {
            ForEach(offsets, id: \.self) { offset in
                let candidate = snapped(hours + offset)
                let isCenter = abs(offset) < 0.01
                let isInBounds = candidate >= minHours - 0.01 && candidate <= maxHours + 0.01 && abs(candidate - (hours + offset)) < 0.01

                Button {
                    guard !isCenter, isInBounds else { return }
                    ESHaptics.selection()
                    withAnimation(ESMotion.quick) {
                        hours = candidate
                    }
                } label: {
                    VStack(spacing: 3) {
                        Text(isCenter ? formatCenter(hours) : formatNeighbor(candidate))
                            .font(.system(size: isCenter ? 14 : 12, weight: isCenter ? .semibold : .regular).monospacedDigit())
                            .foregroundStyle(centerOrNeighborColor(offset: offset, inBounds: isInBounds))
                            .contentTransition(.numericText())

                        Circle()
                            .fill(isDragging ? ESUI.sage : ESUI.inkPrimary)
                            .frame(width: 4, height: 4)
                            .opacity(isCenter ? 1 : 0)
                    }
                    .frame(minWidth: isCenter ? 36 : 24, minHeight: 28)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isCenter || !isInBounds)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 5)
                .onChanged { value in
                    if dragBaseHours == nil {
                        dragBaseHours = hours
                        isDragging = true
                    }
                    let base = dragBaseHours ?? hours
                    let steps = Int((value.translation.width / pointsPerStep).rounded())
                    let next = min(max(snapped(base + Double(steps) * step), minHours), maxHours)
                    if abs(next - hours) >= 0.01 {
                        ESHaptics.selection()
                        withAnimation(ESMotion.quick) {
                            hours = next
                        }
                    }
                }
                .onEnded { _ in
                    dragBaseHours = nil
                    isDragging = false
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今日工时调节")
        .accessibilityValue("\(formatCenter(hours))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                hours = min(maxHours, snapped(hours + step))
            case .decrement:
                hours = max(minHours, snapped(hours - step))
            @unknown default:
                break
            }
        }
    }

    private func centerOrNeighborColor(offset: Double, inBounds: Bool) -> Color {
        if abs(offset) < 0.01 {
            return isDragging ? ESUI.sage : ESUI.inkPrimary
        }
        guard inBounds else { return .clear }
        return abs(offset) <= 0.6 ? ESUI.inkSecondary : ESUI.inkTertiary.opacity(0.65)
    }

    private func snapped(_ value: Double) -> Double {
        (value * 2).rounded() / 2
    }

    private func formatCenter(_ value: Double) -> String {
        String(format: "%.1fh", value)
    }

    private func formatNeighbor(_ value: Double) -> String {
        String(format: "%.1f", value)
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
