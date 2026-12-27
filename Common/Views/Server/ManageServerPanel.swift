//
//  ManageServerPanel.swift
//  claft
//
//  Created by zfu on 2021/12/1.
//

import SwiftUI
import Combine

struct SwipeToDeleteModifier<Label>: ViewModifier where Label: View {
    var label: () -> Label
    public init(@ViewBuilder label: @escaping () -> Label) {
        self.label = label
    }

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 15.0, *) {
            content.swipeActions {
                label()
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

private func deleteServer(_ server: Server, in serverModel: ServerModel) {
    let previousActiveID = serverModel.currentServer?.id
    server.websockets?.disconnectAll()
    serverModel.servers.removeAll { $0.id == server.id }
    if serverModel.servers.isEmpty {
        serverModel.changeCurrentServer(-1)
    } else if let activeID = previousActiveID,
              let newIndex = serverModel.servers.firstIndex(where: { $0.id == activeID }) {
        serverModel.changeCurrentServer(newIndex)
    } else {
        serverModel.changeCurrentServer(0)
    }
    serverModel.saveServers()
}

private struct ServerManageRow: View {
    let server: Server
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill((server.https ? Color.green : Color.accentColor).opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: server.https ? "lock.shield.fill" : "network")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(server.https ? .green : .accentColor)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(server.host)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(":\(server.port)")
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundColor(.secondary)

                    if server.https {
                        Text("HTTPS")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.green)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.green.opacity(0.14)))
                    }

                    if let secret = server.secret, !secret.isEmpty {
                        Text("Auth".localized)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.blue)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color.blue.opacity(0.14)))
                    }
                }
            }

            Spacer(minLength: 8)

            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundColor(.accentColor)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

#if os(iOS) || os(tvOS)
struct ManageServerPanel: View {
    @Environment(\.presentationMode) var presentationMode: Binding<PresentationMode>
    @State private var showSheet = false
    @EnvironmentObject var serverModel: ServerModel

    var body: some View {
        NavigationView {
            Group {
                if serverModel.servers.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "server.rack")
                            .font(.system(size: 40))
                            .foregroundColor(.secondary.opacity(0.6))
                        Text("No Servers".localized)
                            .font(.headline)
                            .foregroundColor(.primary)
                        Text("Add a Clash server to get started".localized)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            showSheet = true
                        } label: {
                            Label("Add Server".localized, systemImage: "plus")
                                .font(.system(size: 15, weight: .semibold))
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color.accentColor))
                                .foregroundColor(.white)
                        }
                        .padding(.top, 4)
                    }
                    .padding()
                } else {
                    List {
                        ForEach(Array(serverModel.servers.enumerated()), id: \.element.id) { index, server in
                            let isSelected = serverModel.currentServer?.id == server.id
                            Button {
                                serverModel.changeCurrentServer(index)
                            } label: {
                                ServerManageRow(server: server, isSelected: isSelected)
                            }
                            .buttonStyle(.plain)
                            #if os(iOS)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    withAnimation {
                                        deleteServer(server, in: serverModel)
                                    }
                                } label: {
                                    Label("Delete".localized, systemImage: "trash")
                                }
                            }
                            #endif
                        }
                    }
                    #if os(iOS)
                    .listStyle(.insetGrouped)
                    #endif
                }
            }
            .navigationTitle("Servers")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done".localized) {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            #endif
            .sheet(isPresented: $showSheet) {
                CreateServer()
            }
        }
        #if os(iOS)
        .navigationViewStyle(StackNavigationViewStyle())
        #endif
    }
}
#elseif os(macOS)
struct ManageServerPanel: View {
    @Environment(\.presentationMode) var presentationMode: Binding<PresentationMode>
    @State private var showSheet = false
    @EnvironmentObject var serverModel: ServerModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Done".localized) {
                    presentationMode.wrappedValue.dismiss()
                }
                Spacer()
                Text("Servers".localized)
                    .font(.headline)
                Spacer()
                Button {
                    showSheet = true
                } label: {
                    Label("Add Server".localized, systemImage: "plus")
                }
            }
            .padding()

            Divider()

            if serverModel.servers.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.6))
                    Text("No Servers".localized)
                        .font(.headline)
                    Button("Add Server".localized) {
                        showSheet = true
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(Array(serverModel.servers.enumerated()), id: \.element.id) { index, server in
                        HStack {
                            Button {
                                serverModel.changeCurrentServer(index)
                            } label: {
                                ServerManageRow(
                                    server: server,
                                    isSelected: serverModel.currentServer?.id == server.id
                                )
                            }
                            .buttonStyle(.plain)

                            Button {
                                withAnimation {
                                    deleteServer(server, in: serverModel)
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red.opacity(0.8))
                            }
                            .buttonStyle(.plain)
                            .padding(.leading, 8)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showSheet) {
            CreateServer()
                .frame(width: 420, height: 340)
        }
    }
}
#endif

#if DEBUG
struct ManageServerPanel_Previews: PreviewProvider {
    static var previews: some View {
        let serverModel = ServerModel()
        serverModel.servers = [
            Server(id: UUID(), host: "192.168.23.1", port: "9090", secret: "abc", https: true),
            Server(id: UUID(), host: "127.0.0.1", port: "9091")
        ]
        serverModel.currentServer = serverModel.servers.first
        return ManageServerPanel().environmentObject(serverModel)
    }
}
#endif
