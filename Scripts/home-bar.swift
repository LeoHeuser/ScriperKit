// Tells whether a screenshot shows the home bar, the strip iOS draws at the bottom edge.
// Compiled once per run by screenshots.sh. See Documentation/ScriperKit.md.
//
// Usage:
//   home-bar <screenshot>
//     Exits 0 when the home bar is visible, 1 when it is not, 66 when the image cannot be read.

import CoreGraphics
import Foundation
import ImageIO

// Shares of the image, so they hold for every device size. The bar covers more than the middle
// columns on every device and never reaches the outer ones: a line across the whole screen, such
// as the edge of a panel, shows in both and is no home bar.
let middleColumns = 0.42...0.58
let outerColumns = [0.18...0.26, 0.74...0.82]
let rowsFromBottom = 0.006...0.025
/// Distance to the rows above and below that a row is compared with, more than half a bar.
let neighborDistance = 0.0045
/// Smallest difference in brightness, of 255, between the bar and its surroundings. A bar that
/// came to rest measured 34 and more, a screen without one below 2.
let smallestContrast = 10.0
/// Share of the middle columns that must differ in the same direction. Content is uneven, the bar is not.
let evenShare = 0.95

guard CommandLine.arguments.count == 2,
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
else {
    FileHandle.standardError.write(Data("Cannot read the screenshot to look for the home bar\n".utf8))
    exit(66)
}

let width = image.width, height = image.height
var pixels = [UInt8](repeating: 0, count: width * height)
pixels.withUnsafeMutableBytes { buffer in
    let context = CGContext(
        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    )
    context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
}

let distance = Int(Double(height) * neighborDistance)

/// How much brighter each pixel of a row is than the rows above and below it.
func contrasts(row: Int, columns: ClosedRange<Double>) -> [Double] {
    (Int(Double(width) * columns.lowerBound)..<Int(Double(width) * columns.upperBound)).map { x in
        let above = Double(pixels[(row - distance) * width + x])
        let below = Double(pixels[(row + distance) * width + x])
        return Double(pixels[row * width + x]) - (above + below) / 2
    }
}

func average(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }

let rows = Int(Double(height) * (1 - rowsFromBottom.upperBound))..<Int(Double(height) * (1 - rowsFromBottom.lowerBound))
let showsHomeBar = rows.contains { row in
    let middle = contrasts(row: row, columns: middleColumns)
    let contrast = average(middle)
    guard abs(contrast) >= smallestContrast else { return false }
    let even = middle.count { $0 * contrast > 0 }
    guard Double(even) >= Double(middle.count) * evenShare else { return false }
    return outerColumns.allSatisfy { abs(average(contrasts(row: row, columns: $0))) < abs(contrast) / 3 }
}
exit(showsHomeBar ? 0 : 1)
