import XCTest

/// App Store 掲載用スクリーンショットを撮る。
///
/// デモデータは `-seedDemoData` でアプリ側が投入する。撮った画像は xcresult の
/// 添付として持ち帰る。端末の準備から取り出しまでは
/// `tools/appstore/capture-screenshots.sh` が行う。
///
/// 添付の名前は画面の名前にする。掲載する順番は compose-screenshots.swift が決める。
final class ScreenshotTests: XCTestCase {
    private static let launchTimeout: TimeInterval = 60
    private static let timeout: TimeInterval = 15
    /// 写真の読み込みと画面遷移の動きが終わるまでの時間。どちらも外から検出できない。
    private static let settleTime: TimeInterval = 2.5
    private static let notificationTimeout: TimeInterval = 30

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [DemoDataLaunchArgument]
        app.launch()
        XCTAssertTrue(
            element("recentMealRow").waitForExistence(timeout: Self.launchTimeout),
            "デモデータの入ったホームが出ない"
        )
        settle()
    }

    func testCaptureAll() throws {
        try capture(named: "home")

        element("recentMealRow").tap()
        XCTAssertTrue(
            element("recentMealRow").waitForNonExistence(timeout: Self.timeout),
            "記録の詳細へ遷移していない"
        )
        settle()
        try capture(named: "meal-detail")

        openTab(at: 1)
        try capture(named: "calendar")

        openTab(at: 2)
        let favorite = app.buttons.matching(identifier: "cookbookRow").firstMatch
        XCTAssertTrue(favorite.waitForExistence(timeout: Self.timeout), "図鑑のカードが見つからない")
        try capture(named: "cookbook")

        favorite.tap()
        // 戻るボタンやナビゲーションバーは図鑑にもあり、遷移の失敗を検出できない。
        XCTAssertTrue(
            element("dishCookCount").waitForExistence(timeout: Self.timeout),
            "料理の詳細へ遷移していない"
        )
        settle()
        try capture(named: "dish-history")
    }

    // MARK: - 部品

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func openTab(at index: Int) {
        let tab = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(tab.waitForExistence(timeout: Self.timeout), "\(index + 1) 個目のタブが無い")
        tab.tap()
        settle()
    }

    private func settle() {
        Thread.sleep(forTimeInterval: Self.settleTime)
    }

    private func capture(named name: String) throws {
        try waitForNotificationToDisappear()
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 消去した直後の端末では、OS のお知らせが画面の上に出て写り込むことがある。
    private func waitForNotificationToDisappear() throws {
        let banner = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            .descendants(matching: .any)
            .matching(identifier: "NotificationShortLookView").firstMatch
        guard banner.exists else { return }
        XCTAssertTrue(
            banner.waitForNonExistence(timeout: Self.notificationTimeout), "OS のお知らせが消えない"
        )
        settle()
    }
}

/// アプリ側の DemoDataSeeder.launchArgument と揃える。
/// UI テストからはアプリのモジュールを import できないため定数を置く。
private let DemoDataLaunchArgument = "-seedDemoData"
