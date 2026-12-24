import SwiftUI

/// A landscape drawn in code, for the first screen. Nothing of the user's is shown there, and
/// there are no pictures to license.
struct Landscape: View {
    enum Scene: CaseIterable { case peak, ocean, valley, dunes, night, alpine, lake, ridge }

    let scene: Scene

    private struct Look {
        let sky: [Color]
        /// From far to near.
        let hills: [Color]
        var roughness = 1.0
        var sun: UnitPoint?
        var hasSnow = false
        var hasWater = false
    }

    private static func color(_ hex: UInt32) -> Color {
        Color(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    private var look: Look {
        func c(_ values: UInt32...) -> [Color] { values.map(Self.color) }
        return switch scene {
        case .peak: Look(sky: c(0x7FB0D6, 0xC9DCEA), hills: c(0x8FB4D0, 0x3E6E95, 0x24485C), roughness: 1.5, hasSnow: true)
        case .ocean: Look(sky: c(0x9C86B0, 0xF0C7B4), hills: [], sun: UnitPoint(x: 0.62, y: 0.42), hasWater: true)
        case .valley: Look(sky: c(0x5E9BD0, 0xBBD8EC), hills: c(0x6D93A8, 0x35607A, 0x2F6B3C), roughness: 1.3)
        case .dunes: Look(sky: c(0xAFC2D3, 0xEAD6B8), hills: c(0xE2BE86, 0xD5A561, 0xB98343), roughness: 0.35)
        case .night: Look(sky: c(0x0B1A4A, 0x2C7F8C), hills: c(0x24406B, 0x14264C, 0x0B1733), roughness: 1.2)
        case .alpine: Look(sky: c(0x8E8FBE, 0xF3C9A8), hills: c(0xA9A2BE, 0x6E7296, 0x3E4668), roughness: 1.5, hasSnow: true)
        case .lake: Look(sky: c(0x79AFD6, 0xD6E6EF), hills: c(0x86A7BC, 0x4E7890), roughness: 1.1, hasWater: true)
        case .ridge: Look(sky: c(0x4F92CC, 0xB6D5EA), hills: c(0x9AA9AF, 0x6B7F84, 0x3F6B40), roughness: 1.7)
        }
    }

    var body: some View {
        let look = look, seed = Double(Self.Scene.allCases.firstIndex(of: scene) ?? 0)
        Canvas { context, size in
            let all = CGRect(origin: .zero, size: size)
            context.fill(Path(all), with: .linearGradient(Gradient(colors: look.sky), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height * 0.75)))
            if scene == .night {
                for star in 0..<40 {
                    let x = Self.noise(Double(star) * 7.3) * size.width, y = Self.noise(Double(star) * 3.1 + 9) * size.height * 0.5
                    context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1.4, height: 1.4)), with: .color(.white.opacity(0.8)))
                }
            }
            if let sun = look.sun {
                let center = CGPoint(x: sun.x * size.width, y: sun.y * size.height), r = size.width * 0.055
                context.fill(Path(all), with: .radialGradient(Gradient(colors: [.white.opacity(0.55), .clear]), center: center, startRadius: r, endRadius: size.width * 0.7))
                context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(0.95)))
            }
            for (index, hill) in look.hills.enumerated() {
                let base = 0.42 + 0.19 * Double(index), height = (0.24 - 0.05 * Double(index)) * look.roughness
                let ridge = Self.ridge(size, base: base, height: height, seed: seed * 13 + Double(index) * 5)
                context.fill(ridge, with: .linearGradient(
                    Gradient(colors: [hill, hill.mix(with: .black, by: 0.18)]), startPoint: CGPoint(x: 0, y: size.height * (base - height)), endPoint: CGPoint(x: 0, y: size.height)))
                if look.hasSnow, index < 2 {
                    var snow = context
                    snow.clip(to: ridge)
                    let line = Self.ridge(size, base: base - height * 0.28, height: height * 0.5, seed: seed * 17 + Double(index) * 3)
                    snow.clip(to: line, options: .inverse)
                    snow.fill(Path(all), with: .color(.white.opacity(0.75)))
                }
            }
            if look.hasWater {
                let top = size.height * 0.62
                let water = Path(CGRect(x: 0, y: top, width: size.width, height: size.height - top))
                context.fill(water, with: .linearGradient(
                    Gradient(colors: scene == .ocean ? [Self.color(0xB98FA6), Self.color(0x4A4368)] : [Self.color(0x9CC0D4), Self.color(0x2F5F78)]),
                    startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: size.height)))
                for line in 0..<14 {
                    let y = top + pow(Double(line) / 14, 1.5) * (size.height - top), width = size.width * (0.06 + 0.12 * Self.noise(Double(line)))
                    let x = (look.sun?.x ?? 0.4) * size.width - width / 2
                    context.fill(Path(CGRect(x: x, y: y, width: width, height: 1.2)), with: .color(.white.opacity(0.55 - 0.03 * Double(line))))
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// The same number every time, between 0 and 1.
    private static func noise(_ x: Double) -> Double {
        let value = sin(x * 12.9898 + 4.1414) * 43_758.5453
        return value - value.rounded(.down)
    }

    private static func smooth(_ x: Double) -> Double {
        let from = x.rounded(.down), part = x - from, t = part * part * (3 - 2 * part)
        return noise(from) * (1 - t) + noise(from + 1) * t
    }

    private static func ridge(_ size: CGSize, base: Double, height: Double, seed: Double) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: size.height))
        for step in 0...60 {
            let x = Double(step) / 60
            // Large shapes first, then finer ones on top.
            let y = 0.62 * smooth(seed + x * 3) + 0.26 * smooth(seed * 2 + x * 8) + 0.12 * smooth(seed * 3 + x * 22)
            path.addLine(to: CGPoint(x: x * size.width, y: (base - height * (y - 0.35) * 1.5) * size.height))
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }
}

#Preview { LazyVGrid(columns: Array(repeating: GridItem(), count: 2)) { ForEach(Landscape.Scene.allCases, id: \.self) { Landscape(scene: $0).aspectRatio(0.8, contentMode: .fit).clipShape(.rect(cornerRadius: 24)) } }.padding() }
