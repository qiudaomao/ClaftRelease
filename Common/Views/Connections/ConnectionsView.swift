//
//  ConnectionsView.swift
//  claft
//
//  Created by zfu on 2022/2/27.
//

import SwiftUI
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct GeometryGetterMod: ViewModifier {
    @Binding var rect: CGRect
    func body(content: Content) -> some View {
        return GeometryReader { (g) -> Color in
            DispatchQueue.main.async {
                self.rect = g.frame(in: .global)
            }
            return Color.clear
        }
    }
}

private enum ConnectionFilterTab: Int, CaseIterable, Identifiable {
    case all = 0
    case active = 1
    case closed = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .all: return "All".localized
        case .active: return "Active".localized
        case .closed: return "Closed".localized
        }
    }
}

struct ConnectionsView: View {
    @State var connectionData: ConnectionData = ConnectionData()
    @State private var connectionDataCancellable: AnyCancellable? = nil
    @State private var serverCancellable: AnyCancellable? = nil
    @State private var orderCancellable: AnyCancellable? = nil
    @State private var pauseCancellable: AnyCancellable? = nil
    @State private var keywordCancellable: AnyCancellable? = nil

    @State private var activeServer: Server? = nil
    @State private var pause: Bool = false
    @State private var orderMode: ConnectionOrder = .none
    @State private var keyword: String = ""
    @State private var filterTab: ConnectionFilterTab = .all
    @State private var showCloseAllConfirm: Bool = false
    @State private var toastMessage: String? = nil

    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var serverModel: ServerModel
    @EnvironmentObject var connectionOrderModel: ConnectionOrderModel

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

    private var orderModeTitle: String {
        switch orderMode {
        case .none: return "Default".localized
        case .time: return "Start Time".localized
        case .downloadSize: return "Download Size".localized
        case .uploadSize: return "Upload Size".localized
        case .downloadSpeed: return "Download Speed".localized
        case .uploadSpeed: return "Upload Speed".localized
        }
    }

    private var displayedConnections: [ConnectionItem] {
        let source: [ConnectionItem]
        switch filterTab {
        case .all:
            source = connectionData.connections + connectionData.closedConnections
        case .active:
            source = connectionData.connections
        case .closed:
            source = connectionData.closedConnections
        }

        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = source.filter { conn in
            guard !query.isEmpty else { return true }
            if conn.chains.contains(where: { $0.lowercased().contains(query) }) {
                return true
            }
            let meta = conn.metadata
            let searchable = "\(meta.network) \(meta.type) \(meta.sourceIP) \(meta.destinationIP) \(meta.sourcePort) \(meta.destinationPort) \(meta.host) \(meta.dnsMode) \(conn.rule) \(conn.rulePayload)"
            return searchable.lowercased().contains(query)
        }

        return filtered.sorted { a, b in
            let aClosed = a.closed == true
            let bClosed = b.closed == true
            if aClosed != bClosed {
                return !aClosed
            }
            switch orderMode {
            case .none:
                return false
            case .time:
                return a.start > b.start
            case .downloadSize:
                return a.download > b.download
            case .uploadSize:
                return a.upload > b.upload
            case .downloadSpeed:
                let aSpd = a.downloadSpeed ?? -1
                let bSpd = b.downloadSpeed ?? -1
                if aSpd != bSpd { return aSpd > bSpd }
                return a.download > b.download
            case .uploadSpeed:
                let aSpd = a.uploadSpeed ?? -1
                let bSpd = b.uploadSpeed ?? -1
                if aSpd != bSpd { return aSpd > bSpd }
                return a.upload > b.upload
            }
        }
    }

    private func closeConnection(_ id: String) {
        guard let server = activeServer ?? serverModel.currentServer else { return }
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        serverModel.deleteConnection(server, id)
    }

    private func closeAllDisplayedActive() {
        guard let server = activeServer ?? serverModel.currentServer else { return }
        let targets = displayedConnections.filter { $0.closed != true }
        for conn in targets {
            serverModel.deleteConnection(server, conn.id)
        }
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    private func copyText(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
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

    private func setOrder(_ order: ConnectionOrder) {
        withAnimation(.easeInOut(duration: 0.2)) {
            self.orderMode = order
        }
        self.connectionOrderModel.orderMode = order
        self.connectionOrderModel.saveOrder(order)
    }

    private var summaryCard: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 0) {
            VStack(spacing: 3) {
                Text("\(connectionData.connections.count)")
                    .font(.system(size: 16, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(.primary)
                Text("Active".localized)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)

            Divider().frame(height: 28)

            VStack(spacing: 3) {
                Text(connectionData.downloadTotal.humanReadableByteCount())
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.green)
                    .lineLimit(1)
                Text("Download".localized)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)

            Divider().frame(height: 28)

            VStack(spacing: 3) {
                Text(connectionData.uploadTotal.humanReadableByteCount())
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.blue)
                    .lineLimit(1)
                Text("Upload".localized)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(.vertical, 10)
        .background(shape.fill(cardSurface))
        .overlay(
            shape.stroke(
                Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                lineWidth: 0.75
            )
        )
    }

    var body: some View {
        let items = displayedConnections

        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 10) {
                    #if os(iOS)
                    if horizontalSizeClass != .compact {
                        ServerListView()
                    }
                    #else
                    ServerListView()
                    #endif

                    VStack(spacing: 10) {
                        summaryCard

                        // Active / Closed filter + Paused status
                        HStack(spacing: 8) {
                            Picker("", selection: $filterTab) {
                                Text("\("All".localized) (\(connectionData.connections.count + connectionData.closedConnections.count))")
                                    .tag(ConnectionFilterTab.all)
                                Text("\("Active".localized) (\(connectionData.connections.count))")
                                    .tag(ConnectionFilterTab.active)
                                Text("\("Closed".localized) (\(connectionData.closedConnections.count))")
                                    .tag(ConnectionFilterTab.closed)
                            }
                            .pickerStyle(.segmented)
                        }

                        if pause || orderMode != .none {
                            HStack(spacing: 8) {
                                if pause {
                                    Button {
                                        pause = false
                                        connectionOrderModel.pause = false
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "pause.circle.fill")
                                                .font(.system(size: 12))
                                            Text("Paused".localized)
                                                .font(.system(size: 12, weight: .medium))
                                        }
                                        .foregroundColor(.orange)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(Color.orange.opacity(0.14)))
                                    }
                                    .buttonStyle(.plain)
                                }

                                if orderMode != .none {
                                    Button {
                                        setOrder(.none)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: "arrow.up.arrow.down")
                                                .font(.system(size: 11, weight: .semibold))
                                            Text(orderModeTitle)
                                                .font(.system(size: 12, weight: .medium))
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 12))
                                                .opacity(0.7)
                                        }
                                        .foregroundColor(.accentColor)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                                    }
                                    .buttonStyle(.plain)
                                }
                                Spacer()
                            }
                        }

                        if items.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: keyword.isEmpty ? "point.3.filled.connected.trianglepath.dotted" : "magnifyingglass")
                                    .font(.system(size: 36))
                                    .foregroundColor(.secondary.opacity(0.6))
                                Text(keyword.isEmpty ? "No Connections".localized : "No matching connections".localized)
                                    .font(.headline)
                                    .foregroundColor(.secondary)
                                if !keyword.isEmpty {
                                    Button("Clear Search".localized) {
                                        connectionOrderModel.searchKeyword = ""
                                        keyword = ""
                                    }
                                    .font(.subheadline)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 220)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(items, id: \.id) { connectionItem in
                                    #if os(tvOS)
                                    Button {
                                        if connectionItem.closed != true {
                                            closeConnection(connectionItem.id)
                                        }
                                    } label: {
                                        ConnectionCardView(callback: {
                                            if connectionItem.closed != true {
                                                closeConnection(connectionItem.id)
                                            }
                                        }, connectionItem: connectionItem)
                                    }
                                    .buttonStyle(CardButtonStyle())
                                    #else
                                    ConnectionCardView(callback: {
                                        if connectionItem.closed != true {
                                            closeConnection(connectionItem.id)
                                        }
                                    }, connectionItem: connectionItem)
                                    .contextMenu {
                                        if !connectionItem.metadata.host.isEmpty {
                                            Button {
                                                copyText(connectionItem.metadata.host)
                                            } label: {
                                                Label("Copy Host".localized, systemImage: "doc.on.doc")
                                            }
                                        }
                                        if !connectionItem.metadata.destinationIP.isEmpty {
                                            Button {
                                                copyText(connectionItem.metadata.destinationIP)
                                            } label: {
                                                Label("Copy IP".localized, systemImage: "network")
                                            }
                                        }
                                        if connectionItem.closed != true {
                                            Divider()
                                            Button(role: .destructive) {
                                                closeConnection(connectionItem.id)
                                            } label: {
                                                Label("Close Connection".localized, systemImage: "xmark.circle")
                                            }
                                        }
                                    }
                                    #endif
                                }
                            }
                        }
                    }
                    .frame(maxWidth: 960)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 28)
                }
                .frame(maxWidth: .infinity)
            }
            .background(canvasBackground.ignoresSafeArea())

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
        .navigationTitle("Connections")
        .modifier(ConnectionsSearchView(searchKeyword: $connectionOrderModel.searchKeyword))
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    pause.toggle()
                    connectionOrderModel.pause = pause
                } label: {
                    Image(systemName: pause ? "play.fill" : "pause.fill")
                        .foregroundColor(pause ? .orange : .primary)
                }

                Menu {
                    Section {
                        sortMenuItem(.none, title: "Default".localized)
                        sortMenuItem(.time, title: "Start Time".localized)
                        sortMenuItem(.downloadSize, title: "Download Size".localized)
                        sortMenuItem(.uploadSize, title: "Upload Size".localized)
                        sortMenuItem(.downloadSpeed, title: "Download Speed".localized)
                        sortMenuItem(.uploadSpeed, title: "Upload Speed".localized)
                    } header: {
                        Text("Sort By".localized)
                    }

                    if !connectionData.connections.isEmpty {
                        Divider()
                        Button(role: .destructive) {
                            showCloseAllConfirm = true
                        } label: {
                            Label("Close All".localized, systemImage: "xmark.circle")
                        }
                    }
                } label: {
                    Image(systemName: orderMode == .none
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(orderMode == .none ? .primary : .accentColor)
                }
            }
        }
        .alert("Close All Connections".localized, isPresented: $showCloseAllConfirm) {
            Button("Cancel".localized, role: .cancel) {}
            Button("Close All".localized, role: .destructive) {
                closeAllDisplayedActive()
            }
        } message: {
            Text("Close all active connections matching the current filter?".localized)
        }
        #endif
        .onAppear {
            orderCancellable = connectionOrderModel.$orderMode.sink { order in
                withAnimation(.easeInOut(duration: 0.2)) {
                    self.orderMode = order
                }
            }
            pauseCancellable = connectionOrderModel.$pause.sink { isPaused in
                self.pause = isPaused
            }
            keywordCancellable = connectionOrderModel.$searchKeyword
                .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
                .removeDuplicates()
                .sink { keyword in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.keyword = keyword
                    }
                }
            serverCancellable = serverModel.$currentServer.sink { server in
                let resolvedServer = server.flatMap { s in
                    s.websockets != nil ? s : serverModel.servers.first(where: { $0.id == s.id })
                }
                if let prev = activeServer, prev.id == resolvedServer?.id, prev.websockets === resolvedServer?.websockets, connectionDataCancellable != nil {
                    return
                }
                if let prev = activeServer {
                    connectionDataCancellable?.cancel()
                    prev.websockets?.disconnect(.connections)
                }
                activeServer = resolvedServer
                guard let resolvedServer = resolvedServer else {
                    connectionData = ConnectionData()
                    return
                }
                if !pause {
                    connectionData = ConnectionData()
                }
                resolvedServer.websockets?.connect(.connections)
                connectionDataCancellable = resolvedServer.websockets?.connectionWebSocket.$connectionData.sink { data in
                    if !self.pause {
                        self.connectionData = data
                    }
                }
            }
        }
        .onDisappear {
            orderCancellable?.cancel()
            pauseCancellable?.cancel()
            keywordCancellable?.cancel()
            connectionDataCancellable?.cancel()
            serverCancellable?.cancel()
            orderCancellable = nil
            pauseCancellable = nil
            keywordCancellable = nil
            connectionDataCancellable = nil
            serverCancellable = nil
            activeServer?.websockets?.disconnect(.connections)
            activeServer = nil
        }
    }

    private func sortMenuItem(_ mode: ConnectionOrder, title: String) -> some View {
        Button {
            setOrder(mode)
        } label: {
            if orderMode == mode {
                Label(title, systemImage: "checkmark")
            } else {
                Text(title)
            }
        }
    }
}

struct ConnectionsSearchView: ViewModifier {
    @Binding var searchKeyword: String

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 15.0, *) {
            content
                .searchable(text: $searchKeyword, prompt: "Search connections".localized)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if DEBUG
struct ConnectionsView_Previews: PreviewProvider {
    static var connectionData = previewConnectionData
    static var previews: some View {
        NavigationView {
            ConnectionsView(connectionData: connectionData)
        }
        .environmentObject(ServerModel())
        .environmentObject(ConnectionOrderModel())
    }
}
#endif
