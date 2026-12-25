import Foundation
import Observation

@MainActor
@Observable
final class DishDetailViewModel {
    enum State: Equatable {
        case loading
        case loaded(DishHistory)
        case failed(LocalizedStringResource)
    }

    private(set) var state: State = .loading

    /// 共有用に書き出した画像。共有シートへ渡す。
    private(set) var shareImage: ShareImage?
    private(set) var isPreparingShare = false

    private(set) var deleteError: LocalizedStringResource?
    private var isDeleting = false

    private let dishID: UUID
    private let getDishHistory: GetDishHistoryUseCase
    private let shareDish: ShareDishUseCase
    private let deleteDishUseCase: DeleteDishUseCase

    init(
        dishID: UUID,
        getDishHistory: GetDishHistoryUseCase,
        shareDish: ShareDishUseCase,
        deleteDish: DeleteDishUseCase
    ) {
        self.dishID = dishID
        self.getDishHistory = getDishHistory
        self.shareDish = shareDish
        self.deleteDishUseCase = deleteDish
    }

    func prepareShare() async {
        guard !isPreparingShare else { return }
        isPreparingShare = true
        defer { isPreparingShare = false }

        do {
            shareImage = ShareImage(data: try await shareDish.execute(dishID: dishID))
        } catch {
            state = .failed(L10n.errorGeneric)
        }
    }

    func dismissShare() {
        shareImage = nil
    }

    var history: DishHistory? {
        guard case .loaded(let history) = state else { return nil }
        return history
    }

    func load() async {
        do {
            state = .loaded(try await getDishHistory.execute(dishID: dishID))
        } catch {
            state = .failed(L10n.errorLoad)
        }
    }

    func toggleFavorite() async {
        guard let history else { return }
        do {
            let updated = try await getDishHistory.toggleFavorite(dishID: dishID)
            state = .loaded(DishHistory(
                dish: updated, number: history.number, entries: history.entries
            ))
        } catch {
            state = .failed(L10n.errorSave)
        }
    }

    /// 記録のある料理は消せない。消すと日々の記録から料理が抜け落ちる。
    var canDelete: Bool { history?.entries.isEmpty == true }

    /// - Returns: 削除できたら true。画面を閉じる合図に使う。
    func deleteDish() async -> Bool {
        guard canDelete, !isDeleting else { return false }
        isDeleting = true
        defer { isDeleting = false }

        deleteError = nil
        do {
            try await deleteDishUseCase.execute(id: dishID)
            return true
        } catch {
            deleteError = L10n.dishDeleteFailed
            return false
        }
    }
}
