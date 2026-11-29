import Foundation
import Vision
import ImageIO

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let orientations: [CGImagePropertyOrientation] = [.up, .left, .right, .down]
for orientation in orientations {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    try VNImageRequestHandler(url: url, orientation: orientation).perform([request])
    let text = request.results?.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").lowercased() ?? ""
    if text.contains("check again") && text.contains("cam.cfg") {
        print("Verified the game-data import prompt on the running iPhone simulator.")
        exit(0)
    }
}
fatalError("The expected game-data import prompt was not visible.")
