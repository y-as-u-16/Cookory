import AppTrackingTransparency
import GoogleMobileAds
import UserMessagingPlatform

/// 同意と追跡の確認に使う外部 SDK の呼び出し。順番の決まりは `AdsGate` に置き、ここには持たせない。
struct AdsConsentClient {
    typealias PresentForm = @MainActor () async throws -> Void

    var updateConsentInfo: @MainActor () async throws -> Void
    /// 同意の要らない人には nil を返す。読み込みに時間がかかるため、表示とは分けておく。
    var loadRequiredConsentForm: @MainActor () async throws -> PresentForm?
    var canRequestAds: @MainActor () -> Bool
    var requiresPrivacyOptions: @MainActor () -> Bool
    var presentPrivacyOptions: @MainActor () async throws -> Void
    var allowsTrackingRequest: @MainActor () -> Bool
    var hasAnsweredTracking: @MainActor () -> Bool
    var requestTracking: @MainActor () async -> Void
    var startAds: @MainActor () -> Void
}

extension AdsConsentClient {
    static let live = AdsConsentClient(
        updateConsentInfo: {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: requestParameters())
        },
        loadRequiredConsentForm: {
            guard ConsentInformation.shared.consentStatus == .required else { return nil }
            let form = try await ConsentForm.load()
            return { try await form.present(from: nil) }
        },
        canRequestAds: { ConsentInformation.shared.canRequestAds },
        requiresPrivacyOptions: { ConsentInformation.shared.privacyOptionsRequirementStatus == .required },
        presentPrivacyOptions: { try await ConsentForm.presentPrivacyOptionsForm(from: nil) },
        allowsTrackingRequest: { TrackingEligibility.allowsRequest(in: .standard) },
        hasAnsweredTracking: { ATTrackingManager.trackingAuthorizationStatus != .notDetermined },
        requestTracking: { _ = await ATTrackingManager.requestTrackingAuthorization() },
        startAds: { MobileAds.shared.start() }
    )

    private static func requestParameters() -> RequestParameters {
        let parameters = RequestParameters()
        #if DEBUG
        // ヨーロッパからの利用として扱い、同意画面を確かめる。シミュレータでだけ効く。
        if CommandLine.arguments.contains("-debugEEA") {
            let settings = DebugSettings()
            settings.geography = .EEA
            parameters.debugSettings = settings
        }
        #endif
        return parameters
    }
}
