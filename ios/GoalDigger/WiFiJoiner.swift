import Foundation
import NetworkExtension

/// Joins the ESP32's WiFi hotspot programmatically on launch, so you don't have
/// to switch networks by hand. Requires the "Hotspot Configuration" entitlement
/// (paid Apple Developer account). iOS shows a one-time "join?" system prompt.
final class WiFiJoiner: ObservableObject {
    static let ssid = "goal-digger"
    static let pass = "goaldigger"

    @Published var status = "WiFi: not joined"

    func join() {
        status = "WiFi: joining \(Self.ssid)…"
        let config = NEHotspotConfiguration(ssid: Self.ssid, passphrase: Self.pass, isWEP: false)
        config.joinOnce = false   // let iOS remember it

        NEHotspotConfigurationManager.shared.apply(config) { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let e = error as NSError? {
                    // "already associated" means we're already on it — that's success.
                    if e.domain == NEHotspotConfigurationErrorDomain,
                       e.code == NEHotspotConfigurationError.alreadyAssociated.rawValue {
                        self.status = "WiFi: on \(Self.ssid) ✓"
                    } else {
                        self.status = "WiFi: \(e.localizedDescription)"
                    }
                } else {
                    self.status = "WiFi: on \(Self.ssid) ✓"
                }
            }
        }
    }
}
