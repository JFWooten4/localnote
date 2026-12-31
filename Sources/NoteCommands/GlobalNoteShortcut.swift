import AppKit
import Carbon
import Foundation

public struct GlobalNoteShortcut: Codable, Equatable, Sendable {
  public let keyCode: UInt32
  public let modifiers: UInt32
  public let keyLabel: String

  public init?(keyCode: UInt32, modifiers: UInt32, keyLabel: String) {
    let command = UInt32(cmdKey)
    let control = UInt32(controlKey)
    let option = UInt32(optionKey)
    let shift = UInt32(shiftKey)
    guard keyCode <= 127, keyCode != UInt32(kVK_Escape),
      modifiers & ~(command | control | option | shift) == 0,
      // Do not capture ordinary input, international Option typing, or
      // single-modifier application/editor commands.
      modifiers & (command | control) != 0,
      modifiers.nonzeroBitCount >= 2,
      !keyLabel.isEmpty else { return nil }
    self.keyCode = keyCode
    self.modifiers = modifiers
    self.keyLabel = keyLabel
  }

  private enum CodingKeys: String, CodingKey { case keyCode, modifiers, keyLabel }

  public init(from decoder: Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    let keyCode = try values.decode(UInt32.self, forKey: .keyCode)
    let modifiers = try values.decode(UInt32.self, forKey: .modifiers)
    let label = try values.decode(String.self, forKey: .keyLabel)
    guard let shortcut = Self(keyCode: keyCode, modifiers: modifiers, keyLabel: label) else {
      throw DecodingError.dataCorruptedError(forKey: .modifiers, in: values,
        debugDescription: "Invalid global note shortcut")
    }
    self = shortcut
  }

  public static let standard = GlobalNoteShortcut(
    keyCode: UInt32(kVK_ANSI_N),
    modifiers: UInt32(cmdKey | optionKey | shiftKey),
    keyLabel: "N"
  )!

  public init?(event: NSEvent) {
    let flags = event.modifierFlags
    var modifiers: UInt32 = 0
    if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
    if flags.contains(.control) { modifiers |= UInt32(controlKey) }
    if flags.contains(.option) { modifiers |= UInt32(optionKey) }
    if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
    guard let label = event.charactersIgnoringModifiers,
      label.count == 1, label.unicodeScalars.allSatisfy({
        CharacterSet.alphanumerics.contains($0) || CharacterSet.punctuationCharacters.contains($0)
      }) else { return nil }
    self.init(keyCode: UInt32(event.keyCode), modifiers: modifiers, keyLabel: label.uppercased())
  }

  public var displayName: String {
    (modifiers & UInt32(controlKey) != 0 ? "⌃" : "") +
    (modifiers & UInt32(optionKey) != 0 ? "⌥" : "") +
    (modifiers & UInt32(shiftKey) != 0 ? "⇧" : "") +
    (modifiers & UInt32(cmdKey) != 0 ? "⌘" : "") + keyLabel
  }
}

/// The counter is consumable exactly once, even when a closed board is reopened.
public struct NewNoteRequests {
  public private(set) var revision: UInt64 = 0
  private var pending = 0

  public init() {}

  public mutating func enqueue() {
    pending += 1
    revision &+= 1
  }

  public mutating func drain() -> Int {
    defer { pending = 0 }
    return pending
  }
}

/// Registers only one explicit key combination with the system, rather than
/// observing typing in other applications. The previous registration survives
/// a failed replacement. The application delegate owns this for its lifetime.
@MainActor
public final class NativeGlobalShortcut {
  private static let signature: OSType = 0x4C4E4F54 // LNOT
  private var identifier: UInt32 = 0
  private var current: GlobalNoteShortcut?
  private var hotKey: EventHotKeyRef?
  private var handler: EventHandlerRef?
  private var pressed = false
  private let action: () -> Void

  public init(action: @escaping () -> Void) {
    self.action = action
  }

  public var isRegistered: Bool { hotKey != nil }

  @discardableResult
  public func register(_ shortcut: GlobalNoteShortcut) -> OSStatus {
    if current?.keyCode == shortcut.keyCode, current?.modifiers == shortcut.modifiers, hotKey != nil {
      current = shortcut
      return noErr
    }
    if handler == nil {
      var events = [
        EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
        EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
      ]
      let status = InstallEventHandler(
        GetApplicationEventTarget(), { _, event, context in
          guard let event, let context else { return OSStatus(eventNotHandledErr) }
          var keyID = EventHotKeyID()
          let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &keyID)
          guard status == noErr else { return status }
          let kind = GetEventKind(event)
          return MainActor.assumeIsolated {
            Unmanaged<NativeGlobalShortcut>.fromOpaque(context).takeUnretainedValue()
              .handle(keyID, kind: kind)
          }
        }, events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &handler
      )
      guard status == noErr else { return status }
    }
    let next = identifier &+ 1
    var replacement: EventHotKeyRef?
    let status = RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers,
      EventHotKeyID(signature: Self.signature, id: next),
      GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &replacement)
    guard status == noErr, let replacement else {
      return status == noErr ? OSStatus(paramErr) : status
    }
    if let previous = hotKey {
      let removal = UnregisterEventHotKey(previous)
      guard removal == noErr else {
        UnregisterEventHotKey(replacement)
        return removal
      }
    }
    hotKey = replacement
    current = shortcut
    identifier = next
    pressed = false
    return noErr
  }

  public func stop() {
    if let hotKey { UnregisterEventHotKey(hotKey) }
    if let handler { RemoveEventHandler(handler) }
    hotKey = nil
    handler = nil
    current = nil
    pressed = false
  }

  private func handle(_ keyID: EventHotKeyID, kind: UInt32) -> OSStatus {
    guard hotKey != nil, keyID.signature == Self.signature,
      keyID.id == identifier else { return OSStatus(eventNotHandledErr) }
    if kind == UInt32(kEventHotKeyPressed), !pressed {
      pressed = true
      action()
    } else if kind == UInt32(kEventHotKeyReleased) {
      pressed = false
    }
    return noErr
  }
}
