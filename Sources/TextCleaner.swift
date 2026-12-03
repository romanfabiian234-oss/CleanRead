import Foundation

/// Deterministic, offline cleanup. Ordinary prose, numbers and model names stay intact.
enum TextCleaner {
    static let maximumUTF16Length = 1_000_000

    static func clean(_ input: String) -> String {
        var text = input.replacingOccurrences(of: "\r\n", with: "\n")
        text = text.replacingOccurrences(of: "\r", with: "\n")
        func replace(_ pattern: String, _ replacement: String = "") {
            text = text.replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
        }
        // Fenced code is unsuitable for prose reading, including an unfinished fence.
        replace("(?ms)^[ \\t]*(`{3,}|~{3,})[^\\n]*\\n.*?(?:^[ \\t]*\\1[ \\t]*(?:\\n|$)|\\z)", "\n")
        replace("(?m)^[ \\t]*\\[[^]\\n]+\\]:[ \\t]*\\S+[^\\n]*$", "")
        replace("!\\[([^]\\n]*)\\]\\([^\\n]*?\\)", "$1")
        // Keep labels, discard destinations (balanced parentheses are handled below too).
        replace("\\[([^]\\n]+)\\]\\((?:[^()\\n]|\\([^()\\n]*\\))*\\)", "$1")
        replace("\\[([^]\\n]+)\\]\\[[^]\\n]*\\]", "$1")
        // Apple's expanded links usually appear as label (https://...).
        replace("(?i)\\([ \\t]*(?:https?://|www\\.|mailto:|file://|plugin://|codex://)(?:[^()\\s]|\\([^()\\s]*\\))*[ \\t]*\\)")
        replace("(?i)<(?:https?://|www\\.|mailto:|file://|plugin://|codex://)[^>\\n]+>")
        // NSDataDetector recognizes plain domains and email as well as scheme URLs.
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                if let range = Range(match.range, in: text) { text.removeSubrange(range) }
            }
        }
        replace("(?i)\\b(?:https?://|www\\.|mailto:|file://|plugin://|codex://)[^\\s<>]+")
        // Remove identifiers/paths only when unmistakably machine-oriented.
        replace("(?i)\\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\\b")
        replace("(?i)\\b[0-9a-f]{32,64}\\b")
        replace("(?<!\\S)(?:/Users/|/private/|/var/|/tmp/|~/)[^\\s]+")
        replace("[\\u{200B}-\\u{200D}\\u{2060}\\u{FEFF}]")
        replace("[\\u{E000}-\\u{F8FF}]") // renderer citation/control glyphs
        replace("(?m)^[ \\t]*(?:#{1,6}[ \\t]+|>[ \\t]?|[-*+][ \\t]+)")
        replace("(?m)^[ \\t]*(?:[-*_][ \\t]*){3,}$")
        replace("(?m)^[ \\t]*\\|?[ \\t]*:?-{3,}:?[ \\t]*(?:\\|[ \\t]*:?-{3,}:?[ \\t]*)+\\|?[ \\t]*$")
        replace("`([^`\\n]+)`", "$1")
        replace("\\*\\*([^*\\n]+)\\*\\*", "$1")
        replace("__([^_\\n]+)__", "$1")
        replace("~~([^~\\n]+)~~", "$1")
        replace("\\[\\s*\\]|\\(\\s*\\)|<\\s*>")
        // Tables become short spoken phrases; preserve their actual contents.
        replace("(?m)^[ \\t]*\\||\\|[ \\t]*$", "")
        replace("[ \\t]*\\|[ \\t]*", "; ")
        replace("[ \\t]+", " ")
        replace(" +([,.;:!?])", "$1")
        replace("(?m)^ +| +$", "")
        replace("(?m)^[ \\t]*[·•;,.:—–-]+[ \\t]*$", "")
        replace("\\n{3,}", "\n\n")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
