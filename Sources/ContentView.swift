import SwiftUI
import UIKit
@MainActor
struct ContentView: View {
    @StateObject private var vps = VPSManager()
    @Environment(\.openURL) private var openURL
    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color(red: 0.05, green: 0.06, blue: 0.10), Color(red: 0.09, green: 0.10, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            ScrollView(showsIndicators: false) { VStack(spacing: 16) { headerView; deviceCard; profileCard; controlsCard; noteCard }.padding(18) }
            if let t = vps.toast { Text(t).font(.system(size: 14, weight: .medium)).foregroundColor(.white).padding(.horizontal, 16).padding(.vertical, 10).background(Color.black.opacity(0.84)).clipShape(Capsule()).overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1)).padding(.bottom, 24).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }.task { await vps.fetch() }
    }
    private var headerView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) { Text("MWR Control").font(.system(size: 24, weight: .bold)).foregroundColor(.white); Text("Proxy Controller - App Store Client").font(.system(size: 12)).foregroundColor(.white.opacity(0.6)) }
            Spacer()
            Button { Task { await vps.fetch() } } label: { HStack(spacing: 6) { Circle().fill(stColor).frame(width: 8, height: 8); Text(stText).font(.system(size: 12, weight: .semibold)).foregroundColor(.white) }.padding(.horizontal, 12).padding(.vertical, 7).background(Color.white.opacity(0.08)).clipShape(Capsule()).overlay(Capsule().stroke(stColor.opacity(0.45), lineWidth: 1)) }
        }
    }
    private var deviceCard: some View {
        card("Device Info", "iphone") { row("Model", DeviceInfo.modelName); Divider().background(Color.white.opacity(0.08)); row("iOS Version", DeviceInfo.osVersion); Divider().background(Color.white.opacity(0.08)); row("Hardware ID", DeviceInfo.identifier); Divider().background(Color.white.opacity(0.08)); row("Device Name", DeviceInfo.deviceName) }
    }
    private var profileCard: some View {
        card("DNS & Proxy Profile", "network") {
            VStack(spacing: 10) {
                Button { openURL(vps.profileURL); vps.show("Opening Safari...") } label: { HStack { Image(systemName: "arrow.down.doc.fill"); Text("Download DNS / Cert (.mobileconfig)").font(.system(size: 14, weight: .semibold)) }.frame(maxWidth: .infinity).padding(.vertical, 13).background(LinearGradient(colors: [Color(red: 0.16, green: 0.48, blue: 0.96), Color(red: 0.36, green: 0.32, blue: 0.92)], startPoint: .leading, endPoint: .trailing)).foregroundColor(.white).cornerRadius(12) }
                Button { UIPasteboard.general.string = vps.subURL; vps.show("Copied Happ VLESS link") } label: { HStack { Image(systemName: "doc.on.doc"); Text("Copy Proxy Link (Happ VLESS)").font(.system(size: 14, weight: .medium)) }.frame(maxWidth: .infinity).padding(.vertical, 11).background(Color.white.opacity(0.08)).foregroundColor(.white).cornerRadius(12).overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.12), lineWidth: 1)) }
                Text("Settings -> General -> VPN & Device Management to install, then enable Certificate Trust in About -> Certificate Trust Settings.").font(.system(size: 11)).foregroundColor(.white.opacity(0.55)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private var controlsCard: some View {
        card("VPS Controls (No In-Game Menu)", "slider.horizontal.3") {
            VStack(spacing: 12) {
                tog("ESP Wall (Map)", "Hide map walls & obstacles via .ab proxy", Binding(get: { vps.state.esp_wall }, set: { v in var n = vps.state; n.esp_wall = v; let next = n; Task { await vps.push(next) } }))
                Divider().background(Color.white.opacity(0.08))
                tog("ESP Character (Glow + Antenna)", "Highlight & stretch enemy models", Binding(get: { vps.state.esp_char }, set: { v in var n = vps.state; n.esp_char = v; let next = n; Task { await vps.push(next) } }))
                Divider().background(Color.white.opacity(0.08))
                tog("Block ACE Reports", "Keep session signature, drop anti-cheat logs", Binding(get: { vps.state.anti_report }, set: { v in var n = vps.state; n.anti_report = v; let next = n; Task { await vps.push(next) } }))
            }
        }
    }
    private var noteCard: some View {
        HStack(alignment: .top, spacing: 10) { Image(systemName: "info.circle.fill").foregroundColor(.blue).padding(.top, 2); Text("After toggling ESP, open App Store MiniWorldRoyale and tap Clear Cache in lobby to reload patched assets from VPS.").font(.system(size: 12)).foregroundColor(.white.opacity(0.72)) }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Color.blue.opacity(0.10)).cornerRadius(14).overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.blue.opacity(0.25), lineWidth: 1))
    }
    private var stColor: Color { vps.status == .online ? .green : (vps.status == .loading ? .orange : .red) }
    private var stText: String { vps.status == .online ? "VPS Online" : (vps.status == .loading ? "Connecting" : "Offline") }
    private func card<C: View>(_ title: String, _ icon: String, @ViewBuilder _ body: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) { HStack(spacing: 8) { Image(systemName: icon).foregroundColor(Color(red: 0.42, green: 0.68, blue: 1.0)); Text(title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.92)) }; body() }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Color.white.opacity(0.055)).cornerRadius(16).overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.10), lineWidth: 1))
    }
    private func row(_ l: String, _ v: String) -> some View { HStack { Text(l).font(.system(size: 14)).foregroundColor(.white.opacity(0.6)); Spacer(); Text(v).font(.system(size: 14, weight: .medium)).foregroundColor(.white) } }
    private func tog(_ t: String, _ s: String, _ b: Binding<Bool>) -> some View { Toggle(isOn: b) { VStack(alignment: .leading, spacing: 3) { Text(t).font(.system(size: 14, weight: .medium)).foregroundColor(.white); Text(s).font(.system(size: 12)).foregroundColor(.white.opacity(0.55)) } }.tint(Color(red: 0.24, green: 0.62, blue: 1.0)) }
}
