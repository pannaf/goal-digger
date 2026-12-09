import Foundation
import Vision
import CoreML
import AppKit

// autolabel_model.swift  FRAMES_DIR  MODEL.mlmodel  [confThreshold]
let args = CommandLine.arguments
guard args.count >= 3 else { print("usage: FRAMES_DIR MODEL [conf]"); exit(1) }
let framesDir = args[1]
let modelPath = args[2]
let conf = args.count >= 4 ? Double(args[3]) ?? 0.25 : 0.25

let compiled = try MLModel.compileModel(at: URL(fileURLWithPath: modelPath))
let model = try MLModel(contentsOf: compiled)
let vn = try VNCoreMLModel(for: model)
let request = VNCoreMLRequest(model: vn)
request.imageCropAndScaleOption = .scaleFill

let fm = FileManager.default
let files = (try fm.contentsOfDirectory(atPath: framesDir))
    .filter { $0.hasSuffix(".jpg") }.sorted()

var annotations: [[String: Any]] = []
var hits = 0
for name in files {
    let url = URL(fileURLWithPath: framesDir + "/" + name)
    guard let img = NSImage(contentsOf: url) else { continue }
    var rect = NSRect(origin: .zero, size: img.size)
    guard let cg = img.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { continue }
    let W = Double(cg.width), H = Double(cg.height)

    let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
    try? handler.perform([request])
    guard let results = request.results as? [VNRecognizedObjectObservation] else { continue }
    let balls = results.filter { $0.labels.first?.identifier == "ball" }
    guard let best = balls.max(by: { ($0.labels.first?.confidence ?? 0) < ($1.labels.first?.confidence ?? 0) }),
          let c = best.labels.first?.confidence, Double(c) >= conf else { continue }

    let b = best.boundingBox   // normalized, bottom-left origin
    let cx = b.midX * W
    let cy = (1 - b.midY) * H  // -> top-left origin
    annotations.append([
        "image": name,
        "annotations": [["label": "ball",
            "coordinates": ["x": cx, "y": cy, "width": b.width * W, "height": b.height * H]]]
    ])
    hits += 1
}

let data = try JSONSerialization.data(withJSONObject: annotations, options: [.prettyPrinted])
try data.write(to: URL(fileURLWithPath: framesDir + "/annotations.json"))
FileHandle.standardError.write("labeled \(hits)/\(files.count) frames (conf>=\(conf))\n".data(using: .utf8)!)
