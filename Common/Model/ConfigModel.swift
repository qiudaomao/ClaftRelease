//
//  ConfigModel.swift
//  claft
//
//  Created by zfu on 2021/12/2.
//

import Foundation
import Combine

struct ConfigData: Decodable {
    var allowLan: Bool?
    var authentication: [String]?
    var bindAddress: String?
    var ipv6: Bool?
    var logLevel: String?
    var mode: String?
    var httpPort: Int?
    var mixedPort: Int?
    var port: Int?
    var redirPort: Int?
    var socksPort: Int?
    var tproxyPort: Int?

    enum CodingKeys: String, CodingKey {
        case allowLan = "allow-lan"
        case authentication = "authentication"
        case bindAddress = "bind-address"
        case ipv6 = "ipv6"
        case logLevel = "log-level"
        case httpPort = "http-port"
        case mixedPort = "mixed-port"
        case mode = "mode"
        case port = "port"
        case redirPort = "redir-port"
        case socksPort = "socks-port"
        case tproxyPort = "tproxy-port"
    }
}

struct AllowLanConfig: Codable {
    var allowLan: Bool = false
    enum CodingKeys: String, CodingKey {
        case allowLan = "allow-lan"
    }
}

struct IPv6Config: Codable {
    var ipv6: Bool = false
}

struct ModeConfig: Codable {
    var mode: String = "rule"
}

struct LogLevelConfig: Codable {
    var logLevel: String = "info"
    enum CodingKeys: String, CodingKey {
        case logLevel = "log-level"
    }
}

enum PatchConfigType {
    case allowLan
    case mode
    case logLevel
}

struct ConfigDataModel: Equatable {
    var allowLan: Bool = false
    var authentication: [String] = []
    var bindAddress: String = ""
    var ipv6: Bool = false
    var logLevel: Int = 0
    var httpPort: String = ""
    var mixedPort: String = ""
    var mode: Int = 0
    var port: String = ""
    var redirPort: String = ""
    var socksPort: String = ""
    var tproxyPort: String = ""
    var testURL: String = "http://www.gstatic.com/generate_204"
    var initialized: Bool = false
}

class ConfigModel: ObservableObject {
    @Published var configData: ConfigDataModel = ConfigDataModel()
    @Published var isLoading: Bool = false
    @Published var loadError: String? = nil
    @Published var allowLan: Bool = false
    var finishInit: Bool = false

    private var fetchCancellable: AnyCancellable? = nil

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

    private static func mapConfig(_ config: ConfigData) -> ConfigDataModel {
        var model = ConfigDataModel()
        model.allowLan = config.allowLan ?? false
        model.authentication = config.authentication ?? []
        model.bindAddress = config.bindAddress ?? ""
        model.ipv6 = config.ipv6 ?? false

        if let mode = config.mode?.lowercased() {
            switch mode {
            case "global": model.mode = 0
            case "rule": model.mode = 1
            case "script": model.mode = 2
            case "direct": model.mode = 3
            default: model.mode = 1
            }
        }

        if let logLevel = config.logLevel?.lowercased() {
            switch logLevel {
            case "info": model.logLevel = 0
            case "warning": model.logLevel = 1
            case "error": model.logLevel = 2
            case "debug": model.logLevel = 3
            case "silent": model.logLevel = 4
            default: model.logLevel = 0
            }
        }

        func formatPort(_ value: Int?) -> String {
            if let value = value, value > 0 {
                return "\(value)"
            }
            return "NA".localized
        }

        model.httpPort = formatPort(config.httpPort)
        model.mixedPort = formatPort(config.mixedPort)
        model.port = formatPort(config.port)
        model.redirPort = formatPort(config.redirPort)
        model.socksPort = formatPort(config.socksPort)
        model.tproxyPort = formatPort(config.tproxyPort)
        model.initialized = true
        return model
    }

    func getDataFromServer(_ server: Server) {
        let url = "\(baseURL(for: server))/configs"
        finishInit = false
        isLoading = !configData.initialized
        loadError = nil
        let headers = authHeaders(for: server)
        fetchCancellable = NetworkManager.shared.getData(url: url, type: ConfigData.self, headers: headers)
            .sink { [weak self] completion in
                self?.isLoading = false
                if case .failure(let err) = completion {
                    print("error fetch from \(url) : \(err.localizedDescription)")
                    self?.loadError = err.localizedDescription
                }
            } receiveValue: { [weak self] config in
                self?.finishInit = true
                self?.loadError = nil
                self?.configData = Self.mapConfig(config)
            }
    }

    @MainActor
    func refresh(_ server: Server) async {
        let url = "\(baseURL(for: server))/configs"
        let headers = authHeaders(for: server)
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var resumed = false
            self.fetchCancellable = NetworkManager.shared.getData(url: url, type: ConfigData.self, headers: headers)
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
                } receiveValue: { [weak self] config in
                    self?.finishInit = true
                    self?.configData = Self.mapConfig(config)
                }
        }
    }

    func patchData<T: Encodable>(server: Server, value: T) -> Future<String?, Error>? {
        let url = "\(baseURL(for: server))/configs"
        let headers = authHeaders(for: server)
        return NetworkManager.shared.patchData(url: url, type: T.self, body: value, headers: headers)
    }
}
