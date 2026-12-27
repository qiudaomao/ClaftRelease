//
//  ProxiesView.swift
//  claft
//
//  Created by zfu on 2021/11/29.
//

import SwiftUI
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

private struct DisplayedProxyGroup: Identifiable {
    let group: RenderData
    let items: [ProxyItemData]
    let totalCount: Int
    let autoExpand: Bool

    var id: String { group.id }
}

struct ProxiesView: View {
    @EnvironmentObject var serverModel: ServerModel
    @StateObject var proxyModel: ProxyModel = ProxyModel()
    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif

    @AppStorage("proxySortOrder") private var sortOrderRaw: String = ProxySortOrder.original.rawValue
    @AppStorage("proxyHideUnavailable") private var hideUnavailable: Bool = false

    @State private var expandedGroups: Set<String> = []
    @State private var selectedGroupID: String? = nil
    @State private var keyword: String = ""
    @State private var toastMessage: String? = nil
    @State private var cancellables = Set<AnyCancellable>()
    @State private var didBindPublishers = false

    private var sortOrder: ProxySortOrder {
        ProxySortOrder(rawValue: sortOrderRaw) ?? .original
    }

    private var isCompactLayout: Bool {
        #if os(iOS)
        return horizontalSizeClass == .compact
        #else
        return false
        #endif
    }

    private var hasActiveFilters: Bool {
        sortOrder != .original || hideUnavailable
    }

    private var canvasBackground: Color {
        #if os(iOS)
        return Color(UIColor.systemGroupedBackground)
        #elseif os(macOS)
        return Color(NSColor.windowBackgroundColor)
        #else
        return Color.clear
        #endif
    }

    private var displayedGroups: [DisplayedProxyGroup] {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isSearching = !query.isEmpty

        return proxyModel.renderDatas.compactMap { group -> DisplayedProxyGroup? in
            let allItems = group.items
            var workingItems = allItems
            var autoExpand = false

            if isSearching {
                let groupMatches = group.name.lowercased().contains(query)
                    || group.now.lowercased().contains(query)
                let matchingItems = allItems.filter { item in
                    item.name.lowercased().contains(query)
                        || item.type.lowercased().contains(query)
                }

                if !groupMatches && matchingItems.isEmpty {
                    return nil
                }
                if !groupMatches {
                    workingItems = matchingItems
                    autoExpand = true
                } else if !matchingItems.isEmpty {
                    // Group matched directly, keep all items so user can still pick any node in this group
                    workingItems = allItems
                }
            }

            if hideUnavailable {
                workingItems = workingItems.filter { item in
                    !item.isTimeout || item.name == group.now
                }
            }

            workingItems = sortItems(workingItems)

            return DisplayedProxyGroup(
                group: group,
                items: workingItems,
                totalCount: allItems.count,
                autoExpand: autoExpand
            )
        }
    }

    private func sortItems(_ items: [ProxyItemData]) -> [ProxyItemData] {
        switch sortOrder {
        case .original:
            return items
        case .name:
            return items.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        case .latency:
            let indexed = items.enumerated().map { (offset: $0.offset, item: $0.element, delay: effectiveDelay(for: $0.element)) }
            return indexed.sorted { lhs, rhs in
                let lRank = latencySortRank(lhs.delay)
                let rRank = latencySortRank(rhs.delay)
                if lRank != rRank {
                    return lRank < rRank
                }
                if lRank == 0, let ld = lhs.delay, let rd = rhs.delay, ld != rd {
                    return ld < rd
                }
                return lhs.offset < rhs.offset
            }.map { $0.item }
        }
    }

    private func effectiveDelay(for item: ProxyItemData) -> Int? {
        if item.isGroup {
            return proxyModel.resolvedDelay(for: item.name)
        }
        return item.latestDelay
    }

    private func latencySortRank(_ delay: Int?) -> Int {
        guard let delay = delay else { return 1 } // Untested in the middle
        return delay > 0 ? 0 : 2 // Positive latency first, timeout (0) last
    }

    private var allExpanded: Bool {
        let groups = displayedGroups
        return !groups.isEmpty && groups.allSatisfy { expandedGroups.contains($0.id) }
    }

    // MARK: - Actions

    private func triggerSelectionHaptic() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()
        #endif
    }

    private func showToast(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if toastMessage == message {
                withAnimation(.easeInOut(duration: 0.2)) {
                    toastMessage = nil
                }
            }
        }
    }

    private func copyToClipboard(_ text: String) {
        #if os(iOS)
        UIPasteboard.general.string = text
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        triggerSelectionHaptic()
        showToast("Copied".localized)
    }

    private func testGroupLatency(_ group: RenderData) {
        guard let server = serverModel.currentServer else { return }
        triggerSelectionHaptic()
        if group.isProvider {
            proxyModel.checkHealthy(server, group.name)
        } else {
            let names = group.testableProxyNames
            if !names.isEmpty {
                proxyModel.updateDelay(server, proxies: names, groupName: group.name)
            }
        }
    }

    private func updateProvider(_ group: RenderData) {
        guard let server = serverModel.currentServer, group.isProvider else { return }
        triggerSelectionHaptic()
        proxyModel.updateProvider(server, group.name)
    }

    private func handleNodeTap(group: RenderData, proxy: ProxyItemData) {
        guard let server = serverModel.currentServer else { return }
        if group.isSelectable {
            triggerSelectionHaptic()
            proxyModel.changeProxy(server, group.name, proxy.name)
        } else if proxy.isTestable {
            triggerSelectionHaptic()
            proxyModel.updateDelay(server, proxies: [proxy.name])
        }
    }

    private func testSingleProxy(_ proxy: ProxyItemData) {
        guard let server = serverModel.currentServer, proxy.isTestable else { return }
        triggerSelectionHaptic()
        proxyModel.updateDelay(server, proxies: [proxy.name])
    }

    private func toggleExpand(_ groupID: String) {
        triggerSelectionHaptic()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
            if expandedGroups.contains(groupID) {
                expandedGroups.remove(groupID)
            } else {
                expandedGroups.insert(groupID)
            }
        }
    }

    private func toggleExpandAll() {
        let groups = displayedGroups
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
            if allExpanded {
                expandedGroups.removeAll()
            } else {
                expandedGroups = Set(groups.map { $0.id })
            }
        }
    }

    // MARK: - Subviews

    private var activeFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if sortOrder != .original {
                    filterChip(
                        icon: "arrow.up.arrow.down",
                        title: sortOrder.localizedTitle
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            sortOrderRaw = ProxySortOrder.original.rawValue
                        }
                    }
                }
                if hideUnavailable {
                    filterChip(
                        icon: "eye.slash",
                        title: "Hide Unavailable".localized
                    ) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            hideUnavailable = false
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 2)
        }
    }

    private func filterChip(icon: String, title: String, onRemove: @escaping () -> Void) -> some View {
        Button(action: onRemove) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12))
                    .opacity(0.7)
            }
            .foregroundColor(.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(Color.accentColor.opacity(0.14))
            )
        }
        .buttonStyle(.plain)
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            if proxyModel.isLoading {
                ProgressView()
                    .scaleEffect(1.1)
            } else if !keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 36))
                    .foregroundColor(.secondary.opacity(0.6))
                Text("No matching proxies".localized)
                    .font(.headline)
                    .foregroundColor(.secondary)
                Button("Clear Search".localized) {
                    serverModel.searchKeyword = ""
                    keyword = ""
                }
                .font(.subheadline)
            } else {
                Image(systemName: "network")
                    .font(.system(size: 36))
                    .foregroundColor(.secondary.opacity(0.6))
                Text("No Proxies".localized)
                    .font(.headline)
                    .foregroundColor(.secondary)
                if let server = serverModel.currentServer {
                    Button("Refresh".localized) {
                        proxyModel.update(server)
                    }
                    .font(.subheadline)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .padding()
    }

    // MARK: - Compact iOS Accordion Layout

    private var expandBody: some View {
        let groups = displayedGroups
        return ScrollView {
            VStack(spacing: 0) {
                if hasActiveFilters {
                    activeFilterBar
                }

                if groups.isEmpty {
                    emptyStateView
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(groups) { displayed in
                            let isExpanded = displayed.autoExpand || expandedGroups.contains(displayed.id)
                            ProxyGroupCardView(
                                group: displayed.group,
                                items: displayed.items,
                                totalCount: displayed.totalCount,
                                isExpanded: isExpanded,
                                resolvedDelay: proxyModel.resolvedDelay(for: displayed.group.now),
                                isTestingGroup: proxyModel.testingGroups.contains(displayed.group.name),
                                isUpdatingProvider: proxyModel.updatingProviders.contains(displayed.group.name),
                                testingProxies: proxyModel.testingProxies,
                                resolveItemDelay: { proxyModel.resolvedDelay(for: $0) },
                                onToggleExpand: { toggleExpand(displayed.id) },
                                onTestLatency: { testGroupLatency(displayed.group) },
                                onUpdateProvider: { updateProvider(displayed.group) },
                                onSelectProxy: { handleNodeTap(group: displayed.group, proxy: $0) },
                                onTestProxy: { testSingleProxy($0) },
                                onCopyProxy: { copyToClipboard($0.name) },
                                onResetFilter: {
                                    withAnimation {
                                        hideUnavailable = false
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 80)
                }
            }
        }
        .background(canvasBackground.ignoresSafeArea())
        #if os(iOS)
        .refreshable {
            if let server = serverModel.currentServer {
                await proxyModel.refresh(server)
            }
        }
        #endif
    }

    // MARK: - Split Layout (iPad / macOS / tvOS)

    private func resolvedSelectedGroup(from groups: [DisplayedProxyGroup]) -> DisplayedProxyGroup? {
        if let selectedID = selectedGroupID,
           let match = groups.first(where: { $0.id == selectedID }) {
            return match
        }
        return groups.first
    }

    private func leftBody(groups: [DisplayedProxyGroup], activeGroupID: String?) -> some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(groups) { displayed in
                    let isSelected = displayed.id == activeGroupID
                    #if os(tvOS)
                    Button {
                        selectedGroupID = displayed.id
                    } label: {
                        ProxySidebarRowView(
                            group: displayed.group,
                            itemCount: displayed.items.count,
                            selected: isSelected,
                            resolvedDelay: proxyModel.resolvedDelay(for: displayed.group.now),
                            isTesting: proxyModel.testingGroups.contains(displayed.group.name)
                        )
                    }
                    .buttonStyle(CardButtonStyle())
                    #else
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selectedGroupID = displayed.id
                        }
                    } label: {
                        ProxySidebarRowView(
                            group: displayed.group,
                            itemCount: displayed.items.count,
                            selected: isSelected,
                            resolvedDelay: proxyModel.resolvedDelay(for: displayed.group.now),
                            isTesting: proxyModel.testingGroups.contains(displayed.group.name)
                        )
                    }
                    .buttonStyle(.plain)
                    #endif
                }
            }
            .padding(12)
        }
        #if os(macOS)
        .frame(minWidth: 230, idealWidth: 255, maxWidth: 290)
        #elseif os(tvOS)
        .frame(width: 420)
        #else
        .frame(minWidth: 260, idealWidth: 290, maxWidth: 320)
        #endif
    }

    private func rightBody(displayed: DisplayedProxyGroup?) -> some View {
        VStack(spacing: 0) {
            if let displayed = displayed {
                let group = displayed.group
                let canTest = group.isProvider || !group.testableProxyNames.isEmpty
                let isTestingGroup = proxyModel.testingGroups.contains(group.name)
                let isUpdatingProvider = proxyModel.updatingProviders.contains(group.name)

                // Detail Header
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            if group.isProvider {
                                Image(systemName: "link")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(.blue)
                            }
                            Text(group.name)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            ProxyGroupTypeBadge(group: group)
                            Text("\(displayed.items.count)")
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .foregroundColor(.secondary)
                        }

                        if group.isProvider {
                            if let updateAt = group.updateAt?.updateStr, !updateAt.isEmpty {
                                Text("\("Update at ".localized) \(updateAt)")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                            }
                        } else if !group.now.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.accentColor)
                                Text(group.now)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                ProxyLatencyBadge(
                                    delay: proxyModel.resolvedDelay(for: group.now),
                                    isTesting: isTestingGroup && proxyModel.resolvedDelay(for: group.now) == nil,
                                    scale: 1.0,
                                    showBackground: true
                                )
                            }
                        }
                    }

                    Spacer()

                    #if !os(tvOS)
                    HStack(spacing: 8) {
                        sortAndFilterMenu(includeExpandToggle: false)

                        if group.isProvider {
                            ProxyIconActionButton(
                                systemName: "arrow.clockwise",
                                isLoading: isUpdatingProvider,
                                tint: .blue,
                                accessibilityLabel: "Update Provider".localized
                            ) {
                                updateProvider(group)
                            }
                        }

                        if canTest {
                            ProxyIconActionButton(
                                systemName: "speedometer",
                                isLoading: isTestingGroup,
                                tint: .accentColor,
                                accessibilityLabel: "Test Latency".localized
                            ) {
                                testGroupLatency(group)
                            }
                        }
                    }
                    #endif
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider()

                // Node Grid
                ScrollView {
                    #if os(tvOS)
                    let columns: [GridItem] = Array(repeating: .init(.flexible(), spacing: 20), count: 3)
                    #else
                    let columns: [GridItem] = [GridItem(.adaptive(minimum: 185, maximum: 280), spacing: 10)]
                    #endif

                    if displayed.items.isEmpty {
                        VStack(spacing: 10) {
                            Text("No available proxies".localized)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                            if hideUnavailable {
                                Button("Show All".localized) {
                                    withAnimation {
                                        hideUnavailable = false
                                    }
                                }
                                .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 160)
                    } else {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(displayed.items, id: \.name) { proxy in
                                let isSelected = !group.isProvider && group.now == proxy.name
                                #if os(tvOS)
                                Button {
                                    handleNodeTap(group: group, proxy: proxy)
                                } label: {
                                    ProxyCardView(
                                        proxy: proxy,
                                        selected: isSelected,
                                        isTesting: proxyModel.testingProxies.contains(proxy.name),
                                        resolvedDelay: proxy.isGroup ? proxyModel.resolvedDelay(for: proxy.name) : nil
                                    )
                                }
                                .buttonStyle(CardButtonStyle())
                                #else
                                Button {
                                    handleNodeTap(group: group, proxy: proxy)
                                } label: {
                                    ProxyCardView(
                                        proxy: proxy,
                                        selected: isSelected,
                                        isTesting: proxyModel.testingProxies.contains(proxy.name),
                                        resolvedDelay: proxy.isGroup ? proxyModel.resolvedDelay(for: proxy.name) : nil
                                    )
                                }
                                .buttonStyle(ProxyCardButtonStyle())
                                .contextMenu {
                                    if proxy.isTestable {
                                        Button {
                                            testSingleProxy(proxy)
                                        } label: {
                                            Label("Test Latency".localized, systemImage: "speedometer")
                                        }
                                    }
                                    Button {
                                        copyToClipboard(proxy.name)
                                    } label: {
                                        Label("Copy Name".localized, systemImage: "doc.on.doc")
                                    }
                                }
                                #endif
                            }
                        }
                        .padding(16)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "network")
                        .font(.system(size: 36))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("Select a group".localized)
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var splitBody: some View {
        let groups = displayedGroups
        let activeGroup = resolvedSelectedGroup(from: groups)
        return Group {
            if groups.isEmpty {
                emptyStateView
            } else {
                #if os(macOS)
                HSplitView {
                    leftBody(groups: groups, activeGroupID: activeGroup?.id)
                    rightBody(displayed: activeGroup)
                }
                #else
                HStack(spacing: 0) {
                    leftBody(groups: groups, activeGroupID: activeGroup?.id)
                    Divider()
                    rightBody(displayed: activeGroup)
                }
                #endif
            }
        }
    }

    // MARK: - Toolbar Menu

    #if !os(tvOS)
    private func sortAndFilterMenu(includeExpandToggle: Bool) -> some View {
        Menu {
            Section {
                ForEach(ProxySortOrder.allCases) { option in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            sortOrderRaw = option.rawValue
                        }
                    } label: {
                        if sortOrder == option {
                            Label(option.localizedTitle, systemImage: "checkmark")
                        } else {
                            Text(option.localizedTitle)
                        }
                    }
                }
            } header: {
                Text("Sort By".localized)
            }

            Divider()

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    hideUnavailable.toggle()
                }
            } label: {
                Label(
                    "Hide Unavailable".localized,
                    systemImage: hideUnavailable ? "checkmark.circle.fill" : "eye.slash"
                )
            }

            if includeExpandToggle {
                Divider()
                Button {
                    toggleExpandAll()
                } label: {
                    Label(
                        allExpanded ? "Collapse All".localized : "Expand All".localized,
                        systemImage: allExpanded ? "chevron.up.circle" : "chevron.down.circle"
                    )
                }
            }

            if let server = serverModel.currentServer {
                Divider()
                Button {
                    proxyModel.update(server)
                } label: {
                    Label("Refresh".localized, systemImage: "arrow.clockwise")
                }
            }
        } label: {
            Image(systemName: hasActiveFilters
                  ? "line.3.horizontal.decrease.circle.fill"
                  : "line.3.horizontal.decrease.circle")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(hasActiveFilters ? .accentColor : .primary)
        }
        #if os(macOS)
        .menuStyle(.borderlessButton)
        .fixedSize()
        #endif
    }
    #endif

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                #if os(iOS)
                if horizontalSizeClass != .compact {
                    ServerListView()
                    splitBody
                } else {
                    expandBody
                }
                #else
                ServerListView()
                splitBody
                #endif
            }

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
        .navigationTitle("Proxies")
        .modifier(ProxiesSearchView(searchKeyword: $serverModel.searchKeyword))
        #if os(iOS)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                sortAndFilterMenu(includeExpandToggle: isCompactLayout)
            }
        }
        #endif
        .onAppear {
            if !didBindPublishers {
                didBindPublishers = true

                serverModel.$currentServer
                    .sink { server in
                        guard let server = server else {
                            selectedGroupID = nil
                            return
                        }
                        selectedGroupID = nil
                        proxyModel.update(server)
                    }
                    .store(in: &cancellables)

                serverModel.$searchKeyword
                    .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
                    .removeDuplicates()
                    .sink { newKeyword in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            self.keyword = newKeyword
                        }
                    }
                    .store(in: &cancellables)
            } else if let server = serverModel.currentServer {
                proxyModel.update(server)
            }
        }
    }
}

// MARK: - Group Type Pill

private struct ProxyGroupTypeBadge: View {
    let group: RenderData

    private var tint: Color {
        if group.isProvider {
            return .blue
        }
        switch group.type {
        case "URLTest": return .blue
        case "Fallback": return .purple
        case "LoadBalance": return .indigo
        default: return .secondary
        }
    }

    var body: some View {
        Text(group.displayTypeName)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(tint.opacity(0.12))
            )
            .fixedSize(horizontal: true, vertical: true)
    }
}

// MARK: - Circular Action Button

private struct ProxyIconActionButton: View {
    let systemName: String
    var isLoading: Bool = false
    var tint: Color = .accentColor
    var accessibilityLabel: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.12))
                    .frame(width: 32, height: 32)
                if isLoading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle())
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: systemName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(tint)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
        .accessibilityLabel(accessibilityLabel)
    }
}

// MARK: - Compact iOS Group Card

private struct ProxyGroupCardView: View {
    let group: RenderData
    let items: [ProxyItemData]
    let totalCount: Int
    let isExpanded: Bool
    let resolvedDelay: Int?
    let isTestingGroup: Bool
    let isUpdatingProvider: Bool
    let testingProxies: Set<String>
    let resolveItemDelay: (String) -> Int?
    let onToggleExpand: () -> Void
    let onTestLatency: () -> Void
    let onUpdateProvider: () -> Void
    let onSelectProxy: (ProxyItemData) -> Void
    let onTestProxy: (ProxyItemData) -> Void
    let onCopyProxy: (ProxyItemData) -> Void
    let onResetFilter: () -> Void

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

    private var canTestLatency: Bool {
        group.isProvider || !group.testableProxyNames.isEmpty
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

        VStack(spacing: 0) {
            // Card Header
            HStack(alignment: .center, spacing: 8) {
                Button(action: onToggleExpand) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            if group.isProvider {
                                Image(systemName: "link")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.blue)
                            }

                            Text(group.name)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            if group.isProvider || group.type != "Selector" {
                                ProxyGroupTypeBadge(group: group)
                            }

                            Text(items.count == totalCount ? "\(totalCount)" : "\(items.count)/\(totalCount)")
                                .font(.system(size: 12, weight: .medium))
                                .monospacedDigit()
                                .foregroundColor(.secondary.opacity(0.75))
                                .fixedSize(horizontal: true, vertical: true)
                        }

                        if group.isProvider {
                            if let updateStr = group.updateAt?.updateStr, !updateStr.isEmpty {
                                Text("\("Update at ".localized) \(updateStr)")
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            } else {
                                Text(String(format: "%d nodes".localized, totalCount))
                                    .font(.system(size: 13))
                                    .foregroundColor(.secondary)
                            }
                        } else if !group.now.isEmpty {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.accentColor.opacity(0.85))

                                Text(group.now)
                                    .font(.system(size: 13, weight: .regular))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // Trailing Aligned Columns: Action(s) -> Fixed-Width Right-Aligned Latency -> Chevron
                HStack(spacing: 6) {
                    if group.isProvider {
                        ProxyIconActionButton(
                            systemName: "arrow.clockwise",
                            isLoading: isUpdatingProvider,
                            tint: .blue,
                            accessibilityLabel: "Update Provider".localized,
                            action: onUpdateProvider
                        )
                    }

                    if canTestLatency {
                        ProxyIconActionButton(
                            systemName: "speedometer",
                            isLoading: isTestingGroup,
                            tint: .accentColor,
                            accessibilityLabel: "Test Latency".localized,
                            action: onTestLatency
                        )
                    }

                    if !group.isProvider {
                        Group {
                            if let delay = resolvedDelay {
                                Text(ProxyLatencyStyle.text(for: delay))
                                    .font(.system(size: 13, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundColor(ProxyLatencyStyle.color(for: delay))
                                    .lineLimit(1)
                            } else {
                                Color.clear
                                    .frame(height: 1)
                            }
                        }
                        .frame(width: 60, alignment: .trailing)
                    }

                    Button(action: onToggleExpand) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.secondary.opacity(0.5))
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                            .frame(width: 16, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            // Expanded Node Grid
            if isExpanded {
                Divider()
                    .padding(.horizontal, 14)

                VStack(alignment: .leading, spacing: 10) {
                    if !group.isSelectable && !group.isProvider {
                        HStack(spacing: 5) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 10))
                                .foregroundColor(.blue)
                            Text("Auto-selected by latency".localized)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Spacer()
                        }
                    }

                    if items.isEmpty {
                        HStack {
                            Text("No available proxies".localized)
                                .font(.system(size: 13))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("Show All".localized, action: onResetFilter)
                                .font(.system(size: 13, weight: .medium))
                        }
                        .padding(.vertical, 6)
                    } else {
                        let columns: [GridItem] = Array(repeating: GridItem(.flexible(), spacing: 10), count: 2)
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(items, id: \.name) { proxy in
                                let isSelected = !group.isProvider && group.now == proxy.name
                                Button {
                                    onSelectProxy(proxy)
                                } label: {
                                    ProxyCardView(
                                        proxy: proxy,
                                        selected: isSelected,
                                        isTesting: testingProxies.contains(proxy.name),
                                        resolvedDelay: proxy.isGroup ? resolveItemDelay(proxy.name) : nil
                                    )
                                }
                                .buttonStyle(ProxyCardButtonStyle())
                                #if !os(tvOS)
                                .contextMenu {
                                    if proxy.isTestable {
                                        Button {
                                            onTestProxy(proxy)
                                        } label: {
                                            Label("Test Latency".localized, systemImage: "speedometer")
                                        }
                                    }
                                    Button {
                                        onCopyProxy(proxy)
                                    } label: {
                                        Label("Copy Name".localized, systemImage: "doc.on.doc")
                                    }
                                }
                                #endif
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .transition(.opacity)
            }
        }
        .background(shape.fill(cardSurface))
        .overlay(
            shape.stroke(
                Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                lineWidth: 0.75
            )
        )
        .shadow(
            color: colorScheme == .dark ? Color.clear : Color.black.opacity(0.035),
            radius: 6,
            x: 0,
            y: 2
        )
    }
}

// MARK: - Split View Sidebar Row (iPad / macOS / tvOS)

private struct ProxySidebarRowView: View {
    let group: RenderData
    let itemCount: Int
    let selected: Bool
    let resolvedDelay: Int?
    let isTesting: Bool

    private var unselectedFill: Color {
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
        let scale: CGFloat = 1.6
        #else
        let scale: CGFloat = 1.0
        #endif

        let shape = RoundedRectangle(cornerRadius: 12 * scale, style: .continuous)

        VStack(alignment: .leading, spacing: 5 * scale) {
            HStack(spacing: 6 * scale) {
                if group.isProvider {
                    Image(systemName: "link")
                        .font(.system(size: 12 * scale, weight: .semibold))
                        .foregroundColor(.blue)
                }

                Text(group.name)
                    .font(.system(size: 14 * scale, weight: selected ? .semibold : .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("\(itemCount)")
                    .font(.system(size: 11 * scale, weight: .medium))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 6 * scale) {
                if group.isProvider {
                    Text(group.displayTypeName)
                        .font(.system(size: 11 * scale))
                        .foregroundColor(.blue)
                } else if !group.now.isEmpty {
                    Text(group.now)
                        .font(.system(size: 12 * scale))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                ProxyLatencyBadge(
                    delay: resolvedDelay,
                    isTesting: isTesting,
                    scale: 0.9 * scale,
                    showBackground: false
                )
            }
        }
        .padding(.horizontal, 12 * scale)
        .padding(.vertical, 10 * scale)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            shape.fill(selected ? Color.accentColor.opacity(0.15) : unselectedFill)
        )
        .overlay(
            shape.stroke(
                selected ? Color.accentColor : Color.primary.opacity(0.07),
                lineWidth: selected ? 1.5 : 0.75
            )
        )
        .contentShape(shape)
    }
}

struct ProxiesSearchView: ViewModifier {
    @Binding var searchKeyword: String

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 15.0, *) {
            content
                .searchable(text: $searchKeyword, prompt: "Search proxies".localized)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if DEBUG
struct ProxiesView_Previews: PreviewProvider {
    static var previews: some View {
        let serverModel = ServerModel()
        return NavigationView {
            ProxiesView()
        }
        .environmentObject(serverModel)
    }
}
#endif
