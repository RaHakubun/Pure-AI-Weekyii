import SwiftUI

// MARK: - In-App Motion Preference

/// `EnvironmentValues.accessibilityReduceMotion` is read-only, so the in-app
/// “减少动效” preference travels through its own key. `ContentView` combines it with
/// the system setting and publishes the result down the view tree.
private struct WeekyiiReduceMotionKey: EnvironmentKey {
    nonisolated static let defaultValue = false
}

extension EnvironmentValues {
    /// True when the user enabled “减少动效” inside Weekyii (system setting excluded).
    var weekyiiReduceMotion: Bool {
        get { self[WeekyiiReduceMotionKey.self] }
        set { self[WeekyiiReduceMotionKey.self] = newValue }
    }
}

// MARK: - Unified Motion Tokens (GPU-composited, reduceMotion-aware)

/// Centralized motion curves and GPU-only transitions (`opacity`, `scale`, `offset`,
/// native iOS 18 `.zoom`) so every screen switch shares one consistent feel without
/// triggering layout churn or offscreen blur/shadow re-renders.
enum WeekMotion {
    /// Apple HIG / Rams restrained deceleration curve (`cubic-bezier(0.22, 1, 0.36, 1)`).
    static func easeOutExpo(duration: Double) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: duration)
    }

    /// Crisp transition for segmented switches and browse-mode flips (week list ↔ month).
    static func snappy(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : easeOutExpo(duration: 0.24)
    }

    /// Settled deceleration for major state transitions (draft → execute → completed, focus promotion).
    static func gentle(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : easeOutExpo(duration: 0.32)
    }

    /// Fast cross-fade / micro-scale for in-place card swaps (highlights ↔ trend).
    static func micro(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : easeOutExpo(duration: 0.18)
    }

    /// GPU-only transition for mode switches (week list ↔ month, tiles ↔ track).
    static func modeSwitchTransition(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.985)),
            removal: .opacity.combined(with: .scale(scale: 0.99))
        )
    }

    /// Directional rise-into-focus transition when a task completes and the next promotes.
    static func focusPromoteTransition(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity
                .combined(with: .offset(y: 12))
                .combined(with: .scale(scale: 0.985)),
            removal: .opacity
                .combined(with: .offset(y: -10))
                .combined(with: .scale(scale: 0.985))
        )
    }

    /// Subtle scale-settle transition for Today day-status changes (empty/draft/execute/completed).
    static func dayStateTransition(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.combined(with: .scale(scale: 0.975)),
            removal: .opacity
        )
    }
}

// MARK: - Animation Extensions

extension Animation {
    /// 阻尼减速曲线 - 用于按钮和卡片
    static let weekSpring = WeekMotion.easeOutExpo(duration: 0.28)
    
    /// 平滑动画 - 用于过渡
    static let weekSmooth = WeekMotion.easeOutExpo(duration: 0.28)
    
    /// 快速动画 - 用于小元素
    static let weekQuick = WeekMotion.easeOutExpo(duration: 0.18)
    
    /// 克制收敛动画 - 用于完成任务
    static let weekCelebration = WeekMotion.easeOutExpo(duration: 0.36)
}

// MARK: - View Modifiers

/// 淡入动画修饰符
struct FadeInModifier: ViewModifier {
    @State private var opacity: Double = 0
    let delay: Double
    
    func body(content: Content) -> some View {
        content
            .opacity(opacity)
            .onAppear {
                withAnimation(.weekSmooth.delay(delay)) {
                    opacity = 1
                }
            }
    }
}

/// 滑入动画修饰符
struct SlideInModifier: ViewModifier {
    @State private var offset: CGFloat = 20
    @State private var opacity: Double = 0
    let delay: Double
    
    func body(content: Content) -> some View {
        content
            .offset(y: offset)
            .opacity(opacity)
            .onAppear {
                withAnimation(.weekSpring.delay(delay)) {
                    offset = 0
                    opacity = 1
                }
            }
    }
}

/// 缩放动画修饰符
struct ScaleInModifier: ViewModifier {
    @State private var scale: CGFloat = 0.8
    @State private var opacity: Double = 0
    let delay: Double
    
    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .opacity(opacity)
            .onAppear {
                withAnimation(.weekSpring.delay(delay)) {
                    scale = 1
                    opacity = 1
                }
            }
    }
}

/// 庆祝动画修饰符
struct CelebrationModifier: ViewModifier {
    @State private var scale: CGFloat = 1
    @State private var rotation: Double = 0
    let isTriggered: Bool
    
    func body(content: Content) -> some View {
        content
            .scaleEffect(scale)
            .rotationEffect(.degrees(rotation))
            .onChange(of: isTriggered) { _, triggered in
                if triggered {
                    withAnimation(.weekCelebration) {
                        scale = 1.2
                        rotation = 5
                    }
                    withAnimation(.weekCelebration.delay(0.2)) {
                        scale = 1
                        rotation = 0
                    }
                }
            }
    }
}

// MARK: - View Extensions

extension View {
    /// 淡入动画
    func fadeIn(delay: Double = 0) -> some View {
        modifier(FadeInModifier(delay: delay))
    }
    
    /// 滑入动画
    func slideIn(delay: Double = 0) -> some View {
        modifier(SlideInModifier(delay: delay))
    }
    
    /// 缩放动画
    func scaleIn(delay: Double = 0) -> some View {
        modifier(ScaleInModifier(delay: delay))
    }
    
    /// 庆祝动画
    func celebration(isTriggered: Bool) -> some View {
        modifier(CelebrationModifier(isTriggered: isTriggered))
    }

    /// Marks a card/tile as the source for an iOS 18 native GPU-composited zoom transition.
    @ViewBuilder
    func weekZoomTransitionSource<ID: Hashable>(
        id: ID,
        in namespace: Namespace.ID?
    ) -> some View {
        if let namespace {
            self.matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }

    /// Applies an iOS 18 native zoom navigation transition when `reduceMotion` is off;
    /// falls back to the standard push transition when `reduceMotion` is on.
    @ViewBuilder
    func weekZoomNavigationDestination<ID: Hashable>(
        sourceID: ID,
        in namespace: Namespace.ID?,
        reduceMotion: Bool
    ) -> some View {
        if let namespace, !reduceMotion {
            self.navigationTransition(.zoom(sourceID: sourceID, in: namespace))
        } else {
            self
        }
    }
}
