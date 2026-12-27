//
//  OverView.swift
//  claft
//
//  Created by zfu on 2022/3/2.
//

import SwiftUI
import Combine

struct OverView: View {
    @EnvironmentObject var serverModel: ServerModel
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif
    @Environment(\.colorScheme) private var colorScheme

    @State private var trafficData: TrafficData = TrafficData()
    @State private var trafficHistory: [TrafficData] = []
    @State private var serverCancellable: AnyCancellable? = nil
    @State private var trafficDataCancellable: AnyCancellable? = nil
    @State private var historyCancellable: AnyCancellable? = nil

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

    private var peakDown: Int {
        max(trafficData.down, trafficHistory.map { $0.down }.max() ?? 0)
    }

    private var peakUp: Int {
        max(trafficData.up, trafficHistory.map { $0.up }.max() ?? 0)
    }

    private var statusInfo: (title: String, color: Color) {
        switch trafficData.connectionStatus {
        case .connected: return ("Connected".localized, .green)
        case .connecting: return ("Connecting".localized, .blue)
        case .failed: return ("Disconnected".localized, .red)
        case .none: return ("Idle".localized, .secondary)
        }
    }

    private func bind(to server: Server?) {
        trafficDataCancellable?.cancel()
        historyCancellable?.cancel()
        let resolvedServer = server.flatMap { s in
            s.websockets != nil ? s : serverModel.servers.first(where: { $0.id == s.id })
        }
        guard let resolvedServer = resolvedServer else {
            trafficData = TrafficData()
            trafficHistory = []
            return
        }
        trafficData = resolvedServer.websockets?.trafficWebSocket.trafficData ?? TrafficData()
        trafficHistory = resolvedServer.websockets?.trafficWebSocket.trafficHistory ?? []

        trafficDataCancellable = resolvedServer.websockets?.trafficWebSocket.$trafficData
            .sink { data in
                trafficData = data
            }
        historyCancellable = resolvedServer.websockets?.trafficWebSocket.$trafficHistory
            .sink { history in
                trafficHistory = history
            }
    }

    private func metricCard(
        title: String,
        speed: Int,
        peak: Int,
        icon: String,
        tint: Color
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.14))
                        .frame(width: 28, height: 28)
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(tint)
                }
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Text("\(speed.humanReadableByteCount())/s")
                .font(.system(size: 22, weight: .bold))
                .monospacedDigit()
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            HStack(spacing: 4) {
                Text("Peak".localized)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Text("\(peak.humanReadableByteCount())/s")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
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

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                #if os(iOS)
                if horizontalSizeClass != .compact {
                    ServerListView()
                }
                #else
                ServerListView()
                #endif

                VStack(spacing: 14) {
                    // Hero Live Speed Cards
                    HStack(spacing: 12) {
                        metricCard(
                            title: "Download Speed".localized,
                            speed: trafficData.down,
                            peak: peakDown,
                            icon: "arrow.down",
                            tint: .green
                        )
                        metricCard(
                            title: "Upload Speed".localized,
                            speed: trafficData.up,
                            peak: peakUp,
                            icon: "arrow.up",
                            tint: .blue
                        )
                    }

                    // Realtime Traffic Chart Card
                    let chartShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            Text("Realtime Traffic".localized)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)

                            Spacer()

                            HStack(spacing: 5) {
                                Circle()
                                    .fill(statusInfo.color)
                                    .frame(width: 7, height: 7)
                                Text(statusInfo.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(statusInfo.color)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(statusInfo.color.opacity(0.14)))
                        }

                        HStack(spacing: 14) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color.green)
                                    .frame(width: 7, height: 7)
                                Text("Download".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(Color.blue)
                                    .frame(width: 7, height: 7)
                                Text("Upload".localized)
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }

                        NetworkSpeedDraw(trafficHistory: trafficHistory)
                            #if os(tvOS)
                            .frame(height: 360)
                            #else
                            .frame(height: 220)
                            #endif
                    }
                    .padding(16)
                    .background(chartShape.fill(cardSurface))
                    .overlay(
                        chartShape.stroke(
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

                    // Active Server Summary Card
                    if let server = serverModel.currentServer {
                        let serverShape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.14))
                                    .frame(width: 40, height: 40)
                                Image(systemName: server.https ? "lock.shield.fill" : "server.rack")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(.accentColor)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("Current Server".localized)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text("\(server.host):\(server.port)")
                                    .font(.system(size: 15, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                            }

                            Spacer()

                            HStack(spacing: 6) {
                                if server.https {
                                    Text("HTTPS")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.green)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.green.opacity(0.14)))
                                }
                                if let secret = server.secret, !secret.isEmpty {
                                    Text("Auth".localized)
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.blue)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(Color.blue.opacity(0.14)))
                                }
                            }
                        }
                        .padding(14)
                        .background(serverShape.fill(cardSurface))
                        .overlay(
                            serverShape.stroke(
                                Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                                lineWidth: 0.75
                            )
                        )
                    }
                }
                .frame(maxWidth: 900)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity)
        }
        .background(canvasBackground.ignoresSafeArea())
        .navigationTitle("OverView")
        .onAppear {
            serverCancellable = serverModel.$currentServer.sink { server in
                bind(to: server)
            }
        }
        .onDisappear {
            serverCancellable?.cancel()
            trafficDataCancellable?.cancel()
            historyCancellable?.cancel()
            serverCancellable = nil
            trafficDataCancellable = nil
            historyCancellable = nil
        }
    }
}

#if DEBUG
struct OverView_Previews: PreviewProvider {
    static var previews: some View {
        let serverModel = ServerModel()
        serverModel.servers = [Server(id: UUID(), host: "192.168.23.1", port: "9090", secret: "abc", https: true)]
        serverModel.currentServer = serverModel.servers.first
        return NavigationView {
            OverView()
        }
        .environmentObject(serverModel)
    }
}
#endif
