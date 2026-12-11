import Foundation
import SwiftData

/// Collects save failures so the app can tell the user instead of losing a change silently.
final class SaveReporter: ObservableObject {
    static let shared = SaveReporter()

    @Published var message: String?

    func report(_ error: Error) {
        let text = "Your last change could not be saved. Try again, and export a backup from Settings if it keeps happening.\n\n\(error.localizedDescription)"
        if Thread.isMainThread {
            message = text
        } else {
            DispatchQueue.main.async { self.message = text }
        }
    }
}

extension ModelContext {
    /// Saves, and shows an alert if the save fails.
    func saveOrReport() {
        do {
            try save()
        } catch {
            SaveReporter.shared.report(error)
        }
    }
}
