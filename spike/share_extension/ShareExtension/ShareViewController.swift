import UIKit
import UniformTypeIdentifiers

/// Throwaway. Takes a shared web address and, after a tap, leaves it in the
/// folder the app can also read. No network, no tokens.
final class ShareViewController: UIViewController {
  private static let appGroup = "group.io.github.gregbell.nomnom"
  private var url: URL?

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .systemBackground
    let save = UIButton(
      configuration: .filled(),
      primaryAction: UIAction(title: "Save link") { [weak self] _ in self?.save() }
    )
    save.isEnabled = false
    save.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(save)
    NSLayoutConstraint.activate([
      save.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      save.centerYAnchor.constraint(equalTo: view.centerYAnchor),
    ])

    let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
    let provider = items.flatMap { $0.attachments ?? [] }
      .first { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }
    _ = provider?.loadObject(ofClass: URL.self) { url, _ in
      DispatchQueue.main.async {
        self.url = url
        save.isEnabled = url != nil
      }
    }
  }

  private func save() {
    guard let url,
      let folder = FileManager.default
        .containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup)?
        .appendingPathComponent("inbox", isDirectory: true)
    else { return }
    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let body = try JSONEncoder().encode(["url": url.absoluteString])
      try body.write(to: folder.appendingPathComponent("\(UUID().uuidString).json"), options: .atomic)
      extensionContext?.completeRequest(returningItems: nil)
    } catch {
      extensionContext?.cancelRequest(withError: error)
    }
  }
}
