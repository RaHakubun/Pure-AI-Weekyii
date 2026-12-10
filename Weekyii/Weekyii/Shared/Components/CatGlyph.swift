import SwiftUI
import UIKit

// MARK: - 猫猫 glyph set

/// The 猫猫 (Catnap) icon set: solid silhouettes on a 24 × 24 grid with the
/// eyes, nose and folds punched out, like die-cut stickers. A 1.5 pt pencil
/// outline turned into a smudge at 18–25 pt; a filled shape with negative-space
/// features still reads as a cat at tab-bar size. Every glyph takes the current
/// foreground style, so it tints like an SF Symbol and renders as a template
/// image in the tab bar.
enum CatGlyph: String, CaseIterable {
    /// 正脸，醒着。当下 / 今日 / 进行中。
    case face
    /// 正脸，眯着眼打盹。草稿。
    case doze
    /// 蜷成一团睡觉。过去 / 冻结 / 空白。
    case curl
    /// 坐着的背影，望着一颗星。未来。
    case gaze
    /// 纸箱里探出一颗头。扩展 / 项目。
    case box
    /// 项圈上的铃铛。我的 / 设置 / VIP。
    case bell
    /// 一只肉垫。常规任务 / 有记录。
    case paw
    /// 长着猫耳的闹钟。截止任务 / 时间。
    case alarm
    /// 毛线球，拖着一截线头。休闲任务 / 习惯。
    case yarn
    /// 吃干净的鱼骨。已完成。
    case bone
    /// 一条完整的小鱼。还没吃的，留给奖励和空状态。
    case fish

    /// SF Symbol names a call site may pass that this set redraws. Anything not
    /// listed keeps its system symbol, so plain calendars and chevrons stay crisp.
    init?(systemName: String) {
        switch systemName {
        case "target", "sun.max", "sun.max.fill", "flame", "flame.fill":
            self = .face
        case "clock", "clock.fill", "hourglass", "hourglass.circle", "hourglass.circle.fill":
            self = .alarm
        case "clock.arrow.circlepath", "snowflake":
            self = .curl
        case "square.grid.2x2", "circle.grid.2x2", "folder", "folder.fill":
            self = .box
        case "gearshape", "gearshape.fill":
            self = .bell
        case "checkmark.circle", "checkmark.circle.fill", "checkmark.seal", "checkmark.seal.fill":
            self = .bone
        case "leaf", "leaf.fill", "repeat", "repeat.circle", "repeat.circle.fill":
            self = .yarn
        default:
            return nil
        }
    }

    /// Tab-bar icons. 未来 is the cat looking out at a star; elsewhere a
    /// calendar stays a calendar.
    init?(tabSystemName systemName: String) {
        switch systemName {
        case "calendar":
            self = .gaze
        default:
            self.init(systemName: systemName)
        }
    }

    /// Built-in task types that still wear their shipped icon.
    init?(builtInType kind: TaskType, iconName: String) {
        guard iconName == kind.iconName else { return nil }
        switch kind {
        case .regular: self = .paw
        case .ddl: self = .alarm
        case .leisure: self = .yarn
        }
    }

    /// The mark inside a day-status pill.
    init(status: DayStatus) {
        switch status {
        case .empty: self = .curl
        case .draft: self = .doze
        case .execute: self = .face
        case .completed: self = .bone
        case .expired: self = .curl
        }
    }
}

// MARK: - Drawing

/// One drawing step of a glyph, in 24 × 24 grid units.
struct CatGlyphLayer {
    enum Paint {
        case fill
        case stroke(CGFloat)
    }

    let paint: Paint
    /// Punches the path out of everything drawn before it (eyes, nose, folds).
    let cuts: Bool
    let path: Path
}

extension CatGlyph {
    /// Drawn in order: the silhouette, then the cut-outs, then any strokes that
    /// sit on top (tails, alarm legs). Generated from the approved v2 preview.
    var layers: [CatGlyphLayer] {
        switch self {
        case .face:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 4.6, y: 13.6))
                p.addCurve(to: CGPoint(x: 5.8, y: 8.7), control1: CGPoint(x: 4.6, y: 11.3), control2: CGPoint(x: 5.1, y: 9.7))
                p.addLine(to: CGPoint(x: 5.4, y: 4.2))
                p.addQuadCurve(to: CGPoint(x: 6.2, y: 3.7), control: CGPoint(x: 5.4, y: 3.2))
                p.addLine(to: CGPoint(x: 9.7, y: 6.6))
                p.addQuadCurve(to: CGPoint(x: 14.3, y: 6.6), control: CGPoint(x: 12, y: 6))
                p.addLine(to: CGPoint(x: 17.8, y: 3.7))
                p.addQuadCurve(to: CGPoint(x: 18.6, y: 4.2), control: CGPoint(x: 18.6, y: 3.2))
                p.addLine(to: CGPoint(x: 18.2, y: 8.7))
                p.addCurve(to: CGPoint(x: 19.4, y: 13.6), control1: CGPoint(x: 18.9, y: 9.7), control2: CGPoint(x: 19.4, y: 11.3))
                p.addCurve(to: CGPoint(x: 12, y: 20.6), control1: CGPoint(x: 19.4, y: 18), control2: CGPoint(x: 16.2, y: 20.6))
                p.addCurve(to: CGPoint(x: 4.6, y: 13.6), control1: CGPoint(x: 7.8, y: 20.6), control2: CGPoint(x: 4.6, y: 18))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .fill, cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 7.9, y: 13.1))
                p.addCurve(to: CGPoint(x: 8.42, y: 14.27), control1: CGPoint(x: 7.9, y: 13.58), control2: CGPoint(x: 8.1, y: 14.03))
                p.addCurve(to: CGPoint(x: 9.48, y: 14.27), control1: CGPoint(x: 8.75, y: 14.51), control2: CGPoint(x: 9.15, y: 14.51))
                p.addCurve(to: CGPoint(x: 10, y: 13.1), control1: CGPoint(x: 9.8, y: 14.03), control2: CGPoint(x: 10, y: 13.58))
                p.addCurve(to: CGPoint(x: 9.48, y: 11.93), control1: CGPoint(x: 10, y: 12.62), control2: CGPoint(x: 9.8, y: 12.17))
                p.addCurve(to: CGPoint(x: 8.42, y: 11.93), control1: CGPoint(x: 9.15, y: 11.69), control2: CGPoint(x: 8.75, y: 11.69))
                p.addCurve(to: CGPoint(x: 7.9, y: 13.1), control1: CGPoint(x: 8.1, y: 12.17), control2: CGPoint(x: 7.9, y: 12.62))
                p.closeSubpath()
                p.move(to: CGPoint(x: 14, y: 13.1))
                p.addCurve(to: CGPoint(x: 14.52, y: 14.27), control1: CGPoint(x: 14, y: 13.58), control2: CGPoint(x: 14.2, y: 14.03))
                p.addCurve(to: CGPoint(x: 15.58, y: 14.27), control1: CGPoint(x: 14.85, y: 14.51), control2: CGPoint(x: 15.25, y: 14.51))
                p.addCurve(to: CGPoint(x: 16.1, y: 13.1), control1: CGPoint(x: 15.9, y: 14.03), control2: CGPoint(x: 16.1, y: 13.58))
                p.addCurve(to: CGPoint(x: 15.58, y: 11.93), control1: CGPoint(x: 16.1, y: 12.62), control2: CGPoint(x: 15.9, y: 12.17))
                p.addCurve(to: CGPoint(x: 14.52, y: 11.93), control1: CGPoint(x: 15.25, y: 11.69), control2: CGPoint(x: 14.85, y: 11.69))
                p.addCurve(to: CGPoint(x: 14, y: 13.1), control1: CGPoint(x: 14.2, y: 12.17), control2: CGPoint(x: 14, y: 12.62))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .fill, cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 11, y: 15.6))
                p.addLine(to: CGPoint(x: 13, y: 15.6))
                p.addLine(to: CGPoint(x: 12, y: 16.7))
                p.closeSubpath()
            })
            ]
        case .doze:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 4.6, y: 13.6))
                p.addCurve(to: CGPoint(x: 5.8, y: 8.7), control1: CGPoint(x: 4.6, y: 11.3), control2: CGPoint(x: 5.1, y: 9.7))
                p.addLine(to: CGPoint(x: 5.4, y: 4.2))
                p.addQuadCurve(to: CGPoint(x: 6.2, y: 3.7), control: CGPoint(x: 5.4, y: 3.2))
                p.addLine(to: CGPoint(x: 9.7, y: 6.6))
                p.addQuadCurve(to: CGPoint(x: 14.3, y: 6.6), control: CGPoint(x: 12, y: 6))
                p.addLine(to: CGPoint(x: 17.8, y: 3.7))
                p.addQuadCurve(to: CGPoint(x: 18.6, y: 4.2), control: CGPoint(x: 18.6, y: 3.2))
                p.addLine(to: CGPoint(x: 18.2, y: 8.7))
                p.addCurve(to: CGPoint(x: 19.4, y: 13.6), control1: CGPoint(x: 18.9, y: 9.7), control2: CGPoint(x: 19.4, y: 11.3))
                p.addCurve(to: CGPoint(x: 12, y: 20.6), control1: CGPoint(x: 19.4, y: 18), control2: CGPoint(x: 16.2, y: 20.6))
                p.addCurve(to: CGPoint(x: 4.6, y: 13.6), control1: CGPoint(x: 7.8, y: 20.6), control2: CGPoint(x: 4.6, y: 18))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.1), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 7.8, y: 13.4))
                p.addQuadCurve(to: CGPoint(x: 10.2, y: 13.4), control: CGPoint(x: 9, y: 14.4))
                p.move(to: CGPoint(x: 13.8, y: 13.4))
                p.addQuadCurve(to: CGPoint(x: 16.2, y: 13.4), control: CGPoint(x: 15, y: 14.4))
            }),
            CatGlyphLayer(paint: .fill, cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 11, y: 15.6))
                p.addLine(to: CGPoint(x: 13, y: 15.6))
                p.addLine(to: CGPoint(x: 12, y: 16.7))
                p.closeSubpath()
            })
            ]
        case .curl:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 12.6, y: 6.4))
                p.addCurve(to: CGPoint(x: 21, y: 13.8), control1: CGPoint(x: 17.6, y: 6.4), control2: CGPoint(x: 21, y: 9.6))
                p.addCurve(to: CGPoint(x: 12.4, y: 20.8), control1: CGPoint(x: 21, y: 18), control2: CGPoint(x: 17.4, y: 20.8))
                p.addCurve(to: CGPoint(x: 3.2, y: 14.6), control1: CGPoint(x: 7.6, y: 20.8), control2: CGPoint(x: 3.2, y: 18.6))
                p.addCurve(to: CGPoint(x: 4.3, y: 11), control1: CGPoint(x: 3.2, y: 13.2), control2: CGPoint(x: 3.6, y: 12))
                p.addLine(to: CGPoint(x: 3.9, y: 6.9))
                p.addQuadCurve(to: CGPoint(x: 4.7, y: 6.5), control: CGPoint(x: 3.9, y: 6))
                p.addLine(to: CGPoint(x: 7.6, y: 8.6))
                p.addCurve(to: CGPoint(x: 12.6, y: 6.4), control1: CGPoint(x: 9, y: 7.2), control2: CGPoint(x: 10.6, y: 6.4))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.0), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 5.3, y: 13.2))
                p.addQuadCurve(to: CGPoint(x: 7.5, y: 13.2), control: CGPoint(x: 6.4, y: 14.1))
            }),
            CatGlyphLayer(paint: .stroke(1.15), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 8.6, y: 18.3))
                p.addCurve(to: CGPoint(x: 19, y: 15), control1: CGPoint(x: 12.6, y: 19.4), control2: CGPoint(x: 17.4, y: 18.4))
            }),
            CatGlyphLayer(paint: .stroke(1.0), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 11, y: 9.2))
                p.addQuadCurve(to: CGPoint(x: 12, y: 13.2), control: CGPoint(x: 10.6, y: 11.6))
            })
            ]
        case .gaze:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 9.6, y: 3.9))
                p.addLine(to: CGPoint(x: 9.8, y: 6.4))
                p.addCurve(to: CGPoint(x: 9, y: 8.6), control1: CGPoint(x: 9.28, y: 7.02), control2: CGPoint(x: 9, y: 7.8))
                p.addCurve(to: CGPoint(x: 10.2, y: 11.2), control1: CGPoint(x: 8.98, y: 9.6), control2: CGPoint(x: 9.43, y: 10.56))
                p.addCurve(to: CGPoint(x: 6.8, y: 21), control1: CGPoint(x: 7.8, y: 12.4), control2: CGPoint(x: 6.6, y: 15.4))
                p.addLine(to: CGPoint(x: 16.6, y: 21))
                p.addCurve(to: CGPoint(x: 13.2, y: 11.2), control1: CGPoint(x: 16.9, y: 15.4), control2: CGPoint(x: 15.6, y: 12.4))
                p.addCurve(to: CGPoint(x: 14.4, y: 8.6), control1: CGPoint(x: 13.97, y: 10.56), control2: CGPoint(x: 14.42, y: 9.6))
                p.addCurve(to: CGPoint(x: 13.6, y: 6.4), control1: CGPoint(x: 14.4, y: 7.8), control2: CGPoint(x: 14.12, y: 7.02))
                p.addLine(to: CGPoint(x: 13.8, y: 3.9))
                p.addLine(to: CGPoint(x: 11.9, y: 5.4))
                p.addLine(to: CGPoint(x: 11.5, y: 5.4))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.9), cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 16.2, y: 20.6))
                p.addCurve(to: CGPoint(x: 20.4, y: 15.6), control1: CGPoint(x: 19.6, y: 20.6), control2: CGPoint(x: 21, y: 18.6))
            }),
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 19.4, y: 2.6))
                p.addLine(to: CGPoint(x: 20, y: 4.2))
                p.addLine(to: CGPoint(x: 21.6, y: 4.8))
                p.addLine(to: CGPoint(x: 20, y: 5.4))
                p.addLine(to: CGPoint(x: 19.4, y: 7))
                p.addLine(to: CGPoint(x: 18.8, y: 5.4))
                p.addLine(to: CGPoint(x: 17.2, y: 4.8))
                p.addLine(to: CGPoint(x: 18.8, y: 4.2))
                p.closeSubpath()
            })
            ]
        case .box:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 3.4, y: 12.2))
                p.addLine(to: CGPoint(x: 20.6, y: 12.2))
                p.addLine(to: CGPoint(x: 20.6, y: 19.4))
                p.addQuadCurve(to: CGPoint(x: 19, y: 21), control: CGPoint(x: 20.6, y: 21))
                p.addLine(to: CGPoint(x: 5, y: 21))
                p.addQuadCurve(to: CGPoint(x: 3.4, y: 19.4), control: CGPoint(x: 3.4, y: 21))
                p.closeSubpath()
                p.move(to: CGPoint(x: 7, y: 12.2))
                p.addCurve(to: CGPoint(x: 12, y: 8), control1: CGPoint(x: 7, y: 9.6), control2: CGPoint(x: 8.6, y: 8))
                p.addCurve(to: CGPoint(x: 17, y: 12.2), control1: CGPoint(x: 15.4, y: 8), control2: CGPoint(x: 17, y: 9.6))
                p.closeSubpath()
                p.move(to: CGPoint(x: 7.4, y: 9.6))
                p.addLine(to: CGPoint(x: 7.1, y: 5.6))
                p.addQuadCurve(to: CGPoint(x: 7.8, y: 5.2), control: CGPoint(x: 7.1, y: 4.8))
                p.addLine(to: CGPoint(x: 10.2, y: 7.3))
                p.closeSubpath()
                p.move(to: CGPoint(x: 16.6, y: 9.6))
                p.addLine(to: CGPoint(x: 16.9, y: 5.6))
                p.addQuadCurve(to: CGPoint(x: 16.2, y: 5.2), control: CGPoint(x: 16.9, y: 4.8))
                p.addLine(to: CGPoint(x: 13.8, y: 7.3))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.3), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 2.6, y: 12.6))
                p.addLine(to: CGPoint(x: 21.4, y: 12.6))
            }),
            CatGlyphLayer(paint: .fill, cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 9.3, y: 10.4))
                p.addCurve(to: CGPoint(x: 9.72, y: 11.22), control1: CGPoint(x: 9.3, y: 10.74), control2: CGPoint(x: 9.46, y: 11.05))
                p.addCurve(to: CGPoint(x: 10.58, y: 11.22), control1: CGPoint(x: 9.99, y: 11.39), control2: CGPoint(x: 10.31, y: 11.39))
                p.addCurve(to: CGPoint(x: 11, y: 10.4), control1: CGPoint(x: 10.84, y: 11.05), control2: CGPoint(x: 11, y: 10.74))
                p.addCurve(to: CGPoint(x: 10.58, y: 9.58), control1: CGPoint(x: 11, y: 10.06), control2: CGPoint(x: 10.84, y: 9.75))
                p.addCurve(to: CGPoint(x: 9.72, y: 9.58), control1: CGPoint(x: 10.31, y: 9.41), control2: CGPoint(x: 9.99, y: 9.41))
                p.addCurve(to: CGPoint(x: 9.3, y: 10.4), control1: CGPoint(x: 9.46, y: 9.75), control2: CGPoint(x: 9.3, y: 10.06))
                p.closeSubpath()
                p.move(to: CGPoint(x: 13, y: 10.4))
                p.addCurve(to: CGPoint(x: 13.42, y: 11.22), control1: CGPoint(x: 13, y: 10.74), control2: CGPoint(x: 13.16, y: 11.05))
                p.addCurve(to: CGPoint(x: 14.28, y: 11.22), control1: CGPoint(x: 13.69, y: 11.39), control2: CGPoint(x: 14.01, y: 11.39))
                p.addCurve(to: CGPoint(x: 14.7, y: 10.4), control1: CGPoint(x: 14.54, y: 11.05), control2: CGPoint(x: 14.7, y: 10.74))
                p.addCurve(to: CGPoint(x: 14.28, y: 9.58), control1: CGPoint(x: 14.7, y: 10.06), control2: CGPoint(x: 14.54, y: 9.75))
                p.addCurve(to: CGPoint(x: 13.42, y: 9.58), control1: CGPoint(x: 14.01, y: 9.41), control2: CGPoint(x: 13.69, y: 9.41))
                p.addCurve(to: CGPoint(x: 13, y: 10.4), control1: CGPoint(x: 13.16, y: 9.75), control2: CGPoint(x: 13, y: 10.06))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.0), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 8.6, y: 16.4))
                p.addLine(to: CGPoint(x: 15.4, y: 16.4))
            })
            ]
        case .bell:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 12, y: 7.2))
                p.addCurve(to: CGPoint(x: 18.59, y: 13.8), control1: CGPoint(x: 15.64, y: 7.2), control2: CGPoint(x: 18.6, y: 10.16))
                p.addCurve(to: CGPoint(x: 12, y: 20.4), control1: CGPoint(x: 18.59, y: 17.45), control2: CGPoint(x: 15.64, y: 20.4))
                p.addCurve(to: CGPoint(x: 5.4, y: 13.8), control1: CGPoint(x: 8.35, y: 20.4), control2: CGPoint(x: 5.4, y: 17.45))
                p.addCurve(to: CGPoint(x: 11.99, y: 7.2), control1: CGPoint(x: 5.39, y: 10.16), control2: CGPoint(x: 8.35, y: 7.2))
                p.closeSubpath()
                p.move(to: CGPoint(x: 10.4, y: 7.4))
                p.addLine(to: CGPoint(x: 10.6, y: 5.6))
                p.addQuadCurve(to: CGPoint(x: 13.4, y: 5.6), control: CGPoint(x: 12, y: 4.6))
                p.addLine(to: CGPoint(x: 13.6, y: 7.4))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.2), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 5.8, y: 13.3))
                p.addLine(to: CGPoint(x: 18.2, y: 13.3))
            }),
            CatGlyphLayer(paint: .fill, cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 10.9, y: 16.4))
                p.addCurve(to: CGPoint(x: 12, y: 17.5), control1: CGPoint(x: 10.9, y: 17.01), control2: CGPoint(x: 11.39, y: 17.5))
                p.addCurve(to: CGPoint(x: 13.1, y: 16.4), control1: CGPoint(x: 12.61, y: 17.5), control2: CGPoint(x: 13.1, y: 17.01))
                p.addCurve(to: CGPoint(x: 12.55, y: 15.45), control1: CGPoint(x: 13.1, y: 16.01), control2: CGPoint(x: 12.89, y: 15.64))
                p.addCurve(to: CGPoint(x: 11.45, y: 15.45), control1: CGPoint(x: 12.21, y: 15.25), control2: CGPoint(x: 11.79, y: 15.25))
                p.addCurve(to: CGPoint(x: 10.9, y: 16.4), control1: CGPoint(x: 11.11, y: 15.64), control2: CGPoint(x: 10.9, y: 16.01))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.0), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 12, y: 17.2))
                p.addLine(to: CGPoint(x: 12, y: 19.6))
            })
            ]
        case .paw:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 12, y: 12.2))
                p.addCurve(to: CGPoint(x: 17.8, y: 17.6), control1: CGPoint(x: 15.4, y: 12.2), control2: CGPoint(x: 17.8, y: 15.2))
                p.addCurve(to: CGPoint(x: 14.4, y: 20.2), control1: CGPoint(x: 17.8, y: 19.6), control2: CGPoint(x: 16.2, y: 20.6))
                p.addQuadCurve(to: CGPoint(x: 9.6, y: 20.2), control: CGPoint(x: 12, y: 19.6))
                p.addCurve(to: CGPoint(x: 6.2, y: 17.6), control1: CGPoint(x: 7.8, y: 20.6), control2: CGPoint(x: 6.2, y: 19.6))
                p.addCurve(to: CGPoint(x: 12, y: 12.2), control1: CGPoint(x: 6.2, y: 15.2), control2: CGPoint(x: 8.6, y: 12.2))
                p.closeSubpath()
                p.move(to: CGPoint(x: 4.2, y: 10.4))
                p.addCurve(to: CGPoint(x: 5.35, y: 12.9), control1: CGPoint(x: 4.15, y: 11.37), control2: CGPoint(x: 4.61, y: 12.36))
                p.addCurve(to: CGPoint(x: 7.6, y: 12.9), control1: CGPoint(x: 6.09, y: 13.45), control2: CGPoint(x: 6.98, y: 13.45))
                p.addCurve(to: CGPoint(x: 8.2, y: 10.4), control1: CGPoint(x: 8.22, y: 12.36), control2: CGPoint(x: 8.46, y: 11.37))
                p.addCurve(to: CGPoint(x: 7.05, y: 7.9), control1: CGPoint(x: 8.25, y: 9.43), control2: CGPoint(x: 7.79, y: 8.44))
                p.addCurve(to: CGPoint(x: 4.8, y: 7.9), control1: CGPoint(x: 6.31, y: 7.35), control2: CGPoint(x: 5.42, y: 7.35))
                p.addCurve(to: CGPoint(x: 4.2, y: 10.4), control1: CGPoint(x: 4.18, y: 8.44), control2: CGPoint(x: 3.94, y: 9.43))
                p.closeSubpath()
                p.move(to: CGPoint(x: 8, y: 6.4))
                p.addCurve(to: CGPoint(x: 10, y: 9), control1: CGPoint(x: 8, y: 7.84), control2: CGPoint(x: 8.9, y: 9))
                p.addCurve(to: CGPoint(x: 12, y: 6.4), control1: CGPoint(x: 11.1, y: 9), control2: CGPoint(x: 12, y: 7.84))
                p.addCurve(to: CGPoint(x: 10, y: 3.8), control1: CGPoint(x: 12, y: 4.96), control2: CGPoint(x: 11.1, y: 3.8))
                p.addCurve(to: CGPoint(x: 8, y: 6.4), control1: CGPoint(x: 8.9, y: 3.8), control2: CGPoint(x: 8, y: 4.96))
                p.closeSubpath()
                p.move(to: CGPoint(x: 12, y: 6.4))
                p.addCurve(to: CGPoint(x: 14, y: 9), control1: CGPoint(x: 12, y: 7.84), control2: CGPoint(x: 12.9, y: 9))
                p.addCurve(to: CGPoint(x: 16, y: 6.4), control1: CGPoint(x: 15.1, y: 9), control2: CGPoint(x: 16, y: 7.84))
                p.addCurve(to: CGPoint(x: 14, y: 3.8), control1: CGPoint(x: 16, y: 4.96), control2: CGPoint(x: 15.1, y: 3.8))
                p.addCurve(to: CGPoint(x: 12, y: 6.4), control1: CGPoint(x: 12.9, y: 3.8), control2: CGPoint(x: 12, y: 4.96))
                p.closeSubpath()
                p.move(to: CGPoint(x: 15.8, y: 10.4))
                p.addCurve(to: CGPoint(x: 16.4, y: 12.9), control1: CGPoint(x: 15.54, y: 11.37), control2: CGPoint(x: 15.78, y: 12.36))
                p.addCurve(to: CGPoint(x: 18.65, y: 12.9), control1: CGPoint(x: 17.02, y: 13.45), control2: CGPoint(x: 17.91, y: 13.45))
                p.addCurve(to: CGPoint(x: 19.8, y: 10.4), control1: CGPoint(x: 19.39, y: 12.36), control2: CGPoint(x: 19.85, y: 11.37))
                p.addCurve(to: CGPoint(x: 19.2, y: 7.9), control1: CGPoint(x: 20.06, y: 9.43), control2: CGPoint(x: 19.82, y: 8.44))
                p.addCurve(to: CGPoint(x: 16.95, y: 7.9), control1: CGPoint(x: 18.58, y: 7.35), control2: CGPoint(x: 17.69, y: 7.35))
                p.addCurve(to: CGPoint(x: 15.8, y: 10.4), control1: CGPoint(x: 16.21, y: 8.44), control2: CGPoint(x: 15.75, y: 9.43))
                p.closeSubpath()
            })
            ]
        case .alarm:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 12, y: 6.2))
                p.addCurve(to: CGPoint(x: 19.39, y: 13.6), control1: CGPoint(x: 16.09, y: 6.2), control2: CGPoint(x: 19.4, y: 9.52))
                p.addCurve(to: CGPoint(x: 11.99, y: 21), control1: CGPoint(x: 19.39, y: 17.69), control2: CGPoint(x: 16.08, y: 21))
                p.addCurve(to: CGPoint(x: 4.6, y: 13.6), control1: CGPoint(x: 7.91, y: 21), control2: CGPoint(x: 4.6, y: 17.69))
                p.addCurve(to: CGPoint(x: 11.99, y: 6.2), control1: CGPoint(x: 4.59, y: 9.52), control2: CGPoint(x: 7.9, y: 6.2))
                p.closeSubpath()
                p.move(to: CGPoint(x: 4.6, y: 8.6))
                p.addLine(to: CGPoint(x: 4, y: 3.6))
                p.addQuadCurve(to: CGPoint(x: 4.8, y: 3.2), control: CGPoint(x: 4, y: 2.8))
                p.addLine(to: CGPoint(x: 8.8, y: 5.8))
                p.closeSubpath()
                p.move(to: CGPoint(x: 19.4, y: 8.6))
                p.addLine(to: CGPoint(x: 20, y: 3.6))
                p.addQuadCurve(to: CGPoint(x: 19.2, y: 3.2), control: CGPoint(x: 20, y: 2.8))
                p.addLine(to: CGPoint(x: 15.2, y: 5.8))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.6), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 12, y: 9.6))
                p.addLine(to: CGPoint(x: 12, y: 13.6))
                p.addLine(to: CGPoint(x: 14.6, y: 15.4))
            }),
            CatGlyphLayer(paint: .stroke(1.6), cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 7.2, y: 20.6))
                p.addLine(to: CGPoint(x: 6, y: 22))
                p.move(to: CGPoint(x: 16.8, y: 20.6))
                p.addLine(to: CGPoint(x: 18, y: 22))
            })
            ]
        case .yarn:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 11.4, y: 4.6))
                p.addCurve(to: CGPoint(x: 18.99, y: 12.2), control1: CGPoint(x: 15.6, y: 4.6), control2: CGPoint(x: 19, y: 8.01))
                p.addCurve(to: CGPoint(x: 11.4, y: 19.8), control1: CGPoint(x: 18.99, y: 16.4), control2: CGPoint(x: 15.59, y: 19.8))
                p.addCurve(to: CGPoint(x: 3.8, y: 12.2), control1: CGPoint(x: 7.2, y: 19.8), control2: CGPoint(x: 3.8, y: 16.4))
                p.addCurve(to: CGPoint(x: 11.39, y: 4.6), control1: CGPoint(x: 3.79, y: 8.01), control2: CGPoint(x: 7.19, y: 4.6))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.05), cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 5.4, y: 9.4))
                p.addCurve(to: CGPoint(x: 16.6, y: 15.8), control1: CGPoint(x: 9, y: 9), control2: CGPoint(x: 13.6, y: 11))
                p.move(to: CGPoint(x: 4.6, y: 13.4))
                p.addCurve(to: CGPoint(x: 13, y: 19.4), control1: CGPoint(x: 8, y: 13.2), control2: CGPoint(x: 11.6, y: 15.6))
                p.move(to: CGPoint(x: 9.6, y: 5))
                p.addCurve(to: CGPoint(x: 18.8, y: 9.2), control1: CGPoint(x: 13, y: 6.4), control2: CGPoint(x: 17.6, y: 7.4))
            }),
            CatGlyphLayer(paint: .stroke(1.5), cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 17.6, y: 16.6))
                p.addCurve(to: CGPoint(x: 21.6, y: 20.6), control1: CGPoint(x: 19.6, y: 18), control2: CGPoint(x: 21, y: 18.6))
            })
            ]
        case .bone:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 2.6, y: 12))
                p.addLine(to: CGPoint(x: 6, y: 8.8))
                p.addLine(to: CGPoint(x: 6, y: 15.2))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .stroke(1.7), cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 6, y: 12))
                p.addLine(to: CGPoint(x: 17.2, y: 12))
                p.move(to: CGPoint(x: 8.8, y: 8.6))
                p.addLine(to: CGPoint(x: 8.8, y: 15.4))
                p.move(to: CGPoint(x: 11.6, y: 8))
                p.addLine(to: CGPoint(x: 11.6, y: 16))
                p.move(to: CGPoint(x: 14.4, y: 8.6))
                p.addLine(to: CGPoint(x: 14.4, y: 15.4))
            }),
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 17, y: 12))
                p.addCurve(to: CGPoint(x: 18.6, y: 14.94), control1: CGPoint(x: 17, y: 13.21), control2: CGPoint(x: 17.61, y: 14.34))
                p.addCurve(to: CGPoint(x: 21.8, y: 14.94), control1: CGPoint(x: 19.59, y: 15.55), control2: CGPoint(x: 20.81, y: 15.55))
                p.addCurve(to: CGPoint(x: 23.4, y: 12), control1: CGPoint(x: 22.79, y: 14.34), control2: CGPoint(x: 23.4, y: 13.21))
                p.addCurve(to: CGPoint(x: 21.8, y: 9.06), control1: CGPoint(x: 23.4, y: 10.79), control2: CGPoint(x: 22.79, y: 9.66))
                p.addCurve(to: CGPoint(x: 18.6, y: 9.06), control1: CGPoint(x: 20.81, y: 8.45), control2: CGPoint(x: 19.59, y: 8.45))
                p.addCurve(to: CGPoint(x: 17, y: 12), control1: CGPoint(x: 17.61, y: 9.66), control2: CGPoint(x: 17, y: 10.79))
                p.closeSubpath()
            })
            ]
        case .fish:
            return [
            CatGlyphLayer(paint: .fill, cuts: false, path: Path { p in
                p.move(to: CGPoint(x: 3, y: 12))
                p.addCurve(to: CGPoint(x: 16.6, y: 10.4), control1: CGPoint(x: 6, y: 7.6), control2: CGPoint(x: 12, y: 6.6))
                p.addLine(to: CGPoint(x: 20.6, y: 7.4))
                p.addQuadCurve(to: CGPoint(x: 21.2, y: 7.8), control: CGPoint(x: 21.4, y: 7))
                p.addLine(to: CGPoint(x: 20.2, y: 12))
                p.addLine(to: CGPoint(x: 21.2, y: 16.2))
                p.addQuadCurve(to: CGPoint(x: 20.6, y: 16.6), control: CGPoint(x: 21.4, y: 17))
                p.addLine(to: CGPoint(x: 16.6, y: 13.6))
                p.addCurve(to: CGPoint(x: 3, y: 12), control1: CGPoint(x: 12, y: 17.4), control2: CGPoint(x: 6, y: 16.4))
                p.closeSubpath()
            }),
            CatGlyphLayer(paint: .fill, cuts: true, path: Path { p in
                p.move(to: CGPoint(x: 6.6, y: 11.2))
                p.addCurve(to: CGPoint(x: 7.55, y: 12.15), control1: CGPoint(x: 6.6, y: 11.72), control2: CGPoint(x: 7.03, y: 12.15))
                p.addCurve(to: CGPoint(x: 8.5, y: 11.2), control1: CGPoint(x: 8.07, y: 12.15), control2: CGPoint(x: 8.5, y: 11.72))
                p.addCurve(to: CGPoint(x: 7.55, y: 10.25), control1: CGPoint(x: 8.5, y: 10.68), control2: CGPoint(x: 8.07, y: 10.25))
                p.addCurve(to: CGPoint(x: 6.6, y: 11.2), control1: CGPoint(x: 7.03, y: 10.25), control2: CGPoint(x: 6.6, y: 10.68))
                p.closeSubpath()
            })
            ]
        }
    }
}

/// One glyph sized by its frame, drawn in the current foreground style.
struct CatGlyphView: View {
    let glyph: CatGlyph

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            guard side > 0 else { return }
            context.translateBy(x: (size.width - side) / 2, y: (size.height - side) / 2)
            context.scaleBy(x: side / 24, y: side / 24)
            // One transparency layer, so a die cut only erases this glyph and
            // never punches through to whatever is drawn behind the view.
            context.drawLayer { layerContext in
                for layer in glyph.layers {
                    var step = layerContext
                    step.blendMode = layer.cuts ? .destinationOut : .normal
                    switch layer.paint {
                    case .fill:
                        step.fill(layer.path, with: .foreground)
                    case .stroke(let width):
                        step.stroke(
                            layer.path,
                            with: .foreground,
                            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

// MARK: - Tab bar images

/// `tabItem` only accepts an `Image`, so the cat glyphs are rendered once into
/// template images the tab bar can tint.
@MainActor
enum CatTabIcon {
    private static var cache: [CatGlyph: UIImage] = [:]

    static func image(_ glyph: CatGlyph, fallbackSystemName: String) -> Image {
        if let cached = cache[glyph] {
            return Image(uiImage: cached)
        }
        let renderer = ImageRenderer(
            content: CatGlyphView(glyph: glyph)
                .foregroundStyle(Color.black)
                .frame(width: 26, height: 26)
        )
        renderer.scale = 3
        guard let rendered = renderer.uiImage else {
            return Image(systemName: fallbackSystemName)
        }
        let template = rendered.withRenderingMode(.alwaysTemplate)
        cache[glyph] = template
        return Image(uiImage: template)
    }
}

/// SF Symbol at call sites that are not on the shared `ThemedSymbol` path.
/// Middle-earth and Cat skins redraw matching symbols; classic themes keep the
/// system image, including its font, so those themes do not move.
struct CatCoveredSymbol: View {
    let systemName: String
    var pointSize: CGFloat
    @Environment(\.themeSkin) private var skin

    var body: some View {
        if skin.drawsMiddleEarthGlyphs, let glyph = LotrGlyph(systemName: systemName) {
            LotrGlyphView(glyph: glyph)
                .frame(width: pointSize, height: pointSize)
        } else if skin.glyphs == .cat, let glyph = CatGlyph(systemName: systemName) {
            CatGlyphView(glyph: glyph)
                .frame(width: pointSize, height: pointSize)
        } else if skin.glyphs == .astrolabe, let glyph = AstrolabeGlyph(systemName: systemName) {
            AstrolabeGlyphView(glyph: glyph)
                .frame(width: pointSize, height: pointSize)
        } else if skin.glyphs == .celadon, let glyph = CeladonGlyph(systemName: systemName) {
            CeladonGlyphView(glyph: glyph)
                .frame(width: pointSize, height: pointSize)
        } else {
            Image(systemName: systemName)
        }
    }
}

// MARK: - Ornaments

/// Two ears, each a rounded triangle with its base on the bottom edge of the
/// rect. Used on the focus panel (the panel is the cat) and over the wordmark.
struct CatEarPairShape: Shape {
    /// Draw only the smaller inner ear, inset from the outer one.
    var inner: Bool = false

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        func ear(baseLeft: CGFloat, tip: CGFloat, baseRight: CGFloat) {
            let tipPoint = CGPoint(x: rect.minX + w * tip, y: rect.minY + h * (inner ? 0.42 : 0.0))
            let left = CGPoint(x: rect.minX + w * baseLeft, y: rect.maxY)
            let right = CGPoint(x: rect.minX + w * baseRight, y: rect.maxY)
            // A short rounded cap at the tip instead of a sharp point.
            let capIn = h * (inner ? 0.08 : 0.14)
            path.move(to: left)
            path.addLine(to: CGPoint(x: tipPoint.x - (tipPoint.x - left.x) * 0.1, y: tipPoint.y + capIn))
            path.addQuadCurve(
                to: CGPoint(x: tipPoint.x + (right.x - tipPoint.x) * 0.1, y: tipPoint.y + capIn),
                control: tipPoint
            )
            path.addLine(to: right)
            path.closeSubpath()
        }
        if inner {
            ear(baseLeft: 0.12, tip: 0.15, baseRight: 0.24)
            ear(baseLeft: 0.76, tip: 0.85, baseRight: 0.88)
        } else {
            ear(baseLeft: 0.02, tip: 0.13, baseRight: 0.35)
            ear(baseLeft: 0.65, tip: 0.87, baseRight: 0.98)
        }
        return path
    }
}

/// A tail that drops out of the panel's bottom trailing corner and curls back.
/// Stroked with a round cap at roughly the width of the panel's corner radius.
struct CatTailShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        func q(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x / 60 * rect.width, y: rect.minY + y / 30 * rect.height)
        }
        path.move(to: q(4, 2))
        path.addCurve(to: q(46, 20), control1: q(14, 20), control2: q(34, 26))
        path.addCurve(to: q(50, 6), control1: q(54, 16), control2: q(56, 8))
        return path
    }
}

// MARK: - Full-Screen Storybook Cat-World Scene Backgrounds

/// Japanese picture-book style backgrounds exclusively for the 猫猫 (`.cat`) VIP theme.
/// Built from warm filled silhouettes, soft pastel clouds, plump paw prints, fish biscuits,
/// yarn balls, peeking cats and collar bells — zero geometric wireframes or technical rings.
struct CatSceneBackground: View {
    let variant: AstrolabeSceneVariant
    var animationsActive: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shouldAnimate: Bool {
        animationsActive && !reduceMotion
    }

    var body: some View {
        ZStack {
            pastelRoomWash
            if shouldAnimate {
                TimelineView(.animation(minimumInterval: 1.0 / 8.0)) { timeline in
                    storybookCanvas(time: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                storybookCanvas(time: 1.4)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: Soft Storybook Pastel Sky & Room Washes

    @ViewBuilder
    private var pastelRoomWash: some View {
        let isDark = colorScheme == .dark
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(hex: "#291E18"), Color(hex: "#1F1713"), Color(hex: "#1A1310"), Color(hex: "#251B15")]
                    : [Color(hex: "#F9E9D4"), Color(hex: "#FCF3E7"), Color(hex: "#FCF6EE"), Color(hex: "#F6E5CE")],
                startPoint: .top,
                endPoint: .bottom
            )

            switch variant {
            case .meridianDome:
                RadialGradient(
                    colors: [Color(hex: isDark ? "#7D4822" : "#FFE4B3").opacity(isDark ? 0.36 : 0.72), .clear],
                    center: .topTrailing,
                    startRadius: 12,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [Color(hex: isDark ? "#4F2E28" : "#FAD4C8").opacity(isDark ? 0.24 : 0.42), .clear],
                    center: .bottomLeading,
                    startRadius: 12,
                    endRadius: 340
                )

            case .armillaryArchive:
                RadialGradient(
                    colors: [Color(hex: isDark ? "#6E3A28" : "#FAD3BC").opacity(isDark ? 0.36 : 0.62), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 360
                )
                RadialGradient(
                    colors: [Color(hex: isDark ? "#3B2938" : "#EED9E2").opacity(isDark ? 0.30 : 0.44), .clear],
                    center: .bottomLeading,
                    startRadius: 16,
                    endRadius: 360
                )

            case .navigationChart:
                RadialGradient(
                    colors: [Color(hex: isDark ? "#233C2C" : "#D3E8CB").opacity(isDark ? 0.40 : 0.58), .clear],
                    center: .topLeading,
                    startRadius: 12,
                    endRadius: 350
                )
                RadialGradient(
                    colors: [Color(hex: isDark ? "#6B4122" : "#FDE0B5").opacity(isDark ? 0.30 : 0.52), .clear],
                    center: .bottomTrailing,
                    startRadius: 16,
                    endRadius: 360
                )

            case .nebulaConstellations:
                RadialGradient(
                    colors: [Color(hex: isDark ? "#24374C" : "#CFE2F2").opacity(isDark ? 0.38 : 0.52), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [Color(hex: isDark ? "#6E3E22" : "#FDE0BC").opacity(isDark ? 0.34 : 0.58), .clear],
                    center: .topLeading,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [Color(hex: isDark ? "#253B28" : "#D6EAD0").opacity(isDark ? 0.30 : 0.44), .clear],
                    center: .bottom,
                    startRadius: 14,
                    endRadius: 340
                )

            case .horologyVault:
                RadialGradient(
                    colors: [Color(hex: isDark ? "#734424" : "#FDE0B2").opacity(isDark ? 0.38 : 0.62), .clear],
                    center: .topTrailing,
                    startRadius: 10,
                    endRadius: 340
                )
                RadialGradient(
                    colors: [Color(hex: isDark ? "#4D2C28" : "#F8D5CC").opacity(isDark ? 0.28 : 0.42), .clear],
                    center: .bottomLeading,
                    startRadius: 16,
                    endRadius: 340
                )
            }
        }
    }

    // MARK: Picture-Book Scene Canvas

    private func storybookCanvas(time: TimeInterval) -> some View {
        let isDark = colorScheme == .dark
        let ginger = Color(hex: isDark ? "#F29A5E" : "#E58342")
        let gingerDeep = Color(hex: isDark ? "#B86634" : "#C55D27")
        let peach = Color(hex: isDark ? "#F2A7A0" : "#F29D94")
        let cream = Color(hex: isDark ? "#F7EBDD" : "#FFFBF4")
        let sage = Color(hex: isDark ? "#9BC485" : "#78A664")
        let sky = Color(hex: isDark ? "#8BB2D9" : "#7BA1C4")

        return Canvas { context, size in
            guard size.width > 20, size.height > 20 else { return }
            let breath = CGFloat(sin(time * 0.55))

            switch variant {
            case .meridianDome:
                drawSunnyWindowsillScene(
                    context: &context, size: size,
                    ginger: ginger, gingerDeep: gingerDeep, peach: peach, cream: cream,
                    breath: breath, isDark: isDark
                )
            case .armillaryArchive:
                drawNapBlanketPawScene(
                    context: &context, size: size,
                    ginger: ginger, gingerDeep: gingerDeep, peach: peach, cream: cream,
                    breath: breath, isDark: isDark
                )
            case .navigationChart:
                drawStargazingSillScene(
                    context: &context, size: size,
                    ginger: ginger, peach: peach, sage: sage, sky: sky, cream: cream,
                    breath: breath, isDark: isDark
                )
            case .nebulaConstellations:
                drawPlayroomBoxYarnScene(
                    context: &context, size: size,
                    ginger: ginger, gingerDeep: gingerDeep, peach: peach, sage: sage, sky: sky, cream: cream,
                    breath: breath, isDark: isDark
                )
            case .horologyVault:
                drawStudyBellCatScene(
                    context: &context, size: size,
                    ginger: ginger, gingerDeep: gingerDeep, peach: peach, cream: cream,
                    breath: breath, isDark: isDark
                )
            }
        }
    }

    // MARK: 1. 当下 / 本周 — 午后窗台 · 橘猫探头晒太阳

    private func drawSunnyWindowsillScene(
        context: inout GraphicsContext,
        size: CGSize,
        ginger: Color,
        gingerDeep: Color,
        peach: Color,
        cream: Color,
        breath: CGFloat,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height
        let swell = 0.88 + 0.12 * Double(breath)

        // Warm diagonal afternoon sunbeams (light) or soft moonlit window glow (dark)
        if !isDark {
            let bands: [(start: CGFloat, width: CGFloat, alpha: Double)] = [
                (0.38, 0.20, 0.68),
                (0.66, 0.12, 0.52),
                (0.84, 0.07, 0.42)
            ]
            let slant = h * 0.46
            for band in bands {
                let x0 = w * band.start
                let bw = w * band.width
                var strip = Path()
                strip.move(to: CGPoint(x: x0, y: 0))
                strip.addLine(to: CGPoint(x: x0 + bw, y: 0))
                strip.addLine(to: CGPoint(x: x0 + bw - slant, y: h))
                strip.addLine(to: CGPoint(x: x0 - slant, y: h))
                strip.closeSubpath()
                context.fill(
                    strip,
                    with: .linearGradient(
                        Gradient(colors: [cream.opacity(band.alpha * swell), cream.opacity(0)]),
                        startPoint: CGPoint(x: x0, y: 0),
                        endPoint: CGPoint(x: x0 - slant * 0.65, y: h * 0.72)
                    )
                )
            }
        } else {
            drawCrescentMoon(context: &context, center: CGPoint(x: w * 0.16, y: 72), radius: 22, color: ginger.opacity(0.34))
            drawPlumpStar(context: &context, center: CGPoint(x: w * 0.28, y: 58), radius: 6.5, color: cream.opacity(0.30))
        }

        // Peeking ginger cat head from upper-right edge!
        drawPeekingCatHead(
            context: &context,
            center: CGPoint(x: w - 34, y: 92 + breath * 1.5),
            scale: 1.05,
            rotation: -0.22,
            fur: ginger.opacity(isDark ? 0.34 : 0.32),
            stripe: gingerDeep.opacity(isDark ? 0.42 : 0.36),
            innerEar: peach.opacity(isDark ? 0.44 : 0.52)
        )

        // Plump pastel paw-print & fish biscuit floating on upper-left
        drawPlumpPaw(
            context: &context,
            center: CGPoint(x: 42, y: 112),
            scale: 1.05,
            rotation: 0.32,
            color: peach.opacity(isDark ? 0.28 : 0.42)
        )
        drawFishBiscuit(
            context: &context,
            center: CGPoint(x: 92, y: 66 - breath * 1.5),
            scale: 0.85,
            rotation: -0.20,
            color: ginger.opacity(isDark ? 0.26 : 0.30)
        )

        // Soft rolling pastel cushion hills + curled plush tail behind bottom tab bar
        drawSoftHills(
            context: &context,
            size: size,
            color1: ginger.opacity(isDark ? 0.16 : 0.18),
            color2: peach.opacity(isDark ? 0.12 : 0.16)
        )
        drawPlumpCurledTail(
            context: &context,
            origin: CGPoint(x: w - 18, y: h - 32),
            scale: 1.25,
            color: ginger.opacity(isDark ? 0.30 : 0.32)
        )
    }

    // MARK: 2. 过去 — 午睡毛毯 · 漫步猫爪印与打盹橘猫

    private func drawNapBlanketPawScene(
        context: inout GraphicsContext,
        size: CGSize,
        ginger: Color,
        gingerDeep: Color,
        peach: Color,
        cream: Color,
        breath: CGFloat,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height

        // Walking trail of 4 plump, staggered paw prints across the upper-right sky
        let paws: [(x: CGFloat, y: CGFloat, scale: CGFloat, rot: CGFloat, alpha: Double)] = [
            (w * 0.90, 56, 1.15, -0.35, 0.38),
            (w * 0.78, 86, 1.00, -0.52, 0.32),
            (w * 0.67, 66, 0.88, -0.28, 0.26),
            (w * 0.56, 98, 0.76, -0.45, 0.20)
        ]
        for (idx, p) in paws.enumerated() {
            let color = idx.isMultiple(of: 2) ? ginger : peach
            drawPlumpPaw(
                context: &context,
                center: CGPoint(x: p.x, y: p.y),
                scale: p.scale,
                rotation: p.rot,
                color: color.opacity(isDark ? p.alpha * 0.85 : p.alpha)
            )
        }

        // Two plump fish biscuits on the upper-left
        drawFishBiscuit(
            context: &context,
            center: CGPoint(x: w * 0.20, y: 74),
            scale: 1.0,
            rotation: 0.18,
            color: ginger.opacity(isDark ? 0.28 : 0.34)
        )
        drawFishBiscuit(
            context: &context,
            center: CGPoint(x: w * 0.34, y: 102),
            scale: 0.72,
            rotation: -0.26,
            color: peach.opacity(isDark ? 0.26 : 0.36)
        )

        // Cozy curled sleeping cat silhouette resting in the lower-left blanket corner
        drawSoftHills(
            context: &context,
            size: size,
            color1: peach.opacity(isDark ? 0.14 : 0.18),
            color2: ginger.opacity(isDark ? 0.16 : 0.16)
        )
        drawCurledSleepingCat(
            context: &context,
            center: CGPoint(x: 82, y: h - 54),
            scale: 1.35,
            fur: ginger.opacity(isDark ? 0.32 : 0.30),
            stripe: gingerDeep.opacity(isDark ? 0.40 : 0.34),
            breath: breath
        )
        // Soft floating nap clouds beside the sleeping cat
        drawFluffyCloud(context: &context, center: CGPoint(x: w - 66, y: h - 78), scale: 1.0, color: cream.opacity(isDark ? 0.10 : 0.55))
    }

    // MARK: 3. 未来 — 窗边望星 · 猫耳云与弯月小鱼星

    private func drawStargazingSillScene(
        context: inout GraphicsContext,
        size: CGSize,
        ginger: Color,
        peach: Color,
        sage: Color,
        sky: Color,
        cream: Color,
        breath: CGFloat,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height

        // Plump crescent moon + cat-ear cloud on upper-left
        drawCrescentMoon(
            context: &context,
            center: CGPoint(x: w * 0.17, y: 76),
            radius: 26,
            color: ginger.opacity(isDark ? 0.38 : 0.42)
        )
        drawCatEarCloud(
            context: &context,
            center: CGPoint(x: w * 0.34, y: 94 + breath * 1.5),
            scale: 1.05,
            color: cream.opacity(isDark ? 0.14 : 0.78),
            innerEar: peach.opacity(isDark ? 0.28 : 0.45)
        )

        // Sitting stargazer cat silhouette on upper-right looking up at plump stars & sky fish
        drawSittingCatSilhouette(
            context: &context,
            base: CGPoint(x: w - 44, y: 126),
            scale: 1.15,
            color: ginger.opacity(isDark ? 0.34 : 0.32)
        )
        drawPlumpStar(context: &context, center: CGPoint(x: w * 0.68, y: 60), radius: 9.0, color: ginger.opacity(isDark ? 0.44 : 0.48))
        drawPlumpStar(context: &context, center: CGPoint(x: w * 0.57, y: 84), radius: 6.0, color: sage.opacity(isDark ? 0.38 : 0.44))
        drawFishBiscuit(
            context: &context,
            center: CGPoint(x: w * 0.78, y: 54 - breath * 1.5),
            scale: 0.75,
            rotation: -0.30,
            color: sky.opacity(isDark ? 0.34 : 0.38)
        )

        // Soft sage & cream rolling garden hills + paw prints at bottom
        drawSoftHills(
            context: &context,
            size: size,
            color1: sage.opacity(isDark ? 0.18 : 0.24),
            color2: ginger.opacity(isDark ? 0.14 : 0.16)
        )
        drawPlumpPaw(context: &context, center: CGPoint(x: w - 54, y: h - 62), scale: 0.95, rotation: -0.35, color: ginger.opacity(isDark ? 0.26 : 0.32))
    }

    // MARK: 4. 扩展 — 猫猫纸箱游乐角 · 蓬松毛线球与探头小猫

    private func drawPlayroomBoxYarnScene(
        context: inout GraphicsContext,
        size: CGSize,
        ginger: Color,
        gingerDeep: Color,
        peach: Color,
        sage: Color,
        sky: Color,
        cream: Color,
        breath: CGFloat,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height

        // Plump tactile yarn ball on upper-right with playful curved tail-thread
        drawPlumpYarnBall(
            context: &context,
            center: CGPoint(x: w - 58, y: 80),
            radius: 34,
            fill: peach.opacity(isDark ? 0.32 : 0.44),
            accent: gingerDeep.opacity(isDark ? 0.38 : 0.34)
        )

        // Peeking cardboard-box cat silhouette on upper-left
        drawPeekingCatHead(
            context: &context,
            center: CGPoint(x: 56, y: 92 + breath * 1.2),
            scale: 1.0,
            rotation: 0.18,
            fur: ginger.opacity(isDark ? 0.34 : 0.34),
            stripe: gingerDeep.opacity(isDark ? 0.42 : 0.36),
            innerEar: peach.opacity(isDark ? 0.42 : 0.50)
        )
        drawFishBiscuit(
            context: &context,
            center: CGPoint(x: w * 0.40, y: 66),
            scale: 0.82,
            rotation: 0.15,
            color: sky.opacity(isDark ? 0.32 : 0.38)
        )

        // Soft organic pastel clouds peeking through Bento tile gutters
        drawFluffyCloud(context: &context, center: CGPoint(x: w * 0.14, y: h * 0.46), scale: 1.1, color: cream.opacity(isDark ? 0.08 : 0.58))
        drawFluffyCloud(context: &context, center: CGPoint(x: w * 0.88, y: h * 0.62), scale: 1.15, color: sage.opacity(isDark ? 0.14 : 0.22))

        // Bottom playful hills + paw prints
        drawSoftHills(
            context: &context,
            size: size,
            color1: sky.opacity(isDark ? 0.14 : 0.20),
            color2: ginger.opacity(isDark ? 0.16 : 0.18)
        )
        drawPlumpPaw(context: &context, center: CGPoint(x: 58, y: h - 62), scale: 1.0, rotation: 0.24, color: ginger.opacity(isDark ? 0.28 : 0.32))
    }

    // MARK: 5. 我的 / 设置 — 橘猫书房 · 蝴蝶结大铃铛与乖巧探头猫

    private func drawStudyBellCatScene(
        context: inout GraphicsContext,
        size: CGSize,
        ginger: Color,
        gingerDeep: Color,
        peach: Color,
        cream: Color,
        breath: CGFloat,
        isDark: Bool
    ) {
        let w = size.width
        let h = size.height

        // Large plump collar bell with bow ribbon in the upper-right corner!
        drawCollarBellIllustration(
            context: &context,
            center: CGPoint(x: w - 58, y: 84),
            radius: 32,
            bellColor: ginger.opacity(isDark ? 0.34 : 0.38),
            ribbonColor: peach.opacity(isDark ? 0.36 : 0.48),
            highlight: cream.opacity(isDark ? 0.32 : 0.72),
            slotColor: gingerDeep.opacity(isDark ? 0.55 : 0.45)
        )

        // Cute paw print + fish biscuit tucked near upper-left
        drawPlumpPaw(
            context: &context,
            center: CGPoint(x: 46, y: 84),
            scale: 0.92,
            rotation: 0.25,
            color: peach.opacity(isDark ? 0.28 : 0.38)
        )
        drawFishBiscuit(
            context: &context,
            center: CGPoint(x: w * 0.64, y: 62),
            scale: 0.76,
            rotation: -0.18,
            color: ginger.opacity(isDark ? 0.26 : 0.30)
        )

        // Soft rolling pastel cushion base + peeking ginger cat ears at bottom-left
        drawSoftHills(
            context: &context,
            size: size,
            color1: ginger.opacity(isDark ? 0.15 : 0.18),
            color2: peach.opacity(isDark ? 0.12 : 0.16)
        )
        drawPeekingCatHead(
            context: &context,
            center: CGPoint(x: 68, y: h - 36 + breath * 1.2),
            scale: 1.22,
            rotation: 0.10,
            fur: ginger.opacity(isDark ? 0.32 : 0.32),
            stripe: gingerDeep.opacity(isDark ? 0.40 : 0.34),
            innerEar: peach.opacity(isDark ? 0.42 : 0.50)
        )
    }

    // MARK: Storybook Vector Stamps (Filled, Soft & Tactile — Zero Wireframe Clutter)

    private func circlePath(_ center: CGPoint, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }

    private func drawPlumpPaw(
        context: inout GraphicsContext,
        center: CGPoint,
        scale: CGFloat,
        rotation: CGFloat,
        color: Color
    ) {
        var ctx = context
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: .radians(rotation))
        ctx.scaleBy(x: scale, y: scale)

        // Plump main heart-bean pad
        var mainPad = Path()
        mainPad.move(to: CGPoint(x: 0, y: -5))
        mainPad.addCurve(to: CGPoint(x: 11, y: 5), control1: CGPoint(x: 8, y: -5), control2: CGPoint(x: 12, y: 0))
        mainPad.addCurve(to: CGPoint(x: 0, y: 10), control1: CGPoint(x: 10, y: 10), control2: CGPoint(x: 4, y: 11))
        mainPad.addCurve(to: CGPoint(x: -11, y: 5), control1: CGPoint(x: -4, y: 11), control2: CGPoint(x: -10, y: 10))
        mainPad.addCurve(to: CGPoint(x: 0, y: -5), control1: CGPoint(x: -12, y: 0), control2: CGPoint(x: -8, y: -5))
        mainPad.closeSubpath()
        ctx.fill(mainPad, with: .color(color))

        // Four chunky round toe beans
        let toes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-11.5, -5.5, 4.2, 5.2),
            (-4.2, -11.8, 4.4, 5.6),
            (4.2, -11.8, 4.4, 5.6),
            (11.5, -5.5, 4.2, 5.2)
        ]
        for (tx, ty, rx, ry) in toes {
            ctx.fill(Path(ellipseIn: CGRect(x: tx - rx, y: ty - ry, width: rx * 2, height: ry * 2)), with: .color(color))
        }
    }

    private func drawFishBiscuit(
        context: inout GraphicsContext,
        center: CGPoint,
        scale: CGFloat,
        rotation: CGFloat,
        color: Color
    ) {
        var ctx = context
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: .radians(rotation))
        ctx.scaleBy(x: scale, y: scale)

        ctx.drawLayer { layer in
            var body = Path()
            body.move(to: CGPoint(x: -14, y: 0))
            body.addQuadCurve(to: CGPoint(x: 9, y: 0), control: CGPoint(x: -2, y: -12))
            body.addQuadCurve(to: CGPoint(x: -14, y: 0), control: CGPoint(x: -2, y: 12))
            body.closeSubpath()

            // Rounded tail fin
            var tail = Path()
            tail.move(to: CGPoint(x: 7, y: 0))
            tail.addLine(to: CGPoint(x: 16, y: -7))
            tail.addQuadCurve(to: CGPoint(x: 16, y: 7), control: CGPoint(x: 14, y: 0))
            tail.closeSubpath()

            layer.fill(body, with: .color(color))
            layer.fill(tail, with: .color(color))

            var eyeCut = layer
            eyeCut.blendMode = .destinationOut
            eyeCut.fill(circlePath(CGPoint(x: -6.5, y: -1.5), 2.1), with: .color(.black))
        }
    }

    private func drawPeekingCatHead(
        context: inout GraphicsContext,
        center: CGPoint,
        scale: CGFloat,
        rotation: CGFloat,
        fur: Color,
        stripe: Color,
        innerEar: Color
    ) {
        var ctx = context
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: .radians(rotation))
        ctx.scaleBy(x: scale, y: scale)

        // Plump head + two rounded ears
        var head = Path()
        head.move(to: CGPoint(x: -30, y: 16))
        head.addCurve(to: CGPoint(x: -26, y: -8), control1: CGPoint(x: -32, y: 4), control2: CGPoint(x: -30, y: -2))
        head.addLine(to: CGPoint(x: -28, y: -28))
        head.addQuadCurve(to: CGPoint(x: -21, y: -30), control: CGPoint(x: -27, y: -34))
        head.addLine(to: CGPoint(x: -9, y: -18))
        head.addQuadCurve(to: CGPoint(x: 9, y: -18), control: CGPoint(x: 0, y: -21))
        head.addLine(to: CGPoint(x: 21, y: -30))
        head.addQuadCurve(to: CGPoint(x: 28, y: -28), control: CGPoint(x: 27, y: -34))
        head.addLine(to: CGPoint(x: 26, y: -8))
        head.addCurve(to: CGPoint(x: 30, y: 16), control1: CGPoint(x: 30, y: -2), control2: CGPoint(x: 32, y: 4))
        head.addCurve(to: CGPoint(x: -30, y: 16), control1: CGPoint(x: 26, y: 34), control2: CGPoint(x: -26, y: 34))
        head.closeSubpath()
        ctx.fill(head, with: .color(fur))

        // Soft pink inner ears
        for sign in [CGFloat(-1), CGFloat(1)] {
            var ear = Path()
            ear.move(to: CGPoint(x: sign * 23, y: -12))
            ear.addLine(to: CGPoint(x: sign * 24, y: -24))
            ear.addLine(to: CGPoint(x: sign * 14, y: -16))
            ear.closeSubpath()
            ctx.fill(ear, with: .color(innerEar))
        }

        // Three cute tabby forehead stripes
        for dx in [CGFloat(-6), CGFloat(0), CGFloat(6)] {
            let h: CGFloat = dx == 0 ? 10 : 7.5
            ctx.fill(Path(roundedRect: CGRect(x: dx - 1.5, y: -19, width: 3.0, height: h), cornerRadius: 1.5), with: .color(stripe))
        }
    }

    private func drawCurledSleepingCat(
        context: inout GraphicsContext,
        center: CGPoint,
        scale: CGFloat,
        fur: Color,
        stripe: Color,
        breath: CGFloat
    ) {
        var ctx = context
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: scale, y: scale)

        // Plump curled sleeping loaf
        let bodyRect = CGRect(x: -34, y: -18 - breath * 0.8, width: 68, height: 38 + breath * 0.8)
        ctx.fill(Path(ellipseIn: bodyRect), with: .color(fur))

        // Tucked ears on the left side
        var ears = Path()
        ears.move(to: CGPoint(x: -26, y: -10))
        ears.addLine(to: CGPoint(x: -28, y: -22))
        ears.addLine(to: CGPoint(x: -18, y: -14))
        ears.move(to: CGPoint(x: -16, y: -14))
        ears.addLine(to: CGPoint(x: -12, y: -24))
        ears.addLine(to: CGPoint(x: -6, y: -15))
        ctx.fill(ears, with: .color(fur))

        // Three curved tabby back stripes
        for dx in [CGFloat(2), CGFloat(10), CGFloat(18)] {
            var s = Path()
            s.move(to: CGPoint(x: dx, y: -16))
            s.addQuadCurve(to: CGPoint(x: dx + 2, y: -4), control: CGPoint(x: dx - 2, y: -10))
            ctx.stroke(s, with: .color(stripe), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
    }

    private func drawSittingCatSilhouette(
        context: inout GraphicsContext,
        base: CGPoint,
        scale: CGFloat,
        color: Color
    ) {
        var ctx = context
        ctx.translateBy(x: base.x, y: base.y)
        ctx.scaleBy(x: scale, y: scale)

        var cat = Path()
        cat.move(to: CGPoint(x: -16, y: 0))
        cat.addCurve(to: CGPoint(x: -9, y: -28), control1: CGPoint(x: -18, y: -14), control2: CGPoint(x: -14, y: -22))
        cat.addLine(to: CGPoint(x: -11, y: -40))
        cat.addLine(to: CGPoint(x: -4, y: -34))
        cat.addQuadCurve(to: CGPoint(x: 4, y: -34), control: CGPoint(x: 0, y: -36))
        cat.addLine(to: CGPoint(x: 11, y: -40))
        cat.addLine(to: CGPoint(x: 9, y: -28))
        cat.addCurve(to: CGPoint(x: 16, y: 0), control1: CGPoint(x: 14, y: -22), control2: CGPoint(x: 18, y: -14))
        cat.closeSubpath()
        ctx.fill(cat, with: .color(color))

        var tail = Path()
        tail.move(to: CGPoint(x: 12, y: -3))
        tail.addCurve(to: CGPoint(x: 26, y: -18), control1: CGPoint(x: 22, y: -2), control2: CGPoint(x: 28, y: -10))
        ctx.stroke(tail, with: .color(color), style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
    }

    private func drawPlumpYarnBall(
        context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        fill: Color,
        accent: Color
    ) {
        context.fill(circlePath(center, radius), with: .color(fill))

        context.drawLayer { layer in
            layer.clip(to: circlePath(center, radius))
            for offset in [CGFloat(-14), CGFloat(0), CGFloat(14)] {
                var strand = Path()
                strand.move(to: CGPoint(x: center.x - radius, y: center.y + offset - 8))
                strand.addQuadCurve(
                    to: CGPoint(x: center.x + radius, y: center.y + offset + 10),
                    control: CGPoint(x: center.x, y: center.y + offset + 14)
                )
                layer.stroke(strand, with: .color(accent), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
            for offset in [CGFloat(-10), CGFloat(8)] {
                var cross = Path()
                cross.move(to: CGPoint(x: center.x + offset - 12, y: center.y - radius))
                cross.addQuadCurve(
                    to: CGPoint(x: center.x + offset + 14, y: center.y + radius),
                    control: CGPoint(x: center.x + offset + 12, y: center.y)
                )
                layer.stroke(cross, with: .color(accent.opacity(0.7)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))
            }
        }

        // Playful trailing yarn tail curving softly away
        var tail = Path()
        tail.move(to: CGPoint(x: center.x - radius * 0.72, y: center.y + radius * 0.62))
        tail.addCurve(
            to: CGPoint(x: center.x - radius * 2.2, y: center.y + radius * 1.15),
            control1: CGPoint(x: center.x - radius * 1.2, y: center.y + radius * 1.35),
            control2: CGPoint(x: center.x - radius * 1.75, y: center.y + radius * 0.65)
        )
        context.stroke(tail, with: .color(fill), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
    }

    private func drawCollarBellIllustration(
        context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        bellColor: Color,
        ribbonColor: Color,
        highlight: Color,
        slotColor: Color
    ) {
        // Cute two-loop bow ribbon perched on top of the bell
        var leftBow = Path()
        leftBow.move(to: CGPoint(x: center.x, y: center.y - radius - 2))
        leftBow.addCurve(
            to: CGPoint(x: center.x, y: center.y - radius - 2),
            control1: CGPoint(x: center.x - 24, y: center.y - radius - 18),
            control2: CGPoint(x: center.x - 22, y: center.y - radius + 8)
        )
        var rightBow = Path()
        rightBow.move(to: CGPoint(x: center.x, y: center.y - radius - 2))
        rightBow.addCurve(
            to: CGPoint(x: center.x, y: center.y - radius - 2),
            control1: CGPoint(x: center.x + 24, y: center.y - radius - 18),
            control2: CGPoint(x: center.x + 22, y: center.y - radius + 8)
        )
        context.fill(leftBow, with: .color(ribbonColor))
        context.fill(rightBow, with: .color(ribbonColor))
        context.fill(circlePath(CGPoint(x: center.x, y: center.y - radius - 2), 5.5), with: .color(bellColor))

        // Plump golden bell sphere
        context.fill(circlePath(center, radius), with: .color(bellColor))

        // Creamy specular highlight arc on upper-left of bell
        var gleam = Path()
        gleam.addArc(center: center, radius: radius * 0.68, startAngle: .degrees(200), endAngle: .degrees(252), clockwise: false)
        context.stroke(gleam, with: .color(highlight), style: StrokeStyle(lineWidth: 4.5, lineCap: .round))

        // Iconic bell sound-slot keyhole
        context.fill(circlePath(CGPoint(x: center.x, y: center.y + radius * 0.28), 4.6), with: .color(slotColor))
        var slot = Path()
        slot.move(to: CGPoint(x: center.x - radius * 0.45, y: center.y + radius * 0.28))
        slot.addLine(to: CGPoint(x: center.x + radius * 0.45, y: center.y + radius * 0.28))
        context.stroke(slot, with: .color(slotColor), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
    }

    private func drawPlumpCurledTail(
        context: inout GraphicsContext,
        origin: CGPoint,
        scale: CGFloat,
        color: Color
    ) {
        var ctx = context
        ctx.translateBy(x: origin.x, y: origin.y)
        ctx.scaleBy(x: scale, y: scale)

        var tail = Path()
        tail.move(to: CGPoint(x: 16, y: 12))
        tail.addCurve(to: CGPoint(x: -54, y: -12), control1: CGPoint(x: -10, y: 18), control2: CGPoint(x: -44, y: 12))
        tail.addCurve(to: CGPoint(x: -36, y: -32), control1: CGPoint(x: -60, y: -24), control2: CGPoint(x: -48, y: -34))
        ctx.stroke(tail, with: .color(color), style: StrokeStyle(lineWidth: 11, lineCap: .round))
    }

    private func drawCatEarCloud(
        context: inout GraphicsContext,
        center: CGPoint,
        scale: CGFloat,
        color: Color,
        innerEar: Color
    ) {
        var ctx = context
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: scale, y: scale)

        ctx.fill(circlePath(CGPoint(x: -18, y: 4), 14), with: .color(color))
        ctx.fill(circlePath(CGPoint(x: 18, y: 4), 14), with: .color(color))
        ctx.fill(circlePath(CGPoint(x: 0, y: 0), 19), with: .color(color))
        ctx.fill(Path(roundedRect: CGRect(x: -24, y: 2, width: 48, height: 16), cornerRadius: 8), with: .color(color))

        for sign in [CGFloat(-1), CGFloat(1)] {
            var ear = Path()
            ear.move(to: CGPoint(x: sign * 15, y: -8))
            ear.addLine(to: CGPoint(x: sign * 12, y: -24))
            ear.addLine(to: CGPoint(x: sign * 3, y: -14))
            ear.closeSubpath()
            ctx.fill(ear, with: .color(color))

            var inner = Path()
            inner.move(to: CGPoint(x: sign * 13, y: -11))
            inner.addLine(to: CGPoint(x: sign * 11, y: -19))
            inner.addLine(to: CGPoint(x: sign * 6, y: -14))
            inner.closeSubpath()
            ctx.fill(inner, with: .color(innerEar))
        }
    }

    private func drawFluffyCloud(context: inout GraphicsContext, center: CGPoint, scale: CGFloat, color: Color) {
        var ctx = context
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: scale, y: scale)
        ctx.fill(circlePath(CGPoint(x: -18, y: 4), 13), with: .color(color))
        ctx.fill(circlePath(CGPoint(x: 0, y: -2), 18), with: .color(color))
        ctx.fill(circlePath(CGPoint(x: 18, y: 4), 13), with: .color(color))
        ctx.fill(Path(roundedRect: CGRect(x: -22, y: 2, width: 44, height: 15), cornerRadius: 7.5), with: .color(color))
    }

    private func drawSoftHills(context: inout GraphicsContext, size: CGSize, color1: Color, color2: Color) {
        let w = size.width
        let h = size.height
        context.fill(Path(ellipseIn: CGRect(x: -w * 0.25, y: h - 108, width: w * 0.95, height: 180)), with: .color(color1))
        context.fill(Path(ellipseIn: CGRect(x: w * 0.28, y: h - 94, width: w * 0.95, height: 170)), with: .color(color2))
    }

    private func drawCrescentMoon(context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        context.drawLayer { layer in
            layer.fill(circlePath(center, radius), with: .color(color))
            var cut = layer
            cut.blendMode = .destinationOut
            cut.fill(circlePath(CGPoint(x: center.x + radius * 0.42, y: center.y - radius * 0.24), radius * 0.86), with: .color(.black))
        }
    }

    private func drawPlumpStar(context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        let inner = radius * 0.44
        var star = Path()
        for i in 0..<8 {
            let a = CGFloat(i) * (.pi / 4) - .pi / 2
            let r = i.isMultiple(of: 2) ? radius : inner
            let pt = CGPoint(x: center.x + cos(a) * r, y: center.y + sin(a) * r)
            if i == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        context.fill(star, with: .color(color))
    }
}
