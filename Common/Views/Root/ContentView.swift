//
//  ContentView.swift
//  claft
//
//  Created by zfu on 2021/11/29.
//

import SwiftUI
import Combine

struct MenuItem: Identifiable {
    var id = UUID()
    var title: String = "NA"
    var image: String = ""
    var color: Color = .accentColor
}

private struct MenuIconRow: View {
    let item: MenuItem

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(item.color)
                    .frame(width: 28, height: 28)
                Image(systemName: item.image)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
            }
            Text(item.title)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(.primary)
        }
        .padding(.vertical, 4)
    }
}

struct ContentView: View {
    @State private var showSheet = false
    @State private var showCreateServer = false
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @State private var selection: Int? = -1
    #elseif os(tvOS)
    @State private var selection: Int? = -1
    #else
    @State private var selection: Int? = 0
    @State private var cancellables: Set<AnyCancellable> = Set<AnyCancellable>()
    @State var firstChange: Bool = true
    #endif
    @EnvironmentObject var serverModel: ServerModel
    @EnvironmentObject var connectionOrderModel: ConnectionOrderModel

    var menus: [MenuItem] = [
        MenuItem(title: "OverView".localized,
                 image: "chart.xyaxis.line",
                 color: .blue),
        MenuItem(title: "Proxies".localized,
                 image: "network",
                 color: .orange),
        MenuItem(title: "Rules".localized,
                 image: "list.bullet",
                 color: .purple),
        MenuItem(title: "Connections".localized,
                 image: "point.3.filled.connected.trianglepath.dotted",
                 color: .green),
        MenuItem(title: "Config".localized,
                 image: "gearshape.fill",
                 color: .indigo),
        MenuItem(title: "Logs".localized,
                 image: "terminal.fill",
                 color: .teal),
    ]

    private var emptyServerView: some View {
        VStack(spacing: 16) {
            Image(systemName: "server.rack")
                .font(.system(size: 48))
                .foregroundColor(.accentColor.opacity(0.85))
            Text("No Servers".localized)
                .font(.title3)
                .foregroundColor(.primary)
            Text("Add a Clash server to get started".localized)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button {
                showCreateServer = true
            } label: {
                Label("Add Server".localized, systemImage: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(Color.accentColor))
                    .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    var body: some View {
        NavigationView {
            Group {
                if serverModel.servers.count > 0 {
                    #if os(iOS)
                    if horizontalSizeClass == .compact {
                        VStack(spacing: 0) {
                            ServerListView()
                                .padding(.top, 4)

                            List {
                                Section {
                                    NavigationLink(destination: OverView(), tag: 0, selection: $selection) {
                                        MenuIconRow(item: menus[0])
                                    }
                                    NavigationLink(destination: ProxiesView(), tag: 1, selection: $selection) {
                                        MenuIconRow(item: menus[1])
                                    }
                                    NavigationLink(destination: RuleView(), tag: 2, selection: $selection) {
                                        MenuIconRow(item: menus[2])
                                    }
                                    NavigationLink(destination: ConnectionsView(), tag: 3, selection: $selection) {
                                        MenuIconRow(item: menus[3])
                                    }
                                    NavigationLink(destination: ConfigView(server: serverModel.currentServer), tag: 4, selection: $selection) {
                                        MenuIconRow(item: menus[4])
                                    }
                                    NavigationLink(destination: LogView(), tag: 5, selection: $selection) {
                                        MenuIconRow(item: menus[5])
                                    }
                                }
                            }
                            .listStyle(.insetGrouped)
                        }
                        .background(Color(UIColor.systemGroupedBackground).ignoresSafeArea())
                    } else {
                        List {
                            NavigationLink(destination: OverView(), tag: 0, selection: $selection) {
                                MenuIconRow(item: menus[0])
                            }
                            NavigationLink(destination: ProxiesView(), tag: 1, selection: $selection) {
                                MenuIconRow(item: menus[1])
                            }
                            NavigationLink(destination: RuleView(), tag: 2, selection: $selection) {
                                MenuIconRow(item: menus[2])
                            }
                            NavigationLink(destination: ConnectionsView(), tag: 3, selection: $selection) {
                                MenuIconRow(item: menus[3])
                            }
                            NavigationLink(destination: ConfigView(server: serverModel.currentServer), tag: 4, selection: $selection) {
                                MenuIconRow(item: menus[4])
                            }
                            NavigationLink(destination: LogView(), tag: 5, selection: $selection) {
                                MenuIconRow(item: menus[5])
                            }
                        }
                        .listStyle(SidebarListStyle())
                    }
                    #else
                    List {
                        NavigationLink(destination: OverView(), tag: 0, selection: $selection) {
                            MenuIconRow(item: menus[0])
                        }
                        NavigationLink(destination: ProxiesView(), tag: 1, selection: $selection) {
                            MenuIconRow(item: menus[1])
                        }
                        NavigationLink(destination: RuleView(), tag: 2, selection: $selection) {
                            MenuIconRow(item: menus[2])
                        }
                        NavigationLink(destination: ConnectionsView(), tag: 3, selection: $selection) {
                            MenuIconRow(item: menus[3])
                        }
                        NavigationLink(destination: ConfigView(server: serverModel.currentServer), tag: 4, selection: $selection) {
                            MenuIconRow(item: menus[4])
                        }
                        NavigationLink(destination: LogView(), tag: 5, selection: $selection) {
                            MenuIconRow(item: menus[5])
                        }
                    }
                    #if !os(tvOS)
                    .listStyle(SidebarListStyle())
                    #endif
                    #endif
                } else {
                    emptyServerView
                }
            }
            .navigationTitle("Claft")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showSheet.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showSheet) {
                ManageServerPanel()
            }
            .sheet(isPresented: $showCreateServer) {
                CreateServer()
            }
            #endif
        }
        #if os(macOS)
        .sheet(isPresented: $showCreateServer) {
            CreateServer()
                .frame(width: 420, height: 340)
        }
        .toolbar {
            if self.selection == 2 || self.selection == 5 {
                macSearchField(text: $connectionOrderModel.searchKeyword)
            } else if self.selection == 1 {
                macSearchField(text: $serverModel.searchKeyword)
            } else if self.selection == 3 {
                macSearchField(text: $connectionOrderModel.searchKeyword)
                Picker(selection: $connectionOrderModel.orderMode, label: Text("Sort By")) {
                    Text("Default").tag(ConnectionOrder.none)
                    Text("Time").tag(ConnectionOrder.time)
                    Text("Download Size").tag(ConnectionOrder.downloadSize)
                    Text("Upload Size").tag(ConnectionOrder.uploadSize)
                    Text("Download Speed").tag(ConnectionOrder.downloadSpeed)
                    Text("Upload Speed").tag(ConnectionOrder.uploadSpeed)
                }
                Button(action: {
                    connectionOrderModel.pause.toggle()
                }) {
                    Image(systemName: connectionOrderModel.pause ? "play.fill" : "pause.fill")
                }
                Button(action: {
                    guard let server = serverModel.currentServer else { return }
                    let currentServerIndex = serverModel.currentServerIndex
                    guard currentServerIndex >= 0, currentServerIndex < serverModel.servers.count else { return }
                    let connections = serverModel.servers[currentServerIndex].websockets?.connectionWebSocket.connectionData.connections ?? []
                    if !connectionOrderModel.searchKeyword.isEmpty {
                        let keyword = connectionOrderModel.searchKeyword.lowercased()
                        connections.filter { conn in
                            let meta = conn.metadata
                            if conn.chains.contains(where: { $0.lowercased().contains(keyword) }) {
                                return true
                            }
                            return "\(meta.network) \(meta.type) \(meta.sourceIP) \(meta.destinationIP) \(meta.sourcePort) \(meta.destinationPort) \(meta.host) \(meta.dnsMode)".lowercased().contains(keyword)
                        }.forEach { connection in
                            serverModel.deleteConnection(server, connection.id)
                        }
                    } else {
                        connections.forEach { connection in
                            serverModel.deleteConnection(server, connection.id)
                        }
                    }
                }) {
                    Image(systemName: "xmark.circle")
                }
            }
            Button(action: {
                showSheet.toggle()
            }) {
                Label("Servers".localized, systemImage: "slider.horizontal.3")
            }.sheet(isPresented: $showSheet) {
                ManageServerPanel()
                    .frame(width: 480, height: 360)
            }
        }
        #endif
        .onAppear {
            #if os(iOS)
            if horizontalSizeClass != .compact {
                selection = 0
            }
            #endif
        }
    }

    #if os(macOS)
    private func macSearchField(text: Binding<String>) -> some View {
        ZStack {
            TextField("Search".localized, text: text)
                .textFieldStyle(PlainTextFieldStyle())
                .padding(7)
                .padding(.horizontal, 25)
                .background(Color("textFieldBackground"))
                .frame(width: 240, height: 28)
                .cornerRadius(8)
                .padding(.horizontal, 10)
                .overlay(
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 16)
                        Spacer()
                    }
                )
        }
    }
    #endif
}

#if DEBUG
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        let serverModel = ServerModel()
        serverModel.servers = [
            Server(id: UUID(), host: "192.168.23.1", port: "9191", secret: "061x09bg33"),
            Server(id: UUID(), host: "127.0.0.1", port: "9090", https: true),
            Server(id: UUID(), host: "serverC", port: "9091", secret: "abc")
        ]
        serverModel.currentServer = serverModel.servers.first
        return ContentView()
            .environmentObject(serverModel)
            .environmentObject(ConnectionOrderModel())
    }
}
#endif
