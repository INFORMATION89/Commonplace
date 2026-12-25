import AppKit
import Carbon.HIToolbox
import SwiftUI

/// The one system-wide shortcut, for Quick Sticky. None is set until the person records one. It works while
/// Commonplace is running; it never launches it.
@MainActor final class GlobalShortcut {
  struct Combination: Equatable {
    let code: Int
    let modifiers: NSEvent.ModifierFlags
    let key: String

    var label: String {
      let marks: [(NSEvent.ModifierFlags, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
      return marks.filter { modifiers.contains($0.0) }.map(\.1).joined() + key.uppercased()
    }

    fileprivate var carbon: UInt32 {
      var flags = 0
      if modifiers.contains(.command) { flags |= cmdKey }
      if modifiers.contains(.option) { flags |= optionKey }
      if modifiers.contains(.control) { flags |= controlKey }
      if modifiers.contains(.shift) { flags |= shiftKey }
      return UInt32(flags)
    }
  }

  static let shared = GlobalShortcut()
  var pressed: () -> Void = {}
  private var hotKey: EventHotKeyRef?
  private var handler: EventHandlerRef?

  var saved: Combination? {
    guard let stored = UserDefaults.standard.dictionary(forKey: AppConfig.quickShortcutKey),
      let code = stored["code"] as? Int, let modifiers = stored["modifiers"] as? Int, let key = stored["key"] as? String
    else { return nil }
    return Combination(code: code, modifiers: NSEvent.ModifierFlags(rawValue: UInt(modifiers)), key: key)
  }

  /// Takes the shortcut, remembering it only if the system gave it. nil clears it. The system does not say when
  /// another app already listens for the same keys: both are then told.
  @discardableResult func set(_ combination: Combination?) -> Bool {
    unregister()
    guard let combination else {
      UserDefaults.standard.removeObject(forKey: AppConfig.quickShortcutKey)
      return true
    }
    guard register(combination) else {
      // The earlier one, if any, goes on working.
      if let saved { _ = register(saved) }
      return false
    }
    UserDefaults.standard.set(
      ["code": combination.code, "modifiers": Int(combination.modifiers.rawValue), "key": combination.key],
      forKey: AppConfig.quickShortcutKey)
    return true
  }

  /// At launch. False when the system would not give it.
  func restore() -> Bool {
    unregister()
    return saved.map(register) ?? true
  }

  /// While a new one is recorded, the current one must reach the recorder instead of opening the window.
  func suspend() { unregister() }

  private func unregister() {
    if let hotKey { UnregisterEventHotKey(hotKey) }
    hotKey = nil
  }

  private func register(_ combination: Combination) -> Bool {
    if handler == nil {
      var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
      let installed = InstallEventHandler(
        GetApplicationEventTarget(),
        { _, _, _ in
          MainActor.assumeIsolated { GlobalShortcut.shared.pressed() }
          return noErr
        }, 1, &event, nil, &handler)
      guard installed == noErr else { return false }
    }
    let id = EventHotKeyID(signature: OSType(0x434D_5051), id: 1)
    return RegisterEventHotKey(
      UInt32(combination.code), combination.carbon, id, GetApplicationEventTarget(), 0, &hotKey) == noErr
  }
}

/// Settings › General: records the Quick Sticky shortcut.
struct QuickShortcutSetting: View {
  @State private var combination = GlobalShortcut.shared.saved
  @State private var monitor: Any?
  @State private var problem: String?

  var body: some View {
    LabeledContent("Quick Sticky Shortcut") {
      HStack {
        Button(monitor != nil ? "Press Shortcut…" : combination?.label ?? "Record Shortcut") {
          monitor == nil ? record() : stop()
        }
        if combination != nil {
          Button("Clear") {
            GlobalShortcut.shared.set(nil)
            (combination, problem) = (nil, nil)
          }
        }
      }
    }
    .onDisappear { stop() }
    if let problem { Text(problem).font(.callout).foregroundStyle(.secondary) }
  }

  private func record() {
    problem = nil
    GlobalShortcut.shared.suspend()
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      MainActor.assumeIsolated { take(event) }
      return nil
    }
  }

  private func take(_ event: NSEvent) {
    stop()
    // Escape leaves the recorder.
    guard event.keyCode != UInt16(kVK_Escape) else { return }
    let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
    let key = event.keyCode == UInt16(kVK_Space) ? "Space" : event.charactersIgnoringModifiers ?? ""
    guard !key.isEmpty, !modifiers.isDisjoint(with: [.command, .control]) else {
      problem = "Add Command or Control."
      return
    }
    guard !Self.usedByMenu(key, modifiers) else {
      problem = "Commonplace already uses that shortcut."
      return
    }
    let next = GlobalShortcut.Combination(code: Int(event.keyCode), modifiers: modifiers, key: key)
    if GlobalShortcut.shared.set(next) { combination = next } else { problem = "macOS would not take that shortcut." }
  }

  private func stop() {
    guard let monitor else { return }
    NSEvent.removeMonitor(monitor)
    self.monitor = nil
    _ = GlobalShortcut.shared.restore()
  }

  private static func usedByMenu(_ key: String, _ modifiers: NSEvent.ModifierFlags) -> Bool {
    func search(_ menu: NSMenu) -> Bool {
      menu.items.contains { item in
        if let inside = item.submenu, search(inside) { return true }
        var held = item.keyEquivalentModifierMask.intersection([.command, .option, .control, .shift])
        if item.keyEquivalent != item.keyEquivalent.lowercased() { held.insert(.shift) }
        return !item.keyEquivalent.isEmpty && item.keyEquivalent.lowercased() == key.lowercased() && held == modifiers
      }
    }
    return NSApp.mainMenu.map(search) ?? false
  }
}
