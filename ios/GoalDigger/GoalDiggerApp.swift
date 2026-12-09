import SwiftUI
import UIKit

/// App-wide orientation gate. Defaults to portrait; the camera screen flips it
/// to landscape while it's on screen.
enum OrientationLock {
    static var mask: UIInterfaceOrientationMask = .portrait
    static func set(_ m: UIInterfaceOrientationMask) {
        mask = m
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: m)) { _ in }
        scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.mask
    }
}

@main
struct GoalDiggerApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        WindowGroup { RootView() }
    }
}

struct RootView: View {
    @State private var tab = 0
    @State private var showCamera = false
    init() { Self.configureAppearance() }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }
                .tag(0).tabItem { Label("Home", systemImage: "house.fill") }
            NavigationStack { ClipsView() }
                .tag(1).tabItem { Label("Clips", systemImage: "film.stack.fill") }
            // Center "Record" tab intercepts selection to present the camera.
            Color.clear
                .tag(2).tabItem { Label("Record", systemImage: "record.circle.fill") }
            NavigationStack { StatsView() }
                .tag(3).tabItem { Label("Stats", systemImage: "chart.bar.fill") }
            NavigationStack { SettingsView() }
                .tag(4).tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .onChange(of: tab) { old, new in
            if new == 2 { tab = old; showCamera = true }
        }
        .fullScreenCover(isPresented: $showCamera) {
            ContentView()
        }
        .tint(GD.volt)
        .preferredColorScheme(.dark)
    }

    static func configureAppearance() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(GD.bg)
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(GD.bg)
        nav.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
    }
}
