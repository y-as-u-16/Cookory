/// 広告の準備を始めるきっかけ。値が変わるたびに、始めてよいかを見直す。
///
/// 記録の件数は条件にしない。追跡の許可画面にたどり着けないと、審査で指摘される（#155）。
struct AdsPreparationTrigger: Equatable {
    let isActive: Bool
    let isSplashFinished: Bool
    let isHomeSelected: Bool
    let isAtRoot: Bool
    /// カメラ・写真選び・「捨てますか」の確認を重ねているとき。
    let isCovered: Bool

    var isAtHome: Bool { isHomeSelected && isAtRoot && !isCovered }

    var isReady: Bool { isActive && isSplashFinished && isAtHome }
}
