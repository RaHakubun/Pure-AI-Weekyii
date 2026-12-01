import SwiftUI

// MARK: - KillTimeSlider

/// 带上下刻度尺的自定义时间滑动条。
/// 刻度高度与透明度随焦点（thumb 位置）连续渐变：越近越高越深，越远越矮越淡。
struct KillTimeSlider: View {

    /// 当前值（分钟数，0…1439）
    let value: Double
    /// 可选最小值（分钟数）
    let lowerBound: Double
    /// 可选最大值（分钟数），通常为 23×60+59
    let upperBound: Double
    let onChange: (Double) -> Void
    var onEditingChanged: ((Bool) -> Void)? = nil
    /// 当前火焰紧迫度（0…1），用于猫猫主题与环境火焰互动
    var fireIntensity: Double = KillTimeFlameBackground.minimumVisualIntensity
    var animationsActive: Bool = true

    @Environment(\.themeSkin) private var skin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: Layout

    static let layoutThumbDiameter: CGFloat = 18
    static let layoutTopRulerHeight: CGFloat = 20
    static let layoutCatTopStageHeight: CGFloat = 68
    /// Vertical centre of the track, measured from the slider's top edge.
    static var trackCenterY: CGFloat { layoutTopRulerHeight + layoutThumbDiameter / 2 }
    static func trackCenterY(isCat: Bool) -> CGFloat {
        (isCat ? layoutCatTopStageHeight : layoutTopRulerHeight) + layoutThumbDiameter / 2
    }

    private let thumbDiameter: CGFloat = KillTimeSlider.layoutThumbDiameter
    private let trackHeight: CGFloat = 4
    private var topRulerHeight: CGFloat {
        skin.glyphs == .cat ? KillTimeSlider.layoutCatTopStageHeight : KillTimeSlider.layoutTopRulerHeight
    }
    private let bottomRulerHeight: CGFloat = 32   // 多留空间给时间标签

    // MARK: State

    /// 拖动开始时冻结下界，防止 lowerBound 随 value 变化而抖动
    @State private var frozenLowerBound: Double? = nil
    @State private var isDragging = false
    /// 猫猫交互状态：朝向、步频相位与抚摸反馈
    @State private var catFacingRight = false
    @State private var catStrideDistance: CGFloat = 0
    @State private var lastDragX: CGFloat? = nil
    @State private var catPettedUntil: Date = .distantPast
    @State private var catPetCount: Int = 0

    // MARK: Helpers

    private var effectiveLowerBound: Double {
        frozenLowerBound ?? lowerBound
    }

    private var displayValue: Double {
        let lb = effectiveLowerBound
        return min(max(value, lb), upperBound)
    }

    /// Track thickness follows the active theme. `.classic` scales by 1.0, so the
    /// ten original themes keep the 4pt track they have always had.
    private var themedTrackHeight: CGFloat {
        // 猫猫：一条软乎乎的 10 pt 橘色轨道。
        if skin.glyphs == .cat { return 10 }
        // 魔戒：6 pt 古金轨道。
        if skin.glyphs == .lotr { return 6 }
        return WeekTheme.activeTheme.visualStyle.barThickness(trackHeight)
    }

    private var themedTrackCornerRadius: CGFloat {
        if skin.glyphs == .cat { return 5 }
        if skin.glyphs == .lotr { return 3 }
        return WeekTheme.activeTheme.visualStyle.barCornerRadius(for: themedTrackHeight)
    }

    private var trackFill: AnyShapeStyle {
        if skin.glyphs == .cat {
            return AnyShapeStyle(
                LinearGradient(
                    colors: [Color.weekyiiPrimaryLight, Color.weekyiiPrimary],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        return AnyShapeStyle(Color.weekyiiPrimary)
    }

    // MARK: Body

    var body: some View {
        GeometryReader { proxy in
            let totalWidth  = proxy.size.width
            let thumbRadius = thumbDiameter / 2
            let trackWidth  = max(1, totalWidth - thumbDiameter)

            let lb    = effectiveLowerBound
            let range = max(1.0, upperBound - lb)
            let ratio = CGFloat((displayValue - lb) / range)
            let thumbCenterX = thumbRadius + ratio * trackWidth

            VStack(spacing: 0) {
                // 上方刻度尺 + 猫猫交互舞台
                ZStack(alignment: .bottomLeading) {
                    KillTimeRuler(
                        currentMinutes: displayValue,
                        lowerBound: lb,
                        upperBound: upperBound,
                        thumbRadius: thumbRadius,
                        trackWidth: trackWidth,
                        isAbove: true
                    )
                    .frame(height: KillTimeSlider.layoutTopRulerHeight)
                    .allowsHitTesting(false)

                    if skin.glyphs == .cat {
                        let catWidth: CGFloat = 112
                        let clampedCatX = min(max(thumbCenterX, catWidth * 0.44), max(catWidth * 0.44, totalWidth - catWidth * 0.44))
                        KillTimeSliderCatView(
                            fireIntensity: fireIntensity,
                            isDragging: isDragging,
                            facingRight: catFacingRight,
                            strideDistance: catStrideDistance,
                            pettedUntil: catPettedUntil,
                            petCount: catPetCount,
                            animationsActive: animationsActive && !reduceMotion,
                            isDark: colorScheme == .dark
                        )
                        .frame(width: catWidth, height: KillTimeSlider.layoutCatTopStageHeight)
                        .offset(x: clampedCatX - catWidth * 0.5, y: 4)
                        .animation(.interactiveSpring(response: 0.24, dampingFraction: 0.78), value: clampedCatX)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            petCat()
                        }
                        .accessibilityHidden(true)
                    }
                }
                .frame(height: topRulerHeight, alignment: .bottom)

                // 轨道 + 滑块（手势区限定在轨道与下方刻度尺，不与轻拍猫猫冲突）
                VStack(spacing: 0) {
                    trackRow(thumbCenterX: thumbCenterX, thumbRadius: thumbRadius)
                        .frame(height: thumbDiameter)

                    // 下方刻度尺（刻度线向上生长 + 整点标签）
                    KillTimeRuler(
                        currentMinutes: displayValue,
                        lowerBound: lb,
                        upperBound: upperBound,
                        thumbRadius: thumbRadius,
                        trackWidth: trackWidth,
                        isAbove: false
                    )
                    .frame(height: bottomRulerHeight)
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(makeGesture(thumbRadius: thumbRadius, trackWidth: trackWidth))
            }
        }
        .frame(height: topRulerHeight + thumbDiameter + bottomRulerHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "killtime.title"))
        .accessibilityValue(String(format: "%02d:%02d", Int(displayValue) / 60, Int(displayValue) % 60))
        .accessibilityIdentifier("killTimeSlider")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(min(displayValue + 15, upperBound))
            case .decrement: onChange(max(displayValue - 15, effectiveLowerBound))
            @unknown default: break
            }
        }
    }

    // MARK: - Track Row

    @ViewBuilder
    private func trackRow(thumbCenterX: CGFloat, thumbRadius: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            // 背景轨道
            RoundedRectangle(cornerRadius: themedTrackCornerRadius)
                .fill(skin.glyphs == .cat ? Color.backgroundTertiary : Color.secondary.opacity(0.2))
                .frame(height: themedTrackHeight)
                .padding(.horizontal, thumbRadius)

            // 进度填充（从轨道起点到 thumb 中心）
            RoundedRectangle(cornerRadius: themedTrackCornerRadius)
                .fill(trackFill)
                .frame(width: max(0, thumbCenterX - thumbRadius), height: themedTrackHeight)
                .offset(x: thumbRadius)

            // 滑块：scaleEffect 必须在 offset 之前，否则缩放会放大水平偏移导致猫爪偏离进度条
            thumb
                .frame(width: thumbDiameter, height: thumbDiameter)
                .scaleEffect(isDragging ? 1.12 : 1.0)
                .animation(.spring(response: 0.2, dampingFraction: 0.7), value: isDragging)
                .offset(x: thumbCenterX - thumbRadius)
        }
    }

    /// 魔戒：滑块是一枚古金圆环；其他主题保持白色圆点。
    @ViewBuilder
    private var thumb: some View {
        if skin.glyphs == .cat {
            // 猫猫：一只白色肉垫爪，橘色描边，粉色肉球。
            ZStack {
                Circle()
                    .fill(Color.white)
                Circle()
                    .strokeBorder(Color.weekyiiPrimary, lineWidth: 2)
                ToeBeansShape()
                    .fill(Color(hex: "#F2A7A0"))
                    .padding(thumbDiameter * 0.22)
            }
            .shadow(color: .black.opacity(isDragging ? 0.22 : 0.14), radius: isDragging ? 4 : 2, x: 0, y: 1)
        } else if skin.glyphs == .lotr {
            // 玄铁与古金：卡片色戒心 + 一圈哑光古金。
            ZStack {
                Circle()
                    .fill(Color.backgroundSecondary)
                Circle()
                    .strokeBorder(Color.weekyiiPrimary, lineWidth: 3.5)
            }
            .shadow(color: .black.opacity(isDragging ? 0.22 : 0.12), radius: isDragging ? 3 : 1.5, x: 0, y: 1)
        } else {
            Circle()
                .fill(Color.white)
                .shadow(
                    color: .black.opacity(isDragging ? 0.22 : 0.15),
                    radius: isDragging ? 5 : 3,
                    x: 0, y: 1
                )
                .overlay(Circle().stroke(Color.secondary.opacity(0.12), lineWidth: 0.5))
        }
    }

    // MARK: - Gesture

    private func petCat() {
        catPetCount += 1
        catPettedUntil = Date().addingTimeInterval(1.45)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func makeGesture(thumbRadius: CGFloat, trackWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                if !isDragging {
                    isDragging = true
                    frozenLowerBound = lowerBound
                    lastDragX = drag.location.x
                    onEditingChanged?(true)
                }
                if let prevX = lastDragX {
                    let dx = drag.location.x - prevX
                    if abs(dx) > 0.6 {
                        catFacingRight = dx > 0
                        catStrideDistance += abs(dx)
                    }
                }
                lastDragX = drag.location.x

                let lb       = frozenLowerBound ?? lowerBound
                let rawRatio = Double((drag.location.x - thumbRadius) / trackWidth)
                let newValue = lb + rawRatio * (upperBound - lb)
                onChange(min(max(newValue, lb), upperBound))
            }
            .onEnded { _ in
                isDragging = false
                frozenLowerBound = nil
                lastDragX = nil
                onEditingChanged?(false)
            }
    }
}

// MARK: - KillTimeRuler

/// Canvas 刻度尺，上下两用。
/// 每根刻度线的高度与透明度由其与 thumb 的距离决定，形成随 thumb 移动的焦点渐变效果。
private struct KillTimeRuler: View {

    let currentMinutes: Double
    let lowerBound: Double
    let upperBound: Double
    let thumbRadius: CGFloat
    let trackWidth: CGFloat
    /// true = 刻度从底部向上生长（上方尺）；false = 从顶部向下生长（下方尺）
    let isAbove: Bool

    // MARK: Tick Config

    private struct TickLevel {
        let interval: Int       // 分钟间隔（5 / 15 / 30 / 60）
        let baseH: CGFloat      // 远离焦点时的基础高度
        let extraH: CGFloat     // 焦点中心的额外增量
        let baseAlpha: Double   // 远离焦点时的透明度
        let peakAlpha: Double   // 焦点中心的透明度
        let strokeWidth: CGFloat
        /// 每级独立的焦点衰减窗口（越小的刻度窗口越窄，仅在 thumb 附近出现）
        let focusWindow: Double
    }

    private static let levels: [TickLevel] = [
        TickLevel(interval:  5, baseH: 1.5, extraH: 3.5, baseAlpha: 0.00, peakAlpha: 0.35, strokeWidth: 0.6,  focusWindow: 18.0),
        TickLevel(interval: 15, baseH: 2.0, extraH: 5.0, baseAlpha: 0.05, peakAlpha: 0.52, strokeWidth: 0.75, focusWindow: 38.0),
        TickLevel(interval: 30, baseH: 2.5, extraH: 7.0, baseAlpha: 0.09, peakAlpha: 0.68, strokeWidth: 1.0,  focusWindow: 62.0),
        TickLevel(interval: 60, baseH: 3.0, extraH: 12.0, baseAlpha: 0.13, peakAlpha: 0.92, strokeWidth: 1.0,  focusWindow: 88.0),
    ]

    // MARK: Body

    var body: some View {
        Canvas { context, size in
            let range = upperBound - lowerBound
            guard range > 0, trackWidth > 0 else { return }

            // 以 5 分钟为步长遍历所有刻度（细密度基础）
            let step   = 5
            let startM = (Int(lowerBound) / step) * step
            let endM   = ((Int(ceil(upperBound)) / step) + 1) * step

            var m = startM
            while m <= endM {
                let mD = Double(m)
                guard mD >= lowerBound, mD <= upperBound else { m += step; continue }

                // 按间隔选取刻度级别（优先取最高级）
                let level: TickLevel
                if      m % 60 == 0 { level = Self.levels[3] }
                else if m % 30 == 0 { level = Self.levels[2] }
                else if m % 15 == 0 { level = Self.levels[1] }
                else                { level = Self.levels[0] }

                // X 坐标：与 Slider 轨道完全对齐（thumbRadius 为轨道起点偏移）
                let ratio = CGFloat((mD - lowerBound) / range)
                let x     = thumbRadius + ratio * trackWidth

                // 各级独立焦点窗口 + 三次方衰减，小间隔刻度仅在 thumb 附近浮现
                let t         = max(0.0, 1.0 - abs(mD - currentMinutes) / level.focusWindow)
                let proximity = t * t * t

                let tickH = level.baseH  + CGFloat(proximity) * level.extraH
                let alpha = level.baseAlpha + proximity * (level.peakAlpha - level.baseAlpha)

                // 绘制刻度线
                let y0: CGFloat = isAbove ? size.height : 0
                let y1: CGFloat = isAbove ? size.height - tickH : tickH

                var path = Path()
                path.move(to: CGPoint(x: x, y: y0))
                path.addLine(to: CGPoint(x: x, y: y1))
                context.stroke(path, with: .color(Color.secondary.opacity(alpha)), lineWidth: level.strokeWidth)

                // 整点时间标签（仅下方刻度尺）
                if !isAbove, m % 60 == 0 {
                    drawHourLabel(
                        context: context,
                        hour: m / 60,
                        x: x,
                        yTop: tickH + 3,
                        alpha: alpha * 0.85,
                        canvasWidth: size.width
                    )
                }

                m += step
            }
        }
    }

    // MARK: - Label Drawing

    private func drawHourLabel(
        context: GraphicsContext,
        hour: Int,
        x: CGFloat,
        yTop: CGFloat,
        alpha: Double,
        canvasWidth: CGFloat
    ) {
        // 边缘处调整对齐方向，防止文字被裁剪
        let anchor: UnitPoint
        if x < thumbRadius + 18 {
            anchor = .topLeading
        } else if x > thumbRadius + trackWidth - 18 {
            anchor = .topTrailing
        } else {
            anchor = .top
        }

        context.draw(
            Text(String(format: "%d:00", hour))
                .font(.system(size: 9, weight: .regular, design: .monospaced))
                .foregroundStyle(Color.secondary.opacity(alpha)),
            at: CGPoint(x: x, y: yTop),
            anchor: anchor
        )
    }
}

// MARK: - Preview

#Preview {
    struct PreviewWrapper: View {
        @State var minutes: Double = 21 * 60 + 30
        var body: some View {
            VStack(spacing: WeekSpacing.lg) {
                WeekCard {
                    VStack(alignment: .leading, spacing: WeekSpacing.sm) {
                        Text(String(format: "%02d:%02d", Int(minutes) / 60, Int(minutes) % 60))
                            .font(.titleLarge)
                            .monospacedDigit()
                        KillTimeSlider(
                            value: minutes,
                            lowerBound: 18 * 60,
                            upperBound: 23 * 60 + 59,
                            onChange: { minutes = $0 }
                        )
                    }
                }
            }
            .padding()
            .background(Color.backgroundPrimary)
        }
    }
    return PreviewWrapper()
}

/// Four small toe beans over one heel pad, for the cat slider thumb.
private struct ToeBeansShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        func bean(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) {
            path.addEllipse(in: CGRect(
                x: rect.minX + (cx - rx) * w,
                y: rect.minY + (cy - ry) * h,
                width: rx * 2 * w,
                height: ry * 2 * h
            ))
        }
        bean(0.14, 0.38, 0.11, 0.13)
        bean(0.37, 0.18, 0.11, 0.13)
        bean(0.63, 0.18, 0.11, 0.13)
        bean(0.86, 0.38, 0.11, 0.13)
        bean(0.50, 0.72, 0.25, 0.21)
        return path
    }
}

// MARK: - Interactive KillTime Slider Kitten (Cat Theme)

/// 截止时间滑条上的烤鱼小橘猫：侧身、修长的姜黄虎斑猫，举着小鱼串与滑条、火焰、轻拍联动。
/// - 低火：乖巧坐着烤鱼，微闭眼惬意取暖，小鱼呈金黄色。
/// - 中火：亮晶晶盯着烤鱼，小鱼变成焦香橙色并冒出热腾腾的蒸汽。
/// - 高火：小鱼烤糊冒烟，小猫飞机耳 `> o <` 鼓腮向下吹风灭火。
/// - 拖动：叼起鱼串四足奔跑转身，身后拖出速度线和尘土。
/// - 轻拍：开心蹦跳眯眼蹭手，冒出爱心或呼噜音符。
private struct KillTimeSliderCatView: View {
    let fireIntensity: Double
    let isDragging: Bool
    let facingRight: Bool
    let strideDistance: CGFloat
    let pettedUntil: Date
    let petCount: Int
    let animationsActive: Bool
    let isDark: Bool

    static let petDuration: TimeInterval = 1.45

    var body: some View {
        if animationsActive {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                scene(now: timeline.date, animated: true)
            }
        } else {
            scene(now: Date(timeIntervalSinceReferenceDate: 2.0), animated: false)
        }
    }

    private func scene(now: Date, animated: Bool) -> some View {
        let heat = min(max(fireIntensity, 0), 1)
        let petRemaining = animated ? max(0, pettedUntil.timeIntervalSince(now)) : 0
        let petted = petRemaining > 0
        let mood: KillTimeCatMood = heat >= 0.70 ? .hot : (heat >= 0.38 ? .toasting : .calm)
        let poseSpring: Animation? = animated ? .spring(response: 0.42, dampingFraction: 0.80) : nil
        let turnSpring: Animation? = animated ? .spring(response: 0.26, dampingFraction: 0.86) : nil

        return KillTimeCatScene(
            t: now.timeIntervalSinceReferenceDate,
            heat: heat,
            mood: mood,
            petted: petted,
            petProgress: petted ? 1 - min(petRemaining / Self.petDuration, 1) : 0,
            petVariant: petCount % 2,
            strideDistance: strideDistance,
            isDark: isDark,
            toastBlend: mood == .calm ? 0 : 1,
            hotBlend: (mood == .hot && !petted) ? 1 : 0,
            runBlend: isDragging ? 1 : 0,
            facing: facingRight ? 1 : -1
        )
        .animation(poseSpring, value: mood)
        .animation(poseSpring, value: petted)
        .animation(poseSpring, value: isDragging)
        .animation(turnSpring, value: facingRight)
    }
}

private enum KillTimeCatMood: Equatable {
    case calm, toasting, hot
}

private enum KillTimeCatEyes {
    case content, open, blink, focused, squeeze, happy
}

private enum KillTimeCatMouth {
    case small, puff, purr
}

/// 小猫的骨架：躯干脊线、四条腿、尾巴曲线与头部位置。
/// 坐标以猫脚下的轨道中心为原点，y 轴向上为负，默认面朝右。
private struct KillTimeCatPose {
    var hip: CGPoint
    var shoulder: CGPoint
    var spineControl: CGPoint
    var bodyThickness: CGFloat
    var haunch: CGPoint
    var haunchRadius: CGFloat
    var chest: CGPoint
    var chestRadius: CGFloat
    var head: CGPoint
    var headTilt: Double
    var nearFrontRoot: CGPoint
    var nearFrontPaw: CGPoint
    var farFrontRoot: CGPoint
    var farFrontPaw: CGPoint
    var nearBackRoot: CGPoint
    var nearBackPaw: CGPoint
    var farBackRoot: CGPoint
    var farBackPaw: CGPoint
    var tailRoot: CGPoint
    var tailControl1: CGPoint
    var tailControl2: CGPoint
    var tailTip: CGPoint
    var earFlatten: CGFloat
    var lift: CGFloat

    func mixed(with o: KillTimeCatPose, _ f: CGFloat) -> KillTimeCatPose {
        guard f > 0.0001 else { return self }
        guard f < 0.9999 else { return o }
        func m(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f)
        }
        func m(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * f }
        return KillTimeCatPose(
            hip: m(hip, o.hip),
            shoulder: m(shoulder, o.shoulder),
            spineControl: m(spineControl, o.spineControl),
            bodyThickness: m(bodyThickness, o.bodyThickness),
            haunch: m(haunch, o.haunch),
            haunchRadius: m(haunchRadius, o.haunchRadius),
            chest: m(chest, o.chest),
            chestRadius: m(chestRadius, o.chestRadius),
            head: m(head, o.head),
            headTilt: headTilt + (o.headTilt - headTilt) * Double(f),
            nearFrontRoot: m(nearFrontRoot, o.nearFrontRoot),
            nearFrontPaw: m(nearFrontPaw, o.nearFrontPaw),
            farFrontRoot: m(farFrontRoot, o.farFrontRoot),
            farFrontPaw: m(farFrontPaw, o.farFrontPaw),
            nearBackRoot: m(nearBackRoot, o.nearBackRoot),
            nearBackPaw: m(nearBackPaw, o.nearBackPaw),
            farBackRoot: m(farBackRoot, o.farBackRoot),
            farBackPaw: m(farBackPaw, o.farBackPaw),
            tailRoot: m(tailRoot, o.tailRoot),
            tailControl1: m(tailControl1, o.tailControl1),
            tailControl2: m(tailControl2, o.tailControl2),
            tailTip: m(tailTip, o.tailTip),
            earFlatten: m(earFlatten, o.earFlatten),
            lift: m(lift, o.lift)
        )
    }

    /// 坐姿烤鱼：前爪举着鱼串，随火焰紧迫度从惬意微倾到焦急后仰吹风。
    static func roasting(t: TimeInterval, toast: CGFloat, hot: CGFloat) -> KillTimeCatPose {
        let breathe = CGFloat(sin(t * 2.1)) * 0.4
        let sway = CGFloat(sin(t * (hot > 0.5 ? 7.5 : (toast > 0.5 ? 3.2 : 1.8)))) * (hot > 0.5 ? 3.2 : 2.0)
        let pawBob = CGFloat(sin(t * (hot > 0.5 ? 8.0 : 2.8))) * (hot > 0.5 ? 1.5 : 0.9)
        let leanForward = toast * (1 - hot) * 1.4 - hot * 1.6
        let hop = hot * CGFloat(abs(sin(t * 7.0))) * 1.6

        return KillTimeCatPose(
            hip: CGPoint(x: -8.5, y: -8.5),
            shoulder: CGPoint(x: 0.5 + leanForward, y: -19.5),
            spineControl: CGPoint(x: -7.5, y: -15.5),
            bodyThickness: 10.6 + breathe * 0.35,
            haunch: CGPoint(x: -9.0, y: -8.2),
            haunchRadius: 8.0,
            chest: CGPoint(x: 1.5 + leanForward, y: -17.5),
            chestRadius: 5.5,
            head: CGPoint(x: 4.5 + leanForward * 1.2, y: -29.0 - breathe * 0.4),
            headTilt: 2 + Double(toast * (1 - hot)) * 6 - Double(hot) * 5,
            nearFrontRoot: CGPoint(x: 3.0 + leanForward, y: -15.5),
            nearFrontPaw: CGPoint(x: 10.5 + leanForward * 0.6, y: -12.0 + pawBob - hot * 2.5),
            farFrontRoot: CGPoint(x: 0.5 + leanForward, y: -15.5),
            farFrontPaw: CGPoint(x: 1.5, y: -2),
            nearBackRoot: CGPoint(x: -7.0, y: -6),
            nearBackPaw: CGPoint(x: -3.5, y: -2),
            farBackRoot: CGPoint(x: -10.0, y: -6),
            farBackPaw: CGPoint(x: -6.5, y: -2),
            tailRoot: CGPoint(x: -14.0, y: -4.5),
            tailControl1: CGPoint(x: -24.0, y: -2.0),
            tailControl2: CGPoint(x: -27.0, y: -14.0 - hot * 7.0 + sway * 0.4),
            tailTip: CGPoint(x: -22.0 + sway * 0.6, y: -23.0 - hot * 11.0),
            earFlatten: hot * 0.72,
            lift: hop
        )
    }

    /// 拖动：叼起小鱼串四足奔跑，步态相位来自累计拖动距离。
    static func running(phase φ: Double) -> KillTimeCatPose {
        let s = sin(φ)
        let bounce = CGFloat(abs(cos(φ))) * 2
        let shoulderY = -14 - bounce
        let hipY = -13.5 - bounce * 0.6
        let legLength: CGFloat = 10.2
        func leg(_ root: CGPoint, offset: Double, direction: Double) -> CGPoint {
            let angle = sin(φ + offset) * 0.75 * direction
            let swingingForward = cos(φ + offset) * direction
            var paw = CGPoint(
                x: root.x + CGFloat(sin(angle)) * legLength,
                y: root.y + CGFloat(cos(angle)) * legLength
            )
            paw.y = min(paw.y, -2) - CGFloat(max(0, swingingForward)) * 3
            return paw
        }
        let nearFrontRoot = CGPoint(x: 8.5, y: shoulderY + 3.5)
        let farFrontRoot = CGPoint(x: 6.5, y: shoulderY + 3.5)
        let nearBackRoot = CGPoint(x: -11, y: hipY + 3.5)
        let farBackRoot = CGPoint(x: -9, y: hipY + 3.5)
        let wave = CGFloat(sin(φ * 0.5))
        return KillTimeCatPose(
            hip: CGPoint(x: -12, y: hipY),
            shoulder: CGPoint(x: 9, y: shoulderY),
            spineControl: CGPoint(x: -1.5, y: -17 - CGFloat(s) * 2.8 - bounce),
            bodyThickness: 10,
            haunch: CGPoint(x: -12, y: hipY),
            haunchRadius: 6.6,
            chest: CGPoint(x: 9, y: shoulderY + 0.5),
            chestRadius: 5.6,
            head: CGPoint(x: 17.5, y: -20 - bounce),
            headTilt: 3,
            nearFrontRoot: nearFrontRoot,
            nearFrontPaw: leg(nearFrontRoot, offset: 0, direction: 1),
            farFrontRoot: farFrontRoot,
            farFrontPaw: leg(farFrontRoot, offset: -0.7, direction: 1),
            nearBackRoot: nearBackRoot,
            nearBackPaw: leg(nearBackRoot, offset: 0, direction: -1),
            farBackRoot: farBackRoot,
            farBackPaw: leg(farBackRoot, offset: -0.7, direction: -1),
            tailRoot: CGPoint(x: -17, y: hipY - 0.5),
            tailControl1: CGPoint(x: -24, y: -16),
            tailControl2: CGPoint(x: -30, y: -19 + wave * 2.5),
            tailTip: CGPoint(x: -37, y: -18 + CGFloat(sin(φ * 0.5 + 1.2)) * 3),
            earFlatten: 0.65,
            lift: 0
        )
    }
}

private struct KillTimeCatScene: View, Animatable {
    let t: TimeInterval
    let heat: Double
    let mood: KillTimeCatMood
    let petted: Bool
    let petProgress: Double
    let petVariant: Int
    let strideDistance: CGFloat
    let isDark: Bool
    var toastBlend: Double
    var hotBlend: Double
    var runBlend: Double
    var facing: Double

    var animatableData: AnimatablePair<AnimatablePair<Double, Double>, AnimatablePair<Double, Double>> {
        get { AnimatablePair(AnimatablePair(toastBlend, hotBlend), AnimatablePair(runBlend, facing)) }
        set {
            toastBlend = newValue.first.first
            hotBlend = newValue.first.second
            runBlend = newValue.second.first
            facing = newValue.second.second
        }
    }

    // Warm storybook palette
    private let furTop = Color(hex: "#EE9858")
    private let furMid = Color(hex: "#F4AE71")
    private let furBottom = Color(hex: "#F9C894")
    private let furFar = Color(hex: "#DB8450")
    private let stripe = Color(hex: "#C9682F")
    private let cream = Color(hex: "#FFF6EA")
    private let creamFar = Color(hex: "#F2DDC6")
    private let earInner = Color(hex: "#F5AEA6")
    private let ink = Color(hex: "#4A2B1C")
    private let nosePink = Color(hex: "#E8848B")
    private let blushPink = Color(hex: "#FF97A4")
    private let scarfRed = Color(hex: "#E45B4D")
    private let scarfLight = Color(hex: "#FF8A7A")
    private let fireGlow = Color(hex: "#FF7A2E")

    private static let scale: CGFloat = 1.12

    var body: some View {
        Canvas { context, size in
            render(in: &context, size: size)
        }
    }

    // MARK: Render

    private func render(in context: inout GraphicsContext, size: CGSize) {
        let cx = size.width * 0.48
        let groundY = size.height - 1.5
        let toast = CGFloat(min(max(toastBlend, 0), 1))
        let hot = CGFloat(min(max(hotBlend, 0), 1))
        let run = CGFloat(min(max(runBlend, 0), 1))
        let stridePhase = Double(strideDistance) * 0.16

        let petEnvelope: CGFloat = petted
            ? CGFloat(min(1, petProgress / 0.12) * min(1, (1 - petProgress) / 0.25))
            : 0

        var pose = KillTimeCatPose.roasting(t: t, toast: toast, hot: hot)
            .mixed(with: .running(phase: stridePhase), run)
        if petted {
            pose.headTilt += sin(petProgress * .pi * 4) * 8 * Double(petEnvelope)
            pose.earFlatten += (0.35 - pose.earFlatten) * petEnvelope
            pose.lift += CGFloat(sin(min(petProgress / 0.28, 1) * .pi)) * 3.0
        }

        let squash = 1 - 0.05 * petEnvelope * CGFloat(abs(sin(petProgress * .pi * 4)))
        let sx = CGFloat(facing) * Self.scale * (2 - squash)
        let sy = Self.scale * squash
        let lift = pose.lift

        func toWorld(_ p: CGPoint) -> CGPoint {
            CGPoint(x: cx + p.x * sx, y: groundY + (p.y - lift) * sy)
        }

        // Expression
        let eyes: KillTimeCatEyes
        if petted {
            eyes = .happy
        } else if run > 0.5 {
            eyes = .focused
        } else if hot > 0.5 {
            eyes = .squeeze
        } else if toast > 0.5 {
            eyes = t.truncatingRemainder(dividingBy: 3.9) > 3.76 ? .blink : .open
        } else {
            let cycle = t.truncatingRemainder(dividingBy: 6.0)
            eyes = (cycle > 4.2 && cycle < 5.2) ? .open : .content
        }
        let mouth: KillTimeCatMouth = petted ? .purr : (hot > 0.5 ? .puff : .small)

        // 1. 轨道上的火光与投影
        if heat > 0.30 {
            let glowAlpha = (heat - 0.30) * (isDark ? 0.55 : 0.38)
            let glowRect = CGRect(x: cx - 44, y: groundY - 9, width: 88, height: 14)
            context.fill(
                Path(ellipseIn: glowRect),
                with: .radialGradient(
                    Gradient(colors: [fireGlow.opacity(glowAlpha), fireGlow.opacity(0)]),
                    center: CGPoint(x: cx, y: groundY - 1),
                    startRadius: 1,
                    endRadius: 42
                )
            )
        }
        let shadowWidth = (30 + run * 10) * Self.scale * max(0.7, 1 - lift * 0.05)
        context.fill(
            Path(ellipseIn: CGRect(
                x: cx - shadowWidth * 0.5 - 2 * sx,
                y: groundY - 1.8,
                width: shadowWidth,
                height: 3.2
            )),
            with: .color(Color.black.opacity(isDark ? 0.28 : 0.09))
        )

        var local = context
        local.translateBy(x: cx, y: groundY)
        local.scaleBy(x: sx, y: sy)
        local.translateBy(x: 0, y: -lift)

        // 2. 奔跑速度线与尘土
        if run > 0.02 {
            drawRunTrail(in: &local, phase: stridePhase, amount: run, lift: lift)
        }

        // 3. 小猫本体 + 围巾 + 烤鱼串
        var catContext = context
        if isDark {
            catContext.addFilter(.shadow(color: fireGlow.opacity(0.26 + heat * 0.2), radius: 3.5))
        } else {
            catContext.addFilter(.shadow(color: Color(hex: "#9A5426").opacity(0.18), radius: 1.4, x: 0, y: 0.8))
        }
        catContext.drawLayer { layer in
            layer.translateBy(x: cx, y: groundY)
            layer.scaleBy(x: sx, y: sy)
            layer.translateBy(x: 0, y: -lift)
            drawCat(in: &layer, pose: pose, eyes: eyes, mouth: mouth, hot: hot, run: run)
            drawFishSkewer(in: &layer, pose: pose, toast: toast, hot: hot, run: run)
        }

        // 4. 高火时向下吹风灭火的气流 + 汗滴
        if hot > 0.5 && !petted && run < 0.3 {
            var headCtx = local
            headCtx.translateBy(x: pose.head.x, y: pose.head.y)
            headCtx.rotate(by: .degrees(pose.headTilt))
            drawBlowingWindPuffs(in: &headCtx, mouthPos: CGPoint(x: 3.5, y: 4.5), alpha: Double(hot * (1 - run)))
            let bob = CGFloat(sin(t * 6)) * 0.6
            drawSweatDrop(in: &headCtx, center: CGPoint(x: -9.5, y: -5.5 + bob), alpha: Double(hot))
        }

        // 5. 低火舒适星光 / 轻拍爱心或呼噜音符
        if petted {
            let origin = toWorld(CGPoint(x: pose.head.x, y: pose.head.y - 11))
            if petVariant == 0 {
                drawPetHearts(in: &context, origin: origin, progress: petProgress)
            } else {
                drawPurrNotes(in: &context, origin: origin, progress: petProgress)
            }
        } else if mood == .calm && run < 0.2 {
            let p = (t * 0.45).truncatingRemainder(dividingBy: 1)
            let alpha = p < 0.25 ? (p / 0.25) * 0.65 : max(0, (1 - p) * 0.85)
            let origin = toWorld(CGPoint(x: pose.head.x - 10, y: pose.head.y - 8))
            drawTinySparkle(
                in: &context,
                center: CGPoint(x: origin.x + CGFloat(sin(p * .pi * 2)) * 2, y: origin.y - CGFloat(p) * 9),
                radius: 2.8,
                color: Color(hex: "#F5B841").opacity(alpha)
            )
        }
    }

    // MARK: Cat Body

    private func drawCat(
        in layer: inout GraphicsContext,
        pose: KillTimeCatPose,
        eyes: KillTimeCatEyes,
        mouth: KillTimeCatMouth,
        hot: CGFloat,
        run: CGFloat
    ) {
        let fur = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [furTop, furMid, furBottom]),
            startPoint: CGPoint(x: 0, y: -40),
            endPoint: CGPoint(x: 0, y: 0)
        )

        // Tail with soft tabby rings (puffs slightly when startled by high fire)
        var tail = Path()
        tail.move(to: pose.tailRoot)
        tail.addCurve(to: pose.tailTip, control1: pose.tailControl1, control2: pose.tailControl2)
        let tailWidth: CGFloat = 3.8 + hot * (1 - run) * 1.4
        layer.stroke(tail, with: fur, style: StrokeStyle(lineWidth: tailWidth, lineCap: .round))
        layer.stroke(
            tail,
            with: .color(stripe.opacity(0.4)),
            style: StrokeStyle(lineWidth: tailWidth * 0.78, lineCap: .butt, dash: [1.8, 3.0], dashPhase: 4)
        )

        // Far legs
        drawLeg(in: &layer, root: pose.farBackRoot, paw: pose.farBackPaw, width: 3.4, fill: .color(furFar), pawColor: creamFar)
        drawLeg(in: &layer, root: pose.farFrontRoot, paw: pose.farFrontPaw, width: 3.1, fill: .color(furFar), pawColor: creamFar)

        // Torso
        var spine = Path()
        spine.move(to: pose.hip)
        spine.addQuadCurve(to: pose.shoulder, control: pose.spineControl)
        layer.fill(spine.strokedPath(StrokeStyle(lineWidth: pose.bodyThickness, lineCap: .round)), with: fur)
        layer.fill(circle(pose.haunch, pose.haunchRadius), with: fur)
        layer.fill(circle(pose.chest, pose.chestRadius), with: fur)

        // Tabby stripes + cream bib
        layer.blendMode = .sourceAtop
        for u in [0.34, 0.56, 0.76] {
            let (p, n) = spinePoint(pose, u: u)
            let tangent = CGPoint(x: -n.y, y: n.x)
            var stroke = Path()
            stroke.move(to: p + n * (pose.bodyThickness * 0.5 + 0.6))
            stroke.addQuadCurve(
                to: p + n * (pose.bodyThickness * 0.5 - 4.0) + tangent * 0.5,
                control: p + n * (pose.bodyThickness * 0.5 - 1.7) - tangent * 0.8
            )
            layer.stroke(stroke, with: .color(stripe.opacity(0.48)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
        }
        let bib = CGRect(
            x: pose.chest.x - pose.chestRadius * 0.15,
            y: pose.chest.y - pose.chestRadius * 0.55,
            width: pose.chestRadius * 1.25,
            height: pose.chestRadius * 1.7
        )
        layer.fill(Path(ellipseIn: bib), with: .color(cream.opacity(0.92)))
        layer.blendMode = .normal

        // Cozy red scarf around the neck
        drawScarf(in: &layer, neck: CGPoint(x: pose.shoulder.x + 1.5, y: pose.shoulder.y - 2.0), hot: hot, run: run)

        // Near legs
        drawLeg(in: &layer, root: pose.nearBackRoot, paw: pose.nearBackPaw, width: 3.8, fill: fur, pawColor: cream)
        drawLeg(in: &layer, root: pose.nearFrontRoot, paw: pose.nearFrontPaw, width: 3.4, fill: fur, pawColor: cream)

        // Head
        drawHead(in: &layer, pose: pose, eyes: eyes, mouth: mouth)

        // Warm fire bounce-light on lower body
        let glowStrength = max(0, (heat - 0.25) / 0.75) * (isDark ? 0.42 : 0.28)
        if glowStrength > 0.01 {
            layer.blendMode = .sourceAtop
            layer.fill(
                Path(CGRect(x: -60, y: -70, width: 120, height: 74)),
                with: .linearGradient(
                    Gradient(colors: [fireGlow.opacity(0), fireGlow.opacity(glowStrength)]),
                    startPoint: CGPoint(x: 0, y: -24 + pose.lift),
                    endPoint: CGPoint(x: 0, y: 1 + pose.lift)
                )
            )
            layer.blendMode = .normal
        }
    }

    private func drawScarf(in layer: inout GraphicsContext, neck: CGPoint, hot: CGFloat, run: CGFloat) {
        let flutter = CGFloat(sin(t * (run > 0.5 ? 14 : (hot > 0.5 ? 10 : 3.2)))) * (run > 0.5 ? 2.6 : 1.1)
        var tail = Path()
        tail.move(to: CGPoint(x: neck.x - 4.5, y: neck.y + 0.5))
        tail.addQuadCurve(
            to: CGPoint(x: neck.x - 13.0 - run * 3, y: neck.y + 3.2 + flutter),
            control: CGPoint(x: neck.x - 9.0, y: neck.y - 0.5 + flutter * 0.5)
        )
        tail.addLine(to: CGPoint(x: neck.x - 11.5 - run * 3, y: neck.y + 6.2 + flutter))
        tail.addQuadCurve(
            to: CGPoint(x: neck.x - 3.5, y: neck.y + 3.0),
            control: CGPoint(x: neck.x - 8.0, y: neck.y + 3.5 + flutter * 0.5)
        )
        tail.closeSubpath()
        layer.fill(tail, with: .color(scarfRed))

        var band = Path()
        band.move(to: CGPoint(x: neck.x - 5.4, y: neck.y - 0.3))
        band.addQuadCurve(to: CGPoint(x: neck.x + 5.8, y: neck.y - 0.3), control: CGPoint(x: neck.x + 0.2, y: neck.y + 3.6))
        layer.stroke(band, with: .color(scarfRed), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
        layer.stroke(band, with: .color(scarfLight.opacity(0.6)), style: StrokeStyle(lineWidth: 1.0, lineCap: .round, dash: [2, 3]))
    }

    private func drawHead(
        in layer: inout GraphicsContext,
        pose: KillTimeCatPose,
        eyes: KillTimeCatEyes,
        mouth: KillTimeCatMouth
    ) {
        var h = layer
        h.translateBy(x: pose.head.x, y: pose.head.y)
        h.rotate(by: .degrees(pose.headTilt))

        let headFur = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [furTop, furMid, furBottom]),
            startPoint: CGPoint(x: 0, y: -8),
            endPoint: CGPoint(x: 0, y: 7)
        )
        let flat = pose.earFlatten

        drawEar(
            in: &h,
            at: CGPoint(x: -4.4, y: -4.6 + flat * 1.8),
            angle: -16 - Double(flat) * 48,
            fill: .color(furFar),
            inner: earInner.opacity(0.7)
        )
        drawEar(
            in: &h,
            at: CGPoint(x: 4.6, y: -5.0 + flat * 1.8),
            angle: 14 + Double(flat) * 50,
            fill: headFur,
            inner: earInner
        )

        // Head with soft cheek ruffs
        var ruffs = Path()
        ruffs.move(to: CGPoint(x: -7.4, y: 0.8))
        ruffs.addQuadCurve(to: CGPoint(x: -10.0, y: 4.2), control: CGPoint(x: -9.6, y: 1.8))
        ruffs.addQuadCurve(to: CGPoint(x: -5.4, y: 5.4), control: CGPoint(x: -7.4, y: 5.4))
        ruffs.closeSubpath()
        ruffs.move(to: CGPoint(x: 7.6, y: 0.8))
        ruffs.addQuadCurve(to: CGPoint(x: 10.2, y: 4.2), control: CGPoint(x: 9.8, y: 1.8))
        ruffs.addQuadCurve(to: CGPoint(x: 5.6, y: 5.4), control: CGPoint(x: 7.6, y: 5.4))
        ruffs.closeSubpath()
        h.fill(ruffs, with: headFur)
        h.fill(Path(ellipseIn: CGRect(x: -8.6, y: -7.2, width: 17.2, height: 14.4)), with: headFur)

        // Forehead "M" stripes + cream muzzle
        h.blendMode = .sourceAtop
        for (x, len) in [(-1.7, 2.2), (1.0, 3.0), (3.7, 2.2)] as [(CGFloat, CGFloat)] {
            var s = Path()
            s.move(to: CGPoint(x: x, y: -7.4))
            s.addLine(to: CGPoint(x: x, y: -7.4 + len + 0.6))
            h.stroke(s, with: .color(stripe.opacity(0.5)), style: StrokeStyle(lineWidth: 1.25, lineCap: .round))
        }
        h.fill(Path(ellipseIn: CGRect(x: -3.6, y: 0.7, width: 9.4, height: 6.2)), with: .color(cream))
        h.blendMode = .normal

        // Blush
        let blushAlpha: Double = mouth == .purr ? 0.78 : (mouth == .puff ? 0.66 : 0.5)
        h.fill(Path(ellipseIn: CGRect(x: -8.1, y: 1.3, width: 3.4, height: 1.8)), with: .color(blushPink.opacity(blushAlpha)))
        h.fill(Path(ellipseIn: CGRect(x: 4.9, y: 1.3, width: 3.4, height: 1.8)), with: .color(blushPink.opacity(blushAlpha)))

        // Eyes (all-dark beans or line eyes; never big whites)
        let leftEye = CGPoint(x: -2.5, y: -0.4)
        let rightEye = CGPoint(x: 4.5, y: -0.4)
        let inkShade = GraphicsContext.Shading.color(ink)
        for (index, eye) in [leftEye, rightEye].enumerated() {
            switch eyes {
            case .content:
                var p = Path()
                p.move(to: CGPoint(x: eye.x - 1.6, y: eye.y - 0.2))
                p.addQuadCurve(to: CGPoint(x: eye.x + 1.6, y: eye.y - 0.2), control: CGPoint(x: eye.x, y: eye.y + 1.4))
                h.stroke(p, with: inkShade, style: StrokeStyle(lineWidth: 1.05, lineCap: .round))
            case .blink:
                var p = Path()
                p.move(to: CGPoint(x: eye.x - 1.5, y: eye.y + 0.2))
                p.addLine(to: CGPoint(x: eye.x + 1.5, y: eye.y + 0.2))
                h.stroke(p, with: inkShade, style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
            case .open, .focused:
                let height: CGFloat = eyes == .open ? 3.0 : 2.3
                h.fill(Path(ellipseIn: CGRect(x: eye.x - 1.25, y: eye.y - height * 0.5, width: 2.5, height: height)), with: inkShade)
                h.fill(Path(ellipseIn: CGRect(x: eye.x - 0.85, y: eye.y - height * 0.5 + 0.35, width: 1.0, height: 1.0)), with: .color(.white.opacity(0.95)))
            case .squeeze:
                let dir: CGFloat = index == 0 ? 1 : -1
                var p = Path()
                p.move(to: CGPoint(x: eye.x - 1.2 * dir, y: eye.y - 1.3))
                p.addLine(to: CGPoint(x: eye.x + 1.1 * dir, y: eye.y))
                p.addLine(to: CGPoint(x: eye.x - 1.2 * dir, y: eye.y + 1.3))
                h.stroke(p, with: inkShade, style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
            case .happy:
                var p = Path()
                p.move(to: CGPoint(x: eye.x - 1.6, y: eye.y + 0.7))
                p.addQuadCurve(to: CGPoint(x: eye.x + 1.6, y: eye.y + 0.7), control: CGPoint(x: eye.x, y: eye.y - 1.6))
                h.stroke(p, with: inkShade, style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
            }
        }

        // Nose + mouth
        var nose = Path()
        nose.move(to: CGPoint(x: 0.1, y: 1.9))
        nose.addLine(to: CGPoint(x: 2.1, y: 1.9))
        nose.addLine(to: CGPoint(x: 1.1, y: 3.0))
        nose.closeSubpath()
        h.fill(nose, with: .color(nosePink))
        h.stroke(nose, with: .color(nosePink), style: StrokeStyle(lineWidth: 0.6, lineJoin: .round))

        switch mouth {
        case .puff:
            h.fill(Path(ellipseIn: CGRect(x: 0.1, y: 3.5, width: 2.0, height: 2.2)), with: .color(Color(hex: "#B4525B")))
        case .small, .purr:
            let depth: CGFloat = mouth == .purr ? 1.5 : 1.1
            var m = Path()
            m.move(to: CGPoint(x: 1.1, y: 3.0))
            m.addQuadCurve(to: CGPoint(x: -0.6, y: 3.6), control: CGPoint(x: 0.3, y: 3.0 + depth + 0.2))
            m.move(to: CGPoint(x: 1.1, y: 3.0))
            m.addQuadCurve(to: CGPoint(x: 2.8, y: 3.6), control: CGPoint(x: 1.9, y: 3.0 + depth + 0.2))
            h.stroke(m, with: .color(ink.opacity(0.8)), style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
        }

        // Fine whiskers
        var whiskers = Path()
        whiskers.move(to: CGPoint(x: 7.6, y: 2.6)); whiskers.addLine(to: CGPoint(x: 12.4, y: 1.6))
        whiskers.move(to: CGPoint(x: 7.6, y: 3.7)); whiskers.addLine(to: CGPoint(x: 12.6, y: 4.3))
        whiskers.move(to: CGPoint(x: -5.6, y: 2.6)); whiskers.addLine(to: CGPoint(x: -10.4, y: 1.8))
        whiskers.move(to: CGPoint(x: -5.6, y: 3.7)); whiskers.addLine(to: CGPoint(x: -10.4, y: 4.4))
        h.stroke(whiskers, with: .color(ink.opacity(isDark ? 0.4 : 0.26)), style: StrokeStyle(lineWidth: 0.5, lineCap: .round))
    }

    private func drawEar(
        in context: inout GraphicsContext,
        at center: CGPoint,
        angle: Double,
        fill: GraphicsContext.Shading,
        inner: Color
    ) {
        var e = context
        e.translateBy(x: center.x, y: center.y)
        e.rotate(by: .degrees(angle))
        var outer = Path()
        outer.move(to: CGPoint(x: -4.2, y: 1.5))
        outer.addQuadCurve(to: CGPoint(x: -0.7, y: -6.2), control: CGPoint(x: -3.6, y: -3.4))
        outer.addQuadCurve(to: CGPoint(x: 0.7, y: -6.2), control: CGPoint(x: 0, y: -7.0))
        outer.addQuadCurve(to: CGPoint(x: 4.2, y: 1.5), control: CGPoint(x: 3.6, y: -3.4))
        outer.closeSubpath()
        e.fill(outer, with: fill)
        var innerPath = Path()
        innerPath.move(to: CGPoint(x: -2.2, y: 1.0))
        innerPath.addQuadCurve(to: CGPoint(x: 0, y: -4.2), control: CGPoint(x: -1.8, y: -2.2))
        innerPath.addQuadCurve(to: CGPoint(x: 2.2, y: 1.0), control: CGPoint(x: 1.8, y: -2.2))
        innerPath.closeSubpath()
        e.fill(innerPath, with: .color(inner))
    }

    private func drawLeg(
        in context: inout GraphicsContext,
        root: CGPoint,
        paw: CGPoint,
        width: CGFloat,
        fill: GraphicsContext.Shading,
        pawColor: Color
    ) {
        var leg = Path()
        leg.move(to: root)
        leg.addLine(to: paw)
        context.stroke(leg, with: fill, style: StrokeStyle(lineWidth: width, lineCap: .round))
        context.fill(
            Path(ellipseIn: CGRect(x: paw.x - width * 0.62, y: paw.y - 1.2, width: width * 1.3, height: 2.6)),
            with: .color(pawColor)
        )
    }

    // MARK: Fish Skewer & Effects

    private func drawFishSkewer(
        in context: inout GraphicsContext,
        pose: KillTimeCatPose,
        toast: CGFloat,
        hot: CGFloat,
        run: CGFloat
    ) {
        // 静止时抓在前爪里烤鱼，奔跑时叼在嘴边一起冲！
        let pawAnchor = pose.nearFrontPaw
        let mouthAnchor = CGPoint(x: pose.head.x + 2.5, y: pose.head.y + 3.2)
        let anchor = CGPoint(
            x: pawAnchor.x + (mouthAnchor.x - pawAnchor.x) * run,
            y: pawAnchor.y + (mouthAnchor.y - pawAnchor.y) * run
        )
        let sway = CGFloat(sin(t * (hot > 0.5 ? 10.0 : (toast > 0.5 ? 3.5 : 1.9)))) * (hot > 0.5 ? 2.0 : 1.1)
        let tipYOffset = (-3.5 + toast * 2.2 - hot * 7.5) * (1 - run) + 1.5 * run + sway
        let tip = CGPoint(x: anchor.x + 19.0 - run * 2.0, y: anchor.y + tipYOffset)

        // Wooden skewer stick
        var stick = Path()
        stick.move(to: CGPoint(x: anchor.x - 2.5, y: anchor.y + 0.5))
        stick.addLine(to: tip)
        context.stroke(stick, with: .color(Color(hex: "#B57845")), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))

        // Fish biscuit color transitions: golden -> crispy amber -> charred brown
        let fishColor: Color = hot > 0.5
            ? Color(hex: "#614536")
            : (toast > 0.5 ? Color(hex: "#F29436") : Color(hex: "#F6BE62"))
        let fishBelly: Color = hot > 0.5
            ? Color(hex: "#785847")
            : (toast > 0.5 ? Color(hex: "#FFBE6E") : Color(hex: "#FFE09E"))

        let fishCenter = CGPoint(x: tip.x - 1.5, y: tip.y - 0.3)
        var fCtx = context
        fCtx.translateBy(x: fishCenter.x, y: fishCenter.y)
        fCtx.rotate(by: .degrees(Double(hot * -18 - (1 - hot) * 8) * Double(1 - run)))

        var tail = Path()
        tail.move(to: CGPoint(x: -4.2, y: 0))
        tail.addLine(to: CGPoint(x: -7.8, y: -2.8))
        tail.addLine(to: CGPoint(x: -7.8, y: 2.8))
        tail.closeSubpath()
        fCtx.fill(tail, with: .color(fishColor))

        let bodyRect = CGRect(x: -4.8, y: -2.8, width: 9.0, height: 5.6)
        fCtx.fill(
            Path(ellipseIn: bodyRect),
            with: .linearGradient(
                Gradient(colors: [fishBelly, fishColor]),
                startPoint: CGPoint(x: 0, y: -2.8),
                endPoint: CGPoint(x: 0, y: 2.8)
            )
        )
        // Cute little fish eye & gill mark
        fCtx.fill(Path(ellipseIn: CGRect(x: 1.4, y: -0.9, width: 1.2, height: 1.2)), with: .color(ink))

        // Steam wisps when toasting, or comical smoke curls when charred!
        if (toast > 0.35 || hot > 0.35) && run < 0.3 {
            let isCharred = hot > 0.5
            let puffColor = isCharred ? (isDark ? Color(hex: "#CFC5BC") : Color(hex: "#8A8078")) : Color.white
            for i in 0..<2 {
                let p = (t * (isCharred ? 1.3 : 0.85) + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
                let fp = CGFloat(p)
                let alpha = sin(p * .pi) * (isCharred ? 0.58 : 0.72)
                let sx = fishCenter.x + CGFloat(i == 0 ? -1.5 : 2.2) + CGFloat(sin(p * .pi * 2)) * 1.8
                let sy = fishCenter.y - 4.0 - fp * 10.0
                let r = isCharred ? (1.6 + fp * 1.9) : (1.1 + fp * 1.2)
                context.fill(circle(CGPoint(x: sx, y: sy), r), with: .color(puffColor.opacity(alpha)))
            }
        }
    }

    private func drawBlowingWindPuffs(in context: inout GraphicsContext, mouthPos: CGPoint, alpha: Double) {
        for i in 0..<2 {
            let p = (t * 2.1 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
            let fp = CGFloat(p)
            let a = (1 - p) * 0.75 * alpha
            let c = CGPoint(x: mouthPos.x + fp * 12.5, y: mouthPos.y + fp * 9.5 + CGFloat(i == 0 ? -1.2 : 1.6))
            let r = 1.6 + fp * 2.1
            context.fill(
                Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.85, width: r * 2, height: r * 1.7)),
                with: .color(Color.white.opacity(a))
            )
            context.stroke(
                Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * 0.85, width: r * 2, height: r * 1.7)),
                with: .color(Color(hex: "#9AD5FF").opacity(a * 0.7)),
                lineWidth: 0.65
            )
        }
    }

    private func drawSweatDrop(in context: inout GraphicsContext, center c: CGPoint, alpha: Double) {
        var drop = Path()
        drop.move(to: CGPoint(x: c.x, y: c.y - 2.2))
        drop.addQuadCurve(to: CGPoint(x: c.x + 1.2, y: c.y + 0.4), control: CGPoint(x: c.x + 1.2, y: c.y - 0.8))
        drop.addQuadCurve(to: CGPoint(x: c.x - 1.2, y: c.y + 0.4), control: CGPoint(x: c.x, y: c.y + 1.9))
        drop.addQuadCurve(to: CGPoint(x: c.x, y: c.y - 2.2), control: CGPoint(x: c.x - 1.2, y: c.y - 0.8))
        drop.closeSubpath()
        context.fill(drop, with: .color(Color(hex: "#9ED4F4").opacity(alpha)))
    }

    private func drawRunTrail(in context: inout GraphicsContext, phase: Double, amount: CGFloat, lift: CGFloat) {
        let lineColor = isDark ? Color(hex: "#F5DEC8") : Color(hex: "#E2A06C")
        for (i, y) in [-5.5, -10.5].enumerated() {
            let p = (phase * 0.18 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1)
            let fp = CGFloat(p)
            let x0: CGFloat = -21 - fp * 9
            let length = 6 * (1 - fp) + 2.5
            var line = Path()
            line.move(to: CGPoint(x: x0, y: CGFloat(y)))
            line.addLine(to: CGPoint(x: x0 - length, y: CGFloat(y)))
            context.stroke(
                line,
                with: .color(lineColor.opacity((1 - p) * 0.7 * Double(amount))),
                style: StrokeStyle(lineWidth: 1.3, lineCap: .round)
            )
        }
        let dust = isDark ? Color(hex: "#F5DEC8") : Color.white
        for i in 0..<3 {
            let p = (phase * 0.25 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1)
            let fp = CGFloat(p)
            let c = CGPoint(x: -14 - fp * 12, y: -1.5 - fp * 3 + lift)
            context.fill(circle(c, 1.4 + fp * 1.8), with: .color(dust.opacity((1 - p) * 0.8 * Double(amount))))
        }
    }

    private func drawPetHearts(in context: inout GraphicsContext, origin: CGPoint, progress: Double) {
        let specs: [(dx: CGFloat, delay: Double, size: CGFloat)] = [(0, 0, 4.4), (-10, 0.14, 3.2), (10, 0.24, 3.5)]
        for s in specs {
            let p = max(0, min(1, (progress - s.delay) / max(0.2, 1 - s.delay)))
            guard p > 0 else { continue }
            let alpha = p < 0.2 ? p / 0.2 : max(0, 1 - (p - 0.4) / 0.6)
            let c = CGPoint(x: origin.x + s.dx + CGFloat(sin(p * .pi * 2)) * 2, y: origin.y - CGFloat(p) * 14)
            drawHeart(in: &context, center: c, size: s.size, color: Color(hex: "#FF7A9C").opacity(alpha))
        }
    }

    private func drawPurrNotes(in context: inout GraphicsContext, origin: CGPoint, progress: Double) {
        let noteColor = isDark ? Color(hex: "#FFC08A") : Color(hex: "#E8875A")
        let specs: [(dx: CGFloat, delay: Double, size: CGFloat)] = [(-7, 0, 4.2), (8, 0.2, 3.6)]
        for s in specs {
            let p = max(0, min(1, (progress - s.delay) / max(0.2, 1 - s.delay)))
            guard p > 0 else { continue }
            let alpha = p < 0.2 ? p / 0.2 : max(0, 1 - (p - 0.4) / 0.6)
            let c = CGPoint(x: origin.x + s.dx + CGFloat(sin(p * .pi * 3)) * 2.4, y: origin.y - CGFloat(p) * 13)
            let z = s.size
            let color = noteColor.opacity(alpha)
            context.fill(Path(ellipseIn: CGRect(x: c.x - z * 0.55, y: c.y + z * 0.35, width: z * 0.95, height: z * 0.7)), with: .color(color))
            var stem = Path()
            stem.move(to: CGPoint(x: c.x + z * 0.32, y: c.y + z * 0.65))
            stem.addLine(to: CGPoint(x: c.x + z * 0.32, y: c.y - z * 0.9))
            stem.addQuadCurve(to: CGPoint(x: c.x + z * 0.95, y: c.y - z * 0.1), control: CGPoint(x: c.x + z * 1.05, y: c.y - z * 0.6))
            context.stroke(stem, with: .color(color), style: StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round))
        }
    }

    private func drawHeart(in context: inout GraphicsContext, center c: CGPoint, size s: CGFloat, color: Color) {
        var heart = Path()
        heart.move(to: CGPoint(x: c.x, y: c.y + s))
        heart.addCurve(
            to: CGPoint(x: c.x - s, y: c.y - s * 0.2),
            control1: CGPoint(x: c.x - s * 0.6, y: c.y + s * 0.5),
            control2: CGPoint(x: c.x - s, y: c.y + s * 0.2)
        )
        heart.addArc(center: CGPoint(x: c.x - s * 0.5, y: c.y - s * 0.2), radius: s * 0.5, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        heart.addArc(center: CGPoint(x: c.x + s * 0.5, y: c.y - s * 0.2), radius: s * 0.5, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        heart.addCurve(
            to: CGPoint(x: c.x, y: c.y + s),
            control1: CGPoint(x: c.x + s, y: c.y + s * 0.2),
            control2: CGPoint(x: c.x + s * 0.6, y: c.y + s * 0.5)
        )
        context.fill(heart, with: .color(color))
    }

    private func drawTinySparkle(in context: inout GraphicsContext, center c: CGPoint, radius r: CGFloat, color: Color) {
        var star = Path()
        star.move(to: CGPoint(x: c.x, y: c.y - r))
        star.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
        star.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
        star.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
        star.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
        star.closeSubpath()
        context.fill(star, with: .color(color))
    }

    // MARK: Geometry Helpers

    private func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    private func spinePoint(_ pose: KillTimeCatPose, u: Double) -> (CGPoint, CGPoint) {
        let k = CGFloat(u)
        let a = pose.hip, c = pose.spineControl, b = pose.shoulder
        let p = CGPoint(
            x: (1 - k) * (1 - k) * a.x + 2 * (1 - k) * k * c.x + k * k * b.x,
            y: (1 - k) * (1 - k) * a.y + 2 * (1 - k) * k * c.y + k * k * b.y
        )
        let d = CGPoint(
            x: 2 * (1 - k) * (c.x - a.x) + 2 * k * (b.x - c.x),
            y: 2 * (1 - k) * (c.y - a.y) + 2 * k * (b.y - c.y)
        )
        let len = max(0.001, sqrt(d.x * d.x + d.y * d.y))
        var n = CGPoint(x: d.y / len, y: -d.x / len)
        if n.y > 0 { n = CGPoint(x: -n.x, y: -n.y) }
        return (p, n)
    }
}

private func + (l: CGPoint, r: CGPoint) -> CGPoint { CGPoint(x: l.x + r.x, y: l.y + r.y) }
private func - (l: CGPoint, r: CGPoint) -> CGPoint { CGPoint(x: l.x - r.x, y: l.y - r.y) }
private func * (l: CGPoint, r: CGFloat) -> CGPoint { CGPoint(x: l.x * r, y: l.y * r) }
