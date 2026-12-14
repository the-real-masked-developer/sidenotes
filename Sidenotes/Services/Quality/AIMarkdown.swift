import Foundation

/// Réponses de l'IA : la syntaxe markdown (titres, listes, gras, italique, code,
/// tableaux, citations, liens, formules LaTeX simples) devient une mise en forme
/// lisible au lieu de symboles bruts. Aucun mot n'est retiré : seuls les
/// marqueurs de mise en forme disparaissent ; le texte enregistré reste intact.
enum AIMarkdown {
    enum Block: Equatable {
        case heading(level: Int, text: String)
        case paragraph(String)
        case bullet(depth: Int, text: String)
        case numbered(depth: Int, marker: String, text: String)
        case quote(String)
        case code([String])
        case rule
        case table([[String]])
        case blank
    }

    // MARK: Blocs

    static func blocks(_ source: String) -> [Block] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var result: [Block] = []
        var fence: Character?
        var code: [String] = []
        var table: [[String]] = []
        func flushTable() {
            if !table.isEmpty { result.append(.table(table)); table = [] }
        }
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let open = fence {
                if trimmed.count >= 3, trimmed.allSatisfy({ $0 == open }) {
                    result.append(.code(code)); code = []; fence = nil
                } else { code.append(line) }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flushTable()
                fence = trimmed.first; code = []
                continue
            }
            if isTableRow(trimmed) {
                if !isTableSeparator(trimmed) { table.append(cells(trimmed)) }
                continue
            }
            flushTable()
            if trimmed.isEmpty {
                if result.last != .blank { result.append(.blank) }
            } else if isRule(trimmed) {
                result.append(.rule)
            } else if let m = match(headingPattern, line) {
                result.append(.heading(level: m[1].count, text: m[2]))
            } else if let m = match(quotePattern, line) {
                var text = m[1]
                while let nested = match(quotePattern, text) { text = nested[1] }
                result.append(.quote(text))
            } else if let m = match(bulletPattern, line) {
                result.append(.bullet(depth: depth(m[1]), text: m[3]))
            } else if let m = match(numberedPattern, line) {
                result.append(.numbered(depth: depth(m[1]), marker: m[2] + m[3], text: m[4]))
            } else {
                result.append(.paragraph(line))
            }
        }
        if fence != nil { result.append(.code(code)) } // bloc non refermé : gardé tel quel
        flushTable()
        return result
    }

    // MARK: Rendus

    /// Résultats mémorisés : la mise en page des zones IA redemande le même texte
    /// à chaque passage (défilement) ; NSCache est sûr entre fils d'exécution.
    nonisolated(unsafe) private static let inlineCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>(); cache.countLimit = 512; return cache
    }()
    nonisolated(unsafe) private static let plainCache: NSCache<NSString, NSString> = {
        let cache = NSCache<NSString, NSString>(); cache.countLimit = 512; return cache
    }()
    private static func memo(_ cache: NSCache<NSString, NSString>, _ source: String, _ make: (String) -> String) -> String {
        guard source.utf16.count <= 50_000 else { return make(source) }
        let key = source as NSString
        if let hit = cache.object(forKey: key) { return hit as String }
        let value = make(source)
        cache.setObject(value as NSString, forKey: key)
        return value
    }

    /// Texte pour l'affichage : seul le markdown « en ligne » subsiste (gras,
    /// italique, code), les blocs étant déjà convertis (• puces, titres en gras…).
    static func inlineMarkdown(_ source: String) -> String { memo(inlineCache, source, renderInline) }

    private static func renderInline(_ source: String) -> String {
        blocks(source).map { block -> String in
            switch block {
            case .heading(_, let text):
                let inner = normalizeInline(text).replacingOccurrences(of: "**", with: "")
                return inner.isEmpty ? "" : "**" + inner + "**"
            case .paragraph(let text): return normalizeInline(text)
            case .bullet(let depth, let text): return indent(depth) + "• " + normalizeInline(text)
            case .numbered(let depth, let marker, let text): return indent(depth) + marker + " " + normalizeInline(text)
            case .quote(let text): return "│ " + normalizeInline(text)
            case .code(let lines): return lines.map(codeSpan).joined(separator: "\n")
            case .rule: return "―――――"
            case .table(let rows):
                return rows.enumerated().map { i, row in
                    let line = row.map(normalizeInline).joined(separator: "  │  ")
                    return i == 0 && rows.count > 1 && !line.contains("**") && !line.isEmpty ? "**" + line + "**" : line
                }.joined(separator: "\n")
            case .blank: return ""
            }
        }.joined(separator: "\n")
    }

    /// Texte brut sans aucun marqueur (copie, export, pages compilées).
    static func plain(_ source: String) -> String { memo(plainCache, source, renderPlain) }

    private static func renderPlain(_ source: String) -> String {
        blocks(source).map { block -> String in
            switch block {
            case .heading(_, let text): return stripInline(text)
            case .paragraph(let text): return stripInline(text)
            case .bullet(let depth, let text): return indent(depth) + "• " + stripInline(text)
            case .numbered(let depth, let marker, let text): return indent(depth) + marker + " " + stripInline(text)
            case .quote(let text): return "│ " + stripInline(text)
            case .code(let lines): return lines.joined(separator: "\n")
            case .rule: return "―――――"
            case .table(let rows): return rows.map { $0.map(stripInline).joined(separator: " │ ") }.joined(separator: "\n")
            case .blank: return ""
            }
        }.joined(separator: "\n")
    }

    /// Marqueurs en ligne retirés : gras, italique, code, liens, échappements, formules.
    static func stripInline(_ text: String) -> String {
        var s = normalizeInline(text)
        s = replace(codePattern, in: s, with: "$2")
        s = replace(boldPattern, in: s, with: "$1")
        s = replace(italicStarPattern, in: s, with: "$1")
        s = replace(escapePattern, in: s, with: "$1")
        return s
    }

    /// Inline normalisé pour l'analyseur markdown du système : __gras__ → **gras**,
    /// _italique_ → *italique*, liens et images → texte (URL gardée), formules LaTeX → Unicode.
    static func normalizeInline(_ text: String) -> String {
        var s = replace(lineBreakTagPattern, in: text, with: " ")
        s = replace(displayMathPattern, in: s) { latex($0) }
        s = replace(parenMathPattern, in: s) { latex($0) }
        s = replace(inlineMathPattern, in: s) { latex($0) }
        s = replace(imagePattern, in: s, with: "$1")
        s = replace(linkPattern, in: s, with: "$1 ($2)")
        s = replace(underscoreBoldPattern, in: s, with: "**$1**")
        s = replace(underscoreItalicPattern, in: s, with: "*$1*")
        return s
    }

    // MARK: Formules (sous-ensemble courant, lisible sans moteur LaTeX)

    static func latex(_ source: String) -> String {
        var s = source
        // \frac{a}{b} → (a)/(b), parenthèses omises pour un seul symbole.
        while let m = match(fracPattern, s), let range = s.range(of: m[0]) {
            s.replaceSubrange(range, with: group(m[1]) + "/" + group(m[2]))
        }
        while let m = match(sqrtPattern, s), let range = s.range(of: m[0]) {
            s.replaceSubrange(range, with: "√" + group(m[1]))
        }
        s = replace(textCommandPattern, in: s, with: "$1")
        for (command, symbol) in symbols { s = s.replacingOccurrences(of: command, with: symbol) }
        s = replace(superscriptPattern, in: s) { scripted($0, map: superscripts, marker: "^") }
        s = replace(subscriptPattern, in: s) { scripted($0, map: subscripts, marker: "_") }
        s = s.replacingOccurrences(of: "\\,", with: " ").replacingOccurrences(of: "\\;", with: " ")
            .replacingOccurrences(of: "\\ ", with: " ").replacingOccurrences(of: "\\left", with: "")
            .replacingOccurrences(of: "\\right", with: "")
        s = s.replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func group(_ s: String) -> String {
        let inner = latex(s)
        return inner.count <= 1 || inner.allSatisfy({ $0.isLetter || $0.isNumber }) ? inner : "(" + inner + ")"
    }

    private static func scripted(_ raw: String, map: [Character: Character], marker: String) -> String {
        let text = raw.hasPrefix("{") && raw.hasSuffix("}") ? String(raw.dropFirst().dropLast()) : raw
        let converted = text.compactMap { map[$0] }
        return converted.count == text.count && !text.isEmpty ? String(converted) : marker + "(" + text + ")"
    }

    private static let symbols: [(String, String)] = [
        ("\\rightarrow", "→"), ("\\leftarrow", "←"), ("\\Rightarrow", "⇒"), ("\\Leftrightarrow", "⇔"),
        ("\\leftrightarrow", "↔"), ("\\rightleftharpoons", "⇌"), ("\\to", "→"), ("\\times", "×"), ("\\cdot", "·"),
        ("\\div", "÷"), ("\\pm", "±"), ("\\leq", "≤"), ("\\geq", "≥"), ("\\le", "≤"), ("\\ge", "≥"),
        ("\\neq", "≠"), ("\\approx", "≈"), ("\\equiv", "≡"), ("\\propto", "∝"), ("\\infty", "∞"),
        ("\\partial", "∂"), ("\\nabla", "∇"), ("\\sum", "∑"), ("\\prod", "∏"), ("\\int", "∫"),
        ("\\Delta", "Δ"), ("\\Omega", "Ω"), ("\\Sigma", "Σ"), ("\\Phi", "Φ"), ("\\Pi", "Π"), ("\\Gamma", "Γ"),
        ("\\alpha", "α"), ("\\beta", "β"), ("\\gamma", "γ"), ("\\delta", "δ"), ("\\epsilon", "ε"),
        ("\\varepsilon", "ε"), ("\\theta", "θ"), ("\\lambda", "λ"), ("\\mu", "µ"), ("\\pi", "π"),
        ("\\rho", "ρ"), ("\\sigma", "σ"), ("\\tau", "τ"), ("\\phi", "φ"), ("\\varphi", "φ"), ("\\omega", "ω"),
        ("\\eta", "η"), ("\\kappa", "κ"), ("\\nu", "ν"), ("\\chi", "χ"), ("\\psi", "ψ"), ("\\zeta", "ζ"),
        ("\\xi", "ξ"), ("\\degree", "°"), ("\\circ", "°"), ("\\%", "%"), ("\\ldots", "…"), ("\\dots", "…"),
    ].sorted { $0.0.count > $1.0.count }

    private static let superscripts: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻", "=": "⁼", "(": "⁽", ")": "⁾", "n": "ⁿ", "i": "ⁱ",
    ]
    private static let subscripts: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
        "+": "₊", "-": "₋", "−": "₋", "=": "₌", "(": "₍", ")": "₎", "a": "ₐ", "e": "ₑ", "o": "ₒ", "x": "ₓ",
        "i": "ᵢ", "j": "ⱼ", "n": "ₙ", "m": "ₘ", "k": "ₖ", "p": "ₚ", "t": "ₜ",
    ]

    // MARK: Outils

    private static func indent(_ depth: Int) -> String { String(repeating: "    ", count: max(0, min(depth, 6))) }
    private static func depth(_ leading: String) -> Int {
        leading.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } / 2
    }
    private static func codeSpan(_ line: String) -> String {
        guard !line.isEmpty else { return "" }
        var longest = 0, run = 0
        for c in line { if c == "`" { run += 1; longest = max(longest, run) } else { run = 0 } }
        let fence = String(repeating: "`", count: longest + 1)
        let pad = line.hasPrefix("`") || line.hasSuffix("`") || line.hasPrefix(" ") ? " " : ""
        return fence + pad + line + pad + fence
    }

    private static func isRule(_ trimmed: String) -> Bool {
        let compact = trimmed.filter { $0 != " " }
        guard compact.count >= 3, let first = compact.first, "-*_".contains(first) else { return false }
        return compact.allSatisfy { $0 == first }
    }
    private static func isTableRow(_ trimmed: String) -> Bool {
        trimmed.hasPrefix("|") && trimmed.dropFirst().contains("|")
    }
    private static func isTableSeparator(_ trimmed: String) -> Bool {
        let body = trimmed.filter { $0 != " " }
        return body.contains("-") && body.allSatisfy { "|-:".contains($0) }
    }
    private static func cells(_ trimmed: String) -> [String] {
        var body = Substring(trimmed)
        if body.hasPrefix("|") { body = body.dropFirst() }
        if body.hasSuffix("|") { body = body.dropLast() }
        return body.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// Motifs constants vérifiés par les tests ; un motif refusé désactive seulement sa règle.
    private static func regex(_ pattern: String) -> NSRegularExpression? { try? NSRegularExpression(pattern: pattern) }
    nonisolated(unsafe) private static let headingPattern = regex(#"^ {0,3}(#{1,6})[ \t]+(.*?)(?:[ \t]+#+)?[ \t]*$"#)
    nonisolated(unsafe) private static let quotePattern = regex(#"^ {0,3}>[ \t]?(.*)$"#)
    nonisolated(unsafe) private static let bulletPattern = regex(#"^([ \t]*)([-*+•])[ \t]+(.*)$"#)
    nonisolated(unsafe) private static let numberedPattern = regex(#"^([ \t]*)(\d{1,3})([.)])[ \t]+(.*)$"#)
    nonisolated(unsafe) private static let boldPattern = regex(#"(?<!\\)\*\*(?=\S)(.+?)(?<=[^\s\\])\*\*"#)
    nonisolated(unsafe) private static let italicStarPattern = regex(#"(?<![\*\w\\])\*(?=[^\s*])([^*\n]+?)(?<=[^\s*\\])\*(?![\*\w])"#)
    nonisolated(unsafe) private static let underscoreBoldPattern = regex(#"(?<![\w_])__(?=\S)(.+?)(?<=\S)__(?![\w_])"#)
    nonisolated(unsafe) private static let underscoreItalicPattern = regex(#"(?<![\w_])_(?=[^\s_])([^_\n]+?)(?<=[^\s_])_(?![\w_])"#)
    nonisolated(unsafe) private static let codePattern = regex(#"(`+)(.+?)\1"#)
    nonisolated(unsafe) private static let escapePattern = regex(#"\\([\\`*_{}\[\]()#+\-.!|$>~])"#)
    nonisolated(unsafe) private static let imagePattern = regex(#"!\[([^\]\n]*)\]\([^)\s]+\)"#)
    nonisolated(unsafe) private static let linkPattern = regex(#"\[([^\]\n]+)\]\(([^)\s]+)\)"#)
    nonisolated(unsafe) private static let lineBreakTagPattern = regex(#"(?i)<br\s*/?>"#)
    nonisolated(unsafe) private static let displayMathPattern = regex(#"\$\$(.+?)\$\$"#)
    nonisolated(unsafe) private static let parenMathPattern = regex(#"\\\((.+?)\\\)"#)
    nonisolated(unsafe) private static let inlineMathPattern = regex(#"(?<![\$\\\w])\$(?=[^\s$])([^$\n]+?)(?<=[^\s$\\])\$(?![\$\w])"#)
    nonisolated(unsafe) private static let fracPattern = regex(#"\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}"#)
    nonisolated(unsafe) private static let sqrtPattern = regex(#"\\sqrt\{([^{}]*)\}"#)
    nonisolated(unsafe) private static let textCommandPattern = regex(#"\\(?:text|mathrm|mathbf|mathit|operatorname|textbf|textit)\{([^{}]*)\}"#)
    nonisolated(unsafe) private static let superscriptPattern = regex(#"\^(\{[^{}]*\}|[^\s{}\\])"#)
    nonisolated(unsafe) private static let subscriptPattern = regex(#"_(\{[^{}]*\}|[^\s{}\\])"#)

    /// Tous les motifs se compilent (vérifié par les tests automatiques).
    static var patternsCompile: Bool {
        [headingPattern, quotePattern, bulletPattern, numberedPattern, boldPattern, italicStarPattern,
         underscoreBoldPattern, underscoreItalicPattern, codePattern, escapePattern, imagePattern, linkPattern,
         displayMathPattern, parenMathPattern, inlineMathPattern, fracPattern, sqrtPattern, textCommandPattern,
         superscriptPattern, subscriptPattern, lineBreakTagPattern].allSatisfy { $0 != nil }
    }

    /// Groupes du premier appariement sur toute la ligne (`[0]` = texte apparié).
    private static func match(_ regex: NSRegularExpression?, _ text: String) -> [String]? {
        let ns = text as NSString
        guard let regex, let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { i in
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }
    private static func replace(_ regex: NSRegularExpression?, in text: String, with template: String) -> String {
        guard let regex else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: template)
    }
    /// Remplacement calculé : le groupe 1 de chaque appariement passe par `transform`.
    private static func replace(_ regex: NSRegularExpression?, in text: String, transform: (String) -> String) -> String {
        guard let regex else { return text }
        let ns = text as NSString
        var out = "", last = 0
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
            out += transform(ns.substring(with: m.range(at: 1)))
            last = m.range.location + m.range.length
        }
        return out + ns.substring(from: last)
    }
}
