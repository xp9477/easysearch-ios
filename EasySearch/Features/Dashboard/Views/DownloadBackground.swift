import BackgroundTasks
import UIKit

/// One system activity represents the whole queue. Never publish filenames or links.
@MainActor
final class DownloadBackground {
    static let shared = DownloadBackground()
    private let identifier = (Bundle.main.bundleIdentifier ?? "com.easysearch.xp9477") + ".downloads.queue"
    private var registered = false
    private var requested = false
    private var submissionFailed = false
    private var activity: BGContinuedProcessingTask?
    private var usedGracePeriod = false
    private var gracePeriod = UIBackgroundTaskIdentifier.invalid
    private var total: Int64 = 0
    private var received: Int64 = 0
    private var count = 0
    private var cancel: (() -> Void)?

    func update(count: Int, received: Int64, total: Int64, success: Bool, cancel: @escaping () -> Void) {
        self.count = count
        self.received = received
        self.total = total
        guard count > 0 else {
            finish(success: success)
            return
        }
        self.cancel = cancel
        if !requested && !submissionFailed && UIApplication.shared.applicationState == .active { submit() }
        if UIApplication.shared.applicationState == .background { enteredBackground() }
        report()
    }

    private func submit() {
        let scheduler = BGTaskScheduler.shared
        if !registered {
            registered = scheduler.register(forTaskWithIdentifier: identifier, using: .main) { task in
                MainActor.assumeIsolated {
                    guard let continuation = task as? BGContinuedProcessingTask,
                          self.requested, self.count > 0 else {
                        task.setTaskCompleted(success: false)
                        return
                    }
                    self.activity = continuation
                    continuation.expirationHandler = { [weak continuation] in
                        Task { @MainActor in
                            guard let continuation, self.activity === continuation else { return }
                            let pause = self.cancel
                            self.finish(success: false)
                            pause?()
                        }
                    }
                    self.report()
                    self.endGracePeriod()
                }
            }
        }
        guard registered else {
            submissionFailed = true
            return
        }
        requested = true
        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: "文件下载", subtitle: "正在连接")
        do {
            try scheduler.submit(request)
        } catch {
            // Foreground transfers still work. Retry once on the next foreground entry.
            requested = false
            submissionFailed = true
        }
    }

    func enteredForeground() {
        endGracePeriod()
        usedGracePeriod = false
        submissionFailed = false
        if count > 0 && !requested { submit() }
    }

    func enteredBackground() {
        guard count > 0, activity == nil, !usedGracePeriod else { return }
        usedGracePeriod = true
        gracePeriod = UIApplication.shared.beginBackgroundTask(withName: "File transfer") {
            self.endGracePeriod()
        }
    }

    private func endGracePeriod() {
        guard gracePeriod != .invalid else { return }
        UIApplication.shared.endBackgroundTask(gracePeriod)
        gracePeriod = .invalid
    }

    private func report() {
        guard let activity else { return }
        let units = total > 0 ? total : -1
        if activity.progress.totalUnitCount != units { activity.progress.totalUnitCount = units }
        // Keep the activity open while the engine verifies the last piece.
        activity.progress.completedUnitCount = min(received, max(0, total - 1))
        let subtitle = "\(count) 个任务进行中"
        if activity.subtitle != subtitle {
            activity.updateTitle("文件下载", subtitle: subtitle)
        }
    }

    private func finish(success: Bool) {
        count = 0
        cancel = nil
        if let activity {
            activity.expirationHandler = nil
            if success { activity.progress.completedUnitCount = max(0, activity.progress.totalUnitCount) }
            activity.setTaskCompleted(success: success)
            self.activity = nil
        } else if requested && registered {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
        requested = false
        submissionFailed = false
        endGracePeriod()
    }
}
