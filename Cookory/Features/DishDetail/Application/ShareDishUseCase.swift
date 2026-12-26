import Foundation

/// 料理の記録を SNS 共有用の画像にする。
///
/// 数字をそのまま出さず、物語として見せる。「12」ではなく
/// 「12回作りました」、「3日前」ではなく「最後に作ったのは3日前」。
struct ShareDishUseCase: Sendable {
    private let getDishHistory: GetDishHistoryUseCase
    private let imageStorage: ImageStorage
    private let renderer: ShareImageRenderer

    init(
        getDishHistory: GetDishHistoryUseCase,
        imageStorage: ImageStorage,
        renderer: ShareImageRenderer = ShareImageRenderer()
    ) {
        self.getDishHistory = getDishHistory
        self.imageStorage = imageStorage
        self.renderer = renderer
    }

    /// - Returns: 共有シートへ渡す PNG。
    func execute(dishID: UUID) async throws -> Data {
        let history = try await getDishHistory.execute(dishID: dishID)

        // 写真が読めなくても共有はできる。文字だけの画像になる。
        let photo = await history.latestPhotoID.flatMap { id in
            try? await imageStorage.load(id: id)
        }

        let content = ShareImageRenderer.Content(
            number: history.number,
            dishName: history.dish.name.value,
            headline: String(localized: Self.headline(for: history)),
            subline: Self.subline(for: history),
            photo: photo
        )
        // 写真の展開と描画で画面を止めない。
        return try await Task.detached { [renderer] in try renderer.render(content) }.value
    }

    /// 回数を物語にする。1 回目は「はじめて作った」と伝えるほうが自然。
    static func headline(for history: DishHistory) -> LocalizedStringResource {
        switch history.cookCount {
        case 0: L10n.shareHeadlineNone
        case 1: L10n.shareHeadlineFirst
        default: L10n.shareHeadlineCount(history.cookCount)
        }
    }

    /// 最新の評価とメモがあれば添える。無ければ日付だけ。
    static func subline(for history: DishHistory) -> String? {
        guard let entry = history.entries.first else { return nil }

        var parts: [String] = []
        if let rating = entry.log.rating {
            parts.append(String(repeating: "★", count: rating.value))
        }
        if let note = entry.log.note {
            parts.append(note)
        }

        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: "  ")
    }
}

private extension Optional {
    /// Optional に対して async な変換をかける。
    func flatMap<T>(_ transform: (Wrapped) async -> T?) async -> T? {
        guard let self else { return nil }
        return await transform(self)
    }
}
