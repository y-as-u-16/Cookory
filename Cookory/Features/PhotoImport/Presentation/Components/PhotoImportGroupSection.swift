import SwiftUI

/// 1 件の記録になる写真と、その日付。
struct PhotoImportGroupSection: View {
    let group: PhotoImportGroup
    @Binding var date: Date
    @Binding var isIncluded: Bool
    let isEditable: Bool
    let onSelectMeal: (UUID) -> Void

    private static let plateSize: CGFloat = 72

    var body: some View {
        Section {
            photos
            if case .saved(let mealID) = group.status {
                Button { onSelectMeal(mealID) } label: { savedRow }
                    .foregroundStyle(.primary)
            } else {
                editor
            }
        }
    }

    private var photos: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(group.items) { item in
                    DishPlate(
                        image: item.thumbnail.map { UIImage(cgImage: $0) },
                        size: Self.plateSize,
                        emptyFill: AnyShapeStyle(.quaternary)
                    )
                }
            }
        }
        .scrollIndicators(.hidden)
        .opacity(group.isIncluded ? 1 : 0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(L10n.photoCount(group.items.count)))
    }

    private var savedRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.occurredAt, format: .dateTime.year().month().day()).appFont(.headline)
                Label(L10n.importSaved, systemImage: "checkmark.circle.fill").appFont(.subheadline)
            }
            Spacer()
            Image(systemName: "chevron.forward")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var editor: some View {
        DatePicker(
            String(localized: L10n.importDate), selection: $date,
            in: ...Date(), displayedComponents: .date
        )
        .disabled(!isEditable || !group.isIncluded)
        if group.isDateUnknown {
            Label(L10n.importDateUnknown, systemImage: "calendar.badge.exclamationmark")
                .appFont(.footnote)
                .foregroundStyle(.secondary)
        }
        if group.status == .failed {
            InlineErrorView(message: L10n.importFailed)
        }
        Toggle(String(localized: L10n.importInclude), isOn: $isIncluded)
            .disabled(!isEditable)
    }
}
