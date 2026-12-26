import Foundation

/// どの写真が使われているかの読み取り。記録とレシピの両方をまたぐ。
protocol PhotoReferenceQuery: Sendable {
    /// 食事の記録とレシピが参照している写真の ID をすべて返す。
    ///
    /// 結果に無い写真は消される。読み取れない参照が 1 つでもあれば、
    /// 欠けた結果を返さずに失敗すること。
    func referencedPhotoIDs() async throws -> Set<UUID>

    /// 記録の元になった写真の、写真ライブラリでの識別子をすべて返す。
    func recordedLibraryPhotoIDs() async throws -> Set<String>
}
