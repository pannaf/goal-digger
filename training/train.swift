import CreateML
import Foundation

setbuf(stdout, nil)   // unbuffered so progress shows live even if piped

let datasetURL = URL(fileURLWithPath: "/Users/panna/code/hobby/goal-digger/training/run1/dataset")
let outURL = URL(fileURLWithPath: "/Users/panna/code/hobby/goal-digger/training/BallNet.mlmodel")

let MAX_ITERATIONS = 1000   // known total; watch "Iteration: N/1000, Loss: …"

print("Loading dataset…")
let data = MLObjectDetector.DataSource.directoryWithImagesAndJsonAnnotation(at: datasetURL)

// Our annotations.json: center-based (anchor), pixel units, top-left origin.
let params = MLObjectDetector.ModelParameters(maxIterations: MAX_ITERATIONS)
print("Training object detector for \(MAX_ITERATIONS) iterations…")
let detector = try MLObjectDetector(
    trainingData: data,
    parameters: params,
    annotationType: .boundingBox(units: .pixel, origin: .topLeft, anchor: .center)
)

print("Training done.")
try detector.write(to: outURL)
print("Saved model -> \(outURL.path)")
