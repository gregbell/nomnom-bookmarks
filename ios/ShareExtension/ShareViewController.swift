import SwiftUI
import UIKit

/// The save sheet, over the app that shares a page.
///
/// It uses no network and has no access to the GitHub sign-in. After a tap on
/// Save it leaves the link in a folder that the app picks up. See `inbox.dart`.
final class ShareViewController: UIViewController {
  private let draft = Draft()

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = UIColor(Look.sheet)

    let sheet = UIHostingController(
      rootView: SaveSheet(
        draft: draft,
        done: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) },
        close: { [weak self] in
          self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
        }
      )
    )
    sheet.view.backgroundColor = .clear
    addChild(sheet)
    sheet.view.frame = view.bounds
    sheet.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(sheet.view)
    sheet.didMove(toParent: self)

    let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
    Task { await draft.read(items) }
  }
}
