//
//  LogView.swift
//  claft
//
//  Created by zfu on 2022/2/28.
//

import SwiftUI
import Combine
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct LogItem: Identifiable {
    var id: Int
    var type: String = ""
    var payload: String = ""
}

private enum LogLevelFilter: String, CaseIterable, Identifiable {
    case all = "all"
    case error = "error"
    case warning = "warning"
    case info = "info"
    case debug = "debug"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "All".localized
        case .error: return "error".localized
        case .warning: return "warning".localized
        case .info: return "info".localized
        case .debug: return "debug".localized
        }
    }

    var color: Color {
        switch self {
        case .all: return .accentColor
        case .error: return .red
        case .warning: return .orange
        case .info: return .blue
        case .debug: return .secondary
        }
    }
}

struct LogView: View {
    @State private var logs: [LogItem] = []
    @State private var activeServer: Server? = nil
    @State private var serverCancellable: AnyCancellable? = nil
    @State private var logsCancellable: AnyCancellable? = nil
    @State private var keywordCancellable: AnyCancellable? = nil

    @State private var keyword: String = ""
    @State private var levelFilter: LogLevelFilter = .all
    @State private var isPaused: Bool = false
    @State private var clearedOffset: Int = 0
    @State private var lastRawCount: Int = 0
    @State private var toastMessage: String? = nil

    #if os(iOS)
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject var serverModel: ServerModel
    @EnvironmentObject var connectionOrderModel: ConnectionOrderModel

    private let maxDisplayedLogs = 500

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

    private func levelStyle(for type: String) -> (label: String, color: Color) {
        switch type.lowercased() {
        case "error", "err": return ("ERR", .red)
        case "warning", "warn": return ("WARN", .orange)
        case "info": return ("INFO", .blue)
        case "debug": return ("DEBUG", .purple)
        default: return (type.uppercased(), .secondary)
        }
    }

    private func matchesLevel(_ type: String, filter: LogLevelFilter) -> Bool {
        guard filter != .all else { return true }
        let lower = type.lowercased()
        switch filter {
        case .all: return true
        case .error: return lower.hasPrefix("err")
        case .warning: return lower.hasPrefix("warn")
        case .info: return lower == "info"
        case .debug: return lower == "debug"
        }
    }

    private var filteredLogs: [LogItem] {
        let query = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return logs.reversed().filter { log in
            if !matchesLevel(log.type, filter: levelFilter) {
                return false
            }
            guard !query.isEmpty else { return true }
            return log.type.lowercased().contains(query)
                || log.payload.lowercased().contains(query)
        }
    }

    private func count(for filter: LogLevelFilter) -> Int {
        if filter == .all { return logs.count }
        return logs.filter { matchesLevel($0.type, filter: filter) }.count
    }

    private func syncLogs(from rawLogs: [LogData]) {
        guard !isPaused else { return }
        if rawLogs.count < clearedOffset {
            clearedOffset = 0
        }
        lastRawCount = rawLogs.count
        let visibleSlice = rawLogs.dropFirst(clearedOffset)
        let startOffset = max(0, visibleSlice.count - maxDisplayedLogs)
        let capped = visibleSlice.dropFirst(startOffset)
        let baseIndex = clearedOffset + startOffset
        logs = capped.enumerated().map { offset, item in
            LogItem(id: baseIndex + offset, type: item.type, payload: item.payload)
        }
    }

    private func clearLogs() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
        clearedOffset = lastRawCount
        withAnimation(.easeInOut(duration: 0.2)) {
            logs = []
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

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LogLevelFilter.allCases) { filter in
                    let isSelected = levelFilter == filter
                    let cnt = count(for: filter)
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            levelFilter = filter
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(filter.title)
                                .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                            Text("\(cnt)")
                                .font(.system(size: 11, weight: .semibold))
                                .monospacedDigit()
                                .opacity(0.8)
                        }
                        .foregroundColor(isSelected ? .white : filter.color)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(isSelected ? filter.color : filter.color.opacity(0.12))
                        )
                    }
                    .buttonStyle(.plain)
                }

                #if os(macOS)
                Spacer(minLength: 8)
                Button {
                    isPaused.toggle()
                    if !isPaused, let raw = activeServer?.websockets?.logWebSocket.logs {
                        syncLogs(from: raw)
                    }
                } label: {
                    Label(isPaused ? "Resume".localized : "Pause".localized, systemImage: isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 12, weight: .medium))
                }
                Button {
                    clearLogs()
                } label: {
                    Label("Clear".localized, systemImage: "trash")
                        .font(.system(size: 12, weight: .medium))
                }
                #endif
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
    }

    var body: some View {
        let items = filteredLogs

        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                #if os(iOS)
                if horizontalSizeClass != .compact {
                    ServerListView()
                }
                #else
                ServerListView()
                #endif

                filterBar
                    .frame(maxWidth: 1024)

                if isPaused {
                    HStack {
                        Button {
                            isPaused = false
                            if let raw = activeServer?.websockets?.logWebSocket.logs {
                                syncLogs(from: raw)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "pause.circle.fill")
                                    .font(.system(size: 12))
                                Text("Paused".localized)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundColor(.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(Color.orange.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .frame(maxWidth: 1024)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
                }

                ScrollView {
                    if items.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: keyword.isEmpty ? "terminal" : "magnifyingglass")
                                .font(.system(size: 36))
                                .foregroundColor(.secondary.opacity(0.6))
                            Text(keyword.isEmpty ? "No Logs".localized : "No matching logs".localized)
                                .font(.headline)
                                .foregroundColor(.secondary)
                            if !keyword.isEmpty || levelFilter != .all {
                                Button("Show All".localized) {
                                    connectionOrderModel.searchKeyword = ""
                                    keyword = ""
                                    levelFilter = .all
                                }
                                .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 240)
                    } else {
                        LazyVStack(spacing: 8) {
                            ForEach(items) { logItem in
                                let style = levelStyle(for: logItem.type)
                                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

                                HStack(alignment: .top, spacing: 10) {
                                    Text(style.label)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(style.color)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(style.color.opacity(0.14)))
                                        .fixedSize(horizontal: true, vertical: true)
                                        .padding(.top, 1)

                                    Text(logItem.payload)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundColor(.primary)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(shape.fill(cardSurface))
                                .overlay(
                                    shape.stroke(
                                        Color.primary.opacity(colorScheme == .dark ? 0.1 : 0.06),
                                        lineWidth: 0.75
                                    )
                                )
                                #if os(tvOS)
                                .focusable(true)
                                #else
                                .contextMenu {
                                    Button {
                                        copyText("[\(logItem.type)] \(logItem.payload)")
                                    } label: {
                                        Label("Copy Log".localized, systemImage: "doc.on.doc")
                                    }
                                }
                                #endif
                            }
                        }
                        .frame(maxWidth: 1024)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .padding(.bottom, 28)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(canvasBackground.ignoresSafeArea())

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
        .navigationTitle("Logs")
        .modifier(LogsSearchView(searchKeyword: $connectionOrderModel.searchKeyword))
        #if os(iOS)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    isPaused.toggle()
                    if !isPaused, let raw = activeServer?.websockets?.logWebSocket.logs {
                        syncLogs(from: raw)
                    }
                } label: {
                    Image(systemName: isPaused ? "play.fill" : "pause.fill")
                        .foregroundColor(isPaused ? .orange : .primary)
                }

                Button {
                    clearLogs()
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(logs.isEmpty)
            }
        }
        #endif
        .onAppear {
            keywordCancellable = connectionOrderModel.$searchKeyword
                .debounce(for: .milliseconds(150), scheduler: RunLoop.main)
                .removeDuplicates()
                .sink { keyword in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self.keyword = keyword
                    }
                }

            serverCancellable = serverModel.$currentServer.sink { server in
                let resolvedServer = server.flatMap { s in
                    s.websockets != nil ? s : serverModel.servers.first(where: { $0.id == s.id })
                }
                if let prev = activeServer, prev.id == resolvedServer?.id, prev.websockets === resolvedServer?.websockets, logsCancellable != nil {
                    return
                }
                if let prev = activeServer {
                    logsCancellable?.cancel()
                    prev.websockets?.disconnect(.log)
                }
                activeServer = resolvedServer
                clearedOffset = 0
                lastRawCount = 0
                logs = []
                guard let resolvedServer = resolvedServer else { return }
                resolvedServer.websockets?.connect(.log)
                logsCancellable = resolvedServer.websockets?.logWebSocket.$logs.sink { rawLogs in
                    syncLogs(from: rawLogs)
                }
            }
        }
        .onDisappear {
            keywordCancellable?.cancel()
            logsCancellable?.cancel()
            serverCancellable?.cancel()
            keywordCancellable = nil
            logsCancellable = nil
            serverCancellable = nil
            activeServer?.websockets?.disconnect(.log)
            activeServer = nil
        }
    }
}

struct LogsSearchView: ViewModifier {
    @Binding var searchKeyword: String

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 15.0, *) {
            content
                .searchable(text: $searchKeyword, prompt: "Search logs".localized)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

#if DEBUG
struct LogView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationView {
            LogView()
        }
        .environmentObject(ServerModel())
        .environmentObject(ConnectionOrderModel())
    }
}
#endif
