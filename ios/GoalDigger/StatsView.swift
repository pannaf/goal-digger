import SwiftUI

struct StatsView: View {
    @State private var sessions: [SessionStat] = []

    private var totalShots: Int { sessions.reduce(0) { $0 + $1.shots } }
    private var totalGoals: Int { sessions.reduce(0) { $0 + $1.goals } }
    private var shootingPct: Int {
        let denom = max(totalShots, totalGoals)
        return denom == 0 ? 0 : Int((Double(totalGoals) / Double(denom) * 100).rounded())
    }
    private var fastestMph: Double { sessions.map(\.maxThrowMph).max() ?? 0 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("GAME ANALYSIS")
                    .font(.system(size: 13, weight: .heavy, design: .monospaced))
                    .kerning(1.5).foregroundColor(GD.sub)
                    .padding(.top, 4)

                if sessions.isEmpty {
                    EmptyStats()
                } else {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        StatTile(value: "\(totalShots)", label: "Shots", icon: "bolt.fill", accent: true)
                        StatTile(value: "\(totalGoals)", label: "Goals", icon: "sportscourt.fill", accent: true)
                        StatTile(value: "\(shootingPct)%", label: "Shooting", icon: "scope", accent: false)
                        StatTile(value: fastestMph > 0 ? String(format: "%.0f", fastestMph) : "—",
                                 label: "Fastest mph", icon: "speedometer", accent: false)
                    }

                    Text("SESSIONS")
                        .font(.system(size: 12, weight: .heavy, design: .monospaced))
                        .kerning(1.5).foregroundColor(GD.sub)
                        .padding(.top, 8)
                    ForEach(sessions) { SessionRow(stat: $0) }
                }

                Text("COMING SOON")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .kerning(1.5).foregroundColor(GD.sub)
                    .padding(.top, 8)
                AnalysisCard(icon: "flame.fill", title: "Heatmaps",
                             sub: "Where the ball spends time in the pool", status: "SOON")
                AnalysisCard(icon: "timer", title: "Possession",
                             sub: "Who controls the ball and for how long", status: "SOON")
            }
            .padding(20)
        }
        .background(GD.bg.ignoresSafeArea())
        .navigationTitle("Stats")
        .onAppear { sessions = SessionStore.load() }
    }
}

private struct StatTile: View {
    let value: String, label: String, icon: String, accent: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(accent ? GD.volt : GD.sub)
            Text(value)
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundColor(.white).minimumScaleFactor(0.5).lineLimit(1)
            Text(label.uppercased())
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .kerning(1).foregroundColor(GD.sub)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GD.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SessionRow: View {
    let stat: SessionStat
    private static let fmt: DateFormatter = {
        let f = DateFormatter(); f.dateFormat = "MMM d · h:mm a"; return f
    }()
    private var durationText: String {
        let m = Int(stat.duration) / 60, s = Int(stat.duration) % 60
        return m > 0 ? "\(m)m \(s)s" : "\(s)s"
    }
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(Self.fmt.string(from: stat.date))
                    .font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                Text(durationText)
                    .font(.system(size: 12)).foregroundColor(GD.sub)
            }
            Spacer()
            statChip("\(stat.goals)", "G", GD.volt)
            statChip("\(stat.shots)", "SH", GD.sub)
            if stat.maxThrowMph > 0 {
                statChip(String(format: "%.0f", stat.maxThrowMph), "MPH", GD.sub)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(GD.surface, in: RoundedRectangle(cornerRadius: 14))
    }

    private func statChip(_ value: String, _ unit: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundColor(color)
            Text(unit).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(GD.sub)
        }
        .frame(minWidth: 38)
    }
}

private struct EmptyStats: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "chart.bar.xaxis")
                .font(.system(size: 40, weight: .semibold)).foregroundColor(GD.sub)
            Text("No games recorded yet")
                .font(.system(size: 18, weight: .bold)).foregroundColor(.white)
            Text("Hit record at the pool and Goal Digger will track your shots, goals and shot speed automatically.")
                .font(.system(size: 14)).foregroundColor(GD.sub)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40).padding(.horizontal, 20)
        .background(GD.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct AnalysisCard: View {
    let icon: String, title: String, sub: String, status: String
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundColor(GD.sub).frame(width: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                Text(sub).font(.system(size: 13)).foregroundColor(GD.sub)
            }
            Spacer()
            Text(status)
                .font(.system(size: 9, weight: .heavy, design: .monospaced)).kerning(1)
                .foregroundColor(GD.sub)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(GD.surface2, in: Capsule())
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(GD.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}
