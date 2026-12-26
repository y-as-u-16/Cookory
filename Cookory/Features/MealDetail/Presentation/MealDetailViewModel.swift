import Foundation
import Observation

@MainActor
@Observable
final class MealDetailViewModel: DiscardConfirming {
    enum State: Equatable {
        case loading
        case loaded(MealDetail)
        case failed(LocalizedStringResource)
    }

    private(set) var state: State = .loading
    private(set) var errorMessage: LocalizedStringResource?

    /// 入力中の値。保存するまで記録には反映しない。
    var noteDraft: String = ""
    var mealTypeDraft: MealType?
    var dishNameDraft: String = "" {
        didSet { if dishNameDraft != oldValue { isDishAlreadyAdded = false } }
    }

    /// レシピ欄を開いている料理。同時に 1 品だけ開く。
    private(set) var expandedDishID: UUID?

    /// 直前に追加しようとした料理が、既にこの記録に付いていたか。
    private var isDishAlreadyAdded = false
    private var isAddingDish = false

    private var suggestions = DishSuggestions.empty

    /// 最後に取り込んだ保存済みのメモ。書きかけかどうかの判定に使う。
    private var appliedNote = ""

    private var recipeDrafts: [UUID: DishRecipeDraft] = [:]

    /// 書き換え中の料理名。保存済みの名前と違うものだけを持つ。
    private var dishNameDrafts: [UUID: String] = [:]

    /// 書き換え中の評価とコツ。保存済みと違うものだけを、履歴の ID ごとに持つ。
    /// 組にすると、触っていない方が別の画面で変わっていても古い値で上書きする。
    private var ratingDrafts: [UUID: DishRating?] = [:]
    private var tipDrafts: [UUID: String] = [:]

    /// 書き換え中の日時。保存済みと違うときだけ持つ。
    private var occurredAtDraft: Date?

    private let mealID: UUID
    private let getMealDetail: GetMealDetailUseCase
    private let getDishSuggestions: GetDishSuggestionsUseCase
    private let updateMealRecord: UpdateMealRecordUseCase
    private let assignDishToMeal: AssignDishToMealUseCase
    private let deleteMealRecord: DeleteMealRecordUseCase
    private let editRecipe: EditRecipeUseCase
    private let removeDishFromMeal: RemoveDishFromMealUseCase

    init(
        mealID: UUID,
        getMealDetail: GetMealDetailUseCase,
        getDishSuggestions: GetDishSuggestionsUseCase,
        updateMealRecord: UpdateMealRecordUseCase,
        assignDishToMeal: AssignDishToMealUseCase,
        deleteMealRecord: DeleteMealRecordUseCase,
        editRecipe: EditRecipeUseCase,
        removeDishFromMeal: RemoveDishFromMealUseCase
    ) {
        self.mealID = mealID
        self.getMealDetail = getMealDetail
        self.getDishSuggestions = getDishSuggestions
        self.updateMealRecord = updateMealRecord
        self.assignDishToMeal = assignDishToMeal
        self.deleteMealRecord = deleteMealRecord
        self.editRecipe = editRecipe
        self.removeDishFromMeal = removeDishFromMeal
    }

    var detail: MealDetail? {
        guard case .loaded(let detail) = state else { return nil }
        return detail
    }

    /// 追加欄のすぐ下に出す理由。画面の下にまとめると、キーボードに隠れる。
    var addDishMessage: LocalizedStringResource? {
        isDishAlreadyAdded ? L10n.errorDishAlreadyAdded : Self.tooLongMessage(for: dishNameDraft)
    }

    var canAddDish: Bool {
        DishName(dishNameDraft) != nil
    }

    /// 追加欄の下に出す、前に付けた料理名。この記録に入っているものは除く。
    var dishSuggestions: [CookbookItem] {
        suggestions.matching(dishNameDraft, excluding: Set(detail?.dishes.map(\.dish.id) ?? []))
    }

    /// 保存されていない変更があるか。保存ボタンの有効・無効に使う。
    var hasUnsavedChanges: Bool {
        noteDraft != appliedNote
            || occurredAtDraft != nil
            || recipeDrafts.values.contains { $0.isDirty }
            || !dishNameDrafts.isEmpty
            || !ratingDrafts.isEmpty
            || !tipDrafts.isEmpty
    }

    /// 戻る前に確認が要るか。追加前の料理名やリンクは保存ボタンの対象では
    /// ないため `hasUnsavedChanges` に含まれないが、戻ると失われる。
    var needsDiscardConfirmation: Bool {
        hasUnsavedChanges
            || dishNameDraft.normalizedOrNil != nil
            || recipeDrafts.values.contains { $0.hasDiscardableInput }
    }

    private func discardInput() {
        noteDraft = appliedNote
        dishNameDraft = ""
        occurredAtDraft = nil
        dishNameDrafts.removeAll()
        ratingDrafts.removeAll()
        tipDrafts.removeAll()
        recipeDrafts.removeAll()
    }

    /// 書き換え中の料理名。触っていなければ保存済みの名前をそのまま返す。
    func dishName(for dishID: UUID) -> String {
        dishNameDrafts[dishID]
            ?? detail?.dishes.first { $0.dish.id == dishID }?.dish.name.value
            ?? ""
    }

    func setDishName(_ name: String, for dishID: UUID) {
        let saved = detail?.dishes.first { $0.dish.id == dishID }?.dish.name.value
        // 元に戻したら下書きを捨てる。空の変更で保存ボタンが有効にならないように。
        if name == saved {
            dishNameDrafts.removeValue(forKey: dishID)
        } else {
            dishNameDrafts[dishID] = name
        }
    }

    var occurredAt: Date { occurredAtDraft ?? detail?.meal.occurredAt ?? Date() }

    /// 日時を選び直す。まだ来ていない日時にはしない。
    func setOccurredAt(_ date: Date, now: Date = Date()) {
        let chosen = min(date, now)
        occurredAtDraft = isSavedOccurredAt(chosen) ? nil : chosen
    }

    /// 画面で選べるのは分まで。秒の違いで「変更あり」にしない。
    private func isSavedOccurredAt(_ date: Date) -> Bool {
        guard let saved = detail?.meal.occurredAt else { return false }
        return Calendar.current.isDate(date, equalTo: saved, toGranularity: .minute)
    }

    func rating(for logID: UUID) -> DishRating? {
        if let draft = ratingDrafts[logID] { return draft }
        return savedLog(logID)?.rating
    }

    func setRating(_ rating: DishRating?, for logID: UUID) {
        if rating == savedLog(logID)?.rating {
            ratingDrafts.removeValue(forKey: logID)
        } else {
            ratingDrafts.updateValue(rating, forKey: logID)
        }
    }

    func tip(for logID: UUID) -> String { tipDrafts[logID] ?? savedLog(logID)?.note ?? "" }

    func setTip(_ tip: String, for logID: UUID) {
        tipDrafts[logID] = tip == savedLog(logID)?.note ?? "" ? nil : tip
    }

    private func savedLog(_ id: UUID) -> DishLog? {
        detail?.dishes.first { $0.log.id == id }?.log
    }

    /// 書き換え中の料理名の下に出す理由。
    func dishNameMessage(for dishID: UUID) -> LocalizedStringResource? {
        dishNameDrafts[dishID].flatMap(Self.tooLongMessage)
    }

    /// 空は書き始める前の普通の状態なので、入力中は長すぎるときだけ知らせる。
    private static func tooLongMessage(for name: String) -> LocalizedStringResource? {
        DishName.problem(in: name) == .tooLong ? L10n.errorDishNameTooLong(DishName.maxLength) : nil
    }

    func load() async {
        await reload()
        await refreshSuggestions()
    }

    private func reload() async {
        do {
            let detail = try await getMealDetail.execute(id: mealID)
            state = .loaded(detail)
            applyNote(detail.meal.note)
            discardFinishedDrafts(in: detail)
            if mealTypeDraft == nil { mealTypeDraft = detail.meal.mealType }
            errorMessage = nil
        } catch {
            state = .failed(L10n.errorLoad)
            // 記録ごと消えていれば保存先が無い。残すと、何も無い画面で確認が出る。
            if case DomainError.notFound = error { discardInput() }
            return
        }
        await refreshRecipeDrafts()
    }

    /// 候補は入力の手助けなので、読めなくても知らせない。名前は今までどおり打てる。
    private func refreshSuggestions() async {
        suggestions = (try? await getDishSuggestions.execute()) ?? .empty
    }

    /// 触っていないときだけ最新値に追従させる。空かどうかで判定すると、
    /// 利用者が消したメモまで元に戻る。
    private func applyNote(_ note: String?) {
        let latest = note ?? ""
        if noteDraft == appliedNote { noteDraft = latest }
        appliedNote = latest
    }

    /// 作り方画面で直した内容を、開いたことのある下書きに取り込む。
    private func refreshRecipeDrafts() async {
        do {
            for (dishID, draft) in recipeDrafts where draft.isLoaded {
                draft.apply(try await editRecipe.find(dishID: dishID))
            }
        } catch {
            errorMessage = L10n.errorLoad
        }
    }

    /// メモと、書きかけのレシピをまとめて保存する。
    ///
    /// 保存ボタンを 1 つに絞る。料理ごとにボタンがあると、どれを押せば
    /// 何が残るのかが読み取れない。
    func saveAll() async {
        do {
            let sentNote = noteDraft
            let updated = try await updateMealRecord.updateMeal(
                id: mealID, mealType: mealTypeDraft, note: sentNote
            )
            appliedNote = sentNote
            applyNote(updated.note)
            if let occurredAtDraft {
                try await updateMealRecord.reschedule(id: mealID, to: occurredAtDraft)
                self.occurredAtDraft = nil
            }
            for (dishID, name) in dishNameDrafts {
                guard let newName = DishName(name) else {
                    await showSaveFailure(Self.tooLongMessage(for: name) ?? L10n.errorDishNameRequired)
                    return
                }
                try await updateMealRecord.renameDish(id: dishID, to: newName)
            }
            dishNameDrafts.removeAll()
            try await saveLogDrafts()
            // 開いただけの料理まで保存すると、書いていないのに更新日時が動く。
            for dishID in recipeDrafts.keys where recipeDraft(for: dishID).isDirty {
                try await recipeDraft(for: dishID).save(dishID: dishID, using: editRecipe)
            }
            errorMessage = nil
            await load()
        } catch DomainError.duplicateDishName {
            // 理由が言えるものを保存失敗で潰すと直しようがない。
            await showSaveFailure(L10n.errorDishNameDuplicate)
        } catch {
            await showSaveFailure(L10n.errorSave)
        }
    }

    private func saveLogDrafts() async throws {
        let logIDs = Set(ratingDrafts.keys).union(tipDrafts.keys)
        guard !logIDs.isEmpty else { return }
        let latest = try await getMealDetail.execute(id: mealID).dishes.map(\.log)
        for logID in logIDs {
            let log = latest.first { $0.id == logID }
            try await updateMealRecord.updateLog(
                id: logID, mealRecordID: mealID,
                rating: ratingDrafts[logID] ?? log?.rating, note: tipDrafts[logID] ?? log?.note
            )
        }
    }

    /// 途中まで保存できていることがある。保存済みの値を古いままにすると、
    /// 元の値に戻す入力が「変更なし」と見なされて保存されない。
    private func showSaveFailure(_ message: LocalizedStringResource) async {
        if let latest = try? await getMealDetail.execute(id: mealID) {
            state = .loaded(latest)
            applyNote(latest.meal.note)
            discardFinishedDrafts(in: latest)
        }
        errorMessage = message
    }

    /// 料理名を追加する。同じ名前なら既存の料理に紐づく。
    ///
    /// 追加した料理のレシピ欄をそのまま開く。料理名を書いた直後こそ
    /// 作り方を覚えているため、別画面に移らせない。
    func addDish() async {
        guard let name = DishName(dishNameDraft) else { return }
        await add(name)
        await refreshSuggestions()
    }

    func addSuggestedDish(_ suggestion: CookbookItem) async {
        await add(suggestion.dish.name)
        await refreshSuggestions()
    }

    private func add(_ name: DishName) async {
        // 素早い 2 回押しの 2 回目が「追加済み」に見えないよう、終わるまで受け付けない。
        guard !isAddingDish else { return }
        isAddingDish = true
        defer { isAddingDish = false }

        do {
            let log = try await assignDishToMeal.execute(mealRecordID: mealID, dishName: name)
            dishNameDraft = ""
            errorMessage = nil
            await reload()
            await expand(dishID: log.dishID)
        } catch DomainError.dishAlreadyInMeal {
            errorMessage = nil
            isDishAlreadyAdded = true
        } catch {
            errorMessage = L10n.errorGeneric
        }
    }

    /// 記録から料理を外す。打ち間違えたときに記録ごと消さずに済ませる。
    func removeDish(entry: MealDishEntry) async {
        do {
            try await removeDishFromMeal.execute(mealRecordID: mealID, dishLogID: entry.log.id)
            errorMessage = nil
            isDishAlreadyAdded = false
            await load()
        } catch {
            errorMessage = L10n.errorGeneric
        }
    }

    /// 画面に無い料理の下書きを残すと、見えない入力が保存され続ける。
    /// 評価とコツは、保存済みと同じになった分もここで片づける。
    private func discardFinishedDrafts(in detail: MealDetail) {
        let listed = Set(detail.dishes.map(\.dish.id))
        recipeDrafts = recipeDrafts.filter { listed.contains($0.key) }
        dishNameDrafts = dishNameDrafts.filter { dishID, name in
            guard let dish = detail.dishes.first(where: { $0.dish.id == dishID })?.dish else { return false }
            return DishName(name) != dish.name
        }
        if let occurredAtDraft, isSavedOccurredAt(occurredAtDraft) { self.occurredAtDraft = nil }
        let logs = Dictionary(uniqueKeysWithValues: detail.dishes.map { ($0.log.id, $0.log) })
        ratingDrafts = ratingDrafts.filter { logID, rating in
            logs[logID].map { rating != $0.rating } ?? false
        }
        tipDrafts = tipDrafts.filter { logID, tip in
            logs[logID].map { tip.normalizedOrNil != $0.note } ?? false
        }
        if let expandedDishID, !listed.contains(expandedDishID) { self.expandedDishID = nil }
    }

    /// 記録ごと削除する。写真と調理履歴も消える。
    func deleteMeal() async -> Bool {
        do {
            try await deleteMealRecord.execute(id: mealID)
            return true
        } catch {
            errorMessage = L10n.errorGeneric
            return false
        }
    }

    // MARK: - レシピ

    func recipeDraft(for dishID: UUID) -> DishRecipeDraft {
        if let existing = recipeDrafts[dishID] { return existing }
        let draft = DishRecipeDraft()
        recipeDrafts[dishID] = draft
        return draft
    }

    func isExpanded(dishID: UUID) -> Bool {
        expandedDishID == dishID
    }

    func canAddLink(dishID: UUID) -> Bool {
        recipeDraft(for: dishID).canAddLink
    }

    func toggleExpansion(dishID: UUID) async {
        if expandedDishID == dishID {
            expandedDishID = nil
        } else {
            await expand(dishID: dishID)
        }
    }

    func saveRecipe(dishID: UUID) async {
        do {
            try await recipeDraft(for: dishID).save(dishID: dishID, using: editRecipe)
            errorMessage = nil
        } catch {
            errorMessage = L10n.errorSave
        }
    }

    func addLink(dishID: UUID) async {
        let draft = recipeDraft(for: dishID)
        do {
            let recipe = try await editRecipe.addLink(
                dishID: dishID, rawURL: draft.linkURL, title: draft.linkTitle
            )
            draft.apply(recipe)
            draft.clearLinkInput()
            errorMessage = nil
        } catch DomainError.invalidInput {
            // Domain の文言は利用者向けではない。表示は Presentation で決める。
            errorMessage = L10n.errorInvalidLink
        } catch {
            errorMessage = L10n.errorGeneric
        }
    }

    /// レシピにスクリーンショットを貼る。
    func addRecipePhotos(dishID: UUID, images: [Data]) async {
        guard !images.isEmpty else { return }
        do {
            recipeDraft(for: dishID).apply(
                try await editRecipe.addPhotos(dishID: dishID, images: images)
            )
            errorMessage = nil
        } catch {
            errorMessage = L10n.errorImageStorage
        }
    }

    func removeRecipePhoto(dishID: UUID, photoID: UUID) async {
        do {
            recipeDraft(for: dishID).apply(
                try await editRecipe.removePhoto(dishID: dishID, photoID: photoID)
            )
            errorMessage = nil
        } catch {
            errorMessage = L10n.errorGeneric
        }
    }

    func removeLink(dishID: UUID, linkID: UUID) async {
        let draft = recipeDraft(for: dishID)
        do {
            draft.apply(try await editRecipe.removeLink(dishID: dishID, linkID: linkID))
            errorMessage = nil
        } catch {
            errorMessage = L10n.errorGeneric
        }
    }

    private func expand(dishID: UUID) async {
        expandedDishID = dishID
        do {
            recipeDraft(for: dishID).apply(try await editRecipe.find(dishID: dishID))
        } catch {
            errorMessage = L10n.errorLoad
        }
    }
}
