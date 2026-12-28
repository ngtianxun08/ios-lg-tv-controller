import UIKit

/// Lets the app carry on for a while after it has left the screen.
@MainActor
final class BackgroundTime {
    private var countdown: Task<Void, Never>?

    /// Calls `finish` shortly before iOS stops the app, which is after about half a minute.
    func begin(finish: @escaping @MainActor () -> Void) {
        end()
        let app = UIApplication.shared
        let id = app.beginBackgroundTask(withName: "Pairing")
        countdown = Task {
            repeat {
                try? await Task.sleep(for: .seconds(1))
            } while !Task.isCancelled && app.backgroundTimeRemaining > 5
            if !Task.isCancelled {
                finish()
                // Disconnecting takes a moment.
                try? await Task.sleep(for: .seconds(1))
            }
            app.endBackgroundTask(id)
        }
    }

    /// Keeps `finish` from being called, because the user is back.
    func end() {
        countdown?.cancel()
        countdown = nil
    }
}
