//
//  ConfigView.swift
//  claft
//
//  Created by zfu on 2021/12/2.
//

import SwiftUI
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct ConfigView: View {
    var server: Server? = nil
    @StateObject var configModel: ConfigModel = ConfigModel()
    @EnvironmentObject var serverModel: ServerModel
    @Environment(\.colorScheme) private var colorScheme
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif

    @State private var cancellables = Set<AnyCancellable>()
    @State private var didBindPublishers = false
    @State var configData: ConfigDataModel = ConfigDataModel()
    @State private var patchCancellables: [String: AnyCancellable] = [:]
    @State private var toastMessage: String? = nil

    private var activeServer: Server? {
        serverModel.currentServer ?? server
    }

    private var canvasBackground: Color {
        #if os(iOS)
        return Color(UIColor.systemGroupedBackground)
        #elseif os(macOS)
        return Color(NSColor.windowBackgroundColor)
        #else
        return Color.clear
        #endif
    }

    private var cardSurface: Color {
        #if os(iOS)
        return Color(UIColor.secondarySystemGroupedBackground)
        #elseif os(macOS)
        return Color(NSColor.controlBackgroundColor)
        #else
        return Color("connectionCard")
        #endif
    }

    private var modeDescription: String {
        switch configData.mode {
        case 0: return "Mode Global Desc".localized
        case 1: return "Mode Rule Desc".localized
        case 2: return "Mode Script Desc".localized
        case 3: return "Mode Direct Desc".localized
        default: return ""
        }
    }

    private let logLevels: [(tag: Int, key: String, color: Color)] = [
        (0, "info", .blue),
        (1, "warning", .orange),
        (2, "error", .red),
        (3, "debug", .purple),
        (4, "silent", .secondary)
    ]

    private var currentLogLevelInfo: (tag: Int, key: String, color: Color) {
        logLevels.first { $0.tag == configData.logLevel } ?? logLevels[0]
    }

    private func triggerHaptic() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func copyText(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        triggerHaptic()
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = "Copied".localized
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if toastMessage == "Copied".localized {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }

    private func onChanged() {
        guard configData.initialized, let targetServer = activeServer else {
            return
        }
        if configModel.configData.allowLan != configData.allowLan {
            let data = AllowLanConfig(allowLan: configData.allowLan)
            patchCancellables["allowLan"] = configModel.patchData(server: targetServer, value: data)?
                .sink(receiveCompletion: { _ in
                    configModel.getDataFromServer(targetServer)
                }, receiveValue: { _ in })
        }
        if configModel.configData.ipv6 != configData.ipv6 {
            let data = IPv6Config(ipv6: configData.ipv6)
            patchCancellables["ipv6"] = configModel.patchData(server: targetServer, value: data)?
                .sink(receiveCompletion: { _ in
                    configModel.getDataFromServer(targetServer)
                }, receiveValue: { _ in })
        }
        if configModel.configData.mode != configData.mode {
            let modes = ["global", "rule", "script", "direct"]
            if configData.mode >= 0 && configData.mode < modes.count {
                let data = ModeConfig(mode: modes[configData.mode])
                patchCancellables["mode"] = configModel.patchData(server: targetServer, value: data)?
                    .sink(receiveCompletion: { _ in
                        configModel.getDataFromServer(targetServer)
                    }, receiveValue: { _ in })
            }
        }
        if configModel.configData.logLevel != configData.logLevel {
            let levels = ["info", "warning", "error", "debug", "silent"]
            if configData.logLevel >= 0 && configData.logLevel < levels.count {
                let data = LogLevelConfig(logLevel: levels[configData.logLevel])
                patchCancellables["logLevel"] = configModel.patchData(server: targetServer, value: data)?
                    .sink(receiveCompletion: { _ in
                        configModel.getDataFromServer(targetServer)
                    }, receiveValue: { _ in })
            }
        }
    }

    private func sectionCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                content()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(shape.fill(cardSurface))
            .overlay(
                shape.stroke(
                    Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                    lineWidth: 0.75
                )
            )
            .shadow(
                color: colorScheme == .dark ? Color.clear : Color.black.opacity(0.03),
                radius: 6,
                x: 0,
                y: 2
            )
        }
    }

    private func portRow(title: String, value: String) -> some View {
        let isAvailable = !value.isEmpty && value != "NA".localized
        return HStack {
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(.primary)
            Spacer()
            Text(value)
                .font(.system(size: 14, weight: isAvailable ? .semibold : .regular, design: .monospaced))
                .foregroundColor(isAvailable ? .primary : .secondary.opacity(0.7))
                .padding(.horizontal, isAvailable ? 9 : 0)
                .padding(.vertical, isAvailable ? 3 : 0)
                .background(
                    Group {
                        if isAvailable {
                            Capsule().fill(Color.primary.opacity(0.07))
                        }
                    }
                )
        }
        .padding(.vertical, 10)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 14) {
                    #if os(iOS)
                    if horizontalSizeClass != .compact {
                        ServerListView()
                    }
                    #else
                    ServerListView()
                    #endif

                    if configModel.isLoading && !configData.initialized {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 240)
                    } else if !configData.initialized {
                        VStack(spacing: 12) {
                            Image(systemName: "gearshape")
                                .font(.system(size: 36))
                                .foregroundColor(.secondary.opacity(0.6))
                            Text("Unable to load config".localized)
                                .font(.headline)
                                .foregroundColor(.secondary)
                            if let target = activeServer {
                                Button("Refresh".localized) {
                                    configModel.getDataFromServer(target)
                                }
                                .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 240)
                    } else {
                        VStack(spacing: 18) {
                            // Proxy Mode Card
                            sectionCard(title: "Mode".localized) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Picker("Mode".localized, selection: $configData.mode) {
                                        Text("Global".localized).tag(0)
                                        Text("Rule".localized).tag(1)
                                        Text("Script".localized).tag(2)
                                        Text("Direct".localized).tag(3)
                                    }
                                    .pickerStyle(.segmented)
                                    .onChange(of: configData.mode) { _ in
                                        triggerHaptic()
                                        onChanged()
                                    }

                                    if !modeDescription.isEmpty {
                                        Text(modeDescription)
                                            .font(.system(size: 12))
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.vertical, 8)
                            }

                            // General Settings Card
                            sectionCard(title: "General".localized) {
                                Toggle(isOn: $configData.allowLan) {
                                    HStack(spacing: 10) {
                                        Image(systemName: "wifi")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.blue)
                                            .frame(width: 24)
                                        Text("Allow LAN".localized)
                                            .font(.system(size: 15))
                                    }
                                }
                                .padding(.vertical, 8)
                                .onChange(of: configData.allowLan) { _ in
                                    triggerHaptic()
                                    onChanged()
                                }

                                Divider()

                                Toggle(isOn: $configData.ipv6) {
                                    HStack(spacing: 10) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.indigo)
                                            .frame(width: 24)
                                        Text("IPv6")
                                            .font(.system(size: 15))
                                    }
                                }
                                .padding(.vertical, 8)
                                .onChange(of: configData.ipv6) { _ in
                                    triggerHaptic()
                                    onChanged()
                                }

                                Divider()

                                HStack {
                                    HStack(spacing: 10) {
                                        Image(systemName: "text.alignleft")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.teal)
                                            .frame(width: 24)
                                        Text("Log Level".localized)
                                            .font(.system(size: 15))
                                    }

                                    Spacer()

                                    #if os(tvOS)
                                    Picker("Log Level".localized, selection: $configData.logLevel) {
                                        ForEach(logLevels, id: \.tag) { level in
                                            Text(level.key.localized).tag(level.tag)
                                        }
                                    }
                                    .onChange(of: configData.logLevel) { _ in
                                        onChanged()
                                    }
                                    #else
                                    Menu {
                                        ForEach(logLevels, id: \.tag) { level in
                                            Button {
                                                triggerHaptic()
                                                configData.logLevel = level.tag
                                                onChanged()
                                            } label: {
                                                if configData.logLevel == level.tag {
                                                    Label(level.key.localized, systemImage: "checkmark")
                                                } else {
                                                    Text(level.key.localized)
                                                }
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(currentLogLevelInfo.color)
                                                .frame(width: 6, height: 6)
                                            Text(currentLogLevelInfo.key.localized)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundColor(currentLogLevelInfo.color)
                                            Image(systemName: "chevron.up.chevron.down")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundColor(.secondary)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(currentLogLevelInfo.color.opacity(0.12)))
                                    }
                                    #if os(macOS)
                                    .menuStyle(.borderlessButton)
                                    .fixedSize()
                                    #endif
                                    #endif
                                }
                                .padding(.vertical, 8)

                                if !configData.bindAddress.isEmpty {
                                    Divider()
                                    HStack {
                                        HStack(spacing: 10) {
                                            Image(systemName: "network")
                                                .font(.system(size: 14, weight: .semibold))
                                                .foregroundColor(.secondary)
                                                .frame(width: 24)
                                            Text("Bind Address".localized)
                                                .font(.system(size: 15))
                                        }
                                        Spacer()
                                        Text(configData.bindAddress)
                                            .font(.system(size: 14, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                    .padding(.vertical, 10)
                                }
                            }

                            // Ports Card
                            sectionCard(title: "Ports".localized) {
                                portRow(title: "Web Port".localized, value: configData.port)
                                Divider()
                                portRow(title: "HTTP Port".localized, value: configData.httpPort)
                                Divider()
                                portRow(title: "Socks Port".localized, value: configData.socksPort)
                                Divider()
                                portRow(title: "Mixed Port".localized, value: configData.mixedPort)
                                Divider()
                                portRow(title: "Redir Port".localized, value: configData.redirPort)
                                Divider()
                                portRow(title: "TProxy Port".localized, value: configData.tproxyPort)
                            }

                            // Diagnostics Card
                            sectionCard(title: "Diagnostics".localized) {
                                Button {
                                    copyText(configData.testURL)
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack {
                                            Text("Test URL".localized)
                                                .font(.system(size: 15))
                                                .foregroundColor(.primary)
                                            Spacer()
                                            Image(systemName: "doc.on.doc")
                                                .font(.system(size: 12))
                                                .foregroundColor(.secondary)
                                        }
                                        Text(configData.testURL)
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .lineLimit(2)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(.vertical, 10)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .frame(maxWidth: 640)
                        .padding(.horizontal, 16)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .background(canvasBackground.ignoresSafeArea())
            #if os(iOS)
            .refreshable {
                if let target = activeServer {
                    await configModel.refresh(target)
                }
            }
            #endif

            if let message = toastMessage {
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .navigationTitle("Config")
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if let target = activeServer {
                    Button {
                        triggerHaptic()
                        configModel.getDataFromServer(target)
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
        #endif
        .onAppear {
            if !didBindPublishers {
                didBindPublishers = true

                configModel.$configData.sink { newConfig in
                    self.configData = newConfig
                }.store(in: &cancellables)

                serverModel.$currentServer.sink { current in
                    guard let target = current ?? server else {
                        self.configData = ConfigDataModel()
                        return
                    }
                    self.configData = ConfigDataModel()
                    configModel.getDataFromServer(target)
                }.store(in: &cancellables)
            } else if let target = activeServer {
                configModel.getDataFromServer(target)
            }
        }
    }
}

#if DEBUG
struct ConfigView_Previews: PreviewProvider {
    static var previews: some View {
        let server = Server(id: UUID(), host: "127.0.0.1", port: "9090", secret: nil, https: false)
        return NavigationView {
            ConfigView(server: server)
        }
        .environmentObject(ServerModel())
    }
}
#endif
