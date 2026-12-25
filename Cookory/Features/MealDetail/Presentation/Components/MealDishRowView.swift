import SwiftUI

/// 記録に紐づく料理 1 品。評価とコツはすぐ書け、「作り方」でレシピ欄が開く。
///
/// 別画面に飛ばさないのは、料理名を書いた直後に作り方まで
/// 書き切れるようにするため。保存は画面に 1 つだけのボタンに任せる。
struct MealDishRowView: View {
    let entry: MealDishEntry
    let isExpanded: Bool
    @Bindable var draft: DishRecipeDraft
    @Binding var name: String
    @Binding var rating: DishRating?
    @Binding var tip: String
    let nameMessage: LocalizedStringResource?
    @FocusState.Binding var isEditingText: Bool

    let onToggle: () -> Void
    let onAddLink: () -> Void
    let onRemoveLink: (UUID) -> Void
    let onAddPhotos: ([Data]) -> Void
    let onRemovePhoto: (UUID) -> Void
    let onOpenHistory: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        summary
        VStack(alignment: .leading, spacing: 0) {
            recipeToggle
            if isExpanded {
                // 作り方画面と同じ「見出しはカードの外、中身は白いカード」に
                // 揃える。List の行の中なので Section は使えず、器だけ再現する。
                VStack(alignment: .leading, spacing: 16) {
                    // 打ち間違えた名前をここで直せるようにする。図鑑や過去の
                    // 記録に出る名前もまとめて変わる。
                    RecipeFieldCard(label: L10n.mealDetailDishName) {
                        VStack(alignment: .leading, spacing: 8) {
                            TextField(String(localized: L10n.mealDetailDishName), text: $name)
                                .focused($isEditingText)
                            if let nameMessage { InlineErrorView(message: nameMessage) }
                        }
                    }

                    RecipeFieldCard(label: L10n.recipeIngredients) {
                        TextField(
                            String(localized: L10n.recipeIngredients), text: $draft.ingredients,
                            prompt: Text(L10n.recipeIngredientsExample), axis: .vertical
                        )
                        .lineLimit(3...10)
                        .focused($isEditingText)
                    }

                    RecipeFieldCard(label: L10n.recipeSteps) {
                        TextField(
                            String(localized: L10n.recipeSteps), text: $draft.steps,
                            prompt: Text(L10n.recipeStepsExample), axis: .vertical
                        )
                        .lineLimit(3...12)
                        .focused($isEditingText)
                    }

                    RecipeFieldCard(label: L10n.recipePhotos) {
                        RecipePhotoStrip(
                            photoIDs: draft.photoIDs,
                            onAdd: onAddPhotos,
                            onRemove: onRemovePhoto
                        )
                    }

                    linkCard
                    historyLink
                }
                .padding(.top, 16)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 8) {
            titleLayout {
                Text(entry.dish.name.value).appFont(.title2, weight: .bold)
                Text(L10n.cookOrdinal(entry.ordinal))
                    .appFont(.footnote, weight: .bold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color(.systemGroupedBackground), in: Capsule())
                    .fixedSize()
            }
            .accessibilityElement(children: .combine)

            DishRatingInput(rating: $rating)
                // 星の余白のぶん、名前より内側に見えるのを揃える。
                .padding(.leading, -8)

            RecipeFieldCard(label: L10n.mealDetailTip) {
                TextField(
                    String(localized: L10n.mealDetailTip), text: $tip,
                    prompt: Text(L10n.mealDetailTipExample), axis: .vertical
                )
                .lineLimit(1...6)
                .focused($isEditingText)
            }
        }
        .padding(.vertical, 6)
    }

    /// 大きな文字では横に並べきれず、料理名が 1 文字ずつ折り返す。
    private var titleLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
    }

    private var recipeToggle: some View {
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Label(L10n.recipeTitle, systemImage: "list.bullet.rectangle")
                Spacer(minLength: 8)
                // 閉じても中身があることが分かるようにする。
                if !isExpanded, draft.hasContent {
                    Text(L10n.mealDetailRecipeFilled)
                        .appFont(.footnote)
                        .foregroundStyle(.secondary)
                }
                chevron
            }
            .padding(.vertical, 6)
            // 行のどこを押しても開く。文字とシェブロンの隙間が反応しないと、
            // 狙って突く操作になる。
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.2), value: isExpanded)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        // 開いているかを値として渡す。ヒントは VoiceOver 設定で切れるため、
        // 状態はそれとは別の経路でも伝える。
        .accessibilityValue(Text(isExpanded ? L10n.a11yExpanded : L10n.a11yCollapsed))
        .accessibilityHint(Text(isExpanded ? L10n.a11yCollapseRecipe : L10n.a11yExpandRecipe))
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .appFont(.caption1, weight: .semibold)
            .foregroundStyle(.tertiary)
            // 回転で開閉を示す。別アイコンに差し替えるより位置が安定する。
            .rotationEffect(.degrees(isExpanded ? 90 : 0))
    }

    /// 参考リンク。作り方画面の Section と同じく、欄ごとに区切り線を挟む。
    private var linkCard: some View {
        RecipeFieldCard(label: L10n.recipeLinks) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(draft.links) { link in
                    HStack {
                        Link(destination: link.url) {
                            Label(link.displayName, systemImage: "link")
                                .lineLimit(1)
                                .padding(.vertical, 10)
                                .contentShape(Rectangle())
                        }
                        // 既定のスタイルは List の行全体を押せる範囲にしてしまい、
                        // 空いている所を押しただけで Safari が開く。
                        .buttonStyle(.borderless)
                        Spacer()
                        Button {
                            onRemoveLink(link.id)
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(L10n.recipeLinkRemove(link.displayName)))
                    }
                    Divider()
                }

                TextField("https://…", text: $draft.linkURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .focused($isEditingText)
                    .padding(.vertical, 10)

                Divider()

                TextField(String(localized: L10n.recipeLinkName), text: $draft.linkTitle)
                    .focused($isEditingText)
                    .padding(.vertical, 10)

                Divider()

                Button(action: onAddLink) {
                    Text(L10n.recipeAddLink)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(!draft.canAddLink)
            }
        }
    }

    private var historyLink: some View {
        Button(action: onOpenHistory) {
            HStack(spacing: 4) {
                Text(L10n.mealDetailOpenDish)
                Image(systemName: "arrow.right")
            }
            .appFont(.footnote)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
    }
}
