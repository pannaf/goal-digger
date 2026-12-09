import SwiftUI
import AVKit

struct HomeView: View {
    @State private var clips: [URL] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {

                // Stat tiles.
                HStack(spacing: 12) {
                    StatTile(value: "\(clips.count)", label: "CLIPS", icon: "film.stack")
                    StatTile(value: "YOLO11s", label: "DETECTOR", icon: "cpu")
                    StatTile(value: "On", label: "DEVICE", icon: "dot.radiowaves.left.and.right")
                }

                // Recent highlights.
                HStack {
                    Text("RECENT HIGHLIGHTS")
                        .font(.system(size: 13, weight: .heavy, design: .monospaced))
                        .kerning(1.5).foregroundColor(GD.sub)
                    Spacer()
                }
                if clips.isEmpty {
                    EmptyRecents()
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(clips.prefix(8), id: \.self) { url in
                                NavigationLink { ClipPlayer(url: url) } label: { ClipThumb(url: url) }
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(GD.bg.ignoresSafeArea())
        .navigationTitle("Goal Digger")
        .navigationBarTitleDisplayMode(.large)
        .onAppear { clips = ClipStore.clips() }
    }
}

private struct HeroCard: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(colors: [Color(hex: 0x1C2A00), GD.surface],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Circle().fill(GD.volt).frame(width: 7, height: 7)
                    Text("READY").font(.system(size: 11, weight: .heavy, design: .monospaced))
                        .kerning(2).foregroundColor(GD.volt)
                }
                Spacer()
                Text("START\nTRACKING")
                    .font(.system(size: 36, weight: .black)).fontWidth(.compressed)
                    .foregroundColor(.white).lineSpacing(-6)
                Text("Point the camera, lock on the ball")
                    .font(.system(size: 13)).foregroundColor(GD.sub)
            }
            .padding(22)
            Image(systemName: "arrow.up.right")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.black)
                .frame(width: 44, height: 44)
                .background(GD.volt, in: Circle())
                .padding(22)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .frame(height: 190)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(GD.volt.opacity(0.25), lineWidth: 1))
    }
}

private struct StatTile: View {
    let value: String, label: String, icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundColor(GD.volt)
            Spacer(minLength: 0)
            Text(value).font(.system(size: 20, weight: .black)).fontWidth(.compressed)
                .foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 10, weight: .bold, design: .monospaced))
                .kerning(1).foregroundColor(GD.sub)
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
        .padding(14)
        .background(GD.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct EmptyRecents: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "film.stack").font(.system(size: 22)).foregroundColor(GD.sub)
            Text("No clips yet — record a session and your throw highlights land here.")
                .font(.system(size: 13)).foregroundColor(GD.sub)
            Spacer()
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(GD.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct ClipThumb: View {
    let url: URL
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                GD.surface2
            }
            Image(systemName: "play.circle.fill")
                .font(.system(size: 28)).foregroundColor(.white.opacity(0.9))
        }
        .frame(width: 180, height: 110)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(.white.opacity(0.08), lineWidth: 1))
        .task { image = await thumbnail(url) }
    }
}

