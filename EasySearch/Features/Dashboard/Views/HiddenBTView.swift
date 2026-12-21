import SwiftUI
import UniformTypeIdentifiers
import QuickLook

private struct BTDownload: Identifiable, Codable, Equatable {
    let id: UUID
    let magnet: String
    var name: String
    var hash = ""
    var received: Int64 = 0
    var total: Int64 = 0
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
        if hash.hasPrefix("ed2k:") {
            if received == total { return "eD2k · 正在校验" }
            return peers == 0 ? "eD2k · 正在寻找来源" : "eD2k · 下载中 · \(peers) 个连接"
        }
        return (total == 0 ? "获取元数据" : "下载中") + " · \(peers) 个连接"
    }
}

private struct BTSnapshot: Decodable {
    let name, hash, error: String
    let total, received: Int64
    let peers: Int
    let complete: Bool

    enum CodingKeys: String, CodingKey {
        case name = "Name", hash = "Hash", error = "Error", total = "Total"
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
        if changes != jobs {
            try JSONEncoder().encode(changes).write(to: index, options: .atomic)
            jobs = changes
        }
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
        if changes[i].paused { ESBTStop(job.folder.path) }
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
    @Published var jobs: [BTDownload] = []
    @Published var error: String?
    private var polling: Task<Void, Never>?

    func perform(_ action: @escaping (BTStore) async throws -> [BTDownload]) {
        Task {
            do {
                jobs = try await action(store)
                if polling == nil && jobs.contains(where: \.running) {
                    polling = Task {
                        defer { polling = nil }
                        do {
                            while jobs.contains(where: \.running) {
                                jobs = try await store.refresh()
                                try await Task.sleep(for: .seconds(1))
                            }
                        } catch { self.error = error.localizedDescription }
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
                        manager.perform { try await $0.add(magnet: link, file: nil) }
                        magnet = ""
                    }
                    .disabled(magnet.isEmpty)
                }
                .buttonStyle(.borderless)
            } footer: {
                Text("文件仅保存在本机隐藏空间。切到后台后下载可能暂停，重启应用后打开此页可续传。")
            }
            Section("下载任务 · \(manager.jobs.count)") {
                if manager.jobs.isEmpty { Text("暂无下载任务").foregroundStyle(.secondary) }
                ForEach(manager.jobs) { job in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(job.name).font(.headline).lineLimit(2)
                        if job.total > 0 {
                            ProgressView(value: Double(min(job.received, job.total)), total: Double(job.total))
                            Text("\(bytes(job.received)) / \(bytes(job.total))").monospacedDigit()
                        }
                        HStack {
                            Text(job.status).foregroundStyle(.secondary)
                            Spacer()
                            if job.complete {
                                Button("查看文件") { viewing = job }
                            } else {
                                Button(job.running ? "暂停" : "继续") {
                                    manager.perform { try await $0.toggle(job) }
                                }
                            }
                            Button("删除", role: .destructive) { removing = job }
                        }
                        .buttonStyle(.borderless)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 6)
                    .listRowBackground(ESUI.surface)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .esScreenBackground()
        .navigationTitle("BT / eD2k 下载")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $viewing) { job in
            NavigationStack {
                BTFilesView(job: job)
                    .toolbar { Button("完成") { viewing = nil } }
            }
        }
        .onAppear { manager.perform { try await $0.load() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "torrent") ?? .data]) { result in
            manager.perform { try await $0.add(magnet: "", file: result.get()) }
        }
        .alert("BT / eD2k 下载", isPresented: Binding(get: { manager.error != nil }, set: { if !$0 { manager.error = nil } })) {
            Button("好") { manager.error = nil }
        } message: { Text(manager.error ?? "") }
        .confirmationDialog("删除任务和本机文件？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { job in
            Button("删除", role: .destructive) { manager.perform { try await $0.remove(job) } }
        }
    }

    private func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: value, countStyle: .file)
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
        .navigationTitle("下载文件")
        .quickLookPreview($preview)
        .task { files = await BTManager.shared.store.files(job) }
    }
}
