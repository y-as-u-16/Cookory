import Foundation

/// 写真ライブラリで選ばれた写真。中身は使うときに読む。
protocol PickedPhoto: Sendable {
    /// 端末の写真ライブラリでの識別子。取り込み済みかを見分けるために使う。
    var libraryID: String? { get }

    func loadData() async throws -> Data?
}
