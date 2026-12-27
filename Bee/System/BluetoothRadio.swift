import Foundation

protocol BluetoothPower: Sendable {
    func isOn() async -> Bool
    func setOn(_ on: Bool) async -> Bool
}

/// Turns the Bluetooth radio off and back on. The radio's state outlives Bee, so Bee records that it turned the radio
/// off and only turns back on what it turned off, even after a crash.
@MainActor
final class BluetoothRadio {
    private let defaults: UserDefaults
    private let power: any BluetoothPower
    private var worker: Task<Void, Never>?
    /// Nil until the first `hold`, so the first one always applies, which turns back on a radio left off by a crash.
    private var requested: Request?

    private enum Request {
        case off
        case restored
    }

    private static let ownershipKey = "bee.ownsBluetoothOff"

    init(defaults: UserDefaults, power: any BluetoothPower) {
        self.defaults = defaults
        self.power = power
    }

    private(set) var ownsRadioOff: Bool {
        get { defaults.bool(forKey: Self.ownershipKey) }
        set { defaults.set(newValue, forKey: Self.ownershipKey) }
    }

    /// Idempotent. Leaves a radio the user turned off alone.
    func hold(off: Bool) {
        let request = off ? Request.off : .restored
        guard request != requested else { return }
        requested = request
        guard worker == nil else { return }
        worker = Task {
            var applied: Request?
            while let current = requested, current != applied {
                applied = current
                await apply(current)
            }
            worker = nil
        }
    }

    func settled() async {
        await worker?.value
    }

    private func apply(_ request: Request) async {
        switch request {
        case .off:
            guard await power.isOn(), requested == .off else { return }
            let alreadyOwned = ownsRadioOff
            ownsRadioOff = true
            if await !power.setOn(false) {
                ownsRadioOff = alreadyOwned
                if requested == request { requested = nil }
            }
        case .restored:
            guard ownsRadioOff else { return }
            if await power.setOn(true) {
                ownsRadioOff = false
            } else if requested == request {
                requested = nil
            }
        }
    }
}
