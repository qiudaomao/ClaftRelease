//
//  RuleProviderCardView.swift
//  claft
//
//  Created by zfu on 2025/6/3.
//

import SwiftUI

struct RuleProviderCardView: View {
    var rule: ProviderRuleItemData
    var isUpdating: Bool = false
    var doUpdate: (() -> Void)?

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

    private var relativeUpdateText: String {
        if let date = rule.updatedAtDate {
            let str = date.updateStr
            if !str.isEmpty {
                return "\("Update at ".localized) \(str)"
            }
        }
        if let raw = rule.updatedAt, !raw.isEmpty {
            return raw
        }
        return ""
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.purple)

                    Text(rule.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    Text(String(format: "%d rules".localized, rule.ruleCount))
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundColor(.purple)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color.purple.opacity(0.12)))

                    if !rule.behavior.isEmpty {
                        Text(rule.behavior)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.secondary.opacity(0.12)))
                    }

                    if !rule.vehicleType.isEmpty {
                        Text(rule.vehicleType)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.blue)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(Color.blue.opacity(0.12)))
                    }

                    if !relativeUpdateText.isEmpty {
                        Text(relativeUpdateText)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                doUpdate?()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.blue.opacity(0.12))
                        .frame(width: 32, height: 32)
                    if isUpdating {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle())
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.blue)
                    }
                }
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(isUpdating)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(shape.fill(cardSurface))
        .overlay(
            shape.stroke(
                Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                lineWidth: 0.75
            )
        )
        .shadow(
            color: colorScheme == .dark ? Color.clear : Color.black.opacity(0.03),
            radius: 5,
            x: 0,
            y: 2
        )
    }
}

#if DEBUG
struct RuleProviderCardView_Previews: PreviewProvider {
    static var previews: some View {
        RuleProviderCardView(
            rule: ProviderRuleItemData(
                behavior: "Classical",
                format: "YamlRule",
                name: "ChatGPT",
                ruleCount: 14,
                type: "Rule",
                vehicleType: "HTTP",
                updatedAt: "2025-06-03T02:16:53Z"
            )
        )
        .padding()
        .previewLayout(.sizeThatFits)
    }
}
#endif
