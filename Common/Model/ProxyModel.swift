//
//  ProxyModel.swift
//  claft
//
//  Created by zfu on 2022/2/27.
//

import Foundation
import Combine
import SwiftUI

enum ProxyDateParser {
    private static let lock = NSLock()
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Parses Clash/Go RFC3339 timestamps (including nanosecond fractional seconds and timezone offsets)
    /// without compiling regexes on every render.
    static func parse(_ raw: String) -> Date? {
        guard !raw.isEmpty else { return nil }
        let normalized: String
        if let tIndex = raw.firstIndex(of: "T"),
           let dotIndex = raw[tIndex...].firstIndex(of: ".") {
            let afterDot = raw.index(after: dotIndex)
            let suffixIndex = raw[afterDot...].firstIndex(where: { $0 == "Z" || $0 == "+" || $0 == "-" }) ?? raw.endIndex
            normalized = String(raw[..<dotIndex]) + String(raw[suffixIndex...])
        } else {
            normalized = raw
        }
        lock.lock()
        defer { lock.unlock() }
        return formatter.date(from: normalized)
    }
}

enum ProxySortOrder: String, CaseIterable, Identifiable {
    case original
    case latency
    case name

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .original: return "Default".localized
        case .latency: return "Latency".localized
        case .name: return "Name".localized
        }
    }
}

struct RenderData: Identifiable {
    var id: String { "\(isProvider ? "provider:" : "group:")\(name)" }
    var name: String = ""
    var now: String = ""
    var type: String = ""
    var items: [ProxyItemData] = []
    var expanded: Bool = false
    var isProvider = false
    var updateAt: Date? = nil
    var vehicleType: String? = nil

    var isSelectable: Bool {
        !isProvider && type == "Selector"
    }

    var testableProxyNames: [String] {
        items.filter { $0.isTestable }.map { $0.name }
    }

    var displayTypeName: String {
        if isProvider {
            if let vehicleType = vehicleType, !vehicleType.isEmpty {
                return vehicleType
            }
            return "Provider".localized
        }
        switch type {
        case "Selector": return "Selector".localized
        case "URLTest": return "URLTest".localized
        case "Fallback": return "Fallback".localized
        case "LoadBalance": return "LoadBalance".localized
        default: return type
        }
    }
}

struct ProxyHistoryData: Codable, Equatable {
    var time: String = ""
    var delay: Int = 0
}

struct ProxyItemData: Codable, Identifiable {
    static let groupTypes: Set<String> = ["Selector", "URLTest", "Fallback", "LoadBalance", "Relay"]
    static let builtinTypes: Set<String> = ["Direct", "Reject", "RejectDrop", "Pass", "Compatible"]
    static let nonTestableTypes: Set<String> = groupTypes.union(builtinTypes)

    var id: String { name }
    var all: [String] = [] /* proxy didn't have this, only selector/URLTest has it */
    var history: [ProxyHistoryData] = []
    var name: String = ""
    var now: String = ""
    var type: String = ""
    var udp: Bool = false
    var uuid: UUID = UUID()
    var expanded: Bool = false
    var fromProvider: Bool = false

    var latestDelay: Int? {
        history.last?.delay
    }

    var isTimeout: Bool {
        latestDelay == 0
    }

    var isGroup: Bool {
        Self.groupTypes.contains(type)
    }

    var isTestable: Bool {
        !Self.nonTestableTypes.contains(type) && name != "DIRECT" && name != "REJECT"
    }

    var lastTestDate: Date? {
        guard let time = history.last?.time else { return nil }
        return ProxyDateParser.parse(time)
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let all = try container.decodeIfPresent([String].self, forKey: .all) {
            self.all = all
        } else {
            self.all = []
        }
        if let history = try container.decodeIfPresent([ProxyHistoryData].self, forKey: .history) {
            self.history = history
        } else {
            self.history = []
        }
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        now = try container.decodeIfPresent(String.self, forKey: .now) ?? ""
        type = try container.decodeIfPresent(String.self, forKey: .type) ?? ""
        udp = try container.decodeIfPresent(Bool.self, forKey: .udp) ?? false
    }
}

struct ProxyData: Codable {
    var items: [ProxyItemData] = []
    var datas: [String: ProxyItemData] = [:]
    var orderedSelections: [ProxyItemData] = []

    private struct DynamicCodingKeys: CodingKey {
        var stringValue: String

        var intValue: Int?
        init?(intValue: Int) {
            return nil
        }

        init?(stringValue: String) {
            self.stringValue = stringValue
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DynamicCodingKeys.self)
        var array = [ProxyItemData]()
        for key in container.allKeys {
            let decodedObject = try container.decode(ProxyItemData.self, forKey: DynamicCodingKeys(stringValue: key.stringValue)!)
            datas[key.stringValue] = decodedObject
            array.append(decodedObject)
        }
        items = array
        var seen = Set<String>()
        if let d = datas["GLOBAL"] {
            orderedSelections.append(d)
            seen.insert(d.name)
        }
        if let all = datas["GLOBAL"]?.all {
            for name in all {
                if let item = datas[name],
                   ProxyItemData.groupTypes.contains(item.type),
                   !seen.contains(item.name) {
                    orderedSelections.append(item)
                    seen.insert(item.name)
                }
            }
        }
        // Fallback for configs where some proxy groups are not listed in GLOBAL.all
        let remaining = array
            .filter { ProxyItemData.groupTypes.contains($0.type) && !seen.contains($0.name) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        orderedSelections.append(contentsOf: remaining)
    }

    init(items: [ProxyItemData]) {
        self.items = items
    }
}

struct ProxiesData: Codable {
    var proxies: ProxyData = ProxyData(items: [])
}

struct DelayData: Codable {
    var delay: Int = 0
}

class ProxyModel: ObservableObject {
    private var currentServer: Server? = nil
    @Published var renderDatas: [RenderData] = []
    @Published var isLoading: Bool = false
    @Published var loadError: String? = nil
    @Published var testingProxies: Set<String> = []
    @Published var testingGroups: Set<String> = []
    @Published var updatingProviders: Set<String> = []

    @Published var proxiesData: ProxiesData = {
        var data: ProxiesData? = nil
        do {
            data = try JSONDecoder().decode(ProxiesData.self, from: "{\"proxies\":{}}".data(using: .utf8)!)
        } catch let error {
            print("error \(error)")
        }
        return data!
    }()
    @Published var proxyProviderData: ProxyProviderData = {
        var data: ProxyProviderData? = nil
        do {
            data = try JSONDecoder().decode(ProxyProviderData.self, from: "{\"providers\":{}}".data(using: .utf8)!)
        } catch let error {
            print("error \(error)")
        }
        return data!
    }()

    private var cancellables = Set<AnyCancellable>()
    private var fetchProxiesCancellable: AnyCancellable? = nil
    private var fetchProvidersCancellable: AnyCancellable? = nil
    private var delayCancellables: [String: AnyCancellable] = [:]
    private var actionCancellables: [String: AnyCancellable] = [:]
    private var groupTestingProxies: [String: Set<String>] = [:]

    init() {
        Publishers.CombineLatest($proxiesData, $proxyProviderData)
            .map { data, providerData -> [RenderData] in
                Self.buildRenderDatas(data: data, providerData: providerData)
            }
            .sink { [weak self] renderDatas in
                self?.renderDatas = renderDatas
            }
            .store(in: &cancellables)
    }

    private static func buildRenderDatas(data: ProxiesData, providerData: ProxyProviderData) -> [RenderData] {
        // Build lookup map of provider proxies once to avoid O(N*M) nested loops
        var providerProxyMap: [String: ProxyItemData] = [:]
        for provider in providerData.providers.items {
            let fromRealProvider = !(provider.updatedAt == nil || provider.vehicleType == "Compatible")
            for proxy in provider.proxies {
                var p = proxy
                p.fromProvider = fromRealProvider
                if providerProxyMap[p.name] == nil || fromRealProvider {
                    providerProxyMap[p.name] = p
                }
            }
        }

        var renderDatas = data.proxies.orderedSelections.map { item -> RenderData in
            var renderItem = RenderData()
            renderItem.name = item.name
            renderItem.now = item.now
            renderItem.type = item.type
            renderItem.items = item.all.compactMap { name -> ProxyItemData? in
                if let directProxy = data.proxies.datas[name] {
                    if let providerProxy = providerProxyMap[name] {
                        var merged = directProxy
                        merged.fromProvider = providerProxy.fromProvider
                        if merged.history.isEmpty && !providerProxy.history.isEmpty {
                            merged.history = providerProxy.history
                        }
                        return merged
                    }
                    return directProxy
                }
                return providerProxyMap[name]
            }
            return renderItem
        }

        let renderProviders = providerData.providers.items
            .filter { provider in
                provider.name != "default"
                    && provider.vehicleType != "Compatible"
                    && (provider.updatedAt != nil || provider.vehicleType != "Compatible")
            }
            .map { provider -> RenderData in
                var renderItem = RenderData()
                renderItem.name = provider.name
                renderItem.type = "Provider"
                renderItem.items = provider.proxies.map { proxy in
                    if let updated = data.proxies.datas[proxy.name], !updated.history.isEmpty {
                        var merged = proxy
                        merged.history = updated.history
                        merged.fromProvider = true
                        return merged
                    }
                    var p = proxy
                    p.fromProvider = true
                    return p
                }
                renderItem.now = ""
                renderItem.isProvider = true
                if let updateAt = provider.updatedAt {
                    renderItem.updateAt = ProxyDateParser.parse(updateAt)
                }
                renderItem.vehicleType = provider.vehicleType
                return renderItem
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        renderDatas.append(contentsOf: renderProviders)
        return renderDatas
    }

    private func baseURL(for server: Server) -> String {
        "\(server.https ? "https" : "http")://\(server.host):\(server.port)"
    }

    private func authHeaders(for server: Server) -> [String: String] {
        var headers: [String: String] = [:]
        if let secret = server.secret, !secret.isEmpty {
            headers["Authorization"] = "Bearer \(secret)"
        }
        return headers
    }

    /// Resolves the final leaf proxy by following nested group `.now` selections.
    func resolvedLeafProxy(for proxyName: String) -> ProxyItemData? {
        guard !proxyName.isEmpty else { return nil }
        var currentName = proxyName
        var visited = Set<String>()
        while !visited.contains(currentName), visited.count < 12 {
            visited.insert(currentName)
            if let item = proxiesData.proxies.datas[currentName] {
                if item.isGroup, !item.now.isEmpty {
                    currentName = item.now
                    continue
                }
                return item
            }
            for provider in proxyProviderData.providers.items {
                if let found = provider.proxies.first(where: { $0.name == currentName }) {
                    return found
                }
            }
            return nil
        }
        return nil
    }

    /// Returns the measured delay for a proxy (or the leaf proxy if it is a nested group).
    func resolvedDelay(for proxyName: String) -> Int? {
        resolvedLeafProxy(for: proxyName)?.latestDelay
    }

    public func update(_ server: Server) {
        currentServer = server
        isLoading = renderDatas.isEmpty
        loadError = nil
        let url = "\(baseURL(for: server))/proxies"
        let headers = authHeaders(for: server)
        fetchProxiesCancellable = NetworkManager.shared.getData(url: url, type: ProxiesData.self, headers: headers)
            .sink { [weak self] completion in
                self?.isLoading = false
                switch completion {
                case .failure(let err):
                    print("error fetch from \(url) : \(err.localizedDescription)")
                    self?.loadError = err.localizedDescription
                case .finished:
                    self?.loadError = nil
                }
            } receiveValue: { [weak self] data in
                withAnimation(.easeInOut(duration: 0.2)) {
                    self?.proxiesData = data
                }
            }
        updateProvider(server)
    }

    @MainActor
    public func refresh(_ server: Server) async {
        currentServer = server
        let url = "\(baseURL(for: server))/proxies"
        let headers = authHeaders(for: server)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var resumed = false
            self.fetchProxiesCancellable = NetworkManager.shared.getData(url: url, type: ProxiesData.self, headers: headers)
                .sink { [weak self] completion in
                    self?.isLoading = false
                    if case .failure(let err) = completion {
                        self?.loadError = err.localizedDescription
                    } else {
                        self?.loadError = nil
                    }
                    if !resumed {
                        resumed = true
                        continuation.resume()
                    }
                } receiveValue: { [weak self] data in
                    withAnimation(.easeInOut(duration: 0.2)) {
                        self?.proxiesData = data
                    }
                }
            self.updateProvider(server)
        }
    }

    public func updateProvider(_ server: Server) {
        currentServer = server
        let url = "\(baseURL(for: server))/providers/proxies"
        let headers = authHeaders(for: server)
        fetchProvidersCancellable = NetworkManager.shared.getData(url: url, type: ProxyProviderData.self, headers: headers)
            .sink { completion in
                switch completion {
                case .failure(let err):
                    print("error fetch from \(url) : \(err.localizedDescription)")
                case .finished:
                    break
                }
            } receiveValue: { [weak self] data in
                withAnimation(.easeInOut(duration: 0.2)) {
                    self?.proxyProviderData = data
                }
            }
    }

    private func recordDelay(_ delay: Int, for proxy: String) {
        let entry = ProxyHistoryData(time: Date().ISO8601Str, delay: delay)
        var updatedProxies = proxiesData
        updatedProxies.proxies.datas[proxy]?.history = [entry]
        for idx in updatedProxies.proxies.items.indices where updatedProxies.proxies.items[idx].name == proxy {
            updatedProxies.proxies.items[idx].history = [entry]
        }
        for idx in updatedProxies.proxies.orderedSelections.indices where updatedProxies.proxies.orderedSelections[idx].name == proxy {
            updatedProxies.proxies.orderedSelections[idx].history = [entry]
        }
        proxiesData = updatedProxies

        var updatedProviders = proxyProviderData
        var changedProvider = false
        for idx in updatedProviders.providers.items.indices {
            for i in updatedProviders.providers.items[idx].proxies.indices where updatedProviders.providers.items[idx].proxies[i].name == proxy {
                updatedProviders.providers.items[idx].proxies[i].history = [entry]
                changedProvider = true
            }
        }
        if changedProvider {
            proxyProviderData = updatedProviders
        }
    }

    public func updateDelay(_ server: Server, proxies: [String], groupName: String? = nil) {
        let uniqueProxies = Array(NSOrderedSet(array: proxies)) as? [String] ?? proxies
        guard !uniqueProxies.isEmpty else { return }

        if let groupName = groupName {
            testingGroups.insert(groupName)
            groupTestingProxies[groupName, default: []].formUnion(uniqueProxies)
        }
        for proxy in uniqueProxies {
            testingProxies.insert(proxy)
        }

        let headers = authHeaders(for: server)
        let checkURL = "http://www.gstatic.com/generate_204"
        let base = baseURL(for: server)

        for proxy in uniqueProxies {
            guard let encodedName = proxy.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else {
                finishProxyDelayTest(proxy: proxy, delay: 0)
                continue
            }
            let url = "\(base)/proxies/\(encodedName)/delay?timeout=5000&url=\(checkURL)"
            var receivedDelay: Int? = nil
            delayCancellables[proxy]?.cancel()
            delayCancellables[proxy] = NetworkManager.shared.getData(url: url, type: DelayData.self, headers: headers)
                .sink { [weak self] completion in
                    guard let self = self else { return }
                    let finalDelay: Int
                    if let delay = receivedDelay {
                        finalDelay = delay
                    } else if case .failure(let err) = completion {
                        print("delay test failed for \(proxy): \(err.localizedDescription)")
                        finalDelay = 0
                    } else {
                        finalDelay = 0
                    }
                    self.finishProxyDelayTest(proxy: proxy, delay: finalDelay)
                } receiveValue: { data in
                    receivedDelay = data.delay
                }
        }
    }

    private func finishProxyDelayTest(proxy: String, delay: Int) {
        delayCancellables.removeValue(forKey: proxy)
        testingProxies.remove(proxy)
        recordDelay(delay, for: proxy)
        for (gName, var remaining) in groupTestingProxies where remaining.contains(proxy) {
            remaining.remove(proxy)
            if remaining.isEmpty {
                groupTestingProxies.removeValue(forKey: gName)
                testingGroups.remove(gName)
            } else {
                groupTestingProxies[gName] = remaining
            }
        }
    }

    public func changeProxy(_ server: Server, _ selector: String, _ target: String) {
        guard let encodedURL = selector.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else {
            return
        }
        // Optimistic UI update so selection feels instantaneous
        var optimistic = proxiesData
        optimistic.proxies.datas[selector]?.now = target
        for idx in optimistic.proxies.orderedSelections.indices where optimistic.proxies.orderedSelections[idx].name == selector {
            optimistic.proxies.orderedSelections[idx].now = target
        }
        for idx in optimistic.proxies.items.indices where optimistic.proxies.items[idx].name == selector {
            optimistic.proxies.items[idx].now = target
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            proxiesData = optimistic
        }

        let url = "\(baseURL(for: server))/proxies/\(encodedURL)"
        let body = ChangeProxyBody(name: target)
        let headers = authHeaders(for: server)
        let key = "select:\(selector)"
        actionCancellables[key]?.cancel()
        actionCancellables[key] = NetworkManager.shared.putData(url: url, type: ChangeProxyBody.self, body: body, headers: headers)
            .sink { [weak self] _ in
                self?.actionCancellables.removeValue(forKey: key)
                self?.update(server)
            } receiveValue: { _ in }
    }

    public func checkHealthy(_ server: Server, _ provider: String) {
        guard let encodedURL = provider.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else {
            return
        }
        testingGroups.insert(provider)
        let url = "\(baseURL(for: server))/providers/proxies/\(encodedURL)/healthcheck"
        let headers = authHeaders(for: server)
        let key = "health:\(provider)"
        actionCancellables[key]?.cancel()
        actionCancellables[key] = NetworkManager.shared.getData(url: url, type: String.self, headers: headers)
            .sink { [weak self] _ in
                self?.actionCancellables.removeValue(forKey: key)
                self?.testingGroups.remove(provider)
                self?.update(server)
            } receiveValue: { _ in }
    }

    public func updateProvider(_ server: Server, _ provider: String) {
        guard let encodedURL = provider.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else {
            return
        }
        updatingProviders.insert(provider)
        let url = "\(baseURL(for: server))/providers/proxies/\(encodedURL)"
        let headers = authHeaders(for: server)
        let key = "updateProvider:\(provider)"
        actionCancellables[key]?.cancel()
        actionCancellables[key] = NetworkManager.shared.putData(url: url, type: String.self, body: nil, headers: headers)
            .sink { [weak self] _ in
                self?.actionCancellables.removeValue(forKey: key)
                self?.updatingProviders.remove(provider)
                self?.update(server)
            } receiveValue: { _ in }
    }
}

#if DEBUG
var previewProxyData: ProxiesData = getLocalData("proxies")
#endif
