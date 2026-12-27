import Foundation
import Combine
import SwiftUI

struct ProviderRuleItemData: Codable, Identifiable {
    var id: String { name }
    var behavior: String
    var format: String
    var name: String
    var ruleCount: Int
    var type: String
    var vehicleType: String
    var updatedAt: String?
    var updatedAtDate: Date?
    var updatedAtStr: String?
}

struct ProviderRuleData: Codable {
    var items: [ProviderRuleItemData]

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
        items = []
        for key in container.allKeys {
            var decodedObject = try container.decode(ProviderRuleItemData.self, forKey: DynamicCodingKeys(stringValue: key.stringValue)!)
            if let updateAt = decodedObject.updatedAt,
               let parsed = ProxyDateParser.parse(updateAt) {
                decodedObject.updatedAtDate = parsed
                decodedObject.updatedAtStr = DateFormatter.localizedString(from: parsed, dateStyle: .medium, timeStyle: .short)
            }
            self.items.append(decodedObject)
        }
    }
}

struct RuleProviderData: Codable {
    var providers: ProviderRuleData
}

struct ProviderItemData: Codable {
    var name: String
    var proxies: [ProxyItemData]
    var type: String
    var vehicleType: String
    var updatedAt: String?
}

struct ProviderData: Codable {
    var items: [ProviderItemData]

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
        items = []
        for key in container.allKeys {
            let decodedObject = try container.decode(ProviderItemData.self, forKey: DynamicCodingKeys(stringValue: key.stringValue)!)
            self.items.append(decodedObject)
        }
    }
}

struct ProxyProviderData: Codable {
    var providers: ProviderData
}

class ProviderModel: ObservableObject {
    private var currentServer: Server? = nil
    @Published var updatingProviders: Set<String> = []
    @Published var providerRuleData: RuleProviderData = {
        var data: RuleProviderData? = nil
        do {
            data = try JSONDecoder().decode(RuleProviderData.self, from: "{\"providers\":{}}".data(using: .utf8)!)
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

    private var fetchCancellable: AnyCancellable? = nil
    private var updateCancellables: [String: AnyCancellable] = [:]

    func loadProviderRule(_ server: Server) {
        currentServer = server
        let url = "\(server.https ? "https" : "http")://\(server.host):\(server.port)/providers/rules"
        var headers: [String: String] = [:]
        if let secret = server.secret, !secret.isEmpty {
            headers["Authorization"] = "Bearer \(secret)"
        }
        fetchCancellable = NetworkManager.shared.getData(url: url, type: RuleProviderData.self, headers: headers)
            .sink { completion in
                switch completion {
                case .failure(let err):
                    print("error fetch from \(url) : \(err.localizedDescription)")
                case .finished:
                    break
                }
            } receiveValue: { [weak self] data in
                withAnimation(.easeInOut(duration: 0.2)) {
                    self?.providerRuleData = data
                }
            }
    }

    func updateProviderRule(_ server: Server) {
        currentServer = server
        loadProviderRule(server)
    }

    public func updateProvider(_ server: Server, _ provider: String) {
        guard let encodedURL = provider.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) else {
            return
        }
        updatingProviders.insert(provider)
        let url = "\(server.https ? "https" : "http")://\(server.host):\(server.port)/providers/rules/\(encodedURL)"
        var headers: [String: String] = [:]
        if let secret = server.secret, !secret.isEmpty {
            headers["Authorization"] = "Bearer \(secret)"
        }
        updateCancellables[provider]?.cancel()
        updateCancellables[provider] = NetworkManager.shared.putData(url: url, type: String.self, body: nil, headers: headers)
            .sink { [weak self] _ in
                self?.updateCancellables.removeValue(forKey: provider)
                self?.updatingProviders.remove(provider)
                self?.loadProviderRule(server)
            } receiveValue: { _ in }
    }
}
