import SwiftUI

public struct ExpenseAssistantView: View {
    private enum SectionTab: Hashable {
        case monthly
        case travel
    }

    @StateObject private var viewModel = ExpenseAssistantViewModel()
    @StateObject private var notificationManager = ExpenseAssistantNotificationManager.shared
    @State private var selectedTab: SectionTab = .monthly
    @State private var showingAddTravelSheet = false
    @State private var showingSettings = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ESUI.Space.lg) {
                overviewMonolithCard

                AtelierSegmentedControl(
                    options: [
                        .init(value: .monthly, title: "月度报销", count: viewModel.monthlyClaims.count),
                        .init(value: .travel, title: "出差报销", count: viewModel.travelClaims.count)
                    ],
                    selection: $selectedTab
                )

                if selectedTab == .monthly {
                    monthlyClaimsSection
                        .transition(.opacity.combined(with: .move(edge: .leading)))
                } else {
                    travelClaimsSection
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }
            }
            .padding(.horizontal, ESUI.screenHorizontalPadding)
            .padding(.top, ESUI.Space.sm)
            .padding(.bottom, ESUI.Space.xxl)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .esScreenBackground()
        .navigationTitle("报销助手")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(ESUI.inkPrimary)
                }
                .accessibilityLabel("报销设置")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddTravelSheet = true
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(ESUI.inkPrimary)
                }
                .accessibilityLabel("新增出差")
            }
        }
        .sheet(isPresented: $showingAddTravelSheet) {
            AddTravelClaimSheet(viewModel: viewModel)
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                ExpenseAssistantSettingsDetailView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { showingSettings = false }
                                .fontWeight(.semibold)
                        }
                    }
            }
        }
        .navigationDestination(for: MonthlyExpenseClaim.self) { claim in
            MonthlyClaimDetailView(viewModel: viewModel, claimID: claim.id)
        }
        .navigationDestination(for: TravelExpenseClaim.self) { claim in
            TravelClaimDetailView(viewModel: viewModel, claimID: claim.id)
        }
        .task {
            viewModel.refreshIfNeeded()
            await notificationManager.configure()
        }
    }

    // MARK: - Overview Monolith

    private var overviewMonolithCard: some View {
        let monthlyOverdue = viewModel.overdueMonthlyClaims.count
        let travelOverdue = viewModel.overdueTravelClaims.count

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Button {
                    ESHaptics.selection()
                    withAnimation(ESMotion.quick) { selectedTab = .monthly }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("月单逾期")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ESUI.inkSecondary)

                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(monthlyOverdue)")
                                .font(.system(size: 36, weight: .light).monospacedDigit())
                                .foregroundStyle(monthlyOverdue > 0 ? ESUI.terracotta : ESUI.inkPrimary)
                            Text("项")
                                .font(.caption)
                                .foregroundStyle(ESUI.inkTertiary)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Rectangle()
                    .fill(ESUI.hairline)
                    .frame(width: 0.75)

                Button {
                    ESHaptics.selection()
                    withAnimation(ESMotion.quick) { selectedTab = .travel }
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("出差逾期")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(ESUI.inkSecondary)

                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(travelOverdue)")
                                .font(.system(size: 36, weight: .light).monospacedDigit())
                                .foregroundStyle(travelOverdue > 0 ? ESUI.terracotta : ESUI.inkPrimary)
                            Text("项")
                                .font(.caption)
                                .foregroundStyle(ESUI.inkTertiary)
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Rectangle()
                .fill(ESUI.hairline)
                .frame(height: 0.75)

            HStack(spacing: ESUI.Space.xs) {
                Circle()
                    .fill(notificationManager.notificationsEnabled ? ESUI.sage : ESUI.terracotta)
                    .frame(width: 5, height: 5)

                Text(nextReminderText)
                    .font(.caption)
                    .foregroundStyle(ESUI.inkSecondary)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
        }
        .background(
            RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                .fill(ESUI.surface)
        )
        .clipShape(RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ESUI.Radius.bento, style: .continuous)
                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
        )
    }

    // MARK: - Monthly Claims Section

    @ViewBuilder
    private var monthlyClaimsSection: some View {
        if viewModel.monthlyClaims.isEmpty {
            ESEmptyState(
                title: "暂无月度报销",
                message: "系统会按月份自动生成月单。",
                systemImage: "calendar"
            )
        } else {
            VStack(spacing: ESUI.Space.md) {
                ForEach(viewModel.monthlyClaims) { claim in
                    MonthlyAtelierCard(
                        claim: claim,
                        isOverdue: viewModel.overdueMonthlyClaimIDs.contains(claim.id),
                        onCycleStatus: { field in
                            let current = claim.status(for: field)
                            viewModel.updateMonthlyStatus(
                                claimID: claim.id,
                                field: field,
                                status: current.nextCycled
                            )
                        },
                        onSetStatus: { field, status in
                            viewModel.updateMonthlyStatus(claimID: claim.id, field: field, status: status)
                        },
                        onCompleteAll: {
                            for field in MonthlyExpenseField.allCases
                            where !claim.status(for: field).isResolved {
                                viewModel.updateMonthlyStatus(
                                    claimID: claim.id,
                                    field: field,
                                    status: .completed
                                )
                            }
                            ESHaptics.success()
                        }
                    )
                }
            }
        }
    }

    // MARK: - Travel Claims Section

    @ViewBuilder
    private var travelClaimsSection: some View {
        if viewModel.travelClaims.isEmpty {
            ESEmptyState(
                title: "还没有出差报销单",
                message: "点右上角 + 新增出差，开始跟踪审批与报销项。",
                systemImage: "airplane",
                actionTitle: "新增出差",
                action: { showingAddTravelSheet = true }
            )
        } else {
            VStack(spacing: ESUI.Space.md) {
                ForEach(viewModel.travelClaims) { claim in
                    NavigationLink(value: claim) {
                        TravelAtelierCard(
                            claim: claim,
                            isOverdue: viewModel.overdueTravelClaimIDs.contains(claim.id)
                        )
                    }
                    .buttonStyle(AtelierCardPressStyle())
                }
            }
        }
    }

    private var nextReminderText: String {
        guard notificationManager.notificationsEnabled else {
            return "提醒通知未开启 · 轻点右上角设置开启"
        }

        guard let nextReminderDate = viewModel.nextReminderDate else {
            return "当前没有待提醒报销单"
        }

        return "下次提醒：\(nextReminderDate.formatted(.dateTime.month().day().hour().minute()))"
    }
}

// MARK: - Monthly Atelier Card

private struct MonthlyAtelierCard: View {
    let claim: MonthlyExpenseClaim
    let isOverdue: Bool
    let onCycleStatus: (MonthlyExpenseField) -> Void
    let onSetStatus: (MonthlyExpenseField, ExpenseClaimItemStatus) -> Void
    let onCompleteAll: () -> Void

    var body: some View {
        let fields = MonthlyExpenseField.allCases

        VStack(alignment: .leading, spacing: ESUI.Space.md) {
            HStack(alignment: .center, spacing: ESUI.Space.xs) {
                NavigationLink(value: claim) {
                    HStack(spacing: 8) {
                        Text(claim.monthStart.formatted(.dateTime.year().month()))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(ESUI.inkPrimary)

                        Text("\(claim.completedItemCount)/4")
                            .font(.caption.weight(.medium).monospacedDigit())
                            .foregroundStyle(claim.isCompleted ? ESUI.sage : ESUI.inkTertiary)

                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(ESUI.inkTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: 8)

                if !claim.isCompleted {
                    Button("全部完成", action: onCompleteAll)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(ESUI.sage)
                        .buttonStyle(.plain)
                }

                if isOverdue {
                    Text("逾期")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ESUI.terracotta)
                } else if claim.isCompleted {
                    Text("已结清")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ESUI.sage)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: ESUI.Space.md) {
                    checkItem(fields[0])
                    checkItem(fields[1])
                }
                HStack(spacing: ESUI.Space.md) {
                    checkItem(fields[2])
                    checkItem(fields[3])
                }
            }
        }
        .orbitBentoCard(padding: 20)
    }

    private func checkItem(_ field: MonthlyExpenseField) -> some View {
        let status = claim.status(for: field)
        let isResolved = status.isResolved

        return Button {
            ESHaptics.selection()
            withAnimation(ESMotion.quick) {
                onCycleStatus(field)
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
            Button("已完成", systemImage: "checkmark.circle") { onSetStatus(field, .completed) }
            Button("不需要", systemImage: "minus.circle") { onSetStatus(field, .notNeeded) }
            Button("未开始", systemImage: "circle") { onSetStatus(field, .pending) }
        }
        .accessibilityLabel("\(field.title)\(status.title)，点击切换")
    }
}

// MARK: - Travel Atelier Card

private struct TravelAtelierCard: View {
    let claim: TravelExpenseClaim
    let isOverdue: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: ESUI.Space.sm + 2) {
            HStack(alignment: .firstTextBaseline, spacing: ESUI.Space.xs) {
                Text(claim.resolvedTitle())
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(ESUI.inkPrimary)
                    .lineLimit(2)

                Spacer(minLength: 8)

                if isOverdue {
                    Text("逾期")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ESUI.terracotta)
                } else if claim.isCompleted {
                    Text("已完成")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(ESUI.sage)
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(ESUI.inkTertiary)
            }

            Text(dateSummaryText)
                .font(.caption)
                .foregroundStyle(ESUI.inkSecondary)

            Rectangle()
                .fill(ESUI.hairline)
                .frame(height: 0.75)

            HStack(spacing: ESUI.Space.md) {
                pipelineStep(
                    title: "TA \(claim.travelApprovalStatus.title)",
                    resolved: claim.travelApprovalStatus.isResolved,
                    inProgress: claim.travelApprovalStatus == .submitted
                )
                pipelineStep(
                    title: "Per Diem \(claim.perDiemStatus.title)",
                    resolved: claim.perDiemStatus.isResolved,
                    inProgress: false
                )
                pipelineStep(
                    title: "Expense \(claim.expenseStatus.title)",
                    resolved: claim.expenseStatus.isResolved,
                    inProgress: false
                )
            }
        }
        .orbitBentoCard(padding: 20)
    }

    private func pipelineStep(title: String, resolved: Bool, inProgress: Bool) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(resolved ? ESUI.sage : (inProgress ? ESUI.terracotta : ESUI.inkTertiary.opacity(0.45)))
                .frame(width: 5, height: 5)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(resolved ? ESUI.inkSecondary : ESUI.inkPrimary)
                .lineLimit(1)
        }
    }

    private var dateSummaryText: String {
        let startText = claim.startDate.formatted(.dateTime.month().day().hour().minute())
        guard let endDate = claim.endDate else {
            return "开始：\(startText) · 结束时间未填写"
        }
        return "\(startText) – \(endDate.formatted(.dateTime.month().day().hour().minute()))"
    }
}

extension ExpenseClaimItemStatus {
    var nextCycled: ExpenseClaimItemStatus {
        switch self {
        case .pending:
            return .completed
        case .completed:
            return .notNeeded
        case .notNeeded:
            return .pending
        }
    }

    var capsuleSymbol: String {
        switch self {
        case .pending:
            return "circle"
        case .completed:
            return "checkmark.circle.fill"
        case .notNeeded:
            return "minus.circle"
        }
    }

    var capsuleColor: Color {
        switch self {
        case .pending:
            return ESUI.terracotta
        case .completed:
            return ESUI.sage
        case .notNeeded:
            return ESUI.inkTertiary
        }
    }
}

// MARK: - Detail

private struct MonthlyClaimDetailView: View {
    @ObservedObject var viewModel: ExpenseAssistantViewModel
    let claimID: String

    var body: some View {
        Group {
            if let claim = viewModel.monthlyClaim(id: claimID) {
                List {
                    Section {
                        ESValueRow(
                            title: "月份",
                            value: claim.monthStart.formatted(.dateTime.year().month())
                        )
                        ESValueRow(
                            title: "完成情况",
                            value: claim.isCompleted ? "已完成" : "\(claim.completedItemCount)/4 项已处理"
                        )
                    }
                    .listRowBackground(ESUI.surface)
                    .listRowSeparatorTint(ESUI.hairline)

                    Section("报销项") {
                        ForEach(MonthlyExpenseField.allCases) { field in
                            Picker(field.title, selection: binding(for: field)) {
                                ForEach(ExpenseClaimItemStatus.allCases) { status in
                                    Text(status.title).tag(status)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }
                    .listRowBackground(ESUI.surface)
                    .listRowSeparatorTint(ESUI.hairline)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .esScreenBackground()
                .navigationTitle(claim.monthStart.formatted(.dateTime.year().month()))
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ESErrorState(title: "月度报销单不存在", message: "该单据可能已被删除。")
                    .esScreenBackground()
            }
        }
    }

    private func binding(for field: MonthlyExpenseField) -> Binding<ExpenseClaimItemStatus> {
        Binding {
            viewModel.monthlyClaim(id: claimID)?.status(for: field) ?? .pending
        } set: { newValue in
            viewModel.updateMonthlyStatus(claimID: claimID, field: field, status: newValue)
        }
    }
}

private struct TravelClaimDetailView: View {
    @ObservedObject var viewModel: ExpenseAssistantViewModel
    let claimID: UUID

    var body: some View {
        Group {
            if let claim = viewModel.travelClaim(id: claimID) {
                List {
                    Section("基本信息") {
                        TextField(
                            "出差标题（可选）",
                            text: Binding(
                                get: { viewModel.travelClaim(id: claimID)?.title ?? "" },
                                set: { viewModel.updateTravelTitle(claimID: claimID, title: $0) }
                            )
                        )

                        DatePicker(
                            "开始时间",
                            selection: Binding(
                                get: { viewModel.travelClaim(id: claimID)?.startDate ?? claim.startDate },
                                set: { viewModel.updateTravelStartDate(claimID: claimID, startDate: $0) }
                            ),
                            displayedComponents: [.date, .hourAndMinute]
                        )

                        Toggle(
                            "已填写结束时间",
                            isOn: Binding(
                                get: { viewModel.travelClaim(id: claimID)?.endDate != nil },
                                set: { isOn in
                                    let claim = viewModel.travelClaim(id: claimID)
                                    let defaultEndDate = claim?.endDate ?? claim?.startDate ?? Date()
                                    viewModel.updateTravelEndDate(
                                        claimID: claimID,
                                        endDate: isOn ? defaultEndDate : nil
                                    )
                                }
                            )
                        )

                        if claim.endDate != nil {
                            DatePicker(
                                "结束时间",
                                selection: Binding(
                                    get: { viewModel.travelClaim(id: claimID)?.endDate ?? claim.startDate },
                                    set: { viewModel.updateTravelEndDate(claimID: claimID, endDate: $0) }
                                ),
                                in: claim.startDate...,
                                displayedComponents: [.date, .hourAndMinute]
                            )
                        }
                    }
                    .listRowBackground(ESUI.surface)
                    .listRowSeparatorTint(ESUI.hairline)

                    Section("TA") {
                        Picker(
                            "Travel Approval",
                            selection: Binding(
                                get: { viewModel.travelClaim(id: claimID)?.travelApprovalStatus ?? .pending },
                                set: { viewModel.updateTravelApprovalStatus(claimID: claimID, status: $0) }
                            )
                        ) {
                            ForEach(TravelApprovalStatus.allCases) { status in
                                Text(status.title).tag(status)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                    .listRowBackground(ESUI.surface)
                    .listRowSeparatorTint(ESUI.hairline)

                    Section("报销项") {
                        ForEach(TravelExpenseField.allCases) { field in
                            Picker(
                                field.title,
                                selection: Binding(
                                    get: { viewModel.travelClaim(id: claimID)?.status(for: field) ?? .pending },
                                    set: { viewModel.updateTravelStatus(claimID: claimID, field: field, status: $0) }
                                )
                            ) {
                                ForEach(ExpenseClaimItemStatus.allCases) { status in
                                    Text(status.title).tag(status)
                                }
                            }
                            .pickerStyle(.menu)
                        }
                    }
                    .listRowBackground(ESUI.surface)
                    .listRowSeparatorTint(ESUI.hairline)

                    Section {
                        ESValueRow(
                            title: "整单状态",
                            value: claim.isCompleted ? "已完成" : "待处理"
                        )
                    }
                    .listRowBackground(ESUI.surface)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .esScreenBackground()
                .navigationTitle(claim.resolvedTitle())
                .navigationBarTitleDisplayMode(.inline)
            } else {
                ESErrorState(title: "出差报销单不存在", message: "该单据可能已被删除。")
                    .esScreenBackground()
            }
        }
    }
}

// MARK: - Sheet

private struct AddTravelClaimSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var viewModel: ExpenseAssistantViewModel
    @State private var title = ""
    @State private var startDate = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("出差标题（可选）", text: $title)
                    DatePicker("开始时间", selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                }
                .listRowBackground(ESUI.surface)
                .listRowSeparatorTint(ESUI.hairline)
            }
            .scrollContentBackground(.hidden)
            .esScreenBackground()
            .navigationTitle("新增出差")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        viewModel.addTravelClaim(title: title, startDate: startDate)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        ExpenseAssistantView()
    }
}
