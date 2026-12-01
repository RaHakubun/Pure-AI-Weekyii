import SwiftUI
import SwiftData

// MARK: - WeekStatCard - 周统计卡片

struct WeekStatCard: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.themeSkin) private var skin
    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("Md")
        return formatter
    }()

    private let weekId: String
    private let startDate: Date
    private let endDate: Date

    init(week: WeekModel) {
        // Capture immutable snapshot values only.
        self.weekId = week.weekId
        self.startDate = week.startDate
        self.endDate = week.endDate
    }
    
    var body: some View {
        let completedCount = completedDaysCount
        let completionRate = Double(completedCount) / 7.0

        if skin.isQuenya {
            quenyaBody(completedCount: completedCount, completionRate: completionRate)
        } else {
            WeekCard {
                VStack(alignment: .leading, spacing: WeekSpacing.md) {
                    // 日期范围
                    HStack {
                        CatCoveredSymbol(systemName: "calendar", pointSize: 17)
                            .font(.body)
                            .foregroundColor(.weekyiiPrimary)
                        Text(formatDateRange())
                            .font(.titleSmall)
                            .foregroundColor(.textPrimary)
                    }
                    
                    // 完成进度
                    HStack {
                        VStack(alignment: .leading, spacing: WeekSpacing.xs) {
                            Text(String(localized: "week.completed_days"))
                                .font(.caption)
                                .foregroundColor(.textSecondary)
                            Text("\(completedCount)/7")
                                .font(.titleMedium)
                                .foregroundColor(.accentGreen)
                        }

                        Spacer()

                        // 进度条
                        VStack(alignment: .trailing, spacing: WeekSpacing.xs) {
                            Text("\(Int(completionRate * 100))%")
                                .font(.captionBold)
                                .foregroundColor(.weekyiiPrimary)
                            ProgressBar(progress: completionRate, height: 8)
                                .frame(width: 120)
                        }
                    }
                }
            }
        }
    }

    private func quenyaBody(completedCount: Int, completionRate: Double) -> some View {
        let ivory = Color(hex: "#F8EEDB")
        let gold = Color(hex: "#E9CA8D")
        let muted = Color(hex: "#C5B29A")
        let dimStar = Color(hex: "#6A6258")

        return VStack(alignment: .leading, spacing: WeekSpacing.md) {
            HStack(spacing: WeekSpacing.xs) {
                LotrGlyphView(glyph: .map)
                    .frame(width: 16, height: 16)
                    .foregroundStyle(gold)
                Text(formatDateRange())
                    .font(.titleSmall)
                    .foregroundStyle(ivory)
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "week.completed_days"))
                        .font(.caption2)
                        .foregroundStyle(muted)
                    Text("\(completedCount)/7")
                        .font(.titleMedium.weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(gold)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 6) {
                    Text("\(Int(completionRate * 100))%")
                        .font(.captionBold)
                        .monospacedDigit()
                        .foregroundStyle(ivory)

                    HStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { index in
                            let lit = index < completedCount
                            Image(systemName: "star.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(lit ? gold : dimStar.opacity(0.45))
                                .shadow(color: lit ? gold.opacity(0.45) : .clear, radius: lit ? 3 : 0)
                        }
                    }
                    .accessibilityHidden(true)
                }
            }
        }
        .weekPadding(WeekSpacing.lg)
        .quenyaRealmSurface(.gondor, cornerRadius: skin.card?.cornerRadius ?? 16)
    }
    
    private var completedDaysCount: Int {
        let descriptor = FetchDescriptor<DayModel>(
            predicate: #Predicate { day in
                day.date >= startDate &&
                day.date <= endDate
            }
        )
        let days = (try? modelContext.fetch(descriptor)) ?? []
        return days.reduce(0) { partial, day in
            partial + (day.status == .completed ? 1 : 0)
        }
    }
    
    private func formatDateRange() -> String {
        let start = Self.monthDayFormatter.string(from: startDate)
        let end = Self.monthDayFormatter.string(from: endDate)
        
        return "\(start) - \(end)"
    }
}

// MARK: - Preview

#Preview {
    let calendar = Calendar.current
    let today = Date()
    let startDate = calendar.date(byAdding: .day, value: -3, to: today)!
    let endDate = calendar.date(byAdding: .day, value: 3, to: today)!
    
    WeekStatCard(week: WeekModel(weekId: "2026-W05", startDate: startDate, endDate: endDate, status: .pending))
        .padding()
        .background(Color.backgroundPrimary)
}
