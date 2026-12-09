import SwiftUI

struct ClipsView: View {
    @State private var clips: [URL] = []
    private let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ScrollView {
            if clips.isEmpty {
                ContentUnavailableView {
                    Label("No clips yet", systemImage: "film.stack")
                } description: {
                    Text("Record a session and your throw highlights show up here.")
                }
                .padding(.top, 90)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    Text("\(clips.count) HIGHLIGHT\(clips.count == 1 ? "" : "S")")
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .kerning(1.5).foregroundColor(GD.sub)

                    LazyVGrid(columns: cols, spacing: 16) {
                        ForEach(clips, id: \.self) { url in
                            NavigationLink { ClipPlayer(url: url) } label: { ClipCell(url: url) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button(role: .destructive) { delete(url) } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(GD.bg.ignoresSafeArea())
        .navigationTitle("Clips")
        .task { clips = ClipStore.clips() }
    }

    private func delete(_ url: URL) {
        ClipStore.delete(url)
        clips = ClipStore.clips()
    }
}

private struct ClipCell: View {
    let url: URL
    @State private var image: UIImage?
    @State private var dur: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            RoundedRectangle(cornerRadius: 16)
                .fill(GD.surface2)
                .aspectRatio(16.0 / 10.0, contentMode: .fit)   // defines cell size — no overlap
                .overlay {
                    if let image { Image(uiImage: image).resizable().scaledToFill() }
                }
                .overlay {
                    Image(systemName: "play.circle.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.white, .black.opacity(0.25))
                }
                .overlay(alignment: .bottomTrailing) {
                    if let dur {
                        Text(dur)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(7)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.08), lineWidth: 1))

            Text(dateString)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(GD.sub)
        }
        .task {
            image = await thumbnail(url)
            dur = await clipDuration(url)
        }
    }

    private var dateString: String {
        let d = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .short
        return f.string(from: d)
    }
}
