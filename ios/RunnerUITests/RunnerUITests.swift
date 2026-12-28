import XCTest

/// Taps through the app and Safari in a simulator, with a stand-in GitHub on the
/// same Mac. Start it with `tool/test-iphone.sh`.
final class RunnerUITests: XCTestCase {
  private let app = XCUIApplication()
  private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
  private let sheet = XCUIApplication(
    bundleIdentifier: "io.github.gregbell.nomnom.ShareExtension")

  override func setUp() {
    continueAfterFailure = false
  }

  func testSignInThenShareFromSafari() {
    app.launch()
    tap("Continue with GitHub", in: app)
    // Safari asks before it opens another app.
    tap("Open", in: safari, exactly: true)
    find("JSON Lines", in: app)
    look("1 signed in")

    XCUIDevice.shared.system.open(URL(string: "https://www.rust-lang.org/")!)
    find("A language empowering everyone", in: safari)
    look("2 safari")
    openShareMenu()
    look("3 share menu")
    pickNomNom()
    find("Save link", in: safari, sheet)
    find("Add tag essay", in: safari, sheet)
    look("4 sheet")
    tap("Add tag reference", in: safari, sheet)
    look("5 sheet with a tag")
    tap("Save link", in: safari, sheet)
    look("6 back in safari")

    app.activate()
    find("rust-lang.org", in: app)
    look("7 the link is there")

    tap("Tags", in: app)
    look("8 tags")
  }

  private func openShareMenu() {
    // Where Safari keeps it depends on the version of iOS.
    let share = safari.buttons["ShareButton"]
    if share.waitForExistence(timeout: 5), share.isHittable { return share.tap() }
    tap("MoreMenuButton", in: safari)
    look("2b menu")
    tap("Share", in: safari, exactly: true)
  }

  /// A new app comes last in the row of apps, which may need some scrolling.
  private func pickNomNom() {
    let name = NSPredicate(format: "label == %@", "NomNom")
    let others = NSPredicate(
      format: "label IN %@",
      ["Messages", "Mail", "Reminders", "Notes", "Freeform", "Books", "Journal", "News"])
    for _ in 0..<6 {
      let found = safari.descendants(matching: .any).matching(name).allElementsBoundByIndex
      if found.contains(where: \.isHittable) { break }
      safari.cells.matching(others).allElementsBoundByIndex.last(where: \.isHittable)?.swipeLeft()
    }
    tap("NomNom", in: safari, exactly: true)
  }

  // Finding things

  @discardableResult
  private func find(
    _ text: String, in places: XCUIApplication..., exactly: Bool = false,
    file: StaticString = #filePath, line: UInt = #line
  ) -> XCUIElement? {
    search(text, places, exactly, file, line)
  }

  private func tap(
    _ text: String, in places: XCUIApplication..., exactly: Bool = false,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    search(text, places, exactly, file, line)?.tap()
  }

  private func search(
    _ text: String, _ places: [XCUIApplication], _ exactly: Bool, _ file: StaticString,
    _ line: UInt
  ) -> XCUIElement? {
    let match = exactly ? "==" : "CONTAINS"
    let fits = NSPredicate(format: "label \(match) %@ OR identifier == %@", text, text)
    let end = Date().addingTimeInterval(180)
    repeat {
      // On a new phone Safari explains itself, on top of the page. Never ask while it
      // is in the background: a sleeping app does not answer.
      if places.contains(where: { $0 === safari }), safari.state == .runningForeground {
        let tip = safari.otherElements["TipView"].buttons["xmark.circle.fill"]
        if tip.exists { tip.tap() }
      }
      for place in places where place.exists {
        let all = place.descendants(matching: .any).matching(fits).allElementsBoundByIndex
        if let found = all.first(where: { $0.exists && $0.isHittable }) { return found }
      }
      Thread.sleep(forTimeInterval: 0.5)
    } while Date() < end
    look("not found")
    for place in places where place.exists { print(place.debugDescription) }
    XCTFail("\"\(text)\" is not on the screen", file: file, line: line)
    return nil
  }

  /// Keeps a picture, and gives someone watching the recording time to read.
  private func look(_ name: String) {
    Thread.sleep(forTimeInterval: 2)
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }
}
