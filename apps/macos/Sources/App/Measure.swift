#if SELF_TEST
  import AppKit
  import QuartzCore

  /// The checking tool (`measure.sh`): one scenario per launch, on invented notes in a temporary folder, in a window
  /// that stays behind every other one. It measures and takes pictures; it changes nothing about how the app works.
  /// Results hold counts, times and scenario names, never note text.
  @MainActor enum Measure {
    private static var environment: [String: String] { ProcessInfo.processInfo.environment }
    static var requested: Bool { environment["MEASURE"] != nil }
    static var scenario: String { environment["MEASURE"] ?? "" }
    static var out: URL { URL(fileURLWithPath: environment["MEASURE_OUT"] ?? NSTemporaryDirectory()) }
    private static var dark: Bool { environment["MEASURE_SCHEME"] == "dark" }
    static var listWidth: CGFloat { environment["MEASURE_WIDTH"].flatMap { Double($0) }.map { CGFloat($0) } ?? Metric.noteList.ideal }
    static var repeats: Int { environment["MEASURE_REPEATS"].flatMap { Int($0) } ?? 5 }

    static var controller: WindowController!
    static var store: NoteStore!
    static var library: URL!
    static var window: NSWindow { controller.window! }
    /// Posted to open the new task's date panel, which only its own menu can otherwise do.
    static let openDraftPanel = Notification.Name("measure.openDraftPanel")
    static var notes: NotesModel { controller.library!.notes }
    private static var activity: NSObjectProtocol?

    // MARK: Start

    /// Before anything opens: refuse any folder that could hold real notes.
    static func prepare() {
      guard let folder = environment[AppConfig.dataDirectoryVariable], !folder.isEmpty else { refuse("\(AppConfig.dataDirectoryVariable) is not set") }
      let path = URL(fileURLWithPath: folder).resolvingSymlinksInPath().path
      let temporary = [NSTemporaryDirectory(), environment["TMPDIR"] ?? NSTemporaryDirectory(), "/private/tmp"]
        .map { URL(fileURLWithPath: $0).resolvingSymlinksInPath().path }
      guard temporary.contains(where: { path.hasPrefix($0 + "/") }) else { refuse("the data folder is not a temporary folder") }
      guard !FileManager.default.fileExists(atPath: path + "/Library") else { refuse("the data folder already holds a library") }
      // The test app's own settings only (its bundle id ends in .selftest), so each run starts the same.
      guard let id = Bundle.main.bundleIdentifier, id.hasSuffix(".selftest") else { refuse("this is not the test app") }
      UserDefaults.standard.removePersistentDomain(forName: id)
      UserDefaults.standard.register(defaults: [AppConfig.spellCheckKey: true])
      // Nothing in this run may bring the app forward.
      let never = #selector(NSApplication.measureIgnoresActivation)
      for name in [NSSelectorFromString("activate"), NSSelectorFromString("activateIgnoringOtherApps:")] {
        if let real = class_getInstanceMethod(NSApplication.self, name), let stand = class_getInstanceMethod(NSApplication.self, never) {
          method_setImplementation(real, method_getImplementation(stand))
        }
      }
    }

    static func refuse(_ why: String) -> Never {
      print("NOT RUN \(scenario): \(why)")
      if let data = try? JSONSerialization.data(withJSONObject: ["scenario": scenario, "status": "not run", "notRun": [why]]) {
        try? data.write(to: out.appending(path: "\(scenario).json"))
      }
      exit(2)
    }

    /// The store the window is about to use: the synthetic notes go in before the list first reads them.
    static func opened(_ made: NoteStore) {
      store = made
      do {
        let paths = try AppPaths.evaluation()
        library = paths.library
        try MeasureLibrary.fill(made, folder: paths.library)
      } catch { refuse("the synthetic library could not be made: \(error)") }
    }

    /// A sleeping or locked display draws nothing: pictures come out blank, refresh callbacks stop and slides never
    /// finish, so nothing measured then means anything.
    private static var screenOff: String? {
      if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { return "the display is asleep" }
      let session = CGSessionCopyCurrentDictionary() as? [String: Any]
      return session?["CGSSessionScreenIsLocked"] as? Bool == true ? "the screen is locked" : nil
    }

    static func run(_ made: WindowController) {
      controller = made
      if let why = screenOff { refuse(why) }
      setbuf(stdout, nil)
      // A covered app that is not in front is otherwise napped, which would distort every time.
      activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "measuring")
      let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
      Task {
        try? await Task.sleep(for: .seconds(240))
        refuse("the scenario did not finish in 240 seconds")
      }
      Task {
        // Behind every other window, in this Space only. It acts as the key window without being it.
        Checks.pretendInFront(made)
        window.collectionBehavior = [.ignoresCycle]
        window.setContentSize(Metric.window)
        if let screen = NSScreen.main { window.setFrameOrigin(NSPoint(x: screen.visibleFrame.minX, y: screen.visibleFrame.minY)) }
        window.orderBack(nil)
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        await notes.start()
        if notes.openID == nil, let first = notes.notes.first?.meta.id { await notes.openNote(first) }
        await until("the editor is ready", within: 30) { controller.model.ready && !controller.model.states.isEmpty && controller.model.colors != nil }
        await setListWidth(listWidth)
        Probe.start(window)
        await pause(1000)
        guard failures.isEmpty else { finish() }
        guard let body = MeasureScenarios.all[scenario] else { refuse("there is no scenario with this name") }
        await body()
        if let why = screenOff { refuse("\(why) by the end of the run, so these results do not count") }
        if NSRunningApplication.current.isActive || (front != nil && NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier) {
          failures.append("the test app came to the front")
        }
        finish()
      }
    }

    // MARK: Results

    private(set) static var measures: [[String: Any]] = []
    static var failures: [String] = []
    private(set) static var notRun: [String] = []
    private static var checks = 0
    private static var pictures = 0

    static func record(_ name: String, _ values: [String: Any], _ line: String) {
      measures.append(values.merging(["name": name]) { a, _ in a })
      print("  \(name): \(line)")
    }
    static func check(_ condition: Bool, _ what: String) {
      checks += 1
      print("  \(condition ? "ok" : "FAILED") \(what)")
      if !condition { failures.append(what) }
    }
    static func skip(_ what: String) {
      notRun.append(what)
      print("  NOT RUN \(what)")
    }

    private static func finish() -> Never {
      // A run that measured nothing never passes.
      let nothing = measures.isEmpty && checks == 0 && pictures == 0
      let status = !failures.isEmpty ? "failed" : nothing ? "not run" : notRun.isEmpty ? "ok" : "partly run"
      let result: [String: Any] = [
        "scenario": scenario, "status": status, "scheme": dark ? "dark" : "light", "listWidth": Double(listWidth), "repeats": repeats,
        "windowCovered": !window.occlusionState.contains(.visible), "reduceMotion": Motion.still,
        "measures": measures, "failures": failures, "notRun": notRun, "pictures": pictures,
      ]
      if let data = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]) {
        try? data.write(to: out.appending(path: "\(scenario).json"))
      }
      for failure in failures { print("  FAILED \(failure)") }
      print("\(status.uppercased()) \(scenario)")
      exit(status == "ok" ? 0 : status == "failed" ? 1 : 2)
    }

    // MARK: Small helpers

    static func pause(_ milliseconds: Int) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }
    static func until(_ what: String, within seconds: Int = 5, _ condition: () -> Bool) async {
      let deadline = ContinuousClock.now + .seconds(seconds)
      while ContinuousClock.now < deadline {
        if condition() { return }
        await pause(10)
      }
      failures.append("timed out: " + what)
    }
    static func setListWidth(_ width: CGFloat) async {
      guard let side = controller.sidebar else { return }
      let start = side.isCollapsed ? 0 : side.viewController.view.frame.width
      controller.split.splitView.setPosition(start + width, ofDividerAt: 1)
      await pause(500)
    }
    static func milliseconds(_ seconds: Double) -> Double { (seconds * 10_000).rounded() / 10 }

    // MARK: Pictures

    static func folder(_ name: String) -> URL {
      let url = out.appending(path: "\(scenario)/\(name)")
      try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
      return url
    }
    /// nil when the window could not be photographed, which includes a picture that is one flat color.
    static func grab() -> CGImage? {
      guard let image = Checks.capture(window)?.image else { return nil }
      var small = [UInt8](repeating: 0, count: 64 * 64 * 4)
      small.withUnsafeMutableBytes { bytes in
        CGContext(data: bytes.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64 * 4,
          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
          .draw(image, in: CGRect(x: 0, y: 0, width: 64, height: 64))
      }
      return stride(from: 4, to: small.count, by: 4).contains { small[$0..<$0 + 3] != small[0..<3] } ? image : nil
    }
    /// Frames are kept at half size: writing forty full ones takes longer than the run.
    private static func halved(_ image: CGImage) -> CGImage {
      let width = image.width / 2, height = image.height / 2
      let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
      context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return context?.makeImage() ?? image
    }
    static func write(_ image: CGImage, _ url: URL) {
      guard (try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)) != nil else { return }
      pictures += 1
    }
    static func shoot(_ name: String) async {
      await pause(600)
      guard let image = grab() else { return skip("picture \(name): the window could not be photographed") }
      write(image, folder("").appending(path: name + ".png"))
    }

    /// Numbered pictures and one contact sheet of them.
    static func sheet(_ name: String, _ frames: [(label: String, image: CGImage)]) {
      guard !frames.isEmpty else { return skip("frames of \(name): the window could not be photographed") }
      let into = folder(name)
      for (index, frame) in frames.enumerated() { write(halved(frame.image), into.appending(path: String(format: "%02d.png", index + 1))) }
      let columns = 4, width = 480, label = 22
      let height = frames[0].image.height * width / frames[0].image.width
      let rows = (frames.count + columns - 1) / columns
      guard let context = CGContext(data: nil, width: columns * width, height: rows * (height + label), bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
      context.setFillColor(CGColor(red: 1, green: 0, blue: 1, alpha: 1))
      context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
      for (index, frame) in frames.enumerated() {
        let x = (index % columns) * width, top = context.height - (index / columns) * (height + label)
        context.draw(frame.image, in: CGRect(x: x, y: top - label - height, width: width - 4, height: height - 4))
        NSAttributedString(string: "\(index + 1)  \(frame.label)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor.white])
          .draw(at: NSPoint(x: x + 4, y: top - label + 2))
      }
      NSGraphicsContext.restoreGraphicsState()
      if let image = context.makeImage() { write(image, out.appending(path: "\(scenario)/\(name)-sheet.png")) }
    }

    /// Pictures taken back to back from the moment of `action`. Taking one holds the main thread, so no times are
    /// read from these runs beyond when each picture was taken.
    static func film(_ name: String, for seconds: Double = 0.45, _ action: () -> Void) async {
      var frames: [(label: String, image: CGImage)] = []
      if let before = grab() { frames.append(("before", before)) }
      let start = CACurrentMediaTime()
      action()
      while CACurrentMediaTime() - start < seconds, frames.count < 40 {
        await pause(4)
        if let image = grab() { frames.append(("\(Int((CACurrentMediaTime() - start) * 1000)) ms", image)) }
      }
      await pause(500)
      if let after = grab() { frames.append(("settled", after)) }
      sheet(name, frames)
    }
  }

  extension NSApplication {
    @objc fileprivate func measureIgnoresActivation() {}
  }

  /// Watches the main thread: when each pass of its run loop hands a frame to the window server, how long it was busy,
  /// and whether the display's frame callbacks arrive on time.
  @MainActor final class Probe: NSObject {
    private static let shared = Probe()
    private var link: CADisplayLink?
    private var woke = 0.0
    private var recording = false
    private var start = 0.0, longest = 0.0
    private var arrived: (() -> Bool)?
    private var first: Double?
    private var ticks: [Double] = []
    private var frameDuration = 1.0 / 60

    static func start(_ window: NSWindow) {
      let probe = shared
      for (activity, order) in [(CFRunLoopActivity.afterWaiting, 0), (CFRunLoopActivity.beforeWaiting, 3_000_000)] {
        // After Core Animation's own observer (order 2,000,000), so the frame has been committed.
        let observer = CFRunLoopObserverCreateWithHandler(nil, activity.rawValue, true, CFIndex(order)) { _, activity in
          MainActor.assumeIsolated { shared.pass(activity) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
      }
      // The screen's link, not the window's: a covered window's own link never fires. What it shows is whether the
      // main thread was free to take each refresh; a fade that Core Animation runs by itself goes on regardless.
      probe.link = (window.screen ?? NSScreen.main)?.displayLink(target: probe, selector: #selector(tick))
      probe.link?.add(to: .main, forMode: .common)
    }

    @objc private func tick(_ link: CADisplayLink) {
      if link.duration > 0 { frameDuration = link.duration }
      if recording { ticks.append(CACurrentMediaTime()) }
    }

    private func pass(_ activity: CFRunLoopActivity) {
      let now = CACurrentMediaTime()
      if activity == .afterWaiting { woke = now; return }
      guard recording else { return }
      longest = max(longest, now - max(woke, start))
      if first == nil, arrived?() == true { first = now - start }
    }

    struct Sample {
      /// Action to the first committed frame holding the new content; nil when it never arrived.
      var first: Double?
      var stall: Double
      /// nil when the display's callbacks did not arrive, as for a window the system does not draw.
      var late: Int?, dropped: Int?
    }

    static func time(for seconds: Double = 0.6, _ action: () -> Void, arrived: @escaping () -> Bool) async -> Sample {
      let probe = shared
      probe.first = nil
      probe.longest = 0
      probe.ticks = []
      probe.arrived = arrived
      probe.start = CACurrentMediaTime()
      probe.woke = probe.start
      probe.recording = true
      action()
      let deadline = probe.start + 15
      await Measure.pause(Int(seconds * 1000))
      while probe.first == nil, CACurrentMediaTime() < deadline { await Measure.pause(20) }
      probe.recording = false
      var sample = Sample(first: probe.first, stall: probe.longest)
      let expected = seconds / probe.frameDuration
      if Double(probe.ticks.count) > expected / 3 {
        let gaps = zip(probe.ticks, [probe.start] + probe.ticks).map { $0 - $1 }
        sample.late = gaps.filter { $0 > probe.frameDuration * 1.5 }.count
        sample.dropped = gaps.map { max(0, Int(($0 / probe.frameDuration).rounded()) - 1) }.reduce(0, +)
      }
      return sample
    }
  }

  extension Measure {
    /// Records the first visit and then `repeats` more, each after `reset` puts the window back.
    static func series(_ name: String, reset: () async -> Void, action: () -> Void, arrived: @escaping () -> Bool) async {
      var samples: [Probe.Sample] = []
      for _ in 0...repeats {
        await reset()
        await pause(400)
        samples.append(await Probe.time(action, arrived: arrived))
      }
      summarise(name, samples)
    }

    static func summarise(_ name: String, _ samples: [Probe.Sample]) {
      guard let opening = samples.first, let firstTime = opening.first else {
        return failures.append("\(name): the new content never arrived")
      }
      let rest = Array(samples.dropFirst())
      let times = rest.compactMap(\.first).sorted()
      if times.count < rest.count { failures.append("\(name): the new content did not arrive every time") }
      var values: [String: Any] = ["first_visit_ms": milliseconds(firstTime), "first_visit_stall_ms": milliseconds(opening.stall)]
      values["later_visits_ms"] = rest.compactMap(\.first).map { milliseconds($0) }
      var line = "first \(milliseconds(firstTime)) ms (stall \(milliseconds(opening.stall)))"
      if !times.isEmpty {
        let stalls = rest.map(\.stall).sorted()
        values["median_ms"] = milliseconds(times[times.count / 2])
        values["worst_ms"] = milliseconds(times[times.count - 1])
        values["stall_median_ms"] = milliseconds(stalls[stalls.count / 2])
        values["stall_worst_ms"] = milliseconds(stalls[stalls.count - 1])
        line += ", median \(milliseconds(times[times.count / 2])) ms, worst \(milliseconds(times[times.count - 1])) ms, longest stall \(milliseconds(stalls[stalls.count - 1])) ms, each visit \(rest.compactMap(\.first).map { Int(($0 * 1000).rounded()) })"
      }
      line += " stalls \(samples.map { Int(($0.stall * 1000).rounded()) })"
      // A missing frame count is a remark, not a skipped measurement: the times stand without it.
      if samples.allSatisfy({ $0.late != nil }) {
        values["late_frames"] = samples.map { $0.late ?? 0 }
        values["dropped_frames"] = samples.map { $0.dropped ?? 0 }
        line += ", dropped frames per visit \(samples.map { $0.dropped ?? 0 })"
      } else {
        values["frames_not_counted"] = "the screen sent no refresh callbacks"
        line += ", frames not counted (no refresh callbacks)"
      }
      record(name, values, line)
    }
  }
#endif
