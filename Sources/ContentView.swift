import SwiftUI
import UniformTypeIdentifiers
import UIKit

enum ImportKind {
    case pairing
    case modFile
}

struct ContentView: View {
    @StateObject private var localDev = LocalDevManager()
    @StateObject private var audio = AudioKeepAlive()
    @StateObject private var vps = VPSManager()

    @State private var selectedTab: Int = 0
    @State private var showImporter: Bool = false
    @State private var importKind: ImportKind = .pairing
    @State private var showAppsSheet: Bool = false

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(
                colors: [Color(red: 0.05, green: 0.07, blue: 0.12), Color(red: 0.08, green: 0.11, blue: 0.19)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar

                Picker("Mode", selection: $selectedTab) {
                    Text("LocalDev AFC").tag(0)
                    Text("VPS Happ").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        if selectedTab == 0 {
                            localDevTab
                        } else {
                            vpsTab
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                }
            }

            if let toast = vps.toast {
                Text(toast)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.82))
                    .cornerRadius(20)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        .task { await vps.fetch() }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.item, .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let first = urls.first else { return }
                if importKind == .pairing {
                    localDev.importPairing(from: first)
                } else {
                    localDev.importModFile(from: first)
                }
            case .failure(let err):
                localDev.lastLog = "Loi chon file: \(err.localizedDescription)"
                localDev.isError = true
            }
        }
        .sheet(isPresented: $showAppsSheet) {
            NavigationStack {
                List(localDev.apps) { app in
                    Button {
                        localDev.bundleID = app.bundle_id
                        showAppsSheet = false
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(app.name)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(.white)
                            Text("\(app.bundle_id)  v\(app.version)")
                                .font(.system(size: 12))
                                .foregroundColor(.gray)
                        }
                    }
                }
                .navigationTitle("Chon Game (\(localDev.apps.count))")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Dong") { showAppsSheet = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }

    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("MWR Controller")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                Text("iOS 17.0 - 26.6+  |  External Proxy")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.6))
            }
            Spacer()
            Button {
                audio.toggle()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(audio.isRunning ? Color.green : Color.gray)
                        .frame(width: 8, height: 8)
                    Text(audio.isRunning ? "KeepAlive ON" : "KeepAlive")
                        .font(.system(size: 12, weight: .semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.1))
                .cornerRadius(12)
                .foregroundColor(.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var localDevTab: some View {
        VStack(spacing: 14) {
            card("1. Ket noi LocalDevVPN & Pairing", "network") {
                VStack(spacing: 10) {
                    HStack {
                        Text("Tunnel IP")
                            .font(.system(size: 13))
                            .foregroundColor(.white.opacity(0.7))
                        TextField("10.7.0.1", text: $localDev.vpnIP)
                            .textFieldStyle(.roundedBorder)
                            .keyboardType(.decimalPad)
                    }

                    HStack(spacing: 10) {
                        actionButton(
                            localDev.hasPairing ? "Doi Pairing File" : "Nap .mobiledevicepairing",
                            icon: "key.fill",
                            color: localDev.hasPairing ? .green : .blue
                        ) {
                            importKind = .pairing
                            showImporter = true
                        }

                        actionButton("Test Ket Noi", icon: "bolt.fill", color: .indigo) {
                            Task { await localDev.testConnection() }
                        }
                    }

                    if let info = localDev.deviceInfo {
                        VStack(alignment: .leading, spacing: 4) {
                            row("Thiet bi", info.device_name)
                            row("Phien ban iOS", info.ios_version)
                            row("Model", info.model)
                        }
                        .padding(.top, 4)
                    }
                }
            }

            card("2. Chon Game & Duyet Container (AFC)", "folder.fill") {
                VStack(spacing: 10) {
                    HStack {
                        TextField("Bundle ID game", text: $localDev.bundleID)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)

                        Button {
                            Task {
                                await localDev.scanApps()
                                if !localDev.apps.isEmpty { showAppsSheet = true }
                            }
                        } label: {
                            Text("Quet App")
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                    }

                    HStack(spacing: 8) {
                        actionButton("Mo /Documents", icon: "folder.badge.gearshape", color: .teal) {
                            Task { await localDev.listDirectory("/Documents") }
                        }
                        actionButton("Mo / (Goc)", icon: "internaldrive", color: .gray) {
                            Task { await localDev.listDirectory("/") }
                        }
                        if localDev.currentDir != "/" {
                            Button {
                                Task { await localDev.goUpDirectory() }
                            } label: {
                                Image(systemName: "arrow.up.left")
                                    .padding(10)
                                    .background(Color.white.opacity(0.12))
                                    .cornerRadius(10)
                                    .foregroundColor(.white)
                            }
                        }
                    }

                    if !localDev.dirEntries.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Thu muc: \(localDev.currentDir) [\(localDev.afcMode)]")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.cyan)

                            ForEach(localDev.dirEntries.prefix(25), id: \.self) { entry in
                                Button {
                                    Task { await localDev.openEntry(entry) }
                                } label: {
                                    HStack {
                                        Image(systemName: entry.contains(".") ? "doc.fill" : "folder.fill")
                                            .foregroundColor(entry.contains(".") ? .orange : .blue)
                                        Text(entry)
                                            .font(.system(size: 13))
                                            .foregroundColor(.white)
                                            .lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.vertical, 4)
                                }
                                Divider().background(Color.white.opacity(0.08))
                            }
                        }
                        .padding(10)
                        .background(Color.black.opacity(0.25))
                        .cornerRadius(10)
                    }
                }
            }

            card("3. Kich Hoat ESP (.ab Asset Injector)", "wand.and.stars") {
                VStack(spacing: 10) {
                    actionButton(
                        localDev.selectedModName.isEmpty ? "Chon file mod .ab tu Tep" : "File: \(localDev.selectedModName)",
                        icon: "doc.badge.plus",
                        color: localDev.selectedModName.isEmpty ? .orange : .green
                    ) {
                        importKind = .modFile
                        showImporter = true
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Duong dan ghi de trong game:")
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.65))
                        TextField("/Documents/...", text: $localDev.remotePath)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                    }

                    HStack(spacing: 10) {
                        actionButton("BAT ESP (Inject)", icon: "checkmark.shield.fill", color: .blue) {
                            audio.start()
                            Task { await localDev.injectMod() }
                        }
                        actionButton("TAT ESP (Restore)", icon: "arrow.uturn.backward.circle.fill", color: .red) {
                            Task { await localDev.restoreBackup() }
                        }
                    }
                }
            }

            statusBox
        }
    }

    private var vpsTab: some View {
        VStack(spacing: 14) {
            card("Trang thai VPS", "server.rack") {
                HStack {
                    Circle().fill(stColor).frame(width: 10, height: 10)
                    Text(stText).font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                    Spacer()
                    Button("Tai lai") { Task { await vps.fetch() } }
                        .font(.system(size: 13, weight: .semibold))
                }
            }

            card("Cau hinh Proxy & CA", "lock.shield") {
                VStack(spacing: 10) {
                    Link(destination: vps.profileURL) {
                        HStack {
                            Image(systemName: "arrow.down.doc.fill")
                            Text("Cai ho so CA (mwr.mobileconfig)")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }

                    Button {
                        UIPasteboard.general.string = vps.subURL
                        vps.show("Da copy Happ VLESS link")
                    } label: {
                        HStack {
                            Image(systemName: "doc.on.doc")
                            Text("Copy Proxy Link (Happ VLESS)")
                                .font(.system(size: 14, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color.white.opacity(0.1))
                        .foregroundColor(.white)
                        .cornerRadius(10)
                    }
                }
            }

            card("VPS Controls (No In-Game Menu)", "slider.horizontal.3") {
                VStack(spacing: 12) {
                    tog("ESP Wall (Map)", "Hide map walls & obstacles via .ab proxy", Binding(
                        get: { vps.state.esp_wall },
                        set: { v in var n = vps.state; n.esp_wall = v; let next = n; Task { await vps.push(next) } }
                    ))
                    Divider().background(Color.white.opacity(0.08))
                    tog("ESP Character (Glow + Antenna)", "Highlight & stretch enemy models", Binding(
                        get: { vps.state.esp_char },
                        set: { v in var n = vps.state; n.esp_char = v; let next = n; Task { await vps.push(next) } }
                    ))
                    Divider().background(Color.white.opacity(0.08))
                    tog("Block ACE Reports", "Keep session signature, drop anti-cheat logs", Binding(
                        get: { vps.state.anti_report },
                        set: { v in var n = vps.state; n.anti_report = v; let next = n; Task { await vps.push(next) } }
                    ))
                }
            }
        }
    }

    private var statusBox: some View {
        HStack(alignment: .top, spacing: 10) {
            if localDev.isBusy {
                ProgressView().tint(.white)
            } else {
                Image(systemName: localDev.isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .foregroundColor(localDev.isError ? .red : .blue)
            }
            Text(localDev.lastLog)
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.88))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background((localDev.isError ? Color.red : Color.blue).opacity(0.14))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke((localDev.isError ? Color.red : Color.blue).opacity(0.35), lineWidth: 1))
    }

    private var stColor: Color {
        vps.status == .online ? .green : (vps.status == .loading ? .orange : .red)
    }

    private var stText: String {
        vps.status == .online ? "VPS Online" : (vps.status == .loading ? "Connecting..." : "Offline")
    }

    private func card<C: View>(_ title: String, _ icon: String, @ViewBuilder _ body: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundColor(Color(red: 0.42, green: 0.68, blue: 1.0))
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.95))
            }
            body()
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    private func actionButton(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                Text(title).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(.system(size: 13, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 8)
            .background(color.opacity(0.85))
            .foregroundColor(.white)
            .cornerRadius(10)
        }
        .disabled(localDev.isBusy)
    }

    private func row(_ l: String, _ v: String) -> some View {
        HStack {
            Text(l).font(.system(size: 13)).foregroundColor(.white.opacity(0.6))
            Spacer()
            Text(v).font(.system(size: 13, weight: .medium)).foregroundColor(.white)
        }
    }

    private func tog(_ t: String, _ s: String, _ b: Binding<Bool>) -> some View {
        Toggle(isOn: b) {
            VStack(alignment: .leading, spacing: 3) {
                Text(t).font(.system(size: 14, weight: .medium)).foregroundColor(.white)
                Text(s).font(.system(size: 12)).foregroundColor(.white.opacity(0.55))
            }
        }
        .tint(Color(red: 0.24, green: 0.62, blue: 1.0))
    }
}