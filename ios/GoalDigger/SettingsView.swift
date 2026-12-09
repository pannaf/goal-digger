import SwiftUI

struct SettingsView: View {
    @AppStorage("invertServo") private var invertServo = true

    var body: some View {
        List {
            Section {
                InfoRow("Network", "goal-digger")
                InfoRow("Password", "goaldigger")
                InfoRow("Address", "192.168.4.1")
            } header: { header("HARDWARE") }

            Section {
                InfoRow("Model", "YOLO11s")
                InfoRow("Classes", "ball")
                InfoRow("Runtime", "Core ML · Neural Engine")
            } header: { header("DETECTION") }

            Section {
                Toggle(isOn: $invertServo) {
                    Text("Invert servo direction").foregroundColor(.white)
                }
                .tint(GD.volt)
            } header: { header("TRACKING") } footer: {
                Text("Flip if the camera steers away from the ball instead of toward it.")
                    .foregroundColor(GD.sub)
            }

            Section {
                InfoRow("Version", "1.0")
                InfoRow("Vision", "YOLO11 · on-device")
            } header: { header("ABOUT") }
        }
        .scrollContentBackground(.hidden)
        .background(GD.bg.ignoresSafeArea())
        .navigationTitle("Settings")
    }

    private func header(_ s: String) -> some View {
        Text(s).font(.system(size: 12, weight: .heavy, design: .monospaced))
            .kerning(1.5).foregroundColor(GD.sub)
    }
}

private struct InfoRow: View {
    let label: String, value: String
    init(_ label: String, _ value: String) { self.label = label; self.value = value }
    var body: some View {
        HStack {
            Text(label).foregroundColor(.white)
            Spacer()
            Text(value).foregroundColor(GD.sub)
        }
        .listRowBackground(GD.surface)
    }
}
