//
//  ProxyCardView.swift
//  claft
//
//  Created by zfu on 2022/3/5.
//

import SwiftUI

enum ProxyLatencyStyle {
    static func color(for delay: Int) -> Color {
        if delay <= 0 {
            return .secondary
        } else if delay < 300 {
            return .green
        } else if delay < 1000 {
            return .orange
        } else {
            return .red
        }
    }

    static func text(for delay: Int) -> String {
        if delay <= 0 {
            return "Timeout".localized
        }
        return "\(delay) ms"
    }
}

struct ProxyLatencyBadge: View {
    let delay: Int?
    var isTesting: Bool = false
    var scale: CGFloat = 1.0
    var showBackground: Bool = true

    var body: some View {
        if isTesting {
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle())
                .scaleEffect(0.65 * scale)
                .frame(width: 16 * scale, height: 16 * scale)
        } else if let delay = delay {
            let color = ProxyLatencyStyle.color(for: delay)
            HStack(spacing: 4 * scale) {
                Circle()
                    .fill(color)
                    .frame(width: 5 * scale, height: 5 * scale)
                Text(ProxyLatencyStyle.text(for: delay))
                    .font(.system(size: 12 * scale, weight: .semibold))
                    .monospacedDigit()
                    .foregroundColor(color)
                    .lineLimit(1)
            }
            .padding(.horizontal, showBackground ? 6 * scale : 0)
            .padding(.vertical, showBackground ? 2.5 * scale : 0)
            .background(
                Group {
                    if showBackground {
                        Capsule().fill(color.opacity(delay <= 0 ? 0.12 : 0.14))
                    }
                }
            )
            .fixedSize(horizontal: true, vertical: true)
        }
    }
}

struct ProxyCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct ProxyCardView: View {
    let proxy: ProxyItemData
    var selected: Bool = false
    var isTesting: Bool = false
    var resolvedDelay: Int? = nil

    private var effectiveDelay: Int? {
        if proxy.isGroup {
            return resolvedDelay
        }
        return proxy.latestDelay
    }

    private var unselectedBackground: Color {
        #if os(iOS)
        Color(UIColor.tertiarySystemGroupedBackground)
        #elseif os(macOS)
        Color(NSColor.controlBackgroundColor)
        #else
        Color("connectionCard")
        #endif
    }

    var body: some View {
        #if os(tvOS)
        let scale: CGFloat = 2.0
        #else
        let scale: CGFloat = 1.0
        #endif

        let shape = RoundedRectangle(cornerRadius: 12 * scale, style: .continuous)

        VStack(alignment: .leading, spacing: 8 * scale) {
            HStack(alignment: .top, spacing: 6 * scale) {
                Text(proxy.name)
                    .font(.system(size: 13 * scale, weight: selected ? .semibold : .medium))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15 * scale, weight: .semibold))
                        .foregroundColor(.accentColor)
                } else if proxy.isGroup {
                    Image(systemName: "square.stack")
                        .font(.system(size: 11 * scale))
                        .foregroundColor(.secondary.opacity(0.6))
                        .padding(.top, 2 * scale)
                }
            }

            Spacer(minLength: 2 * scale)

            HStack(alignment: .center, spacing: 4 * scale) {
                Text(proxy.type)
                    .font(.system(size: 11 * scale))
                    .foregroundColor(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4 * scale)

                ProxyLatencyBadge(
                    delay: effectiveDelay,
                    isTesting: isTesting,
                    scale: scale,
                    showBackground: false
                )
            }
        }
        .padding(.horizontal, 11 * scale)
        .padding(.vertical, 10 * scale)
        #if os(tvOS)
        .frame(width: 320, height: 116, alignment: .topLeading)
        #else
        .frame(maxWidth: .infinity, minHeight: 74, maxHeight: .infinity, alignment: .topLeading)
        #endif
        .background(
            shape.fill(selected ? Color.accentColor.opacity(0.14) : unselectedBackground)
        )
        .overlay(
            shape.stroke(
                selected ? Color.accentColor : Color.primary.opacity(0.08),
                lineWidth: selected ? 1.5 : 0.75
            )
        )
        .contentShape(shape)
    }
}

#if DEBUG
struct ProxyCardView_Previews: PreviewProvider {
    static var previews: some View {
        var fast = ProxyItemData()
        fast.name = "🇭🇰 HK-HAI-ANYTLS"
        fast.type = "AnyTLS"
        fast.history = [ProxyHistoryData(time: "2022-03-26T00:52:39.926268244Z", delay: 68)]

        var medium = ProxyItemData()
        medium.name = "🇺🇸 高级 专线 美国 05"
        medium.type = "Shadowsocks"
        medium.history = [ProxyHistoryData(time: "2022-03-26T00:52:39.926268244Z", delay: 420)]

        var timeout = ProxyItemData()
        timeout.name = "🇯🇵 JP-ORACLE-TROJAN"
        timeout.type = "Trojan"
        timeout.history = [ProxyHistoryData(time: "2022-03-26T00:52:39.926268244Z", delay: 0)]

        return Group {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    ProxyCardView(proxy: fast, selected: true)
                    ProxyCardView(proxy: medium, selected: false)
                }
                HStack(spacing: 10) {
                    ProxyCardView(proxy: timeout, selected: false)
                    ProxyCardView(proxy: fast, selected: false, isTesting: true)
                }
            }
            .padding()
            .previewLayout(.sizeThatFits)

            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    ProxyCardView(proxy: fast, selected: true)
                    ProxyCardView(proxy: medium, selected: false)
                }
            }
            .padding()
            .preferredColorScheme(.dark)
            .previewLayout(.sizeThatFits)
        }
    }
}
#endif
