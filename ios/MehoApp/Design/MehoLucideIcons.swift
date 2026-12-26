import SwiftUI

/// Pure SwiftUI Lucide Icons (24x24 viewBox, 1.75px round stroke) following UI_DESIGN_SYSTEM.md.
enum MehoIcon: String, CaseIterable {
    case shield
    case power
    case activity
    case network
    case server
    case fileCode
    case terminal
    case slidersHorizontal
    case check
    case chevronDown
    case chevronRight
    case refreshCw
    case download
    case clipboard
    case trash2
    case externalLink
    case plus
    case zap
    case globe
    case cpu
    case alertTriangle
    case copy
    case sparkles
    case folderOpen
    case x
    case arrowUp
    case arrowDown
    case lock
    case eye
    case eyeOff
    case chevronUp
    case gauge
    case infinity
    case clock
    case arrowUpDown
    case database
    case listFilter
    case arrowUpRight
    case save
}

struct LucideIconView: View {
    let icon: MehoIcon
    var size: CGFloat = 18
    var strokeWidth: CGFloat = 1.75

    var body: some View {
        LucideIconShape(icon: icon)
            .stroke(
                style: StrokeStyle(
                    lineWidth: strokeWidth * (size / 24.0),
                    lineCap: .round,
                    lineJoin: .round
                )
            )
            .frame(width: size, height: size)
    }
}

private struct LucideIconShape: Shape {
    let icon: MehoIcon

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 24.0
        let sy = rect.height / 24.0
        var p = Path()

        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * sx, y: rect.minY + y * sy)
        }
        func line(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
            p.move(to: pt(x1, y1))
            p.addLine(to: pt(x2, y2))
        }
        func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) {
            p.addEllipse(in: CGRect(
                x: rect.minX + (cx - r) * sx,
                y: rect.minY + (cy - r) * sy,
                width: 2 * r * sx,
                height: 2 * r * sy
            ))
        }
        func roundedRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
            p.addRoundedRect(
                in: CGRect(x: rect.minX + x * sx, y: rect.minY + y * sy, width: w * sx, height: h * sy),
                cornerSize: CGSize(width: r * sx, height: r * sy)
            )
        }

        switch icon {
        case .shield:
            p.move(to: pt(12, 22))
            p.addCurve(to: pt(20, 12), control1: pt(16, 20), control2: pt(20, 16))
            p.addLine(to: pt(20, 5))
            p.addLine(to: pt(12, 2))
            p.addLine(to: pt(4, 5))
            p.addLine(to: pt(4, 12))
            p.addCurve(to: pt(12, 22), control1: pt(4, 16), control2: pt(8, 20))
            p.closeSubpath()

        case .power:
            line(12, 2, 12, 12)
            p.addArc(
                center: pt(12, 13),
                radius: 8 * min(sx, sy),
                startAngle: .degrees(-42),
                endAngle: .degrees(222),
                clockwise: false
            )

        case .activity:
            p.move(to: pt(22, 12))
            p.addLine(to: pt(18, 12))
            p.addLine(to: pt(15, 21))
            p.addLine(to: pt(9, 3))
            p.addLine(to: pt(6, 12))
            p.addLine(to: pt(2, 12))

        case .network:
            roundedRect(9, 2, 6, 6, 1)
            roundedRect(16, 16, 6, 6, 1)
            roundedRect(2, 16, 6, 6, 1)
            line(12, 8, 12, 12)
            line(5, 16, 5, 12)
            line(19, 16, 19, 12)
            line(5, 12, 19, 12)

        case .server:
            roundedRect(2, 2, 20, 8, 2)
            roundedRect(2, 14, 20, 8, 2)
            line(6, 6, 6.01, 6)
            line(6, 18, 6.01, 18)

        case .fileCode:
            p.move(to: pt(14, 2))
            p.addLine(to: pt(6, 2))
            p.addQuadCurve(to: pt(4, 4), control: pt(4, 2))
            p.addLine(to: pt(4, 20))
            p.addQuadCurve(to: pt(6, 22), control: pt(4, 22))
            p.addLine(to: pt(18, 22))
            p.addQuadCurve(to: pt(20, 20), control: pt(20, 22))
            p.addLine(to: pt(20, 8))
            p.closeSubpath()
            p.move(to: pt(14, 2))
            p.addLine(to: pt(14, 8))
            p.addLine(to: pt(20, 8))
            p.move(to: pt(10, 13))
            p.addLine(to: pt(8, 15))
            p.addLine(to: pt(10, 17))
            p.move(to: pt(14, 13))
            p.addLine(to: pt(16, 15))
            p.addLine(to: pt(14, 17))

        case .terminal:
            p.move(to: pt(4, 17))
            p.addLine(to: pt(10, 11))
            p.addLine(to: pt(4, 5))
            line(12, 19, 20, 19)

        case .slidersHorizontal:
            line(21, 4, 14, 4); line(10, 4, 3, 4); line(14, 2, 14, 6)
            line(21, 12, 12, 12); line(8, 12, 3, 12); line(8, 10, 8, 14)
            line(21, 20, 16, 20); line(12, 20, 3, 20); line(16, 18, 16, 22)

        case .check:
            p.move(to: pt(20, 6))
            p.addLine(to: pt(9, 17))
            p.addLine(to: pt(4, 12))

        case .chevronDown:
            p.move(to: pt(6, 9))
            p.addLine(to: pt(12, 15))
            p.addLine(to: pt(18, 9))

        case .chevronRight:
            p.move(to: pt(9, 18))
            p.addLine(to: pt(15, 12))
            p.addLine(to: pt(9, 6))

        case .refreshCw:
            p.addArc(center: pt(12, 12), radius: 8 * min(sx, sy), startAngle: .degrees(-150), endAngle: .degrees(-20), clockwise: false)
            p.move(to: pt(20, 4)); p.addLine(to: pt(20, 9)); p.addLine(to: pt(15, 9))
            p.addArc(center: pt(12, 12), radius: 8 * min(sx, sy), startAngle: .degrees(30), endAngle: .degrees(160), clockwise: false)
            p.move(to: pt(4, 20)); p.addLine(to: pt(4, 15)); p.addLine(to: pt(9, 15))

        case .download:
            line(12, 3, 12, 15)
            p.move(to: pt(7, 10)); p.addLine(to: pt(12, 15)); p.addLine(to: pt(17, 10))
            p.move(to: pt(21, 15)); p.addLine(to: pt(21, 19))
            p.addQuadCurve(to: pt(19, 21), control: pt(21, 21))
            p.addLine(to: pt(5, 21))
            p.addQuadCurve(to: pt(3, 19), control: pt(3, 21))
            p.addLine(to: pt(3, 15))

        case .clipboard:
            roundedRect(8, 2, 8, 4, 1)
            p.move(to: pt(16, 4)); p.addLine(to: pt(18, 4))
            p.addQuadCurve(to: pt(20, 6), control: pt(20, 4))
            p.addLine(to: pt(20, 20))
            p.addQuadCurve(to: pt(18, 22), control: pt(20, 22))
            p.addLine(to: pt(6, 22))
            p.addQuadCurve(to: pt(4, 20), control: pt(4, 22))
            p.addLine(to: pt(4, 6))
            p.addQuadCurve(to: pt(6, 4), control: pt(4, 4))
            p.addLine(to: pt(8, 4))

        case .trash2:
            line(3, 6, 21, 6)
            p.move(to: pt(8, 6)); p.addLine(to: pt(8, 4)); p.addLine(to: pt(16, 4)); p.addLine(to: pt(16, 6))
            p.move(to: pt(19, 6)); p.addLine(to: pt(18, 20)); p.addLine(to: pt(6, 20)); p.addLine(to: pt(5, 6))
            line(10, 11, 10, 17); line(14, 11, 14, 17)

        case .externalLink:
            p.move(to: pt(15, 3)); p.addLine(to: pt(21, 3)); p.addLine(to: pt(21, 9))
            line(10, 14, 21, 3)
            p.move(to: pt(18, 13)); p.addLine(to: pt(18, 19))
            p.addQuadCurve(to: pt(16, 21), control: pt(18, 21))
            p.addLine(to: pt(5, 21))
            p.addQuadCurve(to: pt(3, 19), control: pt(3, 21))
            p.addLine(to: pt(3, 8))
            p.addQuadCurve(to: pt(5, 6), control: pt(3, 6))
            p.addLine(to: pt(11, 6))

        case .plus:
            line(12, 5, 12, 19); line(5, 12, 19, 12)

        case .zap:
            p.move(to: pt(13, 2))
            p.addLine(to: pt(3, 14))
            p.addLine(to: pt(12, 14))
            p.addLine(to: pt(11, 22))
            p.addLine(to: pt(21, 10))
            p.addLine(to: pt(12, 10))
            p.closeSubpath()

        case .globe:
            circle(12, 12, 10)
            line(2, 12, 22, 12)
            p.addEllipse(in: CGRect(x: rect.minX + 8 * sx, y: rect.minY + 2 * sy, width: 8 * sx, height: 20 * sy))

        case .cpu:
            roundedRect(5, 5, 14, 14, 2)
            roundedRect(9, 9, 6, 6, 1)
            line(9, 2, 9, 5); line(15, 2, 15, 5)
            line(9, 19, 9, 22); line(15, 19, 15, 22)
            line(2, 9, 5, 9); line(2, 15, 5, 15)
            line(19, 9, 22, 9); line(19, 15, 22, 15)

        case .alertTriangle:
            p.move(to: pt(12, 3))
            p.addLine(to: pt(21, 19))
            p.addLine(to: pt(3, 19))
            p.closeSubpath()
            line(12, 9, 12, 13)
            line(12, 16.5, 12.01, 16.5)

        case .copy:
            roundedRect(9, 9, 12, 12, 2)
            p.move(to: pt(5, 15)); p.addLine(to: pt(4, 15))
            p.addQuadCurve(to: pt(3, 13), control: pt(3, 15))
            p.addLine(to: pt(3, 5))
            p.addQuadCurve(to: pt(5, 3), control: pt(3, 3))
            p.addLine(to: pt(13, 3))
            p.addQuadCurve(to: pt(15, 5), control: pt(15, 3))
            p.addLine(to: pt(15, 6))

        case .sparkles:
            p.move(to: pt(12, 3)); p.addLine(to: pt(14, 9)); p.addLine(to: pt(20, 11))
            p.addLine(to: pt(14, 13)); p.addLine(to: pt(12, 19)); p.addLine(to: pt(10, 13))
            p.addLine(to: pt(4, 11)); p.addLine(to: pt(10, 9)); p.closeSubpath()
            line(19, 3, 19, 6); line(17.5, 4.5, 20.5, 4.5)

        case .folderOpen:
            p.move(to: pt(3, 19)); p.addLine(to: pt(5, 11)); p.addLine(to: pt(21, 11))
            p.addLine(to: pt(19, 19)); p.closeSubpath()
            p.move(to: pt(3, 19)); p.addLine(to: pt(3, 6))
            p.addQuadCurve(to: pt(5, 4), control: pt(3, 4))
            p.addLine(to: pt(9, 4)); p.addLine(to: pt(11, 7)); p.addLine(to: pt(18, 7))
            p.addQuadCurve(to: pt(20, 9), control: pt(20, 7))
            p.addLine(to: pt(20, 11))

        case .x:
            line(18, 6, 6, 18); line(6, 6, 18, 18)

        case .arrowUp:
            line(12, 19, 12, 5)
            p.move(to: pt(6, 11)); p.addLine(to: pt(12, 5)); p.addLine(to: pt(18, 11))

        case .arrowDown:
            line(12, 5, 12, 19)
            p.move(to: pt(6, 13)); p.addLine(to: pt(12, 19)); p.addLine(to: pt(18, 13))

        case .lock:
            roundedRect(4, 11, 16, 10, 2)
            p.move(to: pt(8, 11)); p.addLine(to: pt(8, 7))
            p.addArc(center: pt(12, 7), radius: 4 * min(sx, sy), startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: pt(16, 11))

        case .eye:
            p.move(to: pt(2, 12))
            p.addCurve(to: pt(12, 5), control1: pt(4.6, 7.2), control2: pt(8, 5))
            p.addCurve(to: pt(22, 12), control1: pt(16, 5), control2: pt(19.4, 7.2))
            p.addCurve(to: pt(12, 19), control1: pt(19.4, 16.8), control2: pt(16, 19))
            p.addCurve(to: pt(2, 12), control1: pt(8, 19), control2: pt(4.6, 16.8))
            p.closeSubpath()
            circle(12, 12, 3)

        case .eyeOff:
            p.move(to: pt(9.88, 5.24))
            p.addCurve(to: pt(12, 5), control1: pt(10.56, 5.08), control2: pt(11.27, 5))
            p.addCurve(to: pt(22, 12), control1: pt(16, 5), control2: pt(19.4, 7.2))
            p.addCurve(to: pt(19.6, 15.6), control1: pt(21.4, 13.3), control2: pt(20.6, 14.5))
            p.move(to: pt(14.12, 18.76))
            p.addCurve(to: pt(12, 19), control1: pt(13.44, 18.92), control2: pt(12.73, 19))
            p.addCurve(to: pt(2, 12), control1: pt(8, 19), control2: pt(4.6, 16.8))
            p.addCurve(to: pt(6.6, 6.7), control1: pt(3.2, 9.8), control2: pt(4.8, 7.9))
            p.addArc(
                center: pt(12, 12),
                radius: 3 * min(sx, sy),
                startAngle: .degrees(45),
                endAngle: .degrees(225),
                clockwise: false
            )
            line(2, 2, 22, 22)

        case .chevronUp:
            p.move(to: pt(18, 15))
            p.addLine(to: pt(12, 9))
            p.addLine(to: pt(6, 15))

        case .gauge:
            line(12, 14, 16, 10)
            p.addArc(
                center: pt(12, 14),
                radius: 9 * min(sx, sy),
                startAngle: .degrees(150),
                endAngle: .degrees(30),
                clockwise: false
            )

        case .infinity:
            p.move(to: pt(6, 16))
            p.addCurve(to: pt(18, 8), control1: pt(11, 16), control2: pt(13, 8))
            p.addArc(center: pt(18, 12), radius: 4 * min(sx, sy), startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            p.addCurve(to: pt(6, 8), control1: pt(13, 16), control2: pt(11, 8))
            p.addArc(center: pt(6, 12), radius: 4 * min(sx, sy), startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)

        case .clock:
            circle(12, 12, 10)
            p.move(to: pt(12, 6))
            p.addLine(to: pt(12, 12))
            p.addLine(to: pt(16, 14))

        case .arrowUpDown:
            p.move(to: pt(21, 16)); p.addLine(to: pt(17, 20)); p.addLine(to: pt(13, 16))
            line(17, 20, 17, 4)
            p.move(to: pt(3, 8)); p.addLine(to: pt(7, 4)); p.addLine(to: pt(11, 8))
            line(7, 4, 7, 20)

        case .database:
            p.addEllipse(in: CGRect(x: rect.minX + 3 * sx, y: rect.minY + 2 * sy, width: 18 * sx, height: 6 * sy))
            p.move(to: pt(3, 5))
            p.addLine(to: pt(3, 19))
            p.addCurve(to: pt(21, 19), control1: pt(3, 22.8), control2: pt(21, 22.8))
            p.addLine(to: pt(21, 5))
            p.move(to: pt(3, 12))
            p.addCurve(to: pt(21, 12), control1: pt(3, 15.8), control2: pt(21, 15.8))

        case .listFilter:
            line(3, 6, 21, 6)
            line(7, 12, 17, 12)
            line(10, 18, 14, 18)

        case .arrowUpRight:
            line(7, 17, 17, 7)
            p.move(to: pt(7, 7)); p.addLine(to: pt(17, 7)); p.addLine(to: pt(17, 17))

        case .save:
            p.move(to: pt(15.2, 3))
            p.addLine(to: pt(5, 3))
            p.addQuadCurve(to: pt(3, 5), control: pt(3, 3))
            p.addLine(to: pt(3, 19))
            p.addQuadCurve(to: pt(5, 21), control: pt(3, 21))
            p.addLine(to: pt(19, 21))
            p.addQuadCurve(to: pt(21, 19), control: pt(21, 21))
            p.addLine(to: pt(21, 8.8))
            p.addLine(to: pt(15.2, 3))
            p.closeSubpath()
            roundedRect(7, 13, 10, 8, 1)
            roundedRect(7, 3, 8, 5, 1)
        }

        return p
    }
}
