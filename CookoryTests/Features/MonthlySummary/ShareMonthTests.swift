import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Cookory

@MainActor
struct ShareMonthTests {
    private let storage = InMemoryImageStorage()
    private let query = StubCalendarMealQuery()
    private let month = Calendar.current.startOfMonth(for: Date(timeIntervalSince1970: 1_700_000_000))

    private func makeViewModel() -> MonthlySummaryViewModel {
        MonthlySummaryViewModel(
            month: month,
            getMonthlySummary: GetMonthlySummaryUseCase(query: query),
            shareMonth: ShareMonthUseCase(imageStorage: storage)
        )
    }

    private func record(_ count: Int, dishNames: [String] = []) async throws {
        var meals: [MealRecord] = []
        for _ in 0..<count {
            let asset = try await storage.save(TestPhoto.jpeg())
            meals.append(MealRecord(occurredAt: month, photoIDs: [asset.id]))
        }
        query.setMeals(meals, on: month, dishNames: dishNames)
    }

    private func size(of data: Data) throws -> [Int] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return [image.width, image.height]
    }

    @Test(arguments: [1, 2, 4, 5, 9, 60])
    func 何件の月でも画像にできる(count: Int) async throws {
        try await record(count, dishNames: [String(repeating: "あ", count: DishName.maxLength)])
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.prepareShare(locale: Locale(identifier: "ja_JP"))

        #expect(try size(of: try #require(viewModel.shareImage?.data)) == [1080, 1920])
        #expect(viewModel.shareError == nil)
    }

    @Test func 記録の無い月は共有できない() async {
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.prepareShare(locale: .current)

        #expect(!viewModel.canShare)
        #expect(viewModel.shareImage == nil)
    }

    @Test func 写真が読めなくても言葉だけで共有できる() async throws {
        try await record(3)
        storage.setError(.imageStorageFailed)
        let viewModel = makeViewModel()
        await viewModel.load()

        await viewModel.prepareShare(locale: .current)

        #expect(viewModel.shareImage != nil)
    }

    @Test func 月を読めなければ知らせ読めれば戻る() async throws {
        try await record(1)
        query.setError(.persistenceFailed)
        let viewModel = makeViewModel()
        await viewModel.load()
        #expect(viewModel.state == .failed(L10n.errorLoad))
        #expect(!viewModel.canShare)

        query.setError(nil)
        await viewModel.load()
        #expect(viewModel.summary?.mealCount == 1)
    }

    @Test func 料理名の無い月は日数だけを伝える() throws {
        let unnamed = MonthlySummary(
            month: month, meals: [CalendarMeal(meal: MealRecord(occurredAt: month), dishNames: [])],
            calendar: .current
        )
        let named = MonthlySummary(
            month: month, meals: [CalendarMeal(meal: MealRecord(occurredAt: month), dishNames: ["唐揚げ"])],
            calendar: .current
        )

        #expect(ShareMonthUseCase.headline(for: unnamed).key == L10n.monthDays(1).key)
        #expect(ShareMonthUseCase.headline(for: named).key == L10n.monthDaysAndDishes(1, 1).key)
    }

    @Test func 日数と種類数を取り違えない() {
        let meals = [("唐揚げ", 0), ("カレー", 0), ("味噌汁", 1), ("サラダ", 1), ("豚汁", 1)].map { name, day in
            CalendarMeal(meal: MealRecord(occurredAt: month.addingTimeInterval(Double(day) * 86_400)), dishNames: [name])
        }
        var text = ShareMonthUseCase.headline(for: MonthlySummary(month: month, meals: meals, calendar: .current))
        text.locale = Locale(identifier: "ja_JP")

        #expect(String(localized: text) == "2日、5種類の料理を作りました")
    }

    @Test func 長い料理名でも回数まで2行に収まる() {
        let name = MonthShareImageRenderer.fittedDishName(String(repeating: "漢", count: DishName.maxLength))
        var text = L10n.monthTopDish(name, 12)

        #expect(name.hasSuffix("…"))
        for language in ["ja_JP", "en_US"] {
            text.locale = Locale(identifier: language)
            let lines = ShareCanvas.lineCount(
                String(localized: text), width: ShareCanvas.contentWidth, size: 44, isBold: false
            )
            #expect(lines <= 2)
        }
    }

    /// 写真が安全域の外や文字の上に重ならず、枚数ぶん描かれているか。
    @Test(arguments: [1, 3, 9])
    func 写真を枚数ぶん安全域の中に描く(count: Int) throws {
        let data = try MonthShareImageRenderer().render(MonthShareImageRenderer.Content(
            month: "2026年9月", headline: "9日、7種類の料理を作りました", topDish: "いちばん作ったのは「唐揚げ」（3回）",
            photos: Array(repeating: TestPhoto.jpeg(), count: count)
        ))
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var plateArea = 0
        var painted = Set<Int>()
        for y in 0..<height {
            for x in 0..<width {
                let index = (y * width + x) * 4
                if abs(Int(pixels[index]) - 204) < 12, abs(Int(pixels[index + 1]) - 102) < 12,
                   abs(Int(pixels[index + 2]) - 51) < 12 { plateArea += 1 }
                if pixels[index] != pixels[0] || pixels[index + 1] != pixels[1] { painted.insert(y) }
            }
        }
        let radius = Double(MonthShareImageRenderer.plateSize(count: count)) / 2
        let expected = Double(count) * .pi * radius * radius

        #expect(abs(Double(plateArea) - expected) < expected * 0.03)
        #expect(try #require(painted.min()) >= Int(ShareCanvas.safeTop))
        #expect(try #require(painted.max()) < height - Int(ShareCanvas.safeBottom))
    }

    @Test func 写真の段の分け方() {
        #expect(MonthShareImageRenderer.rows(count: 0) == [0..<1])
        #expect(MonthShareImageRenderer.rows(count: 1) == [0..<1])
        #expect(MonthShareImageRenderer.rows(count: 3) == [0..<2, 2..<3])
        #expect(MonthShareImageRenderer.rows(count: 5) == [0..<3, 3..<5])
        #expect(MonthShareImageRenderer.rows(count: 9) == [0..<3, 3..<6, 6..<9])
    }
}
