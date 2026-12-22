import Foundation

/// What a link can show in place of words of its own. Made from the address alone; the address never changes.
enum LinkText: String, CaseIterable, Identifiable {
  case title, siteTitle, address, custom
  var id: Self { self }
  var label: String {
    switch self {
    case .title: "Title"
    case .siteTitle: "Site / Title"
    case .address: "Simplified Address"
    case .custom: "Custom"
    }
  }
  /// The words for `address`, or nil when this choice writes none.
  func words(for address: String) -> String? {
    let typed = address.trimmingCharacters(in: .whitespaces)
    guard self != .custom, !typed.isEmpty, let parts = URLComponents(string: typed.contains(":") ? typed : "https://" + typed) else { return nil }
    if parts.scheme?.lowercased() == "mailto" { return parts.path }
    guard let host = parts.host, !host.isEmpty else { return nil }
    let name = host.lowercased()
    let site = name.hasPrefix("www.") ? String(name.dropFirst(4)) : name
    let page = Self.pageName(parts.path)
    switch self {
    case .title: return page.isEmpty ? site : page
    case .siteTitle: return page.isEmpty ? site : "\(site) / \(page)"
    case .address: return site + (parts.path == "/" ? "" : parts.path)
    case .custom: return nil
    }
  }
  /// The readable last part of a path: identifiers and index pages give nothing.
  private static func pageName(_ path: String) -> String {
    guard var last = path.split(separator: "/").last.map(String.init) else { return "" }
    last = last.replacing(/\.(html?|php|aspx?|jsp)$/.ignoresCase(), with: "")
    let letters = last.contains(where: \.isLetter), digits = last.contains(where: \.isNumber)
    let identifier = !letters || last.wholeMatch(of: /[0-9a-fA-F\-]{8,}/) != nil || (digits && last.wholeMatch(of: /[A-Za-z0-9]{10,}/) != nil)
    guard !identifier, !["index", "home", "default"].contains(last.lowercased()) else { return "" }
    let words = last.replacing(/[-_+]+/, with: " ").trimmingCharacters(in: .whitespaces)
    return words.prefix(1).uppercased() + words.dropFirst()
  }
  /// Which choice the form starts on: existing words are kept as Custom unless they are one of these.
  static func starting(text: String, address: String) -> LinkText {
    text.isEmpty ? .title : allCases.first { $0.words(for: address) == text } ?? .custom
  }
}
