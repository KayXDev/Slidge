import Foundation

private let isSpanish = Locale.preferredLanguages.first?.hasPrefix("es") ?? false

/// The interface has two languages; everything that is not Spanish gets English.
func L(_ en: String, _ es: String) -> String { isSpanish ? es : en }
