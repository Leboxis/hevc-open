import BackgroundTasks
import Foundation
import os

@MainActor
final class BackgroundTaskManager {
    static let shared = BackgroundTaskManager()
    static let identifier = "com.leboxis.hevcutopen.compression"

    private static let logger = Logger(
        subsystem: "com.leboxis.hevcutopen",
        category: "BackgroundTask"
    )

    private var isRegistered = false

    func register() {
        guard !isRegistered else { return }
        isRegistered = true

        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.identifier, using: nil) { task in
            guard let processingTask = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let box = LockedBox<BGProcessingTask>(processingTask)
            Task { @MainActor in
                await Self.shared.handle(box.value!)
            }
        }
    }

    func scheduleIfNeeded() {
        Task {
            guard await AppServices.queue.hasPendingJobs else { return }

            let request = BGProcessingTaskRequest(identifier: Self.identifier)
            request.requiresExternalPower = true
            request.requiresNetworkConnectivity = false
            request.earliestBeginDate = Date(timeIntervalSinceNow: 60)

            do {
                try BGTaskScheduler.shared.submit(request)
            } catch {
                Self.logger.error("Background task scheduling failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func handle(_ task: BGProcessingTask) async {
        let expired = LockedBox<Bool>(false)

        task.expirationHandler = {
            expired.value = true
            Task { await AppServices.queue.pauseForBackground() }
        }

        await AppServices.queue.resume()

        let deadline = Date().addingTimeInterval(20 * 60)
        while await AppServices.queue.hasPendingJobs,
              !(expired.value ?? false),
              Date() < deadline {
            try? await Task.sleep(for: .seconds(2))
        }

        task.setTaskCompleted(success: !(expired.value ?? false))
    }
}
