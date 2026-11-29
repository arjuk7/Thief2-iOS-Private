import Foundation
import CoreGraphics
import ImageIO
import Vision

let file = URL(fileURLWithPath: CommandLine.arguments[1])
guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { exit(1) }
let size = 64
var pixels = [UInt8](repeating: 0, count: size * size * 4)
// The centre excludes the status area, touch buttons, light gem and inventory.
let centre = CGRect(x: CGFloat(image.width) * 0.24, y: CGFloat(image.height) * 0.24,
                    width: CGFloat(image.width) * 0.52, height: CGFloat(image.height) * 0.52)
guard let crop = image.cropping(to: centre) else { exit(1) }
pixels.withUnsafeMutableBytes { buffer in
    let ctx = CGContext(data: buffer.baseAddress, width: size, height: size,
        bitsPerComponent: 8, bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.draw(crop, in: CGRect(x: 0, y: 0, width: size, height: size))
}
var lit = 0
var variedTiles = 0
for ty in 0..<8 {
    for tx in 0..<8 {
        var lo = 255, hi = 0
        for y in ty*8..<ty*8+8 {
            for x in tx*8..<tx*8+8 {
                let i = (y * size + x) * 4
                let light = Int(max(pixels[i], pixels[i+1], pixels[i+2]))
                lo = min(light, lo)
                hi = max(light, hi)
                if light >= 12 { lit += 1 }
            }
        }
        if hi - lo >= 8 { variedTiles += 1 }
    }
}
print("Visible centre: \(lit)/4096 lit pixels, \(variedTiles)/64 textured tiles")
guard lit >= 200, variedTiles >= 10 else { exit(2) }
if CommandLine.arguments[2] == "menu" {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    try VNImageRequestHandler(cgImage: image).perform([request])
    let labels = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string.lowercased() }
    print("Menu text: \(labels)")
    let controls = ["new game", "load game", "options", "quit", "credits", "new mission", "start game"]
    guard controls.contains(where: { word in labels.contains(where: { $0.contains(word) }) }) else { exit(3) }
}
