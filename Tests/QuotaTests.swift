import Foundation
import Darwin

@main struct QuotaTests {
    static func main() throws {
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            if !condition() { fputs("FAIL: \(message)\n", stderr); exit(1) }
        }
        func json(_ string: String) throws -> [String: Any] {
            try JSONSerialization.jsonObject(with: Data(string.utf8)) as! [String: Any]
        }
        check(clientVersion(["CFBundleShortVersionString": "2.2.6"]) == "2.2.6", "client version comes from the bundle")
        check(clientVersion(nil) == "0.0.0" && clientVersion(["CFBundleShortVersionString": ""]) == "0.0.0", "client version falls back without a bundle version")
        let plist = NSDictionary(contentsOfFile: "Info.plist") as? [String: Any]
        check(plist != nil && clientVersion(plist) == plist?["CFBundleShortVersionString"] as? String, "client version matches Info.plist")
        check(isMajorUpdate("2.0.0", installedVersion: "1.8.1"), "major update detected")
        check(isMajorUpdate("3.1.0", installedVersion: "1.8.1"), "multiple major versions detected")
        check(!isMajorUpdate("1.9.0", installedVersion: "1.8.1"), "minor update is not major")
        check(!isMajorUpdate("1.8.2", installedVersion: "1.8.1"), "patch update is not major")
        check(!isMajorUpdate("invalid", installedVersion: "1.8.1"), "invalid version is not major")
        check(!isMajorUpdate("2.0.0", installedVersion: ""), "unknown installed version is not major")
        let running = URL(fileURLWithPath: "/Applications/Limitwick.app")
        let copies = otherAppCopies([running, URL(fileURLWithPath: "/Applications/./Limitwick.app"), URL(fileURLWithPath: "/Users/a/Downloads/Limitwick.app"), URL(fileURLWithPath: "/Users/a/Downloads/Limitwick.app"), URL(fileURLWithPath: "/private/var/folders/x/T/AppTranslocation/1/d/Limitwick.app"), URL(fileURLWithPath: "/Volumes/Gone/Limitwick.app")], running: running, exists: { !$0.path.hasPrefix("/Volumes/Gone") })
        check(copies.map(\.path) == ["/Users/a/Downloads/Limitwick.app"], "other copies exclude the running app, duplicates, translocation and missing paths")
        let hooks = #"{"hooks":{"Stop":[{"hooks":[{"command":"/usr/bin/python3 '/Users/a/Downloads/CodexBar.app/Contents/Resources/useAnimations/activity-hook.py'"}]}]}}"#
        check(hooksUseBundles(hooks, [URL(fileURLWithPath: "/Users/a/Downloads/CodexBar.app")], script: "activity-hook.py"), "hooks inside a removed bundle are found")
        check(!hooksUseBundles(hooks, [URL(fileURLWithPath: "/Applications/CodexBar.app")], script: "activity-hook.py"), "hooks of another bundle are kept")
        check(!hooksUseBundles(hooks, [URL(fileURLWithPath: "/Users/a/Downloads/CodexBar.app")], script: "claude-activity-hook.py"), "hooks are matched by script")
        check(isInTrash(URL(fileURLWithPath: "/Users/a/.Trash/CodexBar.app")) && isInTrash(URL(fileURLWithPath: "/Volumes/USB/.Trashes/501/CodexBar.app")), "apps in the Trash are recognized")
        check(!isInTrash(URL(fileURLWithPath: "/Users/a/Downloads/CodexBar.app")), "apps outside the Trash are not in the Trash")
        check(isLowQuota(19, threshold: 20), "below warning threshold")
        check(isLowQuota(20, threshold: 20), "at warning threshold")
        check(!isLowQuota(21, threshold: 20), "above warning threshold")
        check(!isLowQuota(nil, threshold: 20), "missing quota is not warning")
        check(!isLowQuota(.nan, threshold: 20), "invalid quota is not warning")
        let quota = try QuotaParser.parse(json("""
        {"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":25,"resetsAt":1700000000},"secondary":{"windowDurationMins":10080,"usedPercent":80,"resetsAt":1700100000}}}
        """))
        check(quota.fiveHour?.remaining == 75 && quota.weekly?.remaining == 20, "both windows")
        check(quota.fiveHour?.reset != nil && quota.weekly?.reset != nil, "reset dates")
        let partial = try QuotaParser.parse(json("""
        {"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":120}}}
        """))
        check(partial.fiveHour?.remaining == 0 && partial.weekly == nil, "partial and clamped")
        do { _ = try QuotaParser.parse(["other": 1]); fatalError("invalid accepted") } catch QuotaError.invalidResponse { }
        do { _ = try QuotaParser.parse(["rateLimits": [:]]); fatalError("missing accepted") } catch QuotaError.noLimits { }
        let swapped = try QuotaParser.parse(json("""
        {"rateLimits":{"primary":{"windowDurationMins":10080,"usedPercent":1},"secondary":{"windowDurationMins":300,"usedPercent":2},"extra":true}}
        """))
        check(swapped.fiveHour?.remaining == 98 && swapped.weekly?.remaining == 99, "order independent")
        let unknown = try QuotaParser.parse(json("""
        {"rateLimits":{"primary":{"windowDurationMins":90,"usedPercent":20,"resetsAt":-1}}}
        """))
        check(unknown.additional.first?.durationMinutes == 90 && unknown.additional.first?.reset == nil && unknown.weekly == nil, "unknown duration")
        let duplicate = try QuotaParser.parse(json("""
        {"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":20},"secondary":{"windowDurationMins":300,"usedPercent":21}}}
        """))
        check(duplicate.fiveHour == nil && duplicate.conflictingDurations == [300], "conflicting duplicates")
        let same = try QuotaParser.parse(json("""
        {"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":20},"secondary":{"windowDurationMins":300,"usedPercent":20}}}
        """))
        check(same.fiveHour?.remaining == 80 && same.conflictingDurations.isEmpty, "identical duplicates")
        for invalid in ["true", "null", "-1", "1.5", "0"] {
            let input = try json("{\"rateLimits\":{\"primary\":{\"windowDurationMins\":\(invalid),\"usedPercent\":20}}}")
            do { _ = try QuotaParser.parse(input); fatalError("invalid duration accepted") } catch QuotaError.noLimits { }
        }
        let invalidUsed = try json("{\"rateLimits\":{\"primary\":{\"windowDurationMins\":300,\"usedPercent\":true}}}")
        do { _ = try QuotaParser.parse(invalidUsed); fatalError("invalid percentage accepted") } catch QuotaError.noLimits { }
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        check(durationName(300) == "5-hour", "five-hour duration label")
        check(durationName(10080) == "7-day", "weekly duration label")
        check(durationName(90) == "90-minute", "other duration label")
        check(ResetText.describe(nil, now: now) == "Reset unavailable", "missing reset")
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let english = Locale(identifier: "en_US")
        func reset(_ seconds: TimeInterval) -> String {
            ResetText.describe(now.addingTimeInterval(seconds), now: now, calendar: utc, locale: english)
                .replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")
        }
        // now is Fri 15 Jan 2027, 08:00 UTC.
        check(reset(-1) == "Reset passed · 7:59 AM", "past reset")
        check(reset(8100) == "in 2h 15m · 10:15 AM", "same-day reset shows the time only")
        check(reset(367200) == "in 4d 6h · Tue 2:00 PM", "reset within a week shows the weekday")
        check(reset(20 * 86400) == "in 20d 0h · Feb 4, 8:00 AM", "later reset shows the date without the year")
        check(reset(400 * 86400).contains("2028"), "reset next year shows the year")
        let wrapped = ResetText.describe(now.addingTimeInterval(367200), now: now, calendar: utc, locale: english)
        check(wrapped.filter { $0 == " " }.count == 1 && wrapped.contains("· "), "the line breaks only after the separator")
        func parts(_ seconds: TimeInterval) -> [String] {
            let value = ResetText.parts(now.addingTimeInterval(seconds), now: now, calendar: utc, locale: english)
            return [value.relative, value.absolute.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ")]
        }
        check(parts(8100) == ["RST 2h 15m", "10:15 AM"], "card reset: relative time, then the clock time")
        check(parts(367200) == ["RST 4d 6h", "Tue 2:00 PM"], "card reset within a week")
        check(parts(20 * 86400) == ["RST 20d 0h", "Feb 4, 8:00 AM"], "card reset with a date")
        check(parts(-1) == ["Reset passed", "7:59 AM"], "card reset passed")
        check(ResetText.parts(nil, now: now).relative == "Reset unavailable" && ResetText.parts(nil, now: now).absolute.isEmpty, "card reset missing")
        var schedule = RefreshSchedule()
        check(schedule.record(success: false) == 360, "first failure backoff")
        check(schedule.record(success: false) == 720, "second failure backoff")
        check(schedule.record(success: false) == 1440 && schedule.record(success: false) == 1440, "backoff cap")
        check(schedule.record(success: true) == 180, "success resets backoff")
        let old = QuotaWindow(durationMinutes: 300, remaining: 20, reset: now.addingTimeInterval(60))
        let next = QuotaWindow(durationMinutes: 300, remaining: 90, reset: now.addingTimeInterval(3600))
        var tracker = NoticeTracker(resets: [:], delivered: [:])
        check(tracker.evaluate([old], now: now, low: false, reset: false, threshold: 20).isEmpty, "disabled notifications")
        check(tracker.evaluate([old], now: now, low: true, reset: true, threshold: 20).map(\.kind) == ["low"], "threshold inclusive")
        check(tracker.evaluate([old], now: now, low: true, reset: true, threshold: 20).isEmpty, "no duplicate")
        var restored = NoticeTracker(resets: tracker.resets, delivered: tracker.delivered)
        check(restored.evaluate([old], now: now, low: true, reset: true, threshold: 20).isEmpty, "duplicate after restart")
        check(restored.evaluate([next], now: now.addingTimeInterval(61), low: true, reset: true, threshold: 20).map(\.kind) == ["reset"], "confirmed reset")
        check(restored.evaluate([next], now: now.addingTimeInterval(62), low: true, reset: true, threshold: 20).isEmpty, "reset once")
        // The reported reset of one window jitters between polls: by a minute in the Claude CLI text, by a second from Codex.
        let base = now.addingTimeInterval(7200)
        func jitter(_ offset: TimeInterval, _ remaining: Double = 10) -> QuotaWindow { QuotaWindow(durationMinutes: 300, remaining: remaining, reset: base.addingTimeInterval(offset)) }
        var shaky = NoticeTracker(resets: [:], delivered: [:])
        check(shaky.evaluate([jitter(0)], now: now, low: true, reset: true, threshold: 20).map(\.kind) == ["low"], "jitter first low")
        check(shaky.evaluate([jitter(60)], now: now.addingTimeInterval(180), low: true, reset: true, threshold: 20).isEmpty, "low once when reset moves a minute later")
        check(shaky.evaluate([jitter(1)], now: now.addingTimeInterval(360), low: true, reset: true, threshold: 20).isEmpty, "low once when reset moves a second")
        check(shaky.evaluate([jitter(-60)], now: now.addingTimeInterval(540), low: true, reset: true, threshold: 20).isEmpty, "low once when reset moves a minute earlier")
        var shakyRestored = NoticeTracker(resets: shaky.resets, delivered: shaky.delivered)
        check(shakyRestored.evaluate([jitter(60)], now: now.addingTimeInterval(720), low: true, reset: true, threshold: 20).isEmpty, "low once with jitter after restart")
        check(shakyRestored.evaluate([jitter(0)], now: now.addingTimeInterval(900), low: true, reset: true, threshold: 20).isEmpty, "jitter back to the first date")
        check(shakyRestored.evaluate([jitter(60)], now: base.addingTimeInterval(30), low: true, reset: true, threshold: 20).isEmpty, "jitter past the old reset is not a reset")
        let nextWindow = shakyRestored.evaluate([jitter(18_000)], now: base.addingTimeInterval(120), low: true, reset: true, threshold: 20)
        check(nextWindow.map(\.kind) == ["reset", "low"], "next window notifies reset and low again")
        let missing = QuotaWindow(durationMinutes: 60, remaining: 0, reset: nil)
        check(restored.evaluate([missing, old], now: now.addingTimeInterval(120), low: true, reset: true, threshold: 20).isEmpty, "missing and passed reset do not notify")
        // An unused Codex window moves its reset date to "now + 5 h" on every poll.
        let start = now.addingTimeInterval(1000)
        func slide(_ remaining: Double, _ offset: TimeInterval) -> QuotaWindow { QuotaWindow(durationMinutes: 300, remaining: remaining, reset: start.addingTimeInterval(offset)) }
        func at(_ offset: TimeInterval) -> Date { start.addingTimeInterval(offset) }
        var idle = NoticeTracker(resets: [:], delivered: [:])
        check(idle.evaluate([slide(100, 0)], now: at(-60), low: true, reset: true, threshold: 20).isEmpty, "full window seen")
        check(idle.evaluate([slide(99.6, 18_000)], now: at(60), low: true, reset: true, threshold: 20).isEmpty, "full to full reset is silent")
        check(idle.evaluate([slide(100, 18_180)], now: at(240), low: true, reset: true, threshold: 20).isEmpty, "sliding full window stays silent")
        var idleRestored = NoticeTracker(resets: idle.resets, delivered: idle.delivered)
        check(idleRestored.evaluate([slide(100, 36_400)], now: at(18_400), low: true, reset: true, threshold: 20).isEmpty, "full marker survives restart")
        var used = NoticeTracker(resets: [:], delivered: [:])
        check(used.evaluate([slide(40, 0)], now: at(-60), low: true, reset: true, threshold: 20).isEmpty, "used window seen")
        let first = used.evaluate([slide(100, 18_000)], now: at(60), low: true, reset: true, threshold: 20)
        check(first.map(\.kind) == ["reset"], "used window reset notifies")
        used.delivered.removeValue(forKey: "reset:300:\(Int64(start.timeIntervalSince1970 + 18_000))")
        let retry = used.evaluate([slide(100, 18_180)], now: at(240), low: true, reset: true, threshold: 20)
        check(retry.map(\.kind) == ["reset"], "refused reset is offered again on a sliding window")
        used.confirm(retry[0])
        check(used.evaluate([slide(100, 18_360)], now: at(420), low: true, reset: true, threshold: 20).isEmpty, "delivered reset is not repeated on a sliding window")
        check(used.evaluate([slide(70, 18_360)], now: at(10_000), low: true, reset: true, threshold: 20).isEmpty, "window used again")
        check(used.evaluate([slide(100, 36_500)], now: at(18_500), low: true, reset: true, threshold: 20).map(\.kind) == ["reset"], "reset after use notifies again")
        let fake = CommandLine.arguments[1]
        func run(_ scenario: String, timeout: TimeInterval = 2) -> Result<Quota, Error> {
            setenv("FAKE_SCENARIO", scenario, 1)
            return QuotaClient(timeout: timeout).fetch(path: fake)
        }
        if case .success(let q) = run("success") { check(q.fiveHour?.remaining == 75 && q.weekly?.remaining == 20, "protocol success") } else { fatalError("protocol failed") }
        do {
            // A node-style Codex CLI (npm in nvm) must start with the minimal PATH of a GUI app.
            let bin = NSTemporaryDirectory() + "limitwick-node-codex-\(UUID().uuidString)/bin"
            defer { try? FileManager.default.removeItem(atPath: (bin as NSString).deletingLastPathComponent) }
            try FileManager.default.createDirectory(atPath: bin, withIntermediateDirectories: true)
            let script = try String(contentsOfFile: fake, encoding: .utf8)
            for (name, body) in [("fakenode", "#!/bin/bash\nexec /bin/bash \"$@\"\n"), ("codex", "#!/usr/bin/env fakenode\n" + script.drop { $0 != "\n" }.dropFirst())] {
                try body.write(toFile: "\(bin)/\(name)", atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(bin)/\(name)")
            }
            let savedPath = ProcessInfo.processInfo.environment["PATH"] ?? ""
            setenv("PATH", "/usr/bin:/bin:/usr/sbin:/sbin", 1); setenv("FAKE_SCENARIO", "success", 1)
            let result = QuotaClient(timeout: 2).fetch(path: "\(bin)/codex")
            setenv("PATH", savedPath, 1)
            if case .success(let q) = result { check(q.fiveHour?.remaining == 75, "node-style CLI") } else { fatalError("Node-style Codex CLI did not start with a minimal PATH: \(result)") }
        }
        if case .failure(QuotaError.serverError(let message)) = run("auth") { check(message == "Not authenticated", "auth message") } else { fatalError("auth error not reported") }
        if case .failure(QuotaError.timeout) = run("timeout", timeout: 0.2) {} else { fatalError("timeout not reported") }
        if case .failure(QuotaError.launchFailed) = QuotaClient().fetch(path: "/does/not/exist") {} else { fatalError("missing CLI") }
        if case .failure(QuotaError.disconnected) = run("truncated") {} else { fatalError("truncated stream") }
        if case .failure(QuotaError.invalidResponse) = run("large") {} else { fatalError("large stream") }
        if case .failure(QuotaError.timeout) = run("late", timeout: 0.1) {} else { fatalError("late reply must time out") }
        let pidFile = NSTemporaryDirectory() + "limitwick-test-\(UUID().uuidString)"
        setenv("FAKE_PID_FILE", pidFile, 1)
        if case .failure(QuotaError.timeout) = run("timeout", timeout: 0.3) {} else { fatalError("process timeout") }
        let pidText = try String(contentsOfFile: pidFile, encoding: .utf8)
        try? FileManager.default.removeItem(atPath: pidFile)
        unsetenv("FAKE_PID_FILE")
        guard let pid = Int32(pidText) else { fatalError("fake pid") }
        check(kill(pid, 0) == -1 && errno == ESRCH, "timed out process reaped")
        let client = QuotaClient(timeout: 10)
        setenv("FAKE_SCENARIO", "timeout", 1)
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            if case .failure(QuotaError.cancelled) = client.fetch(path: fake) {} else { fatalError("cancelled request") }
            done.signal()
        }
        Thread.sleep(forTimeInterval: 0.1)
        client.cancel()
        check(done.wait(timeout: .now() + 2) == .success, "cancel finishes promptly")
        if case .success = run("success") {} else { fatalError("repeat after failure") }
        // Without F_SETNOSIGPIPE this write ends the whole test process with SIGPIPE.
        if case .failure(QuotaError.disconnected) = run("closed") {} else { fatalError("a closed stdin fails the request") }
        setenv("FAKE_SCENARIO", "listener", 1)
        let listener = QuotaListener()
        let changed = DispatchSemaphore(value: 0)
        let listenerDone = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            listener.run(findPath: { fake }, onChange: { changed.signal() })
            listenerDone.signal()
        }
        check(changed.wait(timeout: .now() + 3) == .success, "rate limit event delivered")
        check(changed.wait(timeout: .now() + 0.2) == .timedOut, "unrelated event ignored")
        listener.cancel()
        check(listenerDone.wait(timeout: .now() + 2) == .success, "listener stops promptly")
        // The provider may change before the listener's thread starts.
        let early = QuotaListener()
        early.cancel()
        early.run(findPath: { fatalError("a cancelled listener must not look for the CLI") }, onChange: {})
        print("All quota tests passed")
    }
}
