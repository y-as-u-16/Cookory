import SwiftUI

struct MealRowView: View {
    let meal: MealRecord
    var title: String?

    var body: some View {
        DishRowCard(photoID: meal.photoIDs.first) {
            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    Text(title).appFont(.headline).lineLimit(2)
                    occurredAt.appFont(.footnote)
                } else {
                    occurredAt.appFont(.headline)
                }
                if let note = meal.note {
                    Text(note).appFont(.footnote).lineLimit(1)
                }
            }
        }
    }

    private var occurredAt: Text {
        Text(meal.occurredAt, format: .relative(presentation: .named))
    }
}
