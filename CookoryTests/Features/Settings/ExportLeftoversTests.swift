import Foundation
import Testing
@testable import Cookory

/// 前回までの起動で残った書き出しファイルの片付け。
struct ExportLeftoversTests {
    private let fileManager = FileManager.default

    private func makeDirectory() throws -> URL {
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("ExportLeftoversTests-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeFile(_ name: String, in directory: URL, createdAt: Date) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try Data("x".utf8).write(to: url)
        try fileManager.setAttributes([.creationDate: createdAt], ofItemAtPath: url.path)
        return url
    }

    @Test func 起動前に作られたZIPと作業用ファイルを消す() throws {
        let directory = try makeDirectory()
        defer { try? fileManager.removeItem(at: directory) }
        let launch = Date()
        let old = launch.addingTimeInterval(-60)
        let leftovers = [
            try makeFile("CookoryExport-A.zip", in: directory, createdAt: old),
            try makeFile("CookoryExport-B", in: directory, createdAt: old),
            try makeFile("CookoryArchive-C.zip", in: directory, createdAt: old),
        ]

        ExportDataUseCase.removeLeftovers(createdBefore: launch, in: directory)

        for file in leftovers {
            #expect(!fileManager.fileExists(atPath: file.path))
        }
    }

    @Test func 起動後の書き出しと無関係なファイルは残す() throws {
        let directory = try makeDirectory()
        defer { try? fileManager.removeItem(at: directory) }
        let launch = Date()
        let current = try makeFile(
            "CookoryExport-A.zip", in: directory, createdAt: launch.addingTimeInterval(60)
        )
        let unrelated = try makeFile(
            "Other.zip", in: directory, createdAt: launch.addingTimeInterval(-60)
        )

        ExportDataUseCase.removeLeftovers(createdBefore: launch, in: directory)

        #expect(fileManager.fileExists(atPath: current.path))
        #expect(fileManager.fileExists(atPath: unrelated.path))
    }

    /// 名前の規則が変わって片付けの対象から外れないようにする。
    @Test func 実際に書き出したZIPも対象になる() async throws {
        let archive = try await ExportDataUseCase(
            mealRepository: InMemoryMealRecordRepository(),
            dishRepository: InMemoryDishRepository(),
            imageStorage: InMemoryImageStorage()
        ).execute().archive
        let directory = try makeDirectory()
        defer { try? fileManager.removeItem(at: directory) }
        let moved = directory.appendingPathComponent(archive.lastPathComponent)
        try fileManager.moveItem(at: archive, to: moved)

        ExportDataUseCase.removeLeftovers(createdBefore: Date().addingTimeInterval(60), in: directory)

        #expect(!fileManager.fileExists(atPath: moved.path))
    }
}
