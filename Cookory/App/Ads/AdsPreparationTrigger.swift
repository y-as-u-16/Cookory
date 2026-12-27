/// 広告の準備を始めるきっかけ。値が変わるたびに、始めてよいかを見直す。
struct AdsPreparationTrigger: Equatable {
    let isActive: Bool
    let isHomeSelected: Bool
    let isAtRoot: Bool
    /// カメラ・写真選び・「捨てますか」の確認を重ねているとき。
    let isCovered: Bool

    var isAtHome: Bool { isHomeSelected && isAtRoot && !isCovered }

    /// 何のアプリか分かる前に追跡の確認を出すと断られやすいため、最初の料理を記録してホームに戻るまで待つ。
    func isReady(hasRecordedMeal: Bool) -> Bool { isActive && isAtHome && hasRecordedMeal }
}
