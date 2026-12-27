import Foundation

enum PowerAssertionKind {
    case system
    case display
}

@MainActor
protocol Backlight {
    var brightness: Float? { get }
    func setBrightness(_ level: Float) -> Bool
}

@MainActor
final class DisplayPower {
    private let backlight: any Backlight
    private let defaults: UserDefaults
    private static let brightnessKey = "bee.brightnessBeforeLidClosed"

    init(backlight: any Backlight, defaults: UserDefaults) {
        self.backlight = backlight
        self.defaults = defaults
    }

    func update(
        keepsAwake: Bool,
        keepsAwakeWithLidClosed: Bool,
        preventsDisplaySleep: Bool,
        presence: Presence
    ) -> PowerAssertionKind? {
        if keepsAwake, keepsAwakeWithLidClosed, presence.isPutAway, !preventsDisplaySleep {
            return turnOffBacklight() ? .display : .system
        }
        restore()
        guard keepsAwake else { return nil }
        return preventsDisplaySleep ? .display : .system
    }

    func restore() {
        let saved = defaults.float(forKey: Self.brightnessKey)
        guard saved > 0, let current = backlight.brightness else { return }
        if current > 0 || backlight.setBrightness(saved) {
            defaults.removeObject(forKey: Self.brightnessKey)
        }
    }

    private func turnOffBacklight() -> Bool {
        guard let current = backlight.brightness else { return false }
        guard current > 0 else { return true }
        let alreadySaved = defaults.float(forKey: Self.brightnessKey) > 0
        if !alreadySaved { defaults.set(current, forKey: Self.brightnessKey) }
        if backlight.setBrightness(0) { return true }
        if !alreadySaved { defaults.removeObject(forKey: Self.brightnessKey) }
        return false
    }
}
