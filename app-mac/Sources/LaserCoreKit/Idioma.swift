import Foundation

/// The app speaks Spanish when the Mac's first language is Spanish, English otherwise.
public let isSpanish: Bool = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("es")

/// Picks the English or Spanish text.
@inline(__always) public func L(_ en: String, _ es: String) -> String { isSpanish ? es : en }
