import CoreBluetooth
import Observation

@MainActor
@Observable
final class BluetoothPermission: NSObject, CBCentralManagerDelegate {
    private(set) var isDenied = false

    @ObservationIgnored var onDecision: (() -> Void)?
    @ObservationIgnored private var prompt: CBCentralManager?

    nonisolated static var isAuthorized: Bool {
        CBManager.authorization == .allowedAlways
    }

    func check(needed: Bool, lidClosed: Bool) -> Bool {
        let authorized = Self.isAuthorized
        guard needed, !authorized else {
            isDenied = false
            return authorized
        }
        let status = CBManager.authorization
        isDenied = status == .denied || status == .restricted
        if !lidClosed, status == .notDetermined, prompt == nil {
            prompt = CBCentralManager(delegate: self, queue: .main)
        }
        return false
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            guard prompt != nil, CBManager.authorization != .notDetermined else { return }
            prompt = nil
            onDecision?()
        }
    }
}
