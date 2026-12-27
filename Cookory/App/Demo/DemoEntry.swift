#if DEBUG
import Foundation

enum DemoLanguage: CaseIterable, Sendable {
    case japanese
    case english

    /// UI の文言と同じ順で決める。料理名と画面の言語が食い違わないようにするため。
    init(override: Locale?, preferred: [String]) {
        let code = override?.language.languageCode?.identifier ?? preferred.first
        self = code == "ja" ? .japanese : .english
    }

    static var current: DemoLanguage {
        DemoLanguage(override: l10nOverrideLocale, preferred: Bundle.main.preferredLocalizations)
    }
}

struct DemoText: Sendable {
    let japanese: String
    let english: String

    init(_ japanese: String, _ english: String) {
        self.japanese = japanese
        self.english = english
    }

    func text(in language: DemoLanguage) -> String {
        switch language {
        case .japanese: japanese
        case .english: english
        }
    }
}

struct DemoEntry: Sendable {
    let dish: DemoText
    let daysAgo: Int
    let mealType: MealType
    let rating: Int
    var mealNote: DemoText?
    let logNote: DemoText
    let photoNames: [String]
}

extension DemoEntry {
    static let favoriteDish = DemoText("鶏の唐揚げ", "Chicken Karaage")
    private static let tonjiru = DemoText("豚汁", "Pork Miso Soup")
    private static let hamburgSteak = DemoText("ハンバーグ", "Hamburg Steak")
    private static let keemaCurry = DemoText("キーマカレー", "Keema Curry")

    /// 同じ料理を複数回入れて、Dish Detail に履歴が並ぶようにする。
    static let all: [DemoEntry] = [
        DemoEntry(
            dish: favoriteDish, daysAgo: 1, mealType: .dinner, rating: 5,
            mealNote: DemoText("家族に好評だった", "The whole family loved it"),
            logNote: DemoText("片栗粉を多めにしたらカリッとした", "Extra potato starch made it crispy"),
            photoNames: ["karaage-3-a", "karaage-3-b", "karaage-3-c"]
        ),
        DemoEntry(
            dish: DemoText("肉じゃが", "Beef and Potato Stew"),
            daysAgo: 3, mealType: .dinner, rating: 4,
            logNote: DemoText("煮込み時間を長めに", "Simmer a little longer"),
            photoNames: ["nikujaga"]
        ),
        DemoEntry(
            dish: DemoText("鮭のホイル焼き", "Foil-Baked Salmon"),
            daysAgo: 5, mealType: .dinner, rating: 4,
            mealNote: DemoText("きのこを追加", "Added mushrooms"),
            logNote: DemoText("バターを少なめでも十分", "Less butter is plenty"),
            photoNames: ["salmon-foil"]
        ),
        DemoEntry(
            dish: DemoText("だし巻き玉子", "Rolled Omelet"),
            daysAgo: 6, mealType: .breakfast, rating: 3,
            logNote: DemoText("巻きが崩れた。火を弱めに", "The roll fell apart. Use lower heat"),
            photoNames: ["dashimaki"]
        ),
        DemoEntry(
            dish: favoriteDish, daysAgo: 18, mealType: .dinner, rating: 4,
            logNote: DemoText("少し味が濃かった", "A bit too salty"),
            photoNames: ["karaage-2"]
        ),
        DemoEntry(
            dish: keemaCurry, daysAgo: 21, mealType: .lunch, rating: 5,
            mealNote: DemoText("作り置きにも良い", "Great for meal prep"),
            logNote: DemoText("クミンを追加したのが正解", "Adding cumin was the right call"),
            photoNames: ["keema-curry-a", "keema-curry-b"]
        ),
        DemoEntry(
            dish: tonjiru, daysAgo: 24, mealType: .dinner, rating: 4,
            logNote: DemoText("根菜を大きめに切る", "Cut the root vegetables into bigger chunks"),
            photoNames: ["tonjiru"]
        ),
        // ホームの「先月の今ごろ」用。1 か月前の日は、月の長さによって 28〜31 日前になる。
        DemoEntry(
            dish: hamburgSteak, daysAgo: 28, mealType: .dinner, rating: 4,
            logNote: DemoText("ソースにきのこを足した", "Added mushrooms to the sauce"),
            photoNames: ["hamburg-steak"]
        ),
        DemoEntry(
            dish: keemaCurry, daysAgo: 30, mealType: .lunch, rating: 4,
            logNote: DemoText("玉ねぎをよく炒めると甘い", "Well-browned onions add sweetness"),
            photoNames: ["keema-curry-a"]
        ),
        DemoEntry(
            dish: tonjiru, daysAgo: 31, mealType: .dinner, rating: 4,
            logNote: DemoText("味噌は火を止めてから", "Stir in the miso off the heat"),
            photoNames: ["tonjiru"]
        ),
        DemoEntry(
            dish: favoriteDish, daysAgo: 46, mealType: .dinner, rating: 3,
            logNote: DemoText("二度揚げを試した", "Tried double-frying"),
            photoNames: ["karaage-1"]
        ),
        DemoEntry(
            dish: hamburgSteak, daysAgo: 83, mealType: .dinner, rating: 5,
            mealNote: DemoText("デミグラスから手作り", "Made the demi-glace from scratch"),
            logNote: DemoText("つなぎを減らして肉感を出した", "Less filler for a meatier bite"),
            photoNames: ["hamburg-steak"]
        ),
        DemoEntry(
            dish: DemoText("ぶり大根", "Simmered Yellowtail and Daikon"),
            daysAgo: 95, mealType: .dinner, rating: 4,
            logNote: DemoText("下茹でを丁寧に", "Parboil the daikon carefully"),
            photoNames: ["buri-daikon"]
        ),
    ]
}
#endif
