//
//  ServerCard.swift
//  claft
//
//  Created by zfu on 2021/11/30.
//

import SwiftUI
import Combine

struct ServerCard: View {
    @EnvironmentObject var serverModel: ServerModel
    var server: Server
    @State var trafficData: TrafficData
    @State var trafficDataCancellable: AnyCancellable? = nil
    var selected: Bool

    private var statusColor: Color {
        switch trafficData.connectionStatus {
        case .none: return .gray
        case .connecting: return .blue
        case .connected: return .green
        case .failed: return .red
        }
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

    var body: some View {
        #if os(tvOS)
        let scale: CGFloat = 2.0
        #else
        let scale: CGFloat = 1.0
        #endif
        let shape = RoundedRectangle(cornerRadius: 14 * scale, style: .continuous)

        VStack(alignment: .leading, spacing: 6 * scale) {
            // Top Row: status dot + host + selected checkmark
            HStack(spacing: 6 * scale) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7 * scale, height: 7 * scale)

                Text(server.host)
                    .font(.system(size: 13 * scale, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer(minLength: 2 * scale)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 13 * scale, weight: .semibold))
                        .foregroundColor(.accentColor)
                }
            }

            // Middle Row: port + security badges
            HStack(spacing: 5 * scale) {
                Text(":\(server.port)")
                    .font(.system(size: 11 * scale, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.secondary)

                if server.https {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 9 * scale))
                        .foregroundColor(.green)
                }
                if let secret = server.secret, !secret.isEmpty {
                    Image(systemName: "key.fill")
                        .font(.system(size: 9 * scale))
                        .foregroundColor(.secondary)
                }

                Spacer(minLength: 0)
            }

            // Bottom Row: live up / down speed
            HStack(spacing: 8 * scale) {
                HStack(spacing: 2 * scale) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 9 * scale, weight: .bold))
                        .foregroundColor(trafficData.up > 0 ? .blue : .secondary.opacity(0.6))
                    Text("\(trafficData.up.humanReadableByteCount())/s")
                        .font(.system(size: 10 * scale, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(trafficData.up > 0 ? .primary : .secondary)
                        .lineLimit(1)
                }

                HStack(spacing: 2 * scale) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 9 * scale, weight: .bold))
                        .foregroundColor(trafficData.down > 0 ? .green : .secondary.opacity(0.6))
                    Text("\(trafficData.down.humanReadableByteCount())/s")
                        .font(.system(size: 10 * scale, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(trafficData.down > 0 ? .primary : .secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12 * scale)
        .padding(.vertical, 10 * scale)
        #if os(tvOS)
        .frame(width: 340, height: 148, alignment: .topLeading)
        #else
        .frame(width: 176, height: 76, alignment: .topLeading)
        #endif
        .background(
            shape.fill(selected ? Color.accentColor.opacity(0.14) : cardSurface)
        )
        .overlay(
            shape.stroke(
                selected ? Color.accentColor : Color.primary.opacity(0.08),
                lineWidth: selected ? 1.5 : 0.75
            )
        )
        .contentShape(shape)
        .onAppear {
            trafficDataCancellable = server.websockets?.trafficWebSocket.$trafficData
                .sink { data in
                    trafficData = data
                }
        }
        .onDisappear {
            trafficDataCancellable?.cancel()
            trafficDataCancellable = nil
        }
    }
}

#if DEBUG
struct ServerCard_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 12) {
            ServerCard(
                server: Server(id: UUID(), host: "192.168.23.1", port: "9090", secret: "abc", https: true),
                trafficData: TrafficData(up: 12340, down: 452100, connectionStatus: .connected),
                selected: true
            )
            ServerCard(
                server: Server(id: UUID(), host: "127.0.0.1", port: "9091"),
                trafficData: TrafficData(up: 0, down: 0, connectionStatus: .connecting),
                selected: false
            )
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}
#endif
