import Cocoa
import Carbon

// 화면을 "감마 테이블"로 검게 만든다. 오버레이 창이 아니므로 screencapture, ScreenCaptureKit,
// 브라우저 스크린샷에는 원래 화면이 그대로 찍힌다. 프로세스가 끝나면 감마는 자동 복구된다.
// 사용: BlackScreen [on|off|toggle|quit|status|auto [on|off|status]]   단축키: Ctrl+Opt+Cmd+B (토글), Esc 3번 (끄기)
// auto: 키보드/마우스 입력이 autoIdleSeconds 동안 없으면 자동으로 켠다.

let bundleID = "com.hunkii.blackscreen"
let noteName = Notification.Name("com.hunkii.blackscreen.set")
let stateDir = NSString(string: "~/.local/state").expandingTildeInPath
let stateFile = stateDir + "/blackscreen.state"
let autoFile = stateDir + "/blackscreen.auto"
let autoIdleSeconds: Double = 180

func post(_ s: String) {
    DistributedNotificationCenter.default().postNotificationName(noteName, object: nil, userInfo: ["state": s], deliverImmediately: true)
}
func readState() -> String { ((try? String(contentsOfFile: stateFile, encoding: .utf8)) ?? "off").trimmingCharacters(in: .whitespacesAndNewlines) }

func readAuto() -> String { ((try? String(contentsOfFile: autoFile, encoding: .utf8)) ?? "off").trimmingCharacters(in: .whitespacesAndNewlines) }

let args = Array(CommandLine.arguments.dropFirst())
// "auto", "auto on" → "auto-on" / "auto off" → "auto-off" / "auto status" → "auto-status"
let arg: String? = args.first == "auto" ? "auto-" + (args.dropFirst().first ?? "on") : args.first
let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter { $0.processIdentifier != getpid() }

if arg == "status" { print(others.isEmpty ? "off" : readState()); exit(0) }
if arg == "auto-status" {
    guard let running = others.first else { print("off"); exit(0) }
    // 새 버전은 시작할 때 auto 파일을 쓴다. 파일이 없거나 앱 시작보다 오래됐으면 auto 를 모르는 예전 버전이 떠 있는 것.
    let mtime = (try? FileManager.default.attributesOfItem(atPath: autoFile)[.modificationDate]) as? Date
    if let launched = running.launchDate, mtime == nil || mtime! < launched.addingTimeInterval(-1) {
        print("unknown")
        FileHandle.standardError.write("실행 중인 Black Screen 이 auto 를 지원하지 않는 예전 버전입니다. 'black quit' 후 다시 실행하세요.\n".data(using: .utf8)!)
        exit(1)
    }
    print(readAuto()); exit(0)
}
if !others.isEmpty {
    if arg == "quit" { others.forEach { $0.terminate() } } else { post(arg ?? "toggle") }
    usleep(300_000); exit(0)
}
if arg == "quit" || arg == "off" || arg == "auto-off" { exit(0) }

final class Delegate: NSObject, NSApplicationDelegate {
    var isOn = false
    var timer: Timer?
    var escHotKey: EventHotKeyRef?
    var toggleHotKey: EventHotKeyRef?
    var escTimes: [Date] = []
    var autoOn = false
    var autoTimer: Timer?
    var autoFired = false   // 이번 유휴 구간에서 이미 켰는지. 입력이 들어와야 다시 무장한다.

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular)
        DistributedNotificationCenter.default().addObserver(forName: noteName, object: nil, queue: .main) { n in
            self.apply((n.userInfo?["state"] as? String) ?? "toggle")
        }
        CGDisplayRegisterReconfigurationCallback({ _, _, ud in
            guard let ud = ud else { return }
            let d = Unmanaged<Delegate>.fromOpaque(ud).takeUnretainedValue()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { if d.isOn { d.paint() } }
        }, Unmanaged.passUnretained(self).toOpaque())
        let src = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        signal(SIGTERM, SIG_IGN)
        src.setEventHandler { NSApp.terminate(nil) }
        src.resume()
        sigSrc = src
        installHotKeyHandler()
        var t: EventHotKeyRef?
        RegisterEventHotKey(UInt32(kVK_ANSI_B), UInt32(controlKey | optionKey | cmdKey), EventHotKeyID(signature: 0x424C4B53, id: 1), GetApplicationEventTarget(), 0, &t)
        toggleHotKey = t
        setAuto(arg == "auto-on")   // 시작할 때 auto 파일을 항상 써 둔다 (예전 버전 판별용)
        if arg != "auto-on" { apply("on") }
    }
    var sigSrc: DispatchSourceSignal?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { apply("toggle"); return false }
    func applicationWillTerminate(_ n: Notification) {
        CGDisplayRestoreColorSyncSettings()
        try? "off".write(toFile: stateFile, atomically: true, encoding: .utf8)
        try? "off".write(toFile: autoFile, atomically: true, encoding: .utf8)
    }

    func installHotKeyHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, ev, ud in
            var hk = EventHotKeyID()
            GetEventParameter(ev, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let d = Unmanaged<Delegate>.fromOpaque(ud!).takeUnretainedValue()
            if hk.id == 1 { d.apply("toggle") } else if hk.id == 2 { d.escPressed() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }
    func escPressed() {
        let now = Date()
        escTimes = (escTimes + [now]).filter { now.timeIntervalSince($0) < 1.5 }
        if escTimes.count >= 3 { escTimes = []; apply("off") }
    }
    func setAuto(_ on: Bool) {
        autoOn = on
        autoTimer?.invalidate(); autoTimer = nil
        if on {
            autoFired = idleSeconds() >= autoIdleSeconds
            autoTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { _ in self.checkIdle() }
        }
        try? FileManager.default.createDirectory(atPath: stateDir, withIntermediateDirectories: true)
        try? (on ? "on" : "off").write(toFile: autoFile, atomically: true, encoding: .utf8)
    }
    // 실제 하드웨어(HID) 입력 기준 유휴 시간. 자동화 도구가 합성한 이벤트는 세지 않는다. 권한 불필요.
    func idleSeconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: CGEventType(rawValue: ~0)!)
    }
    func checkIdle() {
        let idle = idleSeconds()
        if idle < autoIdleSeconds { autoFired = false; return }
        // SSH의 black off 처럼 입력 없이 꺼진 경우 곧바로 다시 켜지 않도록, 유휴 구간당 한 번만 켠다.
        if !autoFired { autoFired = true; if !isOn { apply("on") } }
    }
    func apply(_ s: String) {
        if s == "auto-on" || s == "auto-off" { setAuto(s == "auto-on"); return }
        let want = (s == "toggle") ? !isOn : (s == "on")
        if want != isOn {
            isOn = want
            if isOn {
                paint()
                timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in self.paint() }   // 깨우기 등으로 풀리면 다시 적용
                var t: EventHotKeyRef?
                RegisterEventHotKey(UInt32(kVK_Escape), 0, EventHotKeyID(signature: 0x424C4B53, id: 2), GetApplicationEventTarget(), 0, &t)
                escHotKey = t
            } else {
                timer?.invalidate(); timer = nil
                if let e = escHotKey { UnregisterEventHotKey(e); escHotKey = nil }
                CGDisplayRestoreColorSyncSettings()
            }
        }
        try? FileManager.default.createDirectory(atPath: stateDir, withIntermediateDirectories: true)
        try? (isOn ? "on" : "off").write(toFile: stateFile, atomically: true, encoding: .utf8)
    }
    func paint() {
        var n: UInt32 = 0
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        CGGetActiveDisplayList(16, &ids, &n)
        let zeros = [CGGammaValue](repeating: 0, count: 256)
        for i in 0..<Int(n) { CGSetDisplayTransferByTable(ids[i], 256, zeros, zeros, zeros) }
    }
}
let app = NSApplication.shared
let d = Delegate()
app.delegate = d
app.run()
