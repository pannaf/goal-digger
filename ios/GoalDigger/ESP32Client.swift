import Foundation

/// Sends aim commands to the ESP32 over HTTP (GET /aim?angle=N).
/// Throttled so we don't flood the little web server: at most one in-flight
/// request, and we skip sends that haven't changed the angle enough.
final class ESP32Client {
    static let shared = ESP32Client()

    /// Default softAP address of the ESP32 (WiFi.softAPIP()).
    var baseURL = "http://192.168.4.1"

    private var inFlight = false
    private var lastSentAngle = -999

    /// Send an angle (0...180). Returns silently if throttled.
    func aim(_ angle: Int) {
        let a = max(0, min(180, angle))
        // Skip tiny changes and overlapping requests.
        if inFlight { return }
        if abs(a - lastSentAngle) < 2 { return }

        guard let url = URL(string: "\(baseURL)/aim?angle=\(a)") else { return }
        inFlight = true
        var req = URLRequest(url: url)
        req.timeoutInterval = 1.0   // stay snappy; drop laggy requests

        URLSession.shared.dataTask(with: req) { [weak self] _, _, _ in
            self?.inFlight = false
            self?.lastSentAngle = a
        }.resume()
    }
}
