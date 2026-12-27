//
//  RuleView.swift
//  claft
//
//  Created by zfu on 2022/3/1.
//

import SwiftUI
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct RuleView: View {
    @StateObject var ruleModel: RuleModel = RuleModel()
    @EnvironmentObject var serverModel: ServerModel
    @EnvironmentObject var connectionOrderModel: ConnectionOrderModel
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif

    @State private var cancellables = Set<AnyCancellable>()
    @State private var didBindPublishers = false
    @State private var rules: [RuleItem] = []
    @State private var ruleProviders: [ProviderRuleItemData] = []
    @State private var keyword: String = ""
    @State private var selectedRuleType: String = ""
    @State private var providersExpanded: Bool = true
    @State private var toastMessage: String? = nil

    private var canvasBackground: Color {
        #if os(iOS)
        return Color(UIColor.systemGroupedBackground)
        #elseif os(macOS)
        return Color(NSColor.windowBackgroundColor)
        #else
        return Color.clear
        #endif
    }

    private var availableTypes: [String] {
        let types = Set(rules.map { $0.type }.filter { !$0.isEmpty })
        return types.sorted()
    }

    private var filteredProviders: [ProviderRuleItemData] {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return ruleProviders }
        return ruleProviders.filter { item in
            item.name.lowercased().contains(query)
                || item.behavior.lowercased().contains(query)
                || item.vehicleType.lowercased().contains(query)
        }
    }

    private var filteredRules: [RuleItem] {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return rules.filter { rule in
            if !selectedRuleType.isEmpty && rule.type != selectedRuleType {
                return false
            }
            guard !query.isEmpty else { return true }
            return rule.payload.lowercased().contains(query)
                || rule.proxy.lowercased().contains(query)
                || rule.type.lowercased().contains(query)
        }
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

    private func sectionHeader(title: String, count: Int, collapsible: Bool = false, isExpanded: Bool = true, onToggle: (() -> Void)? = nil) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.secondary)
            Text("\(count)")
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .foregroundColor(.secondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.secondary.opacity(0.14)))
            Spacer()
            if collapsible, let onToggle = onToggle {
                Button(action: onToggle) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 4)
    }

    var body: some View {
        let providers = filteredProviders
        let matchedRules = filteredRules

        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 12) {
                    #if os(iOS)
                    if horizontalSizeClass != .compact {
                        ServerListView()
                    }
                    #else
                    ServerListView()
                    #endif

                    // Active Rule Type Filter Pill
                    if !selectedRuleType.isEmpty {
                        HStack {
                            Button {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedRuleType = ""
                                }
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "line.3.horizontal.decrease")
                                        .font(.system(size: 11, weight: .semibold))
                                    Text(selectedRuleType)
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
                            Spacer()
                        }
                        .frame(maxWidth: 960)
                        .padding(.horizontal, 16)
                    }

                    if ruleModel.isLoading && rules.isEmpty && ruleProviders.isEmpty {
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 240)
                    } else if providers.isEmpty && matchedRules.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: keyword.isEmpty ? "list.bullet" : "magnifyingglass")
                                .font(.system(size: 36))
                                .foregroundColor(.secondary.opacity(0.6))
                            Text(keyword.isEmpty ? "No Rules".localized : "No matching rules".localized)
                                .font(.headline)
                                .foregroundColor(.secondary)
                            if !keyword.isEmpty || !selectedRuleType.isEmpty {
                                Button("Show All".localized) {
                                    connectionOrderModel.searchKeyword = ""
                                    keyword = ""
                                    selectedRuleType = ""
                                }
                                .font(.subheadline)
                            } else if let server = serverModel.currentServer {
                                Button("Refresh".localized) {
                                    ruleModel.loadRule(server)
                                }
                                .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 240)
                        .padding()
                    } else {
                        LazyVStack(spacing: 8) {
                            if !providers.isEmpty {
                                sectionHeader(
                                    title: "Rule Providers".localized,
                                    count: providers.count,
                                    collapsible: true,
                                    isExpanded: providersExpanded
                                ) {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        providersExpanded.toggle()
                                    }
                                }

                                if providersExpanded {
                                    ForEach(providers, id: \.name) { item in
                                        RuleProviderCardView(
                                            rule: item,
                                            isUpdating: ruleModel.updatingProviders.contains(item.name)
                                        ) {
                                            if let server = serverModel.currentServer {
                                                #if os(iOS)
                                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                                #endif
                                                ruleModel.updateRuleProvider(server, item.name)
                                            }
                                        }
                                    }
                                }
                            }

                            if !matchedRules.isEmpty {
                                sectionHeader(
                                    title: "Rules".localized,
                                    count: matchedRules.count
                                )
                                .padding(.top, providers.isEmpty ? 0 : 8)

                                ForEach(matchedRules, id: \.uuid) { rule in
                                    RuleCardView(rule: rule)
                                        #if os(tvOS)
                                        .focusable(true)
                                        #else
                                        .contextMenu {
                                            if !rule.payload.isEmpty {
                                                Button {
                                                    copyText(rule.payload)
                                                } label: {
                                                    Label("Copy Payload".localized, systemImage: "doc.on.doc")
                                                }
                                            }
                                            if !rule.proxy.isEmpty {
                                                Button {
                                                    copyText(rule.proxy)
                                                } label: {
                                                    Label("Copy Proxy".localized, systemImage: "network")
                                                }
                                            }
                                        }
                                        #endif
                                }
                            }
                        }
                        .frame(maxWidth: 960)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 28)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .background(canvasBackground.ignoresSafeArea())
            #if os(iOS)
            .refreshable {
                if let server = serverModel.currentServer {
                    await ruleModel.refresh(server)
                }
            }
            #endif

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
        .navigationTitle("Rules")
        .modifier(RulesSearchView(searchKeyword: $connectionOrderModel.searchKeyword))
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    if !availableTypes.isEmpty {
                        Section {
                            Button {
                                withAnimation { selectedRuleType = "" }
                            } label: {
                                if selectedRuleType.isEmpty {
                                    Label("All Types".localized, systemImage: "checkmark")
                                } else {
                                    Text("All Types".localized)
                                }
                            }
                            ForEach(availableTypes, id: \.self) { type in
                                Button {
                                    withAnimation { selectedRuleType = type }
                                } label: {
                                    if selectedRuleType == type {
                                        Label(type, systemImage: "checkmark")
                                    } else {
                                        Text(type)
                                    }
                                }
                            }
                        } header: {
                            Text("Rule Type".localized)
                        }
                        Divider()
                    }
                    if let server = serverModel.currentServer {
                        Button {
                            ruleModel.loadRule(server)
                        } label: {
                            Label("Refresh".localized, systemImage: "arrow.clockwise")
                        }
                    }
                } label: {
                    Image(systemName: selectedRuleType.isEmpty
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(selectedRuleType.isEmpty ? .primary : .accentColor)
                }
            }
        }
        #endif
        .onAppear {
            if !didBindPublishers {
                didBindPublishers = true

                ruleModel.$rules.sink { rules in
                    self.rules = rules
                }.store(in: &cancellables)

                ruleModel.$ruleProviderData.sink { provider in
                    self.ruleProviders = provider?.providers.items.sorted {
                        $0.name.localizedStandardCompare($1.name) == .orderedAscending
                    } ?? []
                }.store(in: &cancellables)

                serverModel.$currentServer.sink { server in
                    guard let server = server else {
                        self.rules = []
                        self.ruleProviders = []
                        return
                    }
                    self.rules = []
                    ruleModel.loadRule(server)
                }.store(in: &cancellables)

                connectionOrderModel.$searchKeyword
                    .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
                    .removeDuplicates()
                    .sink { keyword in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            self.keyword = keyword
                        }
                    }
                    .store(in: &cancellables)
            } else if let server = serverModel.currentServer {
                ruleModel.loadRule(server)
            }
        }
    }
}

struct RulesSearchView: ViewModifier {
    @Binding var searchKeyword: String

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 15.0, *) {
            content
                .searchable(text: $searchKeyword, prompt: "Search rules".localized)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if DEBUG
struct RuleView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            RuleView()
        }
        .environmentObject(ServerModel())
        .environmentObject(ConnectionOrderModel())
    }
}
#endif
