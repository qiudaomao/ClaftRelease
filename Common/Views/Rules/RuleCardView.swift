//
//  RuleCardView.swift
//  claft
//
//  Created by zfu on 2022/3/1.
//

import SwiftUI

struct RuleCardView: View {
    var rule: RuleItem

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

    private var typeColor: Color {
        let lower = rule.type.lowercased()
        if lower.contains("domain") {
            return .blue
        } else if lower.contains("ip") && !lower.contains("geo") {
            return .purple
        } else if lower.contains("geo") {
            return .teal
        } else if lower.contains("ruleset") || lower.contains("rule-set") {
            return .indigo
        } else if lower.contains("match") {
            return .orange
        } else if lower.contains("process") {
            return .pink
        }
        return .secondary
    }

    private var displayPayload: String {
        if rule.payload.isEmpty {
            return rule.type.isEmpty ? "-" : rule.type
        }
        return rule.payload
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(displayPayload)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 5) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.accentColor)

                    Text(rule.proxy)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !rule.type.isEmpty {
                Text(rule.type)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(typeColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(typeColor.opacity(0.12)))
                    .fixedSize(horizontal: true, vertical: true)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 10)
        .background(shape.fill(cardSurface))
        .overlay(
            shape.stroke(
                Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                lineWidth: 0.75
            )
        )
    }
}

#if DEBUG
struct RuleCardView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 10) {
            RuleCardView(rule: RuleItem(payload: "google.com", proxy: "🚀 节点选择", type: "DomainSuffix"))
            RuleCardView(rule: RuleItem(payload: "192.168.0.0/16", proxy: "DIRECT", type: "IPCIDR"))
            RuleCardView(rule: RuleItem(payload: "", proxy: "🐟 漏网之鱼", type: "Match"))
        }
        .padding()
        .previewLayout(.sizeThatFits)
    }
}
#endif
