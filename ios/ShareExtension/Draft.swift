import Foundation
import UniformTypeIdentifiers

/// The link that is about to be saved.
@MainActor
final class Draft: ObservableObject {
  @Published var url: URL?
  @Published var title = ""
  @Published var description = ""
  @Published var tags: [String] = []
  /// Until the other app has handed over what it shares.
  @Published var reading = true

  private var pageDescription = ""
  var descriptionIsFromPage: Bool { !description.isEmpty && description == pageDescription }

  var host: String {
    let host = url?.host ?? ""
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }

  func read(_ items: [NSExtensionItem]) async {
    defer { reading = false }
    let providers = items.flatMap { $0.attachments ?? [] }
    func load(_ type: UTType) async -> Any? {
      for provider in providers where provider.hasItemConformingToTypeIdentifier(type.identifier) {
        if let item = try? await provider.loadItem(forTypeIdentifier: type.identifier) {
          return item
        }
      }
      return nil
    }

    // Safari, through Page.js
    if let answer = await load(.propertyList) as? [String: Any],
      let page = answer[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any],
      let url = web(URL(string: page["url"] as? String ?? ""))
    {
      self.url = url
      title = String(oneLine(page["title"] as? String ?? "").prefix(300))
      pageDescription = String(oneLine(page["description"] as? String ?? "").prefix(1000))
      description = pageDescription
      return
    }
    // Other browsers and apps. The app looks up the title later.
    if let url = web(await load(.url) as? URL) {
      self.url = url
    } else if let text = await load(.plainText) as? String {
      url = firstAddress(in: text)
    }
  }

  private func web(_ url: URL?) -> URL? {
    guard let url, ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil else {
      return nil
    }
    return url
  }

  private func firstAddress(in text: String) -> URL? {
    let links = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    let all = links?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
    return all.lazy.compactMap { self.web($0.url) }.first
  }

  private func oneLine(_ text: String) -> String {
    text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }

  func add(tag: String) {
    let tag = tag.trimmingCharacters(in: CharacterSet(charactersIn: "#, ").union(.whitespaces))
      .lowercased()
    if !tag.isEmpty, !tags.contains(tag) { tags.append(tag) }
  }

  func save() throws {
    guard let url else { return }
    try SharedFolder.leave(
      SharedLink(
        url: url.absoluteString,
        title: title,
        description: description,
        descriptionFrom: descriptionIsFromPage ? "page" : "user",
        tags: tags,
        added: Date().ISO8601Format()
      )
    )
  }
}

/// `inbox.dart` in the core library reads this.
struct SharedLink: Encodable {
  let url, title, description, descriptionFrom: String
  let tags: [String]
  let added: String
}

/// The one folder that this and the app can both open.
enum SharedFolder {
  private static var folder: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
  }

  /// Signing with a free Apple account adds the account's own code to the name, so
  /// look it up in Apple's profile. `sharedGroup` in `store.dart` does the same.
  private static let group: String = {
    let ours = "group.io.github.gregbell.nomnom"
    guard let file = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let data = try? Data(contentsOf: file),
      let profile = String(data: data, encoding: .isoLatin1)
    else { return ours }
    let names = profile.components(separatedBy: "<string>").dropFirst()
      .compactMap { $0.components(separatedBy: "</string>").first }
      .filter { $0 == ours || $0.hasPrefix(ours + ".") }
    return names.min { $0.count < $1.count } ?? ours
  }()

  /// The tags in use, most used first.
  static func tags() -> [String] {
    guard let file = folder?.appendingPathComponent("tags.json"),
      let data = try? Data(contentsOf: file)
    else { return [] }
    return (try? JSONDecoder().decode([String].self, from: data)) ?? []
  }

  static func leave(_ link: SharedLink) throws {
    guard let inbox = folder?.appendingPathComponent("inbox", isDirectory: true) else {
      throw CocoaError(.fileNoSuchFile)
    }
    try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
    let encoder = JSONEncoder()
    encoder.keyEncodingStrategy = .convertToSnakeCase
    // Atomic, so the app never sees half a file.
    try encoder.encode(link).write(
      to: inbox.appendingPathComponent("\(UUID().uuidString).json"), options: .atomic)
  }
}
