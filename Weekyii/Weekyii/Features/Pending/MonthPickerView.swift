import SwiftUI

enum MonthRestriction {
    case none       // 无限制
    case pastOnly   // 只能看过去和当前月份（用于「过去」视图）
    case futureOnly // 只能看未来和当前月份（用于「未来」视图）
}

enum MonthPickerPresentation {
    case card
    case integrated
}

struct MonthPickerView: View {
    @Binding var month: Date
    var restriction: MonthRestriction = .none
    var presentation: MonthPickerPresentation = .card
    var titleColor: Color? = nil
    var controlColor: Color? = nil
    var showsButtonBackground: Bool = true
    @Environment(\.themeSkin) private var skin
    private let calendar = Calendar(identifier: .iso8601)
    
    // 当前月份的第一天（用于比较）
    private var currentMonthStart: Date {
        let components = calendar.dateComponents([.year, .month], from: Date())
        return calendar.date(from: components) ?? Date()
    }
    
    // 选中月份的第一天
    private var selectedMonthStart: Date {
        let components = calendar.dateComponents([.year, .month], from: month)
        return calendar.date(from: components) ?? month
    }
    
    // 是否可以往前（更早的月份）
    private var canGoPrevious: Bool {
        switch restriction {
        case .none, .pastOnly:
            return true
        case .futureOnly:
            // 未来视图：不能往前于当前月份
            return selectedMonthStart > currentMonthStart
        }
    }
    
    // 是否可以往后（更晚的月份）
    private var canGoNext: Bool {
        switch restriction {
        case .none, .futureOnly:
            return true
        case .pastOnly:
            // 过去视图：不能往后于当前月份
            return selectedMonthStart < currentMonthStart
        }
    }

    private var buttonCornerRadius: CGFloat {
        if let card = skin.card, card.cornerRadius <= 6 {
            return card.cornerRadius
        }
        return 18
    }

    var body: some View {
        let resolvedTitleColor = titleColor ?? Color.textPrimary
        let resolvedControlColor = controlColor ?? Color.weekyiiPrimary
        let buttonFill = (presentation == .integrated && showsButtonBackground)
            ? Color.backgroundSecondary.opacity(0.72)
            : Color.clear

        let content = HStack(spacing: 16) {
            Button(action: { month = previousMonth(from: month) }) {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(resolvedControlColor)
                    .frame(width: 36, height: 36)
                    .background(
                        buttonFill,
                        in: RoundedRectangle(cornerRadius: buttonCornerRadius, style: .continuous)
                    )
            }
            .disabled(!canGoPrevious)
            .opacity(canGoPrevious ? 1 : 0.42)

            Text(month, format: Date.FormatStyle().year().month())
                .font(presentation == .integrated ? .titleMedium.weight(.bold) : .headline)
                .foregroundStyle(resolvedTitleColor)
                .frame(maxWidth: .infinity)
                // 文字内容切换时保持视觉稳定，不触发跨帧 fade
                .contentTransition(.identity)
                .animation(.none, value: month)

            Button(action: { month = nextMonth(from: month) }) {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(resolvedControlColor)
                    .frame(width: 36, height: 36)
                    .background(
                        buttonFill,
                        in: RoundedRectangle(cornerRadius: buttonCornerRadius, style: .continuous)
                    )
            }
            .accessibilityIdentifier("monthPickerNextButton")
            .disabled(!canGoNext)
            .opacity(canGoNext ? 1 : 0.42)
        }
        .padding(presentation == .integrated ? 0 : 12)

        if presentation == .card, let card = skin.card {
            content.themedSurface(card)
        } else {
            // ultraThinMaterial 在内容变化时会重新合成 blur 层导致闪烁；
            // 改用静态背景色，视觉效果相同但不触发 vibrancy 重采样。
            content
                .background(presentation == .integrated ? Color.clear : Color.backgroundSecondary)
                .clipShape(.rect(cornerRadius: WeekRadius.medium))
        }
    }

    private func previousMonth(from date: Date) -> Date {
        calendar.date(byAdding: .month, value: -1, to: date) ?? date
    }

    private func nextMonth(from date: Date) -> Date {
        calendar.date(byAdding: .month, value: 1, to: date) ?? date
    }
}
