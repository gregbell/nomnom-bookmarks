import CoreText
import SwiftUI

/// The same sheet as `save_sheet.dart`, for docs/DESIGN.md's fifth screen.
struct SaveSheet: View {
  @ObservedObject var draft: Draft
  let done: () -> Void
  let close: () -> Void

  @State private var typed = ""
  @State private var known = SharedFolder.tags()
  @State private var state = Progress.editing
  @FocusState private var typingTag: Bool

  private enum Progress { case editing, saved, failed }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        header
        if draft.url != nil {
          page
          description
          tags
        } else if !draft.reading {
          Text("There is no web address in that").font(Look.body(17)).foregroundColor(Look.quiet)
        }
      }
      .padding(20)
    }
    .safeAreaInset(edge: .bottom) { footer }
    .foregroundColor(Look.text)
    .tint(Look.link)
  }

  private var header: some View {
    HStack {
      Text("New link").font(Look.heading(26)).accessibilityAddTraits(.isHeader)
      Spacer()
      Button(action: close) {
        Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
          .frame(width: 44, height: 44)
          .background(Look.well, in: Circle())
      }
      .accessibilityLabel("Close")
    }
  }

  private var page: some View {
    HStack(spacing: 14) {
      Text(tileLetter)
        .font(Look.tile(31))
        .foregroundColor(draft.tags.isEmpty ? Look.text : Look.ink)
        .frame(width: 64, height: 64)
        .background(
          draft.tags.first.map(Look.color(of:)) ?? Look.well,
          in: RoundedRectangle(cornerRadius: 21, style: .continuous)
        )
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        TextField(draft.host, text: $draft.title, axis: .vertical)
          .font(Look.body(20, "SemiBold"))
          .lineLimit(1...3)
          .accessibilityLabel("Title")
        Text(draft.host).font(Look.body(15)).foregroundColor(Look.quiet).lineLimit(1)
      }
    }
  }

  private var description: some View {
    VStack(alignment: .leading, spacing: 10) {
      TextField("Description", text: $draft.description, axis: .vertical)
        .font(Look.body(16))
        .lineLimit(2...8)
      if draft.descriptionIsFromPage {
        Text("From the page").font(Look.body(14)).foregroundColor(Look.quiet)
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
    .background(Look.well, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
  }

  private var tags: some View {
    VStack(alignment: .leading, spacing: 12) {
      Flow(spacing: 8) {
        ForEach(draft.tags, id: \.self) { tag in
          Button {
            draft.tags.removeAll { $0 == tag }
          } label: {
            HStack(spacing: 8) {
              Text(tag).font(Look.body(16, "Medium"))
              Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .foregroundColor(Look.ink)
            .background(Look.color(of: tag), in: Capsule())
          }
          .accessibilityLabel("Remove tag \(tag)")
        }
        TextField("Add a tag", text: $typed)
          .font(Look.body(16))
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .focused($typingTag)
          .submitLabel(.done)
          .onSubmit(addTyped)
          .onChange(of: typed) { text in
            // Tags have no spaces, so a space ends one.
            if text.contains(where: { $0 == " " || $0 == "," }) { addTyped() }
          }
          .padding(.horizontal, 18)
          .frame(width: 190)
          .frame(minHeight: 44)
          .background(Look.well, in: Capsule())
      }
      Flow(spacing: 8) {
        ForEach(suggestions, id: \.self) { tag in
          Button {
            draft.add(tag: tag)
            typed = ""
          } label: {
            HStack(spacing: 8) {
              Circle().fill(Look.color(of: tag)).frame(width: 10, height: 10)
              Text(tag).font(Look.body(16, "Medium"))
            }
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .overlay(Capsule().strokeBorder(Look.line, lineWidth: 1.5))
          }
          .accessibilityLabel("Add tag \(tag)")
        }
      }
    }
  }

  private var footer: some View {
    VStack(spacing: 10) {
      if state == .failed {
        Text("The link could not be saved on this phone. Try again.")
          .font(Look.body(15))
          .foregroundColor(Look.quiet)
      }
      Button(action: save) {
        Text(state == .saved ? "Nom nom. Link saved" : "Save link")
          .font(Look.body(18, "SemiBold"))
          .frame(maxWidth: .infinity, minHeight: 60)
          .foregroundColor(Look.onButton)
          .background(Look.button, in: Capsule())
      }
      .disabled(draft.url == nil || state == .saved)
      .opacity(draft.url == nil ? 0.4 : 1)
    }
    .padding(.horizontal, 20)
    .padding(.vertical, 12)
    .background(Look.sheet)
  }

  private var suggestions: [String] {
    let rest = known.filter { !draft.tags.contains($0) }
    let start = typed.lowercased()
    guard !start.isEmpty else { return Array(rest.prefix(4)) }
    let close = rest.filter { $0.hasPrefix(start) }
    return Array((close + rest.filter { $0.contains(start) && !close.contains($0) }).prefix(4))
  }

  /// "The Zen of Erlang" gets a Z, as in the app.
  private var tileLetter: String {
    var title = draft.title.isEmpty ? draft.host : draft.title
    if title.lowercased().hasPrefix("the ") { title.removeFirst(4) }
    return title.first { $0.isLetter || $0.isNumber }.map { String($0).uppercased() } ?? "?"
  }

  private func addTyped() {
    let words = typed.split { $0 == " " || $0 == "," }
    typed = ""
    words.forEach { draft.add(tag: String($0)) }
  }

  private func save() {
    addTyped()
    do {
      try draft.save()
      state = .saved
      UIAccessibility.post(notification: .announcement, argument: "Link saved")
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: done)
    } catch {
      state = .failed
    }
  }
}

/// Colors and type from docs/DESIGN.md. Keep in step with `colors.dart`.
enum Look {
  static let ink = Color(UIColor(rgb: 0x24122E))
  static let text = pair(0x24122E, 0xF8F3FB)
  static let quiet = pair(0x6A5D75, 0xB9ADC3)
  static let well = pair(0xF4F2F8, 0x2A2032)
  static let line = pair(0xE9E5EF, 0x35293D)
  static let sheet = pair(0xFFFFFF, 0x211827)
  static let link = pair(0x3D3BDB, 0xA9B4FF)
  static let button = pair(0x24122E, 0xFFB627)
  static let onButton = pair(0xFFFFFF, 0x24122E)

  private static let palette = [
    0xFFBE3D, 0x8FCBFF, 0xB9A5FF, 0xFF9088, 0x7EDDB8, 0xFFB3DC, 0xC3E261,
  ]

  /// The same sum as `tagColor` in `colors.dart`.
  static func color(of tag: String) -> Color {
    Color(UIColor(rgb: palette[tag.utf16.reduce(0) { $0 + Int($1) } % palette.count]))
  }

  static func heading(_ size: CGFloat) -> Font {
    Font(UIFontMetrics(forTextStyle: .title1).scaledFont(for: bold(size)))
  }

  static func tile(_ size: CGFloat) -> Font { Font(bold(size)) }

  /// iOS cannot find "Gabarito-Bold": the weights in that file have no names of
  /// their own. So ask for the weight.
  private static func bold(_ size: CGFloat) -> UIFont {
    let wght = 0x7767_6874
    let weight = UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String)
    return UIFont(
      descriptor: UIFontDescriptor(fontAttributes: [.name: "Gabarito-Regular", weight: [wght: 700]]),
      size: size)
  }

  static func body(_ size: CGFloat, _ weight: String = "Regular") -> Font {
    .custom("Onest-\(weight)", size: size, relativeTo: .body)
  }

  private static func pair(_ light: Int, _ dark: Int) -> Color {
    Color(UIColor { UIColor(rgb: $0.userInterfaceStyle == .dark ? dark : light) })
  }
}

extension UIColor {
  fileprivate convenience init(rgb: Int) {
    self.init(
      red: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255,
      blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
  }
}

/// Puts things next to each other and starts a new line when they do not fit.
struct Flow: Layout {
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let (points, height) = place(subviews, width: proposal.width ?? .infinity)
    return CGSize(width: proposal.width ?? 0, height: points.isEmpty ? 0 : height)
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    for (view, point) in zip(subviews, place(subviews, width: bounds.width).points) {
      view.place(
        at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
    }
  }

  private func place(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], height: CGFloat) {
    var points: [CGPoint] = []
    var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x > 0, x + size.width > width {
        x = 0
        y += row + spacing
        row = 0
      }
      points.append(CGPoint(x: x, y: y))
      x += size.width + spacing
      row = max(row, size.height)
    }
    return (points, y + row)
  }
}
