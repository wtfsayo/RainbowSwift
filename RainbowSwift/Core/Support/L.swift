import Foundation
import Observation

@Observable final class L {
  static let shared = L()

  static let languages: [(code: String, label: String)] = {
    let labels: [(String, String)] = [
      ("en_US", "English"), ("zh_CN", "中文"), ("hi_IN", "हिंदी"),
      ("es_419", "Español"), ("fr_FR", "Français"), ("ar_AR", "العربية"),
      ("pt_BR", "Português brasileiro"), ("ru_RU", "Русский"),
      ("id_ID", "Bahasa Indonesia"), ("ja_JP", "日本語"),
      ("tr_TR", "Türkçe"), ("ko_KR", "한국어"), ("th_TH", "ภาษาไทย")
    ]
    let codes = Set((Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
      .map { $0.deletingPathExtension().lastPathComponent }
      .filter { $0.range(of: #"^[a-z]{2}_(?:[A-Z]{2}|[0-9]{3})$"#, options: .regularExpression) != nil })
    let known = labels.filter { codes.contains($0.0) }.map { (code: $0.0, label: $0.1) }
    let knownCodes = Set(labels.map { $0.0 })
    let additional = codes.subtracting(knownCodes).sorted().map { code in
      (code: code, label: Locale(identifier: code).localizedString(forIdentifier: code) ?? code)
    }
    return known + additional
  }()

  var language: String {
    didSet {
      lookupCache.removeAllObjects()
      Preference<String>.language.set(language)
    }
  }

  private let translations: [String: [String: Any]]
  @ObservationIgnored private let lookupCache: NSCache<NSString, LookupResult> = {
    let cache = NSCache<NSString, LookupResult>()
    cache.countLimit = 4096
    return cache
  }()
  private static let interpolationRegex = try? NSRegularExpression(pattern: #"(?:\{\{|%\{)(.*?)(?:\}\}?)"#)

  private final class LookupResult {
    let value: Any?
    init(_ value: Any?) { self.value = value }
  }

  private init() {
    let saved = Preference<String>.language.value
    language = Self.languages.contains(where: { $0.code == saved }) ? saved : "en_US"
    var loaded: [String: [String: Any]] = [:]
    for locale in Self.languages {
      do {
        guard let url = Bundle.main.url(forResource: locale.code, withExtension: "json") else {
          NSLog("Missing localization resource: %@", locale.code)
          continue
        }
        let data = try Data(contentsOf: url)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let values = root["translation"] as? [String: Any] else {
          NSLog("Invalid localization resource: %@", locale.code)
          continue
        }
        loaded[locale.code] = values
      } catch {
        NSLog("Unable to load localization resource %@: %@", locale.code, String(describing: error))
      }
    }
    translations = loaded
  }

  static func t(_ key: String, _ args: [String: String] = [:]) -> String {
    shared.translate(key, args, numericCount: args["count"].flatMap(Double.init))
  }

  static func t(_ key: String, _ args: [String: Any]) -> String {
    let strings = args.mapValues { String(describing: $0) }
    let count = (args["count"] as? NSNumber)?.doubleValue ?? (args["count"] as? String).flatMap(Double.init)
    return shared.translate(key, strings, numericCount: count)
  }

  private func translate(_ key: String, _ args: [String: String], numericCount: Double?) -> String {
    let locale = language
    func lookup(_ locale: String) -> Any? {
      let cacheKey = "\(locale)\u{0}\(key)" as NSString
      if let cached = lookupCache.object(forKey: cacheKey) { return cached.value }
      let value = key.split(separator: ".").reduce(translations[locale] as Any?) { value, part in
        if let array = value as? [Any] { return Int(part).flatMap { array.indices.contains($0) ? array[$0] : nil } }
        return (value as? [String: Any])?[String(part)]
      }
      lookupCache.setObject(LookupResult(value), forKey: cacheKey)
      return value
    }
    let value = lookup(locale) ?? lookup("en_US")
    var text = value as? String
    if let forms = value as? [String: Any], args["count"] != nil {
      let candidates = numericCount == 0 ? ["zero", "other"] : numericCount == 1 ? ["one"] : ["other"]
      let fallback = lookup("en_US") as? [String: Any]
      text = candidates.compactMap { forms[$0] as? String }.first
        ?? candidates.compactMap { fallback?[$0] as? String }.first
      if text == nil { return "[missing \"\(locale).\(key).\(candidates[0])\" translation]" }
    }
    guard let text else { return "[missing \"\(locale).\(key)\" translation]" }
    guard text.contains("{"), let regex = Self.interpolationRegex else { return text }
    var result = text
    let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
    for match in matches.reversed() {
      guard let whole = Range(match.range(at: 0), in: result),
            let nameRange = Range(match.range(at: 1), in: text),
            let originalRange = Range(match.range(at: 0), in: text) else { continue }
      let name = String(text[nameRange])
      result.replaceSubrange(whole, with: args[name] ?? "[missing \(text[originalRange]) value]")
    }
    return result
  }
}
