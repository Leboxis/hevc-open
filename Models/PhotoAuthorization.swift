import Foundation

enum PhotoAuthorization: String, Sendable, CaseIterable {
    case notDetermined
    case denied
    case restricted
    case limited
    case authorized

    var canReadLibrary: Bool {
        self == .authorized || self == .limited
    }

    var needsSettingsAction: Bool {
        self == .denied || self == .restricted
    }
}
