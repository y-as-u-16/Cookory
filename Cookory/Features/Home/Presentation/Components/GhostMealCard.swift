import SwiftUI

/// 記録が 1 件も無いときに出す枠。
///
/// 架空の料理を描かない。個人の記録アプリで偽の履歴を見せると、
/// 自分の記録との区別がつかない。枠の形だけを薄く示す。
struct GhostMealCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotoShape()
                .fill(.quaternary)
                // iPhone 13 mini でも、記録ボタンの下の広告が下のタブと重ならない大きさ。
                .frame(width: 150, height: 150)
                .overlay {
                    Image(systemName: "camera")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            Capsule().fill(.quaternary).frame(width: 140, height: 16)
            Capsule().fill(.quaternary).frame(width: 90, height: 12)
        }
        .padding(18)
        .overlay {
            RoundedRectangle(cornerRadius: CornerRadius.panel, style: .continuous)
                .strokeBorder(.tertiary, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
        }
    }
}
