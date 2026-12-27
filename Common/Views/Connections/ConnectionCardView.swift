//
//  ConnectionCardView.swift
//  claft
//
//  Created by zfu on 2022/2/27.
//

import SwiftUI

private enum ConnectionDateFormatterCache {
    static let closeTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}

struct ConnectionCardView: View {
    let callback: () -> Void
    var connectionItem: ConnectionItem

    @Environment(\.colorScheme) private var colorScheme

    private var cardSurface: Color {
        #if os(iOS)
        return Color(UIColor.secondarySystemGroupedBackground)
        #elseif os(macOS)
        return Color(NSColor.controlBackgroundColor)
        #else
        return Color("connectionCard")
        #endif
    }

    private func getRelativeCloseTime(_ closeTimeString: String) -> String {
        if let closeDate = ConnectionDateFormatterCache.closeTimeFormatter.date(from: closeTimeString) {
            let relativeTime = closeDate.updateStr
            if relativeTime.isEmpty {
                return "\("closed".localized) \("just now".localized)"
            } else {
                return "\("closed".localized) \(relativeTime)"
            }
        }
        return "\("closed".localized) \("recently".localized)"
    }

    private var primaryDestination: String {
        if !connectionItem.metadata.host.isEmpty {
            return connectionItem.metadata.host
        }
        if !connectionItem.metadata.destinationIP.isEmpty {
            return connectionItem.metadata.destinationIP
        }
        return "-"
    }

    private var networkColor: Color {
        let net = connectionItem.metadata.network.lowercased()
        if net == "tcp" { return .blue }
        if net == "udp" { return .teal }
        return .secondary
    }

    private var ruleDisplayText: String {
        if connectionItem.rulePayload.isEmpty {
            return connectionItem.rule
        }
        return "\(connectionItem.rule) · \(connectionItem.rulePayload)"
    }

    var body: some View {
        #if os(tvOS)
        let scale: CGFloat = 1.8
        #else
        let scale: CGFloat = 1.0
        #endif

        let isClosed = connectionItem.closed == true
        let shape = RoundedRectangle(cornerRadius: 14 * scale, style: .continuous)
        let upSpeed = isClosed ? 0 : max(0, connectionItem.uploadSpeed ?? 0)
        let downSpeed = isClosed ? 0 : max(0, connectionItem.downloadSpeed ?? 0)
        let orderedChains = Array(connectionItem.chains.reversed())

        VStack(alignment: .leading, spacing: 8 * scale) {
            // Row 1: Destination host:port + Status / Close action
            HStack(alignment: .center, spacing: 6 * scale) {
                Circle()
                    .fill(isClosed ? Color.secondary.opacity(0.5) : Color.green)
                    .frame(width: 7 * scale, height: 7 * scale)

                Text(primaryDestination)
                    .font(.system(size: 14 * scale, weight: .semibold))
                    .foregroundColor(isClosed ? .secondary : .primary)
                    .lineLimit(1)

                if !connectionItem.metadata.destinationPort.isEmpty {
                    Text(":\(connectionItem.metadata.destinationPort)")
                        .font(.system(size: 12 * scale, weight: .medium))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: true, vertical: true)
                }

                Spacer(minLength: 4)

                if isClosed {
                    if let closeTime = connectionItem.closeTime, !closeTime.isEmpty {
                        Text(getRelativeCloseTime(closeTime))
                            .font(.system(size: 10 * scale, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 7 * scale)
                            .padding(.vertical, 2.5 * scale)
                            .background(Capsule().fill(Color.secondary.opacity(0.12)))
                            .fixedSize(horizontal: true, vertical: true)
                    }
                } else {
                    #if !os(tvOS)
                    Button(action: callback) {
                        ZStack {
                            Circle()
                                .fill(Color.red.opacity(0.1))
                                .frame(width: 26 * scale, height: 26 * scale)
                            Image(systemName: "xmark")
                                .font(.system(size: 10 * scale, weight: .bold))
                                .foregroundColor(.red.opacity(0.85))
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    #endif
                }
            }

            // Row 2: Protocol / Network / Rule badges
            HStack(spacing: 6 * scale) {
                if !connectionItem.metadata.network.isEmpty {
                    Text(connectionItem.metadata.network.uppercased())
                        .font(.system(size: 10 * scale, weight: .semibold))
                        .foregroundColor(isClosed ? .secondary : networkColor)
                        .padding(.horizontal, 6 * scale)
                        .padding(.vertical, 2 * scale)
                        .background(Capsule().fill((isClosed ? Color.secondary : networkColor).opacity(0.12)))
                        .fixedSize(horizontal: true, vertical: true)
                }

                if !connectionItem.metadata.type.isEmpty {
                    Text(connectionItem.metadata.type)
                        .font(.system(size: 10 * scale, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6 * scale)
                        .padding(.vertical, 2 * scale)
                        .background(Capsule().fill(Color.secondary.opacity(0.12)))
                        .fixedSize(horizontal: true, vertical: true)
                }

                if !ruleDisplayText.isEmpty {
                    Text(ruleDisplayText)
                        .font(.system(size: 10 * scale, weight: .medium))
                        .foregroundColor(isClosed ? .secondary : .purple)
                        .lineLimit(1)
                        .padding(.horizontal, 6 * scale)
                        .padding(.vertical, 2 * scale)
                        .background(Capsule().fill((isClosed ? Color.secondary : Color.purple).opacity(0.1)))
                }

                Spacer(minLength: 0)
            }

            // Row 3: Proxy Chain breadcrumb
            if !orderedChains.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4 * scale) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 10 * scale, weight: .semibold))
                            .foregroundColor(.accentColor.opacity(isClosed ? 0.5 : 0.9))

                        ForEach(Array(orderedChains.enumerated()), id: \.offset) { idx, chain in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 8 * scale, weight: .semibold))
                                    .foregroundColor(.secondary.opacity(0.6))
                            }
                            Text(chain)
                                .font(.system(size: 11 * scale, weight: idx == orderedChains.count - 1 ? .semibold : .regular))
                                .foregroundColor(idx == orderedChains.count - 1 && !isClosed ? .primary : .secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }

            Divider()
                .opacity(0.5)

            // Row 4: Source IP + Traffic totals & live speeds
            HStack(alignment: .center, spacing: 8 * scale) {
                if !connectionItem.metadata.sourceIP.isEmpty {
                    Text("\(connectionItem.metadata.sourceIP):\(connectionItem.metadata.sourcePort)")
                        .font(.system(size: 11 * scale))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                HStack(spacing: 10 * scale) {
                    HStack(spacing: 3 * scale) {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 9 * scale, weight: .bold))
                            .foregroundColor(upSpeed > 0 ? .blue : .secondary.opacity(0.7))
                        Text(connectionItem.upload.humanReadableByteCount())
                            .font(.system(size: 11 * scale, weight: .medium))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                        if upSpeed > 0 {
                            Text("(\(upSpeed.humanReadableByteCount())/s)")
                                .font(.system(size: 10 * scale, weight: .semibold))
                                .monospacedDigit()
                                .foregroundColor(.blue)
                        }
                    }

                    HStack(spacing: 3 * scale) {
                        Image(systemName: "arrow.down")
                            .font(.system(size: 9 * scale, weight: .bold))
                            .foregroundColor(downSpeed > 0 ? .green : .secondary.opacity(0.7))
                        Text(connectionItem.download.humanReadableByteCount())
                            .font(.system(size: 11 * scale, weight: .medium))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                        if downSpeed > 0 {
                            Text("(\(downSpeed.humanReadableByteCount())/s)")
                                .font(.system(size: 10 * scale, weight: .semibold))
                                .monospacedDigit()
                                .foregroundColor(.green)
                        }
                    }
                }
                .lineLimit(1)
            }
        }
        .padding(.horizontal, 13 * scale)
        .padding(.vertical, 11 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(cardSurface))
        .overlay(
            shape.stroke(
                Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                lineWidth: 0.75
            )
        )
        .opacity(isClosed ? 0.72 : 1.0)
        .shadow(
            color: colorScheme == .dark ? Color.clear : Color.black.opacity(0.03),
            radius: 5,
            x: 0,
            y: 2
        )
    }
}

#if DEBUG
struct ConnectionCardView_Previews: PreviewProvider {
    static var connectionData = previewConnectionData
    static var previews: some View {
        VStack(spacing: 12) {
            if let first = connectionData.connections.first {
                ConnectionCardView(callback: {}, connectionItem: first)
            }
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}
#endif
