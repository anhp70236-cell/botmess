import SwiftUI
struct VPSState: Codable, Equatable {
    var esp_wall: Bool = false
    var esp_char: Bool = false
    var anti_report: Bool = true
}
enum ConnStatus { case loading, online, offline }
@MainActor
final class VPSManager: ObservableObject {
    @Published var state = VPSState()
    @Published var status: ConnStatus = .loading
    @Published var toast: String?
    let base = "https://iosmods.xyz/happ"
    var profileURL: URL { URL(string: "\(base)/mwr.mobileconfig")! }
    var subURL: String { "\(base)/sub" }
    func fetch() async {
        status = .loading
        guard let u = URL(string: "\(base)/api/state") else { return }
        var r = URLRequest(url: u); r.timeoutInterval = 8; r.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (d, resp) = try await URLSession.shared.data(for: r)
            guard let h = resp as? HTTPURLResponse, h.statusCode == 200 else { status = .offline; return }
            let dec = try JSONDecoder().decode(VPSState.self, from: d)
            withAnimation(.easeInOut(duration: 0.25)) { self.state = dec; self.status = .online }
        } catch { withAnimation(.easeInOut(duration: 0.25)) { self.status = .offline } }
    }
    func push(_ ns: VPSState) async {
        state = ns
        guard let u = URL(string: "\(base)/api/set") else { return }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.timeoutInterval = 8
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONEncoder().encode(ns)
        do {
            let (d, resp) = try await URLSession.shared.data(for: r)
            guard let h = resp as? HTTPURLResponse, h.statusCode == 200 else { status = .offline; show("VPS sync failed"); return }
            let dec = try JSONDecoder().decode(VPSState.self, from: d)
            withAnimation(.easeInOut(duration: 0.2)) { self.state = dec; self.status = .online }
            show("VPS updated")
        } catch { status = .offline; show("Connection error") }
    }
    func show(_ t: String) {
        withAnimation(.easeInOut(duration: 0.25)) { toast = t }
        Task { try? await Task.sleep(nanoseconds: 2_200_000_000); withAnimation(.easeInOut(duration: 0.25)) { if self.toast == t { self.toast = nil } } }
    }
}
