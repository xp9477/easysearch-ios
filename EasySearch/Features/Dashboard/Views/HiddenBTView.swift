import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct BTDownload: Identifiable, Codable, Equatable {
    let id: UUID
    let magnet: String
    var name: String
    var hash = ""
    var received: Int64 = 0
    var total: Int64 = 0
    // Session statistics expire when the process exits. Older indexes may contain a stale peer count.
    enum CodingKeys: String, CodingKey {
        case id, magnet, name, hash, received, total, paused, complete, error
    }

    var down: Int64 = 0
    var up: Int64 = 0
    var sources = 0
    var seeds = 0
    var checking = false
    var peers = 0
    var paused = false
    var complete = false
    var error = ""

    var running: Bool { !paused && !complete && error.isEmpty }
    var folder: URL { Self.root.appending(path: id.uuidString) }
    static let root = URL.applicationSupportDirectory.appending(path: "HiddenBT", directoryHint: .isDirectory)

    var status: String {
        if complete { return "已完成" }
        if !error.isEmpty { return error }
        if paused { return "已暂停" }
        if checking && down == 0 { return "正在校验" }
        if total == 0 { return "获取元数据" }
        if peers == 0 && down == 0 { return "寻找来源" }
        return down == 0 ? "等待传输" : "下载中"
    }

    var isED2K: Bool { hash.hasPrefix("ed2k:") }
    var protocolName: String { isED2K ? "eD2k" : "BitTorrent" }
    var fraction: Double {
        total > 0 ? min(1, Double(received) / Double(total)) : 0
    }

    var remaining: TimeInterval? {
        guard running, down > 0, total > received else { return nil }
        return ceil(Double(total - received) / Double(down))
    }

    var eta: String {
        guard let remaining else { return "—" }
        return Duration.seconds(remaining).formatted(.units(allowed: [.days, .hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    static func bytes(_ value: Int64) -> String {
        if value == 0 { return "0 B" }
        return value.formatted(.byteCount(style: .file, allowedUnits: [.bytes, .kb, .mb, .gb, .tb]))
    }

    static func speed(_ value: Int64) -> String {
        bytes(value) + "/s"
    }
}

private struct BTSnapshot: Decodable {
    let name, hash, error: String
    let total, received: Int64
    let peers, sources, seeds: Int
    let down, up: Int64
    let checking: Bool
    let complete: Bool

    enum CodingKeys: String, CodingKey {
        case name = "Name", hash = "Hash", error = "Error", total = "Total"
        case sources = "Sources", seeds = "Seeds", down = "Down", up = "Up", checking = "Checking"
        case received = "Received", peers = "Peers", complete = "Complete"
    }
}

private enum BTFailure: String, LocalizedError {
    case duplicate = "此任务已存在"
    case invalid = "请输入磁力或电驴链接，或选择不超过 16 MB 的 .torrent 文件"
    case engine = "下载引擎没有响应"
    var errorDescription: String? { rawValue }
}

// Keep disk access and synchronous native calls off the UI thread.
private actor BTStore {
    private let index = BTDownload.root.appending(path: "tasks.json")
    private let disk = FileManager.default
    private var jobs: [BTDownload] = []
    private var loaded = false

    func load() throws -> [BTDownload] {
        if !loaded {
            var root = BTDownload.root
            try disk.createDirectory(at: root, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try root.setResourceValues(values)
            if disk.fileExists(atPath: index.path) {
                jobs = try JSONDecoder().decode([BTDownload].self, from: Data(contentsOf: index))
            }
            loaded = true
        }
        return jobs
    }

    private func save(_ changes: [BTDownload]) throws -> [BTDownload] {
        guard changes != jobs else { return jobs }
        let durableChange = changes.count != jobs.count || zip(changes, jobs).contains { next, old in
            next.id != old.id || next.name != old.name || next.paused != old.paused ||
            next.complete != old.complete || next.error != old.error || next.total != old.total ||
            next.received != old.received || next.hash != old.hash
        }
        if durableChange {
            try JSONEncoder().encode(changes).write(to: index, options: .atomic)
        }
        jobs = changes
        return jobs
    }

    private func update(_ job: BTDownload) throws -> BTDownload {
        guard let raw = ESBTUpdate(job.folder.path, job.magnet) else { throw BTFailure.engine }
        defer { free(raw) }
        let state = try JSONDecoder().decode(BTSnapshot.self, from: Data(bytes: raw, count: strlen(raw)))
        var next = job
        next.error = state.error
        if !state.error.isEmpty { return next }
        if !state.name.isEmpty { next.name = state.name }
        next.hash = state.hash
        next.peers = state.peers
        next.down = state.down
        next.up = state.up
        next.checking = state.checking
        next.sources = state.sources
        next.seeds = state.seeds
        next.total = state.total
        next.received = state.received
        next.complete = state.complete
        return next
    }

    func add(magnet: String, file: URL?) throws -> [BTDownload] {
        _ = try load()
        let job = BTDownload(id: UUID(), magnet: magnet, name: file?.lastPathComponent ?? "磁力任务")
        try disk.createDirectory(at: job.folder.appending(path: "files"), withIntermediateDirectories: true)
        do {
            if let file {
                let scoped = file.startAccessingSecurityScopedResource()
                defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                let values = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard file.pathExtension.lowercased() == "torrent", values.isRegularFile == true,
                      let size = values.fileSize, (1...16_777_216).contains(size) else { throw BTFailure.invalid }
                try disk.copyItem(at: file, to: job.folder.appending(path: "source.torrent"))
            } else if !magnet.lowercased().hasPrefix("magnet:?") && !magnet.lowercased().hasPrefix("ed2k://") {
                throw BTFailure.invalid
            }
            let started = try update(job)
            guard started.error.isEmpty else { throw NSError(domain: "BT", code: 1, userInfo: [NSLocalizedDescriptionKey: started.error]) }
            guard !jobs.contains(where: { $0.hash == started.hash }) else { throw BTFailure.duplicate }
            return try save([started] + jobs)
        } catch {
            ESBTStop(job.folder.path)
            try? disk.removeItem(at: job.folder)
            throw error
        }
    }

    func refresh() throws -> [BTDownload] {
        var changes = jobs
        for (i, job) in jobs.enumerated() where job.running {
            changes[i] = try update(job)
        }
        return try save(changes)
    }

    func toggle(_ job: BTDownload) throws -> [BTDownload] {
        guard let i = jobs.firstIndex(where: { $0.id == job.id }), !jobs[i].complete else { return jobs }
        var changes = jobs
        changes[i].paused = jobs[i].running
        changes[i].error = ""
        changes[i].down = 0
        changes[i].up = 0
        changes[i].peers = 0
        changes[i].sources = 0
        changes[i].seeds = 0
        changes[i].checking = false
        if changes[i].paused { ESBTStop(job.folder.path) }
        return try save(changes)
    }

    func pauseRunning() throws -> [BTDownload] {
        var changes = jobs
        for (index, job) in jobs.enumerated() where job.running {
            ESBTStop(job.folder.path)
            changes[index].paused = true
        }
        return try save(changes)
    }

    func remove(_ job: BTDownload) throws -> [BTDownload] {
        ESBTStop(job.folder.path)
        if disk.fileExists(atPath: job.folder.path) { try disk.removeItem(at: job.folder) }
        return try save(jobs.filter { $0.id != job.id })
    }

    func files(_ job: BTDownload) -> [URL] {
        let folder = job.folder.appending(path: "files")
        guard let entries = disk.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        return entries.compactMap { item -> URL? in
            guard let url = item as? URL,
                  url.resolvingSymlinksInPath().pathComponents.starts(with: folder.resolvingSymlinksInPath().pathComponents),
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { return nil }
            return url
        }.sorted { $0.path < $1.path }
    }
}

@MainActor
private final class BTManager: ObservableObject {
    static let shared = BTManager()
    let store = BTStore()
    private var completedBytes: Int64 = 0
    @Published var jobs: [BTDownload] = [] {
        didSet {
            let active = jobs.filter(\.running)
            let known = active.allSatisfy { $0.total > 0 }
            let previous = Set(oldValue.filter(\.running).map(\.id))
            let completed = jobs.filter { $0.complete && previous.contains($0.id) }
            completedBytes += completed.reduce(0) { $0 + $1.total }
            if active.isEmpty { completedBytes = 0 }
            DownloadBackground.shared.update(
                count: active.count,
                received: known ? active.reduce(completedBytes) { $0 + $1.received } : 0,
                total: known ? active.reduce(completedBytes) { $0 + $1.total } : 0,
                success: completed.count == previous.count
            ) { [weak self] in
                self?.perform { try await $0.pauseRunning() }
            }
        }
    }
    @Published var error: String?
    @Published private(set) var hasLoaded = false
    private var polling: Task<Void, Never>?

    func perform(_ action: @escaping (BTStore) async throws -> [BTDownload]) {
        Task {
            do {
                jobs = try await action(store)
                hasLoaded = true
                if polling == nil && jobs.contains(where: \.running) {
                    polling = Task {
                        defer { polling = nil }
                        do {
                            while jobs.contains(where: \.running) {
                                jobs = try await store.refresh()
                                try await Task.sleep(for: .seconds(1))
                            }
                        } catch {
                            self.error = error.localizedDescription
                            if let paused = try? await store.pauseRunning() { jobs = paused }
                        }
                    }
                }
            } catch { self.error = error.localizedDescription }
        }
    }
}

struct HiddenBTView: View {
    @ObservedObject private var manager = BTManager.shared
    @State private var magnet = ""
    @State private var importing = false
    @State private var removing: BTDownload?
    @State private var viewing: BTDownload?
    @State private var filter = DownloadFilter.all
    @State private var pendingRemoval: BTDownload?

    private var active: [BTDownload] { manager.jobs.filter(\.running) }

    var body: some View {
        List {
            Section {
                TextField("粘贴 magnet:? 或 ed2k:// 链接", text: $magnet, axis: .vertical)
                    .lineLimit(1...3)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                HStack {
                    Button("导入种子", systemImage: "doc.badge.plus") { importing = true }
                    Spacer()
                    Button("开始下载", systemImage: "arrow.down.circle.fill") {
                        let link = magnet.trimmingCharacters(in: .whitespacesAndNewlines)
                        manager.perform { store in
                            let jobs = try await store.add(magnet: link, file: nil)
                            if magnet.trimmingCharacters(in: .whitespacesAndNewlines) == link { magnet = "" }
                            return jobs
                        }
                        filter = .all
                    }
                    .disabled(magnet.isEmpty)
                }
                .buttonStyle(.borderless)
            } footer: {
                Text("文件保存在本机隐藏空间。后台下载时，系统可能在锁屏显示进度。")
            }
            .listRowBackground(ESUI.surface)
            if !manager.jobs.isEmpty {
                Section {
                    Picker("筛选任务", selection: $filter) {
                        ForEach(DownloadFilter.allCases, id: \.self) { item in
                            Text(item.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            Section {
                let jobs = manager.jobs.filter(filter.includes)
                if !manager.hasLoaded {
                    ProgressView("读取任务…").listRowBackground(Color.clear)
                } else if jobs.isEmpty {
                    ContentUnavailableView("暂无" + (filter == .all ? "下载" : filter.rawValue) + "任务", systemImage: "tray")
                        .listRowBackground(Color.clear)
                }
                ForEach(jobs) { job in
                    DownloadRow(job: job) {
                        viewing = job
                    } toggle: {
                        manager.perform { try await $0.toggle(job) }
                    }
                    .listRowBackground(ESUI.surface)
                    .swipeActions(allowsFullSwipe: false) {
                        Button("删除", systemImage: "trash", role: .destructive) { removing = job }
                    }
                }
            } header: {
                HStack {
                    Text("下载任务 · \(manager.jobs.filter(filter.includes).count)")
                    Spacer()
                    if !active.isEmpty {
                        Label(BTDownload.speed(active.reduce(0) { $0 + $1.down }), systemImage: "arrow.down")
                            .monospacedDigit()
                            .foregroundStyle(ESUI.sage)
                    }
                }
                .textCase(nil)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollContentBackground(.hidden)
        .esScreenBackground()
        .navigationTitle("BT / eD2k 下载")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $viewing, onDismiss: {
            removing = pendingRemoval
            pendingRemoval = nil
        }) { job in
            NavigationStack {
                DownloadDetails(id: job.id, manager: manager) {
                    pendingRemoval = job
                    viewing = nil
                }
                .toolbar { Button("完成") { viewing = nil } }
            }
        }
        .onAppear { manager.perform { try await $0.load() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "torrent") ?? .data]) { result in
            filter = .all
            manager.perform { try await $0.add(magnet: "", file: result.get()) }
        }
        .alert("BT / eD2k 下载", isPresented: Binding(get: { manager.error != nil }, set: { if !$0 { manager.error = nil } })) {
            Button("好") { manager.error = nil }
        } message: { Text(manager.error ?? "") }
        .confirmationDialog("删除任务和本机文件？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { job in
            Button("删除", role: .destructive) { manager.perform { try await $0.remove(job) } }
        }
    }

}

private enum DownloadFilter: String, CaseIterable {
    case all = "全部", active = "进行中", stopped = "已停止", completed = "已完成"

    func includes(_ job: BTDownload) -> Bool {
        switch self {
        case .all: true
        case .active: job.running
        case .stopped: !job.running && !job.complete
        case .completed: job.complete
        }
    }
}

private struct DownloadRow: View {
    let job: BTDownload
    let open: () -> Void
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(job.name).font(.headline).lineLimit(2)
                        Text("\(job.protocolName) · \(job.status)")
                            .font(.subheadline)
                            .foregroundStyle(job.error.isEmpty ? Color.secondary : Color.red)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("查看任务详情")
                if job.complete {
                    Button("详情", systemImage: "chevron.right", action: open)
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 44, minHeight: 44)
                } else {
                    Button(action: toggle) {
                        Image(systemName: job.running ? "pause.circle" : "play.circle")
                            .font(.title2)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(job.running ? "暂停" : "继续")
                }
            }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 8) {
                    if job.total > 0 {
                        if !job.complete { ProgressView(value: job.fraction) }
                        HStack {
                            Text(job.complete ? BTDownload.bytes(job.total) : "\(BTDownload.bytes(job.received)) / \(BTDownload.bytes(job.total))")
                            Spacer()
                            Text(job.fraction.formatted(.percent.precision(.fractionLength(1))))
                        }
                        .foregroundStyle(.secondary)
                    } else if job.running {
                        ProgressView().progressViewStyle(.linear)
                    }
                    if job.running {
                        ViewThatFits(in: .horizontal) {
                            HStack { metrics }.fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 6) { metrics }
                        }
                    }
                }
                .font(.subheadline.monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .buttonStyle(.borderless)
    }

    @ViewBuilder private var metrics: some View {
        Label(BTDownload.speed(job.down), systemImage: "arrow.down")
            .fontWeight(.semibold)
            .foregroundStyle(ESUI.sage)
            .accessibilityLabel("下载速度 \(BTDownload.speed(job.down))")
        Text("\(job.peers) 连接")
        Text("剩余 \(job.eta)")
    }
}

private struct DownloadDetails: View {
    let id: UUID
    @ObservedObject var manager: BTManager
    let remove: () -> Void

    var body: some View {
        List {
            if let job = manager.jobs.first(where: { $0.id == id }) {
                Section {
                    Text(job.name).font(.headline).textSelection(.enabled)
                    LabeledContent("协议", value: job.protocolName)
                    LabeledContent("状态", value: job.status)
                    LabeledContent("文件大小", value: job.total > 0 ? BTDownload.bytes(job.total) : "未知")
                    LabeledContent("已下载", value: BTDownload.bytes(job.received))
                    if job.total > 0 {
                        LabeledContent("剩余大小", value: BTDownload.bytes(max(0, job.total - job.received)))
                    }
                }
                if job.running {
                    Section("实时传输") {
                        LabeledContent("下载速度", value: BTDownload.speed(job.down))
                        LabeledContent("上传速度", value: BTDownload.speed(job.up))
                        LabeledContent("已连接 / 已知来源", value: "\(job.peers) / \(job.sources)")
                        if !job.isED2K { LabeledContent("已连接种子", value: "\(job.seeds)") }
                        LabeledContent("预计剩余", value: job.eta)
                        if let remaining = job.remaining {
                            LabeledContent("预计完成", value: Date.now.addingTimeInterval(remaining).formatted(date: .abbreviated, time: .shortened))
                        }
                    }
                    .monospacedDigit()
                }
                Section("文件哈希") {
                    Text(job.hash.replacingOccurrences(of: "ed2k:", with: ""))
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                Section {
                    if job.complete {
                        NavigationLink("查看文件") { BTFilesView(job: job) }
                    } else {
                        Button(job.running ? "暂停下载" : "继续下载") {
                            manager.perform { try await $0.toggle(job) }
                        }
                    }
                    Button("删除任务和文件", role: .destructive, action: remove)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .esScreenBackground()
        .navigationTitle("任务详情")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct BTFilesView: View {
    let job: BTDownload
    @State private var files: [URL] = []
    @State private var preview: URL?

    var body: some View {
        List(files, id: \.self) { url in
            HStack {
                Button(url.lastPathComponent) { preview = url }
                Spacer()
                ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
            }
            .buttonStyle(.borderless)
        }
        .scrollContentBackground(.hidden)
        .esScreenBackground()
        .navigationTitle("下载文件")
        .quickLookPreview($preview)
        .task { files = await BTManager.shared.store.files(job) }
    }
}
