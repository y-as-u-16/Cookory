import Foundation
@testable import Cookory

@MainActor
final class StubPhotoReferenceQuery: PhotoReferenceQuery {
    var libraryIDs: Set<String> = []
    var error: DomainError?

    func referencedPhotoIDs() async throws -> Set<UUID> { [] }

    func recordedLibraryPhotoIDs() async throws -> Set<String> {
        if let error { throw error }
        return libraryIDs
    }
}
