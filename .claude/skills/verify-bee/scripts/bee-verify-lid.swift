#!/usr/bin/swift
import AppKit
import IOKit.pwr_mgt

struct Settings: Decodable {
    let keepsAwakeWithLidClosed: Bool
    let preventsDisplaySleep: Bool
}

struct Reading {
    let closed: Bool
    let brightness: Float
    let assertions: Set<String>
    let time: ContinuousClock.Instant

    var dark: Bool { brightness == 0 && assertions == [display] }

    func lit(at original: Float) -> Bool {
        brightness > 0 && abs(brightness - original) <= 0.001 && assertions == [system]
    }
}

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data("FAIL \(reason)\n".utf8))
    exit(1)
}

guard CommandLine.arguments.count <= 2,
      let seconds = Int(CommandLine.arguments.dropFirst().first ?? "90"), (1...600).contains(seconds)
else { fail("Usage: bee-verify-lid.swift [seconds, 1 to 600]") }
alarm(UInt32(seconds + 2))

let domain = "com.szymonograbek.Bee"
let apps = NSRunningApplication.runningApplications(withBundleIdentifier: domain)
guard apps.count == 1, let bee = apps.first,
      bee.executableURL?.path == "/Applications/Bee.app/Contents/MacOS/Bee"
else { fail("Run only the installed /Applications/Bee.app.") }

let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
guard root != IO_OBJECT_NULL else { fail("No lid sensor.") }
defer { IOObjectRelease(root) }

typealias GetBrightness = @Sendable @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
guard let library = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
      let symbol = dlsym(library, "DisplayServicesGetBrightness")
else { fail("Cannot read DisplayServices brightness.") }
let getBrightness = unsafeBitCast(symbol, to: GetBrightness.self)
let panel = CGMainDisplayID()
let system = kIOPMAssertionTypePreventUserIdleSystemSleep
let display = kIOPMAssertionTypePreventUserIdleDisplaySleep

func read() -> Reading {
    guard NSRunningApplication.runningApplications(withBundleIdentifier: domain) == [bee]
    else { fail("The running Bee process changed.") }
    guard let data = CFPreferencesCopyAppValue("bee.snapshot.v1" as CFString, domain as CFString) as? Data,
          let settings = try? JSONDecoder().decode(Settings.self, from: data),
          settings.keepsAwakeWithLidClosed, !settings.preventsDisplaySleep
    else { fail("Cannot confirm Bee's saved lid switch is on and display switch is off.") }

    guard let session = CGSessionCopyCurrentDictionary() as? [String: Any],
          session[kCGSessionUserIDKey] as? uid_t == getuid(),
          session[kCGSessionOnConsoleKey] as? Bool == true, session[kCGSessionLoginDoneKey] as? Bool == true,
          (session["CGSSessionScreenIsLocked"] ?? false) as? Bool == false
    else { fail("Cannot confirm an active, unlocked desktop.") }

    var ids = [CGDirectDisplayID](repeating: 0, count: 2)
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(2, &ids, &count) == .success, count == 1, ids[0] == panel,
          CGDisplayIsBuiltin(panel) != 0, CGDisplayIsActive(panel) != 0, CGDisplayIsAsleep(panel) == 0
    else { fail("Expected only the original built-in panel, active and awake.") }

    var power: Unmanaged<CFDictionary>?
    guard IOPMCopyAssertionsByProcess(&power) == kIOReturnSuccess,
          let byPID = power?.takeRetainedValue() as? [pid_t: [[String: Any]]],
          let records = byPID[bee.processIdentifier]
    else { fail("Cannot read assertions for the original Bee process.") }
    let assertions = Set(records.compactMap { record -> String? in
        guard record[kIOPMAssertionLevelKey] as? Int == kIOPMAssertionLevelOn else { return nil }
        return record[kIOPMAssertionTypeKey] as? String
    })
    guard !assertions.isDisjoint(with: [system, display]) else { fail("Bee lost its power assertion.") }

    var brightness: Float = .nan
    guard getBrightness(panel, &brightness) == 0, (0...1).contains(brightness)
    else { fail("Cannot read panel brightness.") }
    let state = IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, nil, 0)
    guard let closed = state?.takeRetainedValue() as? Bool else { fail("Cannot read the lid sensor.") }
    return Reading(closed: closed, brightness: brightness, assertions: assertions, time: .now)
}

func verify() {
    let initial = read()
    guard !initial.closed, initial.brightness > 0, initial.assertions == [system]
    else { fail("Start with the lid open, the backlight lit and Bee holding \(system).") }
    var current = initial

    func report(_ event: String) {
        let elapsed = initial.time.duration(to: current.time)
        let line = "\(elapsed) \(event) closed=\(current.closed) brightness=\(current.brightness) \(current.assertions)"
        FileHandle.standardOutput.write(Data("\(line)\n".utf8))
    }

    func advance() {
        Thread.sleep(forTimeInterval: 0.1)
        let next = autoreleasepool { read() }
        guard next.time - current.time < .seconds(1) else { fail("Lost continuous desktop readings.") }
        guard next.time - initial.time <= .seconds(seconds) else { fail("Timed out before a complete lid cycle.") }
        current = next
    }

    report("READY Bee pid \(bee.processIdentifier)")
    while !current.closed {
        guard current.lit(at: initial.brightness)
        else { fail("Brightness or power assertion changed before closure.") }
        advance()
    }

    report("CLOSED")
    let closedAt = current.time
    while true {
        guard current.closed, current.time - closedAt <= .seconds(2)
        else { fail("Expected zero brightness and \(display) within two seconds of closure.") }
        if current.dark { break }
        advance()
    }
    report("DARK")
    let darkAt = current.time
    var lastDark = darkAt
    while current.closed {
        guard current.dark else { fail("Lost dark panel or \(display).") }
        lastDark = current.time
        advance()
    }

    report("OPEN")
    let openedAt = current.time
    guard lastDark - darkAt >= .seconds(1) else { fail("Lid reopened too soon.") }
    while true {
        guard !current.closed, current.time - openedAt <= .seconds(2) else {
            report("LAST")
            fail("Expected brightness \(initial.brightness) and \(system) within two seconds of reopening.")
        }
        if current.lit(at: initial.brightness) {
            report("PASS")
            return
        }
        advance()
    }
}

verify()
