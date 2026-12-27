//
//  RuleModel.swift
//  claft
//
//  Created by zfu on 2022/3/1.
//

import Foundation
import Combine
import SwiftUI

struct RuleData: Codable, Hashable {
    var payload: String = ""
    var proxy: String = ""
    var type: String = ""
}

struct Rule: Codable, Hashable {
    var rules: [RuleData] = []
}

struct RuleItem: Identifiable {
    var id: UUID { uuid }
    var payload: String = ""
    var proxy: String = ""
    var type: String = ""
    var uuid: UUID = UUID()
}

class RuleModel: ObservableObject {
    @Published var rules: [RuleItem] = []
    @Published var ruleProviderData: RuleProviderData? = nil
    @Published var isLoading: Bool = false
    @Published var updatingProviders: Set<String> = []

    private var providerModel = ProviderModel()
    private var cancellables = Set<AnyCancellable>()
    private var fetchCancellable: AnyCancellable? = nil

    init() {
        providerModel.$providerRuleData
            .sink { [weak self] data in
                self?.ruleProviderData = data
            }
            .store(in: &cancellables)

        providerModel.$updatingProviders
            .sink { [weak self] updating in
                self?.updatingProviders = updating
            }
            .store(in: &cancellables)
    }

    func loadRule(_ server: Server) {
        isLoading = rules.isEmpty
        let url = "\(server.https ? "https" : "http")://\(server.host):\(server.port)/rules"
        var headers: [String: String] = [:]
        if let secret = server.secret, !secret.isEmpty {
            headers["Authorization"] = "Bearer \(secret)"
        }
        fetchCancellable = NetworkManager.shared.getData(url: url, type: Rule.self, headers: headers)
            .sink { [weak self] completion in
                self?.isLoading = false
                if case .failure(let err) = completion {
                    print("error fetch from \(url) : \(err.localizedDescription)")
                }
            } receiveValue: { [weak self] rule in
                self?.rules = rule.rules.map { item in
                    RuleItem(payload: item.payload, proxy: item.proxy, type: item.type, uuid: UUID())
                }
            }
        providerModel.updateProviderRule(server)
    }

    @MainActor
    func refresh(_ server: Server) async {
        let url = "\(server.https ? "https" : "http")://\(server.host):\(server.port)/rules"
        var headers: [String: String] = [:]
        if let secret = server.secret, !secret.isEmpty {
            headers["Authorization"] = "Bearer \(secret)"
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var resumed = false
            self.fetchCancellable = NetworkManager.shared.getData(url: url, type: Rule.self, headers: headers)
                .sink { [weak self] _ in
                    self?.isLoading = false
                    if !resumed {
                        resumed = true
                        continuation.resume()
                    }
                } receiveValue: { [weak self] rule in
                    self?.rules = rule.rules.map { item in
                        RuleItem(payload: item.payload, proxy: item.proxy, type: item.type, uuid: UUID())
                    }
                }
            self.providerModel.updateProviderRule(server)
        }
    }

    func updateRuleProvider(_ server: Server, _ provider: String) {
        providerModel.updateProvider(server, provider)
    }
}
