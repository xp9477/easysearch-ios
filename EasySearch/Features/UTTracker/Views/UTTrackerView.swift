import SwiftUI
import UIKit

public struct UTTrackerView: View {
    @StateObject private var viewModel = UTTrackerViewModel()
    @State private var selectedDate = Date()
    @State private var draftHours = UTTrackerMetrics.dailyReferenceHours
    @State private var draftNote = ""
    @State private var selectedFactory: String
    @State private var selectedMachine = ""
    @State private var newMachineName = ""
    @State private var showingMoreOptions = false
    @State private var showingSettings = false
    @State private var showingHistory = false

    public init() {
        let initialFactory = UserDefaults.standard.string(forKey: UTTrackerStorage.lastFactoryKey)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let savedFactories = UserDefaults.standard.stringArray(forKey: UTTrackerStorage.factoriesKey)?
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty } ?? []
        let effectiveFactories = (savedFactories.count == 2 && savedFactories[0] != savedFactories[1])
            ? savedFactories
            : UTFactoryLayout.defaultFactories

        let factory: String
        if let initialFactory, effectiveFactories.contains(initialFactory) {
            factory = initialFactory
        } else {
            factory = ""
        }
        _selectedFactory = State(initialValue: factory)
        _selectedMachine = State(initialValue: UserDefaults.standard.string(forKey: UTTrackerStorage.lastMachineKey) ?? "")
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ESUI.Space.lg) {
                progressCard
                quickLogCard
                machineDurationCard
                if !viewModel.currentMonthEntries.isEmpty {
                    currentMonthEntriesCard
                }
                historyDisclosure
            }
            .padding(.horizontal, ESUI.screenHorizontalPadding)
            .padding(.top, ESUI.Space.sm)
            .padding(.bottom, ESUI.Space.xxl)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .esScreenBackground()
        .onAppear {
            if !selectedFactory.isEmpty && !viewModel.factories.contains(selectedFactory) {
                selectedFactory = viewModel.lastFactory
            }
            if selectedMachine.isEmpty && !viewModel.lastMachine.isEmpty {
                selectedMachine = viewModel.lastMachine
            }
        }
        .navigationTitle("UT 记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundStyle(ESUI.inkPrimary)
                }
                .accessibilityLabel("UT 设置")
            }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                UTTrackerSettingsDetailView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("完成") { showingSettings = false }
                                .fontWeight(.semibold)
                        }
                    }
            }
        }
    }

    // MARK: - Horological Progress Hero

    private var progressCard: some View {
        let summary = viewModel.currentMonthSummary
        let currentProgress = max(summary.elapsedMonthProgress, 0)
        let isPreviewingCurrentMonth = viewModel.isInCurrentMonth(selectedDate) && draftHours > 0
        let projectedTotal = summary.totalHours + (isPreviewingCurrentMonth ? draftHours : 0)
        let projectedProgress = summary.elapsedMonthHours > 0
            ? projectedTotal / summary.elapsedMonthHours
            : 0

        return VStack(alignment: .leading, spacing: ESUI.Space.md + 2) {
            HStack {
                Text(monthRangeText(for: summary))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ESUI.inkSecondary)

                Spacer()

                Text(summary.isTargetMet ? "已达标" : "目标 70%")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(summary.isTargetMet ? ESUI.sage : ESUI.terracotta)
            }

            HStack(alignment: .lastTextBaseline, spacing: ESUI.Space.sm) {
                Text(percentText(for: currentProgress))
                    .font(.system(size: 56, weight: .light).monospacedDigit())
                    .tracking(-2.2)
                    .foregroundStyle(ESUI.inkPrimary)
                    .contentTransition(.numericText())

                if isPreviewingCurrentMonth {
                    let delta = max(0, Int(((projectedProgress - currentProgress) * 100).rounded()))
                    if delta > 0 {
                        Text("→ \(percentText(for: projectedProgress))")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(ESUI.sage)
                            .contentTransition(.numericText())
                    }
                }

                Spacer(minLength: ESUI.Space.sm)

                VStack(alignment: .trailing, spacing: 3) {
                    Text("\(hoursText(summary.totalHours)) / \(hoursText(summary.elapsedMonthHours))h")
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(ESUI.inkPrimary)

                    if summary.isTargetMet {
                        let surplus = max(0, summary.totalHours - summary.targetHours)
                        Text(surplus > 0.05 ? "已越过目标 +\(hoursText(surplus))h" : "已达成 70% 目标线")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ESUI.sage)
                    } else {
                        Text("距 70% 目标差 \(hoursText(summary.remainingToTarget))h")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(ESUI.terracotta)
                    }
                }
            }

            HorologicalScaleView(
                currentProgress: currentProgress,
                previewProgress: isPreviewingCurrentMonth ? projectedProgress : nil,
                targetRatio: UTTrackerMetrics.targetRatio
            )
        }
        .orbitBentoCard(padding: 22)
    }

    // MARK: - Atelier Quick Log

    private var quickLogCard: some View {
        VStack(alignment: .leading, spacing: ESUI.Space.md + 2) {
            HStack(alignment: .center) {
                Text("记录工时")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(ESUI.inkPrimary)
                Spacer()
                DatePicker("", selection: $selectedDate, displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .tint(ESUI.sage)
            }

            VStack(alignment: .leading, spacing: ESUI.Space.xs) {
                Text("厂区")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ESUI.inkSecondary)

                HStack(spacing: ESUI.Space.xs) {
                    presetButton(
                        title: "不选",
                        isSelected: selectedFactory.isEmpty
                    ) {
                        selectedFactory = ""
                        viewModel.rememberFactory("")
                    }

                    ForEach(viewModel.factories, id: \.self) { factory in
                        presetButton(
                            title: factory,
                            isSelected: selectedFactory == factory
                        ) {
                            selectedFactory = factory
                            viewModel.rememberFactory(factory)
                            if !selectedMachine.isEmpty, !viewModel.machines(in: factory).contains(selectedMachine) {
                                selectedMachine = ""
                                viewModel.rememberMachine("")
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: ESUI.Space.xs) {
                Text("机台")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ESUI.inkSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 72), spacing: ESUI.Space.xs)],
                    alignment: .leading,
                    spacing: ESUI.Space.xs
                ) {
                    presetButton(
                        title: "不选",
                        isSelected: selectedMachine.isEmpty
                    ) {
                        selectedMachine = ""
                        viewModel.rememberMachine("")
                    }

                    ForEach(viewModel.machines(in: selectedFactory), id: \.self) { machine in
                        presetButton(
                            title: machine,
                            isSelected: selectedMachine == machine
                        ) {
                            selectedMachine = machine
                            viewModel.rememberMachine(machine)
                        }
                    }
                }

                HStack(spacing: ESUI.Space.xs) {
                    TextField("新机台名称", text: $newMachineName)
                        .font(.subheadline)
                        .foregroundStyle(ESUI.inkPrimary)
                        .padding(.horizontal, ESUI.Space.sm)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: ESUI.Radius.sm, style: .continuous)
                                .fill(ESUI.elevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: ESUI.Radius.sm, style: .continuous)
                                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
                        )
                        .onSubmit(addNewMachine)

                    let canAdd = !newMachineName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    Button(action: addNewMachine) {
                        Text("添加")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, ESUI.Space.md)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: ESUI.Radius.sm, style: .continuous)
                                    .fill(canAdd ? ESUI.inkPrimary : ESUI.elevated)
                            )
                            .foregroundStyle(canAdd ? ESUI.surface : ESUI.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canAdd)
                }
            }

            VStack(alignment: .leading, spacing: ESUI.Space.xs) {
                Text("时长")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(ESUI.inkSecondary)

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 72), spacing: ESUI.Space.xs)],
                    alignment: .leading,
                    spacing: ESUI.Space.xs
                ) {
                    ForEach(quickHourOptions, id: \.self) { hours in
                        presetButton(
                            title: "\(hoursText(hours))h",
                            isSelected: draftHours == hours
                        ) {
                            draftHours = hours
                        }
                    }

                    if let remainingSuggestion = remainingSuggestionHours {
                        presetButton(
                            title: "补齐 \(hoursText(remainingSuggestion))h",
                            isSelected: draftHours == remainingSuggestion
                        ) {
                            draftHours = remainingSuggestion
                        }
                    }
                }
            }

            ESPrimaryCTA(
                title: saveButtonTitle,
                systemImage: "plus",
                enabled: draftHours > 0,
                action: saveEntry
            )

            Rectangle()
                .fill(ESUI.hairline)
                .frame(height: 0.75)

            DisclosureGroup("微调与备注", isExpanded: $showingMoreOptions) {
                VStack(alignment: .leading, spacing: ESUI.Space.sm) {
                    Stepper(value: $draftHours, in: 0.5...16, step: 0.5) {
                        HStack {
                            Text("精确微调")
                                .font(.subheadline)
                                .foregroundStyle(ESUI.inkSecondary)
                            Spacer()
                            Text("\(hoursText(draftHours))h")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(ESUI.inkPrimary)
                        }
                    }

                    TextField("备注（可选）", text: $draftNote, axis: .vertical)
                        .font(.subheadline)
                        .lineLimit(3, reservesSpace: false)
                        .padding(.horizontal, ESUI.Space.sm)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: ESUI.Radius.sm, style: .continuous)
                                .fill(ESUI.elevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: ESUI.Radius.sm, style: .continuous)
                                .strokeBorder(ESUI.hairline, lineWidth: 0.75)
                        )

                    projectedBanner
                }
                .padding(.top, ESUI.Space.xs)
            }
            .font(.subheadline.weight(.medium))
            .tint(ESUI.inkSecondary)
        }
        .orbitBentoCard(padding: 22)
    }

    private var projectedBanner: some View {
        let summary = selectedMonthSummary
        let isProjectedTargetMet = (summary.totalHours + draftHours) >= summary.targetHours

        return ESStatusBanner(
            title: "保存后\(projectedMonthLabel)共 \(hoursText(summary.totalHours + draftHours)) / \(hoursText(summary.targetHours))h",
            message: isProjectedTargetMet ? "可达到 70% 目标" : "仍未达标",
            systemImage: isProjectedTargetMet ? "checkmark.seal.fill" : "scope",
            tone: isProjectedTargetMet ? .success : .warning
        )
    }

    // MARK: - Machine Duration Ledger

    private var machineDurationCard: some View {
        let totals = viewModel.machineDurationTotals
        let maxHours = totals.map(\.totalHours).max() ?? 0.0
        let grandTotal = totals.reduce(0) { $0 + $1.totalHours }

        return VStack(alignment: .leading, spacing: ESUI.Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("机台时长 · 近一年")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(ESUI.inkPrimary)
                Spacer()
                if !totals.isEmpty {
                    Text("共 \(hoursText(grandTotal))h")
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(ESUI.inkSecondary)
                }
            }

            if totals.isEmpty {
                Text("暂无机台记录")
                    .font(.footnote)
                    .foregroundStyle(ESUI.inkTertiary)
                    .padding(.vertical, ESUI.Space.xs)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(totals.enumerated()), id: \.element.id) { index, item in
                        if index != 0 {
                            Rectangle()
                                .fill(ESUI.hairline)
                                .frame(height: 0.75)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.machine)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(ESUI.inkPrimary)

                                Spacer(minLength: ESUI.Space.sm)

                                Text("\(hoursText(item.totalHours))h")
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(item.totalHours > 0 ? ESUI.inkPrimary : ESUI.inkTertiary)
                            }

                            GeometryReader { geo in
                                let progress = maxHours > 0 ? (item.totalHours / maxHours) : 0
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(ESUI.elevated)
                                    if progress > 0 {
                                        Capsule()
                                            .fill(index == 0 ? ESUI.sage : ESUI.inkPrimary.opacity(0.65))
                                            .frame(width: max(4, geo.size.width * CGFloat(progress)))
                                    }
                                }
                            }
                            .frame(height: 3)
                        }
                        .padding(.vertical, 12)
                    }
                }
            }
        }
        .orbitBentoCard(padding: 22)
    }

    // MARK: - Current Month Entries Ledger

    private var currentMonthEntriesCard: some View {
        VStack(alignment: .leading, spacing: ESUI.Space.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text("本月记录")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(ESUI.inkPrimary)
                Spacer()
                Text("\(viewModel.currentMonthEntries.count) 条")
                    .font(.caption.weight(.medium).monospacedDigit())
                    .foregroundStyle(ESUI.inkSecondary)
            }

            VStack(spacing: 0) {
                ForEach(Array(viewModel.currentMonthEntries.enumerated()), id: \.element.id) { index, entry in
                    if index != 0 {
                        Rectangle()
                            .fill(ESUI.hairline)
                            .frame(height: 0.75)
                    }

                    HStack(spacing: ESUI.Space.sm) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entryTitle(for: entry))
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(ESUI.inkPrimary)
                            if !entry.machine.isEmpty {
                                Text(entry.machine)
                                    .font(.caption)
                                    .foregroundStyle(ESUI.inkSecondary)
                            }
                            if !entry.note.isEmpty {
                                Text(entry.note)
                                    .font(.caption)
                                    .foregroundStyle(ESUI.inkTertiary)
                            }
                        }

                        Spacer(minLength: ESUI.Space.sm)

                        Text("\(hoursText(entry.hours))h")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(ESUI.inkPrimary)

                        Menu {
                            Button("删除", systemImage: "trash", role: .destructive) {
                                ESHaptics.impact(.rigid)
                                viewModel.deleteEntry(entry)
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(ESUI.inkTertiary)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                    }
                    .padding(.vertical, 11)
                }
            }
        }
        .orbitBentoCard(padding: 22)
    }

    // MARK: - History Months

    private var historyDisclosure: some View {
        VStack(alignment: .leading, spacing: ESUI.Space.sm) {
            DisclosureGroup("历史月份", isExpanded: $showingHistory) {
                VStack(spacing: 0) {
                    let summaries = Array(viewModel.recentMonthSummaries(limit: 6).dropFirst())
                    ForEach(Array(summaries.enumerated()), id: \.element.id) { index, summary in
                        if index != 0 {
                            Rectangle()
                                .fill(ESUI.hairline)
                                .frame(height: 0.75)
                        }

                        VStack(alignment: .leading, spacing: ESUI.Space.xs) {
                            HStack {
                                Text(monthRangeText(for: summary))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(ESUI.inkPrimary)
                                Spacer()
                                Text("\(hoursText(summary.totalHours))h")
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(ESUI.inkPrimary)
                                Text(summary.isTargetMet ? "达标" : "差 \(hoursText(summary.remainingToTarget))h")
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(summary.isTargetMet ? ESUI.sage : ESUI.terracotta)
                            }

                            GeometryReader { geo in
                                let progress = clamped(summary.elapsedMonthProgress)
                                ZStack(alignment: .leading) {
                                    Capsule().fill(ESUI.elevated)
                                    Capsule()
                                        .fill(summary.isTargetMet ? ESUI.sage : ESUI.terracotta)
                                        .frame(width: max(4, geo.size.width * CGFloat(progress)))
                                }
                            }
                            .frame(height: 3)
                        }
                        .padding(.vertical, 12)
                    }
                }
                .padding(.top, ESUI.Space.xs)
            }
            .font(.subheadline.weight(.bold))
            .tint(ESUI.inkPrimary)
        }
        .orbitBentoCard(padding: 22)
    }

    // MARK: - Helpers

    private var quickHourOptions: [Double] {
        [4, 6, 8, 10]
    }

    private var selectedMonthSummary: UTMonthSummary {
        viewModel.summary(for: selectedDate)
    }

    private var remainingSuggestionHours: Double? {
        let remaining = roundedToHalfHour(selectedMonthSummary.remainingToTarget)
        guard remaining >= 0.5, remaining <= 16, !quickHourOptions.contains(remaining) else {
            return nil
        }
        return remaining
    }

    private var projectedMonthLabel: String {
        viewModel.isInCurrentMonth(selectedDate) ? "本月" : "该月"
    }

    private var saveButtonTitle: String {
        "保存\(selectedDateTitle) \(hoursText(draftHours))h"
    }

    private var selectedDateTitle: String {
        if Calendar.utTracker.isDateInToday(selectedDate) {
            return "今天"
        }
        if Calendar.utTracker.isDateInYesterday(selectedDate) {
            return "昨天"
        }
        return selectedDate.formatted(.dateTime.month().day())
    }

    private func presetButton(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            ESHaptics.selection()
            action()
        } label: {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? ESUI.surface : ESUI.inkPrimary)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, ESUI.Space.sm)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: ESUI.Radius.sm, style: .continuous)
                        .fill(isSelected ? ESUI.inkPrimary : ESUI.elevated)
                )
                .animation(ESMotion.quick, value: isSelected)
        }
        .buttonStyle(.plain)
    }

    private func saveEntry() {
        viewModel.addEntry(date: selectedDate, hours: draftHours, note: draftNote, machine: selectedMachine)
        ESHaptics.success()
        selectedDate = Date()
        draftHours = UTTrackerMetrics.dailyReferenceHours
        draftNote = ""
        showingMoreOptions = false
    }

    private func addNewMachine() {
        let targetFactory = selectedFactory.isEmpty ? nil : selectedFactory
        if let added = viewModel.addMachine(newMachineName, factory: targetFactory) {
            selectedMachine = added
            viewModel.rememberMachine(added)
            newMachineName = ""
            ESHaptics.success()
        }
    }

    private func monthRangeText(for summary: UTMonthSummary) -> String {
        let start = summary.monthStart.formatted(.dateTime.month().day())
        let end = summary.monthEnd.formatted(.dateTime.month().day())
        return "\(start) – \(end)"
    }

    private func entryTitle(for entry: UTEntry) -> String {
        if viewModel.isToday(entry.date) {
            return "今天"
        }
        return entry.date.formatted(.dateTime.month().day().weekday(.abbreviated))
    }

    private func hoursText(_ hours: Double) -> String {
        hours.formatted(.number.precision(.fractionLength(0 ... 1)))
    }

    private func percentText(for progress: Double) -> String {
        let percent = Int((progress * 100).rounded())
        return "\(max(percent, 0))%"
    }

    private func clamped(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    private func roundedToHalfHour(_ hours: Double) -> Double {
        (hours * 2).rounded() / 2
    }
}

#Preview {
    NavigationStack {
        UTTrackerView()
    }
}
