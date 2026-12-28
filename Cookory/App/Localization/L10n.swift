import Foundation

/// 設定で選ばれた言語。nil なら端末設定に従う。
///
/// `LocalizedStringResource` は解決を表示時まで遅らせるため、SwiftUI は
/// `.environment(\.locale)` に追従して自動で再描画する。String を先に組み立てると
/// 言語を変えても古い文言が残るので、UI へ渡す文言はすべてこの型で扱う。
nonisolated(unsafe) var l10nOverrideLocale: Locale?

private func t(_ key: String.LocalizationValue) -> LocalizedStringResource {
    if let locale = l10nOverrideLocale {
        return LocalizedStringResource(key, locale: locale)
    }
    return LocalizedStringResource(key)
}

/// UI 文言。原文は日本語で、訳は Localizable.xcstrings が持つ。
enum L10n {
    // タブ
    static var tabHome: LocalizedStringResource { t("tab.home") }
    static var tabCalendar: LocalizedStringResource { t("tab.calendar") }
    static var tabCookbook: LocalizedStringResource { t("tab.cookbook") }
    static var tabSearch: LocalizedStringResource { t("tab.search") }

    // ホーム
    static var homeTitle: LocalizedStringResource { t("home.title") }
    static var homeRecordButton: LocalizedStringResource { t("home.button.record") }
    static var homeRecentTitle: LocalizedStringResource { t("home.recent.title") }
    static var homeLastMonthTitle: LocalizedStringResource { t("home.lastMonth.title") }
    static var homeForgottenTitle: LocalizedStringResource { t("home.forgotten.title") }
    static func photoCount(_ count: Int) -> LocalizedStringResource { t("home.a11y.photoCount \(count)") }
    static var homeEmptyTitle: LocalizedStringResource { t("home.empty.title") }
    static var homeEmptyDescription: LocalizedStringResource { t("home.empty.description") }
    static func daysSinceLastCooked(_ days: Int) -> LocalizedStringResource {
        t("home.forgotten.days \(days)")
    }
    static func homeWeeklyCount(_ days: Int) -> LocalizedStringResource {
        t("home.summary.week \(days)")
    }
    static func homeTotalCount(_ records: Int, _ dishes: Int) -> LocalizedStringResource {
        t("home.summary.total \(records) \(dishes)")
    }

    // 撮影
    static var captureTitle: LocalizedStringResource { t("capture.title") }
    static var captureChoosePhoto: LocalizedStringResource { t("capture.button.library") }
    static var captureSaving: LocalizedStringResource { t("capture.saving") }
    static var captureFailedTitle: LocalizedStringResource { t("capture.failed.title") }
    static var captureUnreadable: LocalizedStringResource { t("capture.failed.unreadable") }
    static var captureRetry: LocalizedStringResource { t("capture.button.retry") }
    static var captureChooseAgain: LocalizedStringResource { t("capture.button.chooseAgain") }
    static func capturePhotoLimit(_ limit: Int) -> LocalizedStringResource {
        t("capture.photoLimit \(limit)")
    }
    static var captureDatesTitle: LocalizedStringResource { t("capture.dates.title") }
    static var captureDatesMessage: LocalizedStringResource { t("capture.dates.message") }
    static var captureDatesSplit: LocalizedStringResource { t("capture.dates.split") }
    static var captureDatesTogether: LocalizedStringResource { t("capture.dates.together") }

    // 昔の写真をまとめて記録
    static var importTitle: LocalizedStringResource { t("import.title") }
    static var importIntro: LocalizedStringResource { t("import.intro") }
    static func importReading(_ done: Int, _ total: Int) -> LocalizedStringResource {
        t("import.reading \(done) \(total)")
    }
    static func importSaving(_ done: Int, _ total: Int) -> LocalizedStringResource {
        t("import.saving \(done) \(total)")
    }
    static var importStop: LocalizedStringResource { t("import.button.stop") }
    static var importReview: LocalizedStringResource { t("import.review") }
    static var importFinished: LocalizedStringResource { t("import.finished") }
    static func importAlreadyRecorded(_ count: Int) -> LocalizedStringResource {
        t("import.alreadyRecorded \(count)")
    }
    static func importUnreadable(_ count: Int) -> LocalizedStringResource { t("import.unreadable \(count)") }
    static func importStart(_ count: Int) -> LocalizedStringResource { t("import.button.start \(count)") }
    static func importResume(_ count: Int) -> LocalizedStringResource { t("import.button.resume \(count)") }
    static var importSaved: LocalizedStringResource { t("import.saved") }
    static var importFailed: LocalizedStringResource { t("import.failed") }
    static func importFailedCount(_ count: Int) -> LocalizedStringResource {
        t("import.failedCount \(count)")
    }
    static var importDate: LocalizedStringResource { t("import.field.date") }
    static var importDateUnknown: LocalizedStringResource { t("import.date.unknown") }
    static var importInclude: LocalizedStringResource { t("import.field.include") }

    // カメラ
    static var cameraShutter: LocalizedStringResource { t("camera.button.shutter") }
    static var cameraDone: LocalizedStringResource { t("camera.button.done") }
    static var cameraCancel: LocalizedStringResource { t("camera.button.cancel") }
    static var cameraUndo: LocalizedStringResource { t("camera.button.undo") }
    static var cameraUnavailable: LocalizedStringResource { t("camera.unavailable") }
    static var cameraPermissionDenied: LocalizedStringResource { t("camera.permission.denied") }
    static var cameraOpenSettings: LocalizedStringResource { t("camera.button.openSettings") }
    static func cameraCount(_ taken: Int, _ limit: Int) -> LocalizedStringResource {
        t("camera.count \(taken) \(limit)")
    }

    // 記録の詳細
    static var mealDetailTitle: LocalizedStringResource { t("mealDetail.title") }
    static var mealDetailAddDish: LocalizedStringResource { t("mealDetail.field.addDish") }
    static var mealDetailAdd: LocalizedStringResource { t("mealDetail.button.add") }
    static var a11ySuggestionHint: LocalizedStringResource { t("mealDetail.a11y.suggestion.hint") }
    static var mealDetailDishName: LocalizedStringResource { t("mealDetail.field.dishName") }
    static var mealDetailNoteSection: LocalizedStringResource { t("mealDetail.section.note") }
    static var mealDetailNote: LocalizedStringResource { t("mealDetail.field.note") }
    static var mealDetailDate: LocalizedStringResource { t("mealDetail.field.date") }
    static var mealDetailSave: LocalizedStringResource { t("mealDetail.button.save") }
    static var mealDetailDelete: LocalizedStringResource { t("mealDetail.button.delete") }
    static var mealDetailDeleteConfirm: LocalizedStringResource { t("mealDetail.delete.confirm") }
    static var mealDetailDeleteMessage: LocalizedStringResource { t("mealDetail.delete.message") }
    static var mealDetailDishHint: LocalizedStringResource { t("mealDetail.dishes.hint") }
    static var mealDetailOpenDish: LocalizedStringResource { t("mealDetail.button.openDish") }
    static var mealDetailRemoveDish: LocalizedStringResource { t("mealDetail.button.removeDish") }
    static var mealDetailRecipeFilled: LocalizedStringResource { t("mealDetail.recipe.filled") }
    static var mealDetailTip: LocalizedStringResource { t("mealDetail.field.tip") }
    static var mealDetailTipExample: LocalizedStringResource { t("mealDetail.field.tip.example") }
    static var a11yRating: LocalizedStringResource { t("mealDetail.a11y.rating") }
    static var a11yRatingNone: LocalizedStringResource { t("mealDetail.a11y.rating.none") }
    static var a11yShowPhoto: LocalizedStringResource { t("mealDetail.a11y.photo.show") }
    static var a11yZoomPhoto: LocalizedStringResource { t("a11y.photo.zoom") }

    // 食事の種類
    static var mealTypeUnspecified: LocalizedStringResource { t("mealType.unspecified") }
    static var mealTypeBreakfast: LocalizedStringResource { t("mealType.breakfast") }
    static var mealTypeLunch: LocalizedStringResource { t("mealType.lunch") }
    static var mealTypeDinner: LocalizedStringResource { t("mealType.dinner") }
    static var mealTypeSnack: LocalizedStringResource { t("mealType.snack") }

    // カレンダー
    static var calendarTitle: LocalizedStringResource { t("calendar.title") }
    static func calendarAddMeal(_ day: Date) -> LocalizedStringResource {
        t("calendar.button.add \(day, format: .dateTime.month().day())")
    }
    static var calendarNoRecord: LocalizedStringResource { t("calendar.empty") }
    static var calendarMonthSection: LocalizedStringResource { t("calendar.section.month") }
    static var calendarMonthEmpty: LocalizedStringResource { t("calendar.month.empty") }
    static var calendarPreviousMonth: LocalizedStringResource { t("calendar.a11y.previousMonth") }
    static func a11yMealCount(_ count: Int) -> LocalizedStringResource {
        t("calendar.a11y.mealCount \(count)")
    }
    static var calendarNextMonth: LocalizedStringResource { t("calendar.a11y.nextMonth") }

    // 月のまとめ
    static var monthTitle: LocalizedStringResource { t("month.title") }
    static var monthOpen: LocalizedStringResource { t("month.open") }
    static func monthDays(_ days: Int) -> LocalizedStringResource { t("month.days \(days)") }
    static func monthMeals(_ meals: Int) -> LocalizedStringResource { t("month.meals \(meals)") }
    static func monthMealsAndDishes(_ meals: Int, _ dishes: Int) -> LocalizedStringResource {
        t("month.mealsAndDishes \(meals) \(dishes)")
    }
    static func monthDaysAndDishes(_ days: Int, _ dishes: Int) -> LocalizedStringResource {
        t("month.daysAndDishes \(days) \(dishes)")
    }
    static func monthTopDish(_ name: String, _ count: Int) -> LocalizedStringResource {
        t("month.topDish \(name) \(count)")
    }

    // 図鑑
    static var cookbookTitle: LocalizedStringResource { t("cookbook.title") }
    static var cookbookEmptyTitle: LocalizedStringResource { t("cookbook.empty.title") }
    static var cookbookEmptyDescription: LocalizedStringResource { t("cookbook.empty.description") }
    static func cookCount(_ count: Int) -> LocalizedStringResource { t("cookbook.count \(count)") }
    static var cookbookNoRecord: LocalizedStringResource { t("cookbook.noRecord") }
    static var cookbookSortLabel: LocalizedStringResource { t("cookbook.sort.label") }
    static var sortRecentlyCooked: LocalizedStringResource { t("cookbook.sort.recent") }
    static var sortMostCooked: LocalizedStringResource { t("cookbook.sort.most") }
    static var sortNotCookedRecently: LocalizedStringResource { t("cookbook.sort.notRecent") }
    static var sortFavorite: LocalizedStringResource { t("cookbook.sort.favorite") }
    static var sortName: LocalizedStringResource { t("cookbook.sort.name") }

    // 料理の詳細
    static func dishJourney(_ count: Int) -> LocalizedStringResource {
        count == 1 ? t("dishDetail.journey.first") : t("dishDetail.journey \(count)")
    }
    static func cookOrdinal(_ ordinal: Int) -> LocalizedStringResource {
        t("dishDetail.ordinal \(ordinal)")
    }
    /// 日付は文字列にせず渡す。先に文字列にすると端末の言語で固まる。
    static func dishLastCooked(_ date: Date) -> LocalizedStringResource {
        t("dishDetail.lastCooked \(date, format: Date.FormatStyle(date: .numeric, time: .omitted))")
    }
    static var dishOpenRecipe: LocalizedStringResource { t("dishDetail.button.recipe") }
    static var dishAddFavorite: LocalizedStringResource { t("dishDetail.a11y.addFavorite") }
    static func dishRatingValue(_ value: Int) -> LocalizedStringResource {
        t("dishDetail.a11y.rating \(value)")
    }
    static var dishRemoveFavorite: LocalizedStringResource { t("dishDetail.a11y.removeFavorite") }
    static var dishShare: LocalizedStringResource { t("dishDetail.button.share") }
    static var dishDelete: LocalizedStringResource { t("dishDetail.button.delete") }
    static var dishDeleteConfirm: LocalizedStringResource { t("dishDetail.delete.confirm") }
    static var dishDeleteMessage: LocalizedStringResource { t("dishDetail.delete.message") }
    static var dishDeleteFailed: LocalizedStringResource { t("dishDetail.delete.failed") }

    // 共有画像
    static var shareHeadlineNone: LocalizedStringResource { t("share.headline.none") }
    static var shareHeadlineFirst: LocalizedStringResource { t("share.headline.first") }
    static func shareHeadlineCount(_ count: Int) -> LocalizedStringResource {
        t("share.headline.count \(count)")
    }

    // レシピ
    static var recipeTitle: LocalizedStringResource { t("recipe.title") }
    static var recipeIngredients: LocalizedStringResource { t("recipe.section.ingredients") }
    static var recipeSteps: LocalizedStringResource { t("recipe.section.steps") }
    static var recipeLinks: LocalizedStringResource { t("recipe.section.links") }
    static var recipeAddLink: LocalizedStringResource { t("recipe.button.addLink") }
    static var recipeLinkName: LocalizedStringResource { t("recipe.field.linkName") }
    static var recipeLinkURL: LocalizedStringResource { t("recipe.field.linkURL") }
    static var recipePhotos: LocalizedStringResource { t("recipe.section.photos") }
    static var recipePhotoAdd: LocalizedStringResource { t("recipe.button.addPhoto") }
    static var recipePhotoRemove: LocalizedStringResource { t("recipe.button.removePhoto") }
    static func recipeLinkRemove(_ name: String) -> LocalizedStringResource {
        t("recipe.button.removeLink \(name)")
    }
    static var recipeIngredientsExample: LocalizedStringResource { t("recipe.example.ingredients") }
    static var recipeStepsExample: LocalizedStringResource { t("recipe.example.steps") }

    // アクセシビリティ
    static var a11yExpanded: LocalizedStringResource { t("a11y.state.expanded") }
    static var a11yCollapsed: LocalizedStringResource { t("a11y.state.collapsed") }
    static var a11yExpandRecipe: LocalizedStringResource { t("a11y.recipe.expand") }
    static var a11yCollapseRecipe: LocalizedStringResource { t("a11y.recipe.collapse") }
    static func a11yPhotoIndex(_ index: Int, _ total: Int) -> LocalizedStringResource {
        t("a11y.photo.index \(index) \(total)")
    }
    static var recipeSave: LocalizedStringResource { t("recipe.button.save") }

    // 検索
    static var searchTitle: LocalizedStringResource { t("search.title") }
    static var searchPrompt: LocalizedStringResource { t("search.prompt") }
    static var searchDishesSection: LocalizedStringResource { t("search.section.dishes") }
    static var searchNotesSection: LocalizedStringResource { t("search.section.notes") }
    static var searchRecentSection: LocalizedStringResource { t("search.section.recent") }
    static var searchStartTitle: LocalizedStringResource { t("search.start.title") }
    static var searchStartMessage: LocalizedStringResource { t("search.start.message") }

    // 設定
    static var settingsTitle: LocalizedStringResource { t("settings.title") }
    static var settingsOpen: LocalizedStringResource { t("settings.a11y.open") }
    static var settingsDataSection: LocalizedStringResource { t("settings.section.data") }
    static var settingsExport: LocalizedStringResource { t("settings.button.export") }
    static var settingsExporting: LocalizedStringResource { t("settings.exporting") }
    static var settingsShareExport: LocalizedStringResource { t("settings.button.shareExport") }
    static func settingsExportMissingPhotos(_ count: Int) -> LocalizedStringResource {
        t("settings.export.missingPhotos \(count)")
    }
    static var settingsAppearanceSection: LocalizedStringResource { t("settings.section.appearance") }
    static var settingsTheme: LocalizedStringResource { t("settings.field.theme") }
    static var settingsLanguage: LocalizedStringResource { t("settings.field.language") }
    static var settingsAboutSection: LocalizedStringResource { t("settings.section.about") }
    static var settingsVersion: LocalizedStringResource { t("settings.field.version") }
    static var settingsLicense: LocalizedStringResource { t("settings.field.license") }
    static var settingsLicenseBody: LocalizedStringResource { t("settings.license.body") }
    static var settingsPrivacy: LocalizedStringResource { t("settings.field.privacy") }
    static var settingsPrivacyURL: LocalizedStringResource { t("settings.link.privacy") }
    static var settingsAdPrivacy: LocalizedStringResource { t("settings.field.adPrivacy") }
    static var settingsAdPrivacyError: LocalizedStringResource { t("settings.adPrivacy.error") }

    static var followSystem: LocalizedStringResource { t("settings.followSystem") }
    static var themeLight: LocalizedStringResource { t("settings.theme.light") }
    static var themeDark: LocalizedStringResource { t("settings.theme.dark") }

    // 広告
    static var adLabel: LocalizedStringResource { t("ad.label") }

    // 共通
    static var commonCancel: LocalizedStringResource { t("common.button.cancel") }
    static var commonClose: LocalizedStringResource { t("common.button.close") }
    static var commonDone: LocalizedStringResource { t("common.button.done") }
    static var commonBack: LocalizedStringResource { t("common.button.back") }
    static var discardConfirmTitle: LocalizedStringResource { t("discard.confirm.title") }
    static var discardConfirmMessage: LocalizedStringResource { t("discard.confirm.message") }
    static var discardConfirmDiscard: LocalizedStringResource { t("discard.button.discard") }
    static var discardConfirmKeepEditing: LocalizedStringResource { t("discard.button.keepEditing") }
    static var errorTitle: LocalizedStringResource { t("error.title") }
    static var errorGeneric: LocalizedStringResource { t("error.generic") }
    static var errorLoad: LocalizedStringResource { t("error.load") }
    static var errorSave: LocalizedStringResource { t("error.save") }
    static var errorImageStorage: LocalizedStringResource { t("error.imageStorage") }
    static var errorInvalidLink: LocalizedStringResource { t("error.invalidLink") }
    static var errorDishNameRequired: LocalizedStringResource { t("error.dishNameRequired") }
    static func errorDishNameTooLong(_ limit: Int) -> LocalizedStringResource {
        t("error.dishNameTooLong \(limit)")
    }
    static var errorDishNameDuplicate: LocalizedStringResource { t("error.dishNameDuplicate") }
    static var errorDishAlreadyAdded: LocalizedStringResource { t("error.dishAlreadyAdded") }
    static var errorNoPhoto: LocalizedStringResource { t("error.noPhoto") }
    static var errorNotFound: LocalizedStringResource { t("error.notFound") }
    static var errorExport: LocalizedStringResource { t("error.export") }
    static var loadFailedTitle: LocalizedStringResource { t("error.load.title") }
    static var loadFailedDescription: LocalizedStringResource { t("error.load.description") }
}
