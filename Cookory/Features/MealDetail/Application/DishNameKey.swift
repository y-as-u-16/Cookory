import Foundation

/// 料理名を、書き方の違いを無視して比べるための形に直す。
nonisolated enum DishNameKey {
    /// ひらがな・カタカナ、全角・半角、大文字・小文字、空白の違いを無くす。
    static func key(for text: String) -> String {
        let compatible = text.precomposedStringWithCompatibilityMapping
        let katakana = compatible.applyingTransform(.hiraganaToKatakana, reverse: false) ?? compatible
        let plain = katakana.applyingTransform(StringTransform("Latin-ASCII"), reverse: false) ?? katakana
        return plain.lowercased().filter { !$0.isWhitespace }
    }

    /// 打ったかなを、読みと比べられる形にする。かな以外が混じれば nil。
    ///
    /// ローマ字入力の途中は「ちゃーh」のように英字が付くので落とす。
    static func typedReading(_ text: String) -> String? {
        var typed = key(for: text)
        while let last = typed.last, last.isASCII, last.isLetter { typed.removeLast() }
        guard !typed.isEmpty, typed.unicodeScalars.allSatisfy(isKatakana) else { return nil }
        return foldingLongVowels(typed)
    }

    /// 語の先頭ごとの読み。「鶏の唐揚げ」なら 3 つ返し、どの語からでも探せる。
    static func readings(of name: String) -> [String] {
        let words = readingWords(in: name.precomposedStringWithCompatibilityMapping)
        return words.indices.map { foldingLongVowels(words[$0...].joined()) }
    }

    private static func readingWords(in name: String) -> [String] {
        let text = name as CFString
        guard let tokenizer = CFStringTokenizerCreate(
            nil, text, CFRange(location: 0, length: CFStringGetLength(text)),
            kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale
        ) else { return [] }

        var words: [String] = []
        while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
            let latin = CFStringTokenizerCopyCurrentTokenAttribute(
                tokenizer, kCFStringTokenizerAttributeLatinTranscription
            ) as? String
            if let kana = latin?.applyingTransform(.latinToHiragana, reverse: false) {
                words.append(key(for: kana))
            }
        }
        return words
    }

    private static func isKatakana(_ scalar: Unicode.Scalar) -> Bool {
        (0x30A1...0x30FC).contains(scalar.value)
    }

    /// 「ぎょうざ」と「ぎょおざ」のような、伸ばす音の書き方の違いを無くす。
    private static func foldingLongVowels(_ kana: String) -> String {
        var folded = ""
        var previousVowel: Character?
        for character in kana {
            if let previousVowel, isExtension(character, of: previousVowel) {
                folded.append("ー")
                continue
            }
            folded.append(character)
            previousVowel = vowel(of: character)
        }
        return folded
    }

    private static func isExtension(_ character: Character, of vowel: Character) -> Bool {
        switch character {
        case "ー": true
        case "ウ": vowel == "u" || vowel == "o"
        case "イ": vowel == "i" || vowel == "e"
        case "ア": vowel == "a"
        case "エ": vowel == "e"
        case "オ": vowel == "o"
        default: false
        }
    }

    private static func vowel(of kana: Character) -> Character? {
        let latin = String(kana).applyingTransform(.latinToKatakana, reverse: true)
        return latin?.last.flatMap { "aiueo".contains($0) ? $0 : nil }
    }
}
