import CoreGraphics

struct BuiltInBacklight: Backlight {
    private var display: CGDirectDisplayID? {
        guard BeeCanControlBacklight() else { return nil }
        return PresenceMonitor.onlineDisplays().first { CGDisplayIsBuiltin($0) != 0 }
    }

    var brightness: Float? {
        var level: Float = 0
        guard let display, DisplayServicesGetBrightness(display, &level) == 0, (0...1).contains(level) else {
            return nil
        }
        return level
    }

    func setBrightness(_ level: Float) -> Bool {
        guard let display else { return false }
        return DisplayServicesSetBrightness(display, level) == 0
    }
}
