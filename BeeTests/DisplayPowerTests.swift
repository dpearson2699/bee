import Foundation
import Testing

@MainActor
struct DisplayPowerTests {
    private final class Panel: Backlight {
        var brightness: Float? = 0.6875
        var canWrite = true
        var writes: [Float] = []

        func setBrightness(_ level: Float) -> Bool {
            guard canWrite else { return false }
            writes.append(level)
            brightness = level
            return true
        }
    }

    private let panel = Panel()
    private let closed = Presence(isLidClosed: true, hasExternalDisplay: false, idleTime: 0)
    private let open = Presence(isLidClosed: false, hasExternalDisplay: false, idleTime: 0)

    private func withDisplay(_ run: (DisplayPower, UserDefaults) -> Void) throws {
        let suite = "DisplayPowerTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        run(DisplayPower(backlight: panel, defaults: defaults), defaults)
    }

    @Test
    func closingTheLidKeepsTheDesktopActiveWithTheBacklightOffUntilReopened() throws {
        try withDisplay { display, _ in
            for _ in 0..<200 {
                #expect(display.update(
                    keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: closed
                ) == .display)
            }
            #expect(panel.writes == [0])
            #expect(display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: open
            ) == .system)
            #expect(panel.writes == [0, 0.6875])
        }
    }

    @Test
    func existingDisplayChoicesAndExternalScreensAreRespected() throws {
        try withDisplay { display, _ in
            var docked = closed
            docked.hasExternalDisplay = true
            #expect(display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: docked
            ) == .system)
            #expect(display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: false, preventsDisplaySleep: false, presence: closed
            ) == .system)
            #expect(display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: true, presence: closed
            ) == .display)
            #expect(panel.writes.isEmpty)
        }
    }

    @Test
    func stoppingKeepAwakeWhileClosedRestoresBrightnessAndReleasesTheAssertion() throws {
        try withDisplay { display, _ in
            _ = display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: closed
            )
            #expect(display.update(
                keepsAwake: false, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: closed
            ) == nil)
            #expect(panel.writes == [0, 0.6875])
        }
    }

    @Test
    func aRelaunchRetriesRestorationWhenThePanelReturns() throws {
        try withDisplay { display, defaults in
            _ = display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: closed
            )
            let relaunched = DisplayPower(backlight: panel, defaults: defaults)
            panel.brightness = nil
            relaunched.restore()
            panel.brightness = 0
            panel.canWrite = false
            relaunched.restore()
            panel.canWrite = true
            relaunched.restore()
            #expect(panel.writes == [0, 0.6875])
        }
    }

    @Test
    func aFailedWriteDoesNotKeepAnIlluminatedDisplayAwake() throws {
        try withDisplay { display, _ in
            panel.canWrite = false
            #expect(display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: closed
            ) == .system)
            panel.canWrite = true
            panel.brightness = 0
            display.restore()
            #expect(panel.writes.isEmpty)
        }
    }

    @Test(arguments: [Float(0), 0.625])
    func neverRestoresOverAnIndependentBrightnessChoice(initial: Float) throws {
        try withDisplay { display, _ in
            panel.brightness = initial
            _ = display.update(
                keepsAwake: true, keepsAwakeWithLidClosed: true, preventsDisplaySleep: false, presence: closed
            )
            if initial > 0 { panel.brightness = 0.5 }
            display.restore()
            #expect(panel.writes == (initial > 0 ? [0] : []))
        }
    }
}
