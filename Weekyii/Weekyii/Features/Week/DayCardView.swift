import SwiftUI

struct DayCardView: View {
    let day: DayModel
    @Environment(\.themeSkin) private var skin

    var body: some View {
        let content = VStack(alignment: .leading, spacing: 6) {
            Text(day.dayOfWeek)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(day.date, format: Date.FormatStyle().month().day())
                .font(.headline)
            StatusBadge(status: day.status)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)

        if let card = skin.card {
            content.themedSurface(card)
        } else {
            content
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: WeekRadius.scaled(12), style: .continuous))
        }
    }
}
