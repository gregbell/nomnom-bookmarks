import Flutter
import Foundation

#if canImport(FoundationModels)
  import FoundationModels
#endif

/// Shortens a page's text with Apple's model on this phone. The text does not
/// leave it. `summaries.dart` is the other side.
///
/// The model gets no tools: a page could contain instructions meant for it.
@MainActor
enum Summaries {
  private static var running: Task<Void, Never>?

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "nomnom/summary", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "available":
        result(available)
      case "summarize":
        let words = call.arguments as? [String: String] ?? [:]
        running?.cancel()
        running = Task {
          do {
            result(try await summarize(words["text"] ?? "", as: words["instructions"] ?? ""))
          } catch {
            // Without details, which could repeat the page's text.
            result(FlutterError(code: "failed", message: nil, details: nil))
          }
        }
      case "cancel":
        running?.cancel()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static var available: Bool {
    #if canImport(FoundationModels)
      if #available(iOS 26, *) { return SystemLanguageModel.default.isAvailable }
    #endif
    return false
  }

  private static func summarize(_ text: String, as instructions: String) async throws -> String {
    #if canImport(FoundationModels)
      if #available(iOS 26, *) {
        // Made for changing text that is already there, such as a news article.
        let model = SystemLanguageModel(guardrails: .permissiveContentTransformations)
        let session = LanguageModelSession(model: model, instructions: instructions)
        return try await session.respond(to: text).content
      }
    #endif
    throw CocoaError(.featureUnsupported)
  }
}
