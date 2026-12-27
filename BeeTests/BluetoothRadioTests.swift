import Foundation
import Testing

@MainActor
struct BluetoothRadioTests {
    @MainActor
    private final class Radio: BluetoothPower {
        var powered = true
        var authorized = true
        var writes: [Bool] = []
        var duringRead: (() -> Void)?
        var duringWrite: (() -> Void)?

        func isOn() async -> Bool {
            duringRead?()
            return powered
        }

        func setOn(_ on: Bool) async -> Bool {
            guard authorized else { return false }
            writes.append(on)
            duringWrite?()
            powered = on
            return true
        }
    }

    private func withRadio(_ run: (BluetoothRadio, Radio) async -> Void) async throws {
        let suite = "BluetoothRadioTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let power = Radio()
        let radio = BluetoothRadio(defaults: defaults, power: power)
        await run(radio, power)
    }

    @Test
    func openingBeforeThePowerReadReturnsDiscardsTheClose() async throws {
        try await withRadio { radio, power in
            power.duringRead = { [weak radio] in radio?.hold(off: false) }
            radio.hold(off: true)
            await radio.settled()
            #expect(power.writes.isEmpty)
            #expect(power.powered)
        }
    }

    @Test
    func openingDuringAnOffWriteRestoresTheRadioOnce() async throws {
        try await withRadio { radio, power in
            power.duringWrite = { [weak radio] in radio?.hold(off: false) }
            radio.hold(off: true)
            await radio.settled()
            #expect(power.writes == [false, true])
            #expect(power.powered)
        }
    }

    @Test
    func reopeningLeavesAnAlreadyDisabledRadioAlone() async throws {
        try await withRadio { radio, power in
            power.powered = false
            radio.hold(off: true)
            await radio.settled()
            radio.hold(off: false)
            await radio.settled()
            #expect(power.writes.isEmpty)
        }
    }

    @Test
    func anInterruptedRestoreCanFinishWhenAccessReturns() async throws {
        try await withRadio { radio, power in
            radio.hold(off: true)
            await radio.settled()
            power.authorized = false
            radio.hold(off: false)
            await radio.settled()
            #expect(!power.powered)
            power.authorized = true
            radio.hold(off: false)
            await radio.settled()
            #expect(power.writes == [false, true])
        }
    }
}
