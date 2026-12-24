import SwiftUI

/// The logo as a shape, so it takes the color of the text around it.
struct LogoMark: Shape {
    static let ratio = 765.0 / 445.0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 143, y: 710))
        path.addLine(to: CGPoint(x: 364, y: 295))
        path.addLine(to: CGPoint(x: 585, y: 710))
        path.closeSubpath()
        path.addEllipse(in: CGRect(x: 467, y: 294, width: 98, height: 98))
        path.addRect(CGRect(x: 626, y: 298, width: 97, height: 413))
        path.addRect(CGRect(x: 785, y: 298, width: 97, height: 97))
        let scale = min(rect.width / 765, rect.height / 445)
        return path.applying(CGAffineTransform(translationX: -130, y: -280).concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: rect.midX - 765 * scale / 2, y: rect.midY - 445 * scale / 2)))
    }
}

#Preview { LogoMark().fill(.ink).aspectRatio(LogoMark.ratio, contentMode: .fit).frame(width: 120).frame(maxWidth: .infinity, maxHeight: .infinity).themed() }
