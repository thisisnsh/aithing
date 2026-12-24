import Accelerate
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// On-device image work with Apple's frameworks.
enum ImageAnalysis {
    /// Text in reading order. Accurate recognition is slower, so it is used where
    /// text is the point: screenshots and scans.
    static func text(in image: CGImage, isAccurate: Bool) async -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = isAccurate ? .accurate : .fast
        request.usesLanguageCorrection = isAccurate
        guard let lines = try? await request.perform(on: image) else { return "" }
        return lines.compactMap { $0.topCandidates(1).first }
            .filter { $0.confidence > 0.4 }.map(\.string).joined(separator: "\n")
    }

    /// How blurry an image is, from 0 to 1, by how little its edges vary. A plain sky
    /// also scores high, which is why this only ever leads to a suggestion to look.
    static func blur(_ image: CGImage) -> Double? {
        let side = 256
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        let gray = vDSP.integerToFloatingPoint(pixels, floatingPointType: Float.self)
        var edges = [Float](repeating: 0, count: side * side)
        vDSP_f3x3(gray, vDSP_Length(side), vDSP_Length(side), [0, 1, 0, 1, -4, 1, 0, 1, 0], &edges)
        let mean = vDSP.mean(edges)
        let variance = vDSP.meanSquare(edges) - mean * mean
        return Double(1 / (1 + variance / 12))
    }

    static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
