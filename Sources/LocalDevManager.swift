import Foundation
import SwiftUI

struct DeviceSummary: Codable {
    let device_name: String
    let ios_version: String
    let model: String
    let udid: String
    let session_id: String
}

struct InstalledApp: Codable, Identifiable {
    var id: String { bundle_id }
    let bundle_id: String
    let name: String
    let version: String
}

struct AppListPayload: Codable {
    let apps: [InstalledApp]
}

struct AfcListPayload: Codable {
    let mode: String
    let path: String
    let entries: [String]
}

struct AfcInjectPayload: Codable {
    let mode: String
    let remote_path: String
    let bytes: UInt64
    let backed_up: Bool
}

struct AfcRestorePayload: Codable {
    let mode: String
    let restored: String
}

struct BridgeResponse<T: Decodable>: Decodable {
    let ok: Bool
    let data: T?
    let error: String?
}

@MainActor
final class LocalDevManager: ObservableObject {
    @Published var vpnIP: String {
        didSet { UserDefaults.standard.set(vpnIP, forKey: "mwr_vpn_ip") }
    }
    @Published var bundleID: String {
        didSet { UserDefaults.standard.set(bundleID, forKey: "mwr_bundle_id") }
    }
    @Published var remotePath: String {
        didSet { UserDefaults.standard.set(remotePath, forKey: "mwr_remote_path") }
    }
    @Published var currentDir: String = "/Documents"
    @Published var hasPairing: Bool = false
    @Published var selectedModName: String = ""
    @Published var selectedModPath: String = ""
    @Published var isBusy: Bool = false
    @Published var deviceInfo: DeviceSummary?
    @Published var apps: [InstalledApp] = []
    @Published var dirEntries: [String] = []
    @Published var afcMode: String = ""
    @Published var lastLog: String = "Chua ket noi LocalDevVPN (10.7.0.1)."
    @Published var isError: Bool = false

    private var docsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var pairingURL: URL {
        docsURL.appendingPathComponent("pairing.mobiledevicepairing")
    }

    var modsDirURL: URL {
        docsURL.appendingPathComponent("Mods", isDirectory: true)
    }

    init() {
        self.vpnIP = UserDefaults.standard.string(forKey: "mwr_vpn_ip") ?? "10.7.0.1"
        self.bundleID = UserDefaults.standard.string(forKey: "mwr_bundle_id") ?? "com.miniworldroyale.ios"
        self.remotePath = UserDefaults.standard.string(forKey: "mwr_remote_path") ?? "/Documents/mod_esp.ab"
        self.selectedModPath = UserDefaults.standard.string(forKey: "mwr_mod_path") ?? ""
        self.selectedModName = selectedModPath.isEmpty ? "" : URL(fileURLWithPath: selectedModPath).lastPathComponent
        self.hasPairing = FileManager.default.fileExists(atPath: pairingURL.path)
        try? FileManager.default.createDirectory(at: modsDirURL, withIntermediateDirectories: true)
    }

    func importPairing(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            if FileManager.default.fileExists(atPath: pairingURL.path) {
                try FileManager.default.removeItem(at: pairingURL)
            }
            try FileManager.default.copyItem(at: url, to: pairingURL)
            hasPairing = true
            setLog("Da nap file pairing: \(url.lastPathComponent)", error: false)
        } catch {
            setLog("Loi nap pairing: \(error.localizedDescription)", error: true)
        }
    }

    func importModFile(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        do {
            try FileManager.default.createDirectory(at: modsDirURL, withIntermediateDirectories: true)
            let dest = modsDirURL.appendingPathComponent(url.lastPathComponent)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.copyItem(at: url, to: dest)
            selectedModPath = dest.path
            selectedModName = dest.lastPathComponent
            UserDefaults.standard.set(dest.path, forKey: "mwr_mod_path")
            setLog("Da chon file mod: \(dest.lastPathComponent)", error: false)
        } catch {
            setLog("Loi nap file mod: \(error.localizedDescription)", error: true)
        }
    }

    func testConnection() async {
        guard ensurePairing() else { return }
        isBusy = true
        defer { isBusy = false }
        let ip = vpnIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairPath = pairingURL.path

        let raw = await Task.detached(priority: .userInitiated) {
            ip.withCString { ipC in
                pairPath.withCString { pairC in
                    Self.consume(mwr_test_connection(ipC, pairC))
                }
            }
        }.value

        if let res: BridgeResponse<DeviceSummary> = decode(raw) {
            if res.ok, let info = res.data {
                deviceInfo = info
                setLog("Ket noi OK: \(info.device_name) (iOS \(info.ios_version))", error: false)
            } else {
                setLog(res.error ?? "Ket noi that bai", error: true)
            }
        }
    }

    func scanApps() async {
        guard ensurePairing() else { return }
        isBusy = true
        defer { isBusy = false }
        let ip = vpnIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairPath = pairingURL.path

        let raw = await Task.detached(priority: .userInitiated) {
            ip.withCString { ipC in
                pairPath.withCString { pairC in
                    Self.consume(mwr_list_apps(ipC, pairC))
                }
            }
        }.value

        if let res: BridgeResponse<AppListPayload> = decode(raw) {
            if res.ok, let payload = res.data {
                let sorted = payload.apps.sorted { lhs, rhs in
                    let lMatch = Self.isMWR(lhs)
                    let rMatch = Self.isMWR(rhs)
                    if lMatch != rMatch { return lMatch }
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                apps = sorted
                if let match = sorted.first(where: { Self.isMWR($0) }) {
                    bundleID = match.bundle_id
                    setLog("Tim thay \(sorted.count) app. Tu dong chon: \(match.name) (\(match.bundle_id))", error: false)
                } else {
                    setLog("Tim thay \(sorted.count) app. Chon game trong danh sach.", error: false)
                }
            } else {
                setLog(res.error ?? "Khong quet duoc danh sach app", error: true)
            }
        }
    }

    func listDirectory(_ dir: String? = nil) async {
        guard ensurePairing() else { return }
        isBusy = true
        defer { isBusy = false }
        let targetDir = dir ?? currentDir
        let ip = vpnIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairPath = pairingURL.path
        let bid = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)

        let raw = await Task.detached(priority: .userInitiated) {
            ip.withCString { ipC in
                pairPath.withCString { pairC in
                    bid.withCString { bidC in
                        targetDir.withCString { dirC in
                            Self.consume(mwr_afc_list(ipC, pairC, bidC, dirC))
                        }
                    }
                }
            }
        }.value

        if let res: BridgeResponse<AfcListPayload> = decode(raw) {
            if res.ok, let payload = res.data {
                currentDir = payload.path
                afcMode = payload.mode
                dirEntries = payload.entries.sorted()
                setLog("[\(payload.mode)] \(payload.path): \(payload.entries.count) muc", error: false)
            } else {
                setLog(res.error ?? "Khong mo duoc thu muc container", error: true)
            }
        }
    }

    func goUpDirectory() async {
        if currentDir == "/" || currentDir.isEmpty { return }
        let parent = (currentDir as NSString).deletingLastPathComponent
        await listDirectory(parent.isEmpty ? "/" : parent)
    }

    func openEntry(_ name: String) async {
        let joined = currentDir == "/" ? "/\(name)" : "\(currentDir)/\(name)"
        if name.contains(".") {
            remotePath = joined
            setLog("Da chon dich ghi de: \(joined)", error: false)
        } else {
            await listDirectory(joined)
        }
    }

    func injectMod() async {
        guard ensurePairing() else { return }
        guard !selectedModPath.isEmpty, FileManager.default.fileExists(atPath: selectedModPath) else {
            setLog("Hay chon file mod .ab truoc khi bam Bat ESP.", error: true)
            return
        }
        isBusy = true
        defer { isBusy = false }
        let ip = vpnIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairPath = pairingURL.path
        let bid = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let localFile = selectedModPath
        let target = remotePath.trimmingCharacters(in: .whitespacesAndNewlines)

        let raw = await Task.detached(priority: .userInitiated) {
            ip.withCString { ipC in
                pairPath.withCString { pairC in
                    bid.withCString { bidC in
                        localFile.withCString { localC in
                            target.withCString { remC in
                                Self.consume(mwr_afc_inject(ipC, pairC, bidC, localC, remC))
                            }
                        }
                    }
                }
            }
        }.value

        if let res: BridgeResponse<AfcInjectPayload> = decode(raw) {
            if res.ok, let data = res.data {
                let bakText = data.backed_up ? " (da backup file goc)" : ""
                setLog("Bat ESP OK: ghi \(data.bytes) bytes -> \(data.remote_path)\(bakText)", error: false)
            } else {
                setLog(res.error ?? "Bom file that bai", error: true)
            }
        }
    }

    func restoreBackup() async {
        guard ensurePairing() else { return }
        isBusy = true
        defer { isBusy = false }
        let ip = vpnIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let pairPath = pairingURL.path
        let bid = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = remotePath.trimmingCharacters(in: .whitespacesAndNewlines)

        let raw = await Task.detached(priority: .userInitiated) {
            ip.withCString { ipC in
                pairPath.withCString { pairC in
                    bid.withCString { bidC in
                        target.withCString { remC in
                            Self.consume(mwr_afc_restore(ipC, pairC, bidC, remC))
                        }
                    }
                }
            }
        }.value

        if let res: BridgeResponse<AfcRestorePayload> = decode(raw) {
            if res.ok, let data = res.data {
                setLog("Tat ESP OK: da khoi phuc file goc \(data.restored)", error: false)
            } else {
                setLog(res.error ?? "Khong tim thay ban backup de khoi phuc", error: true)
            }
        }
    }

    private func ensurePairing() -> Bool {
        if !FileManager.default.fileExists(atPath: pairingURL.path) {
            hasPairing = false
            setLog("Chua nap file .mobiledevicepairing!", error: true)
            return false
        }
        hasPairing = true
        return true
    }

    private func setLog(_ msg: String, error: Bool) {
        lastLog = msg
        isError = error
    }

    private func decode<T: Decodable>(_ raw: String) -> BridgeResponse<T>? {
        guard let data = raw.data(using: .utf8) else {
            setLog("Loi giai ma du lieu UTF-8", error: true)
            return nil
        }
        do {
            return try JSONDecoder().decode(BridgeResponse<T>.self, from: data)
        } catch {
            setLog("Loi JSON bridge: \(error.localizedDescription)", error: true)
            return nil
        }
    }

    private static func isMWR(_ app: InstalledApp) -> Bool {
        let s = (app.bundle_id + " " + app.name).lowercased()
        return s.contains("miniworld") || s.contains("royale") || s.contains("minigame") || s.contains("mini1")
    }

    private nonisolated static func consume(_ ptr: UnsafeMutablePointer<CChar>?) -> String {
        guard let ptr = ptr else { return "{\"ok\":false,\"error\":\"Null bridge response\"}" }
        defer { mwr_free_string(ptr) }
        return String(cString: ptr)
    }
}