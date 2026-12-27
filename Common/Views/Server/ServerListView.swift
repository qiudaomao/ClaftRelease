//
//  ServerListView.swift
//  claft
//
//  Created by zfu on 2022/3/1.
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

enum Focusable: Hashable {
    case none
    case row(id: Int)
}

struct ServerListView: View {
    @EnvironmentObject var serverModel: ServerModel
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif
    #if os(tvOS)
    @FocusState var focused: Focusable?
    #endif

    private func selectServer(_ index: Int) {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        #endif
        withAnimation(.easeInOut(duration: 0.18)) {
            serverModel.changeCurrentServer(index)
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 10) {
                ForEach(Array(serverModel.servers.enumerated()), id: \.element.id) { index, server in
                    #if os(tvOS)
                    Button {
                        selectServer(index)
                    } label: {
                        ServerCard(
                            server: server,
                            trafficData: server.websockets?.trafficWebSocket.trafficData ?? TrafficData(),
                            selected: serverModel.currentServerIndex == index
                        )
                    }
                    .buttonStyle(CardButtonStyle())
                    #else
                    Button {
                        selectServer(index)
                    } label: {
                        ServerCard(
                            server: server,
                            trafficData: server.websockets?.trafficWebSocket.trafficData ?? TrafficData(),
                            selected: serverModel.currentServerIndex == index
                        )
                    }
                    .buttonStyle(ProxyCardButtonStyle())
                    #endif
                }
            }
            #if os(iOS)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            #elseif os(macOS)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            #else
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            #endif
        }
        #if os(iOS)
        .frame(height: 88)
        #elseif os(macOS)
        .frame(height: 92)
        #else
        .frame(height: 184)
        #endif
    }
}

#if DEBUG
struct ServerListView_Previews: PreviewProvider {
    static var previews: some View {
        let serverModel = ServerModel()
        serverModel.servers = [
            Server(id: UUID(), host: "192.168.23.1", port: "9191", secret: "061x09bg33"),
            Server(id: UUID(), host: "127.0.0.1", port: "9090", https: true),
            Server(id: UUID(), host: "serverC", port: "9091", secret: "abc")
        ]
        return ServerListView()
            .environmentObject(serverModel)
            .previewLayout(.sizeThatFits)
    }
}
#endif
