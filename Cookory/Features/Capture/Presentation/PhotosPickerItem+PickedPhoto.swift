import PhotosUI
import SwiftUI

extension PhotosPickerItem: PickedPhoto {
    var libraryID: String? { itemIdentifier }

    func loadData() async throws -> Data? {
        try await loadTransferable(type: Data.self)
    }
}
