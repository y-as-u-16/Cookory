import Foundation
import Testing
@testable import Cookory

/// 設定画面のリンクが、表示中の言語と同じ言語のページを開くこと。
@MainActor
struct PrivacyPolicyTests {
    private static let japanesePage = "https://y-as-u-16.github.io/privacy/cookory/"
    private static let englishPage = "https://y-as-u-16.github.io/privacy/cookory/en/"

    private func localized(_ resource: LocalizedStringResource, in identifier: String) -> LocalizedStringResource {
        var resource = resource
        resource.locale = Locale(identifier: identifier)
        return resource
    }

    @Test(arguments: [
        ("ja_JP", japanesePage),
        ("en_US", englishPage),
    ])
    func 言語に合ったページになる(identifier: String, expected: String) {
        let url = PrivacyPolicy.url(from: localized(L10n.settingsPrivacyURL, in: identifier))

        #expect(url.absoluteString == expected)
    }

    /// 日英以外の端末では、文言がどちらの言語になるかを OS が決める。
    @Test(arguments: ["ja_JP", "en_US", "en_JP", "fr_FR", "zh_Hans_CN"])
    func リンクの文言とページの言語が食い違わない(identifier: String) {
        let label = String(localized: localized(L10n.settingsPrivacy, in: identifier))
        let url = PrivacyPolicy.url(from: localized(L10n.settingsPrivacyURL, in: identifier))

        #expect(url.absoluteString == (label == "Privacy Policy" ? Self.englishPage : Self.japanesePage))
    }
}
