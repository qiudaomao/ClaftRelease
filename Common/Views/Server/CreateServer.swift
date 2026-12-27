//
//  CreateServer.swift
//  claft
//
//  Created by zfu on 2021/12/1.
//

import SwiftUI
import Combine

enum CreateServerFocus: Int, Hashable {
    case host = 0
    case port = 1
    case secret = 2
}

struct CreateServer: View {
    @Environment(\.presentationMode) var presentationMode: Binding<PresentationMode>
    @EnvironmentObject var serverModel: ServerModel
    @State private var host: String = ""
    @State private var port: String = "9090"
    @State private var secret: String = ""
    @State private var https: Bool = false
    @FocusState private var focusedField: CreateServerFocus?

    private var canSave: Bool {
        !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !port.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func saveServer() {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPort = port.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty, !trimmedPort.isEmpty else { return }

        let server = Server(
            id: UUID(),
            host: trimmedHost,
            port: trimmedPort,
            secret: trimmedSecret.isEmpty ? nil : trimmedSecret,
            https: https
        )
        serverModel.servers.append(server)
        let newIndex = serverModel.servers.count - 1
        serverModel.connectServer(newIndex)
        if serverModel.currentServer == nil {
            serverModel.changeCurrentServer(newIndex)
        }
        serverModel.saveServers()
        presentationMode.wrappedValue.dismiss()
    }

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            HStack {
                Button("Cancel".localized) {
                    presentationMode.wrappedValue.dismiss()
                }
                Spacer()
                Text("New Server".localized)
                    .font(.headline)
                Spacer()
                Button("Save".localized) {
                    saveServer()
                }
                .disabled(!canSave)
                .keyboardShortcut(.defaultAction)
            }
            .padding()

            Divider()

            Form {
                TextField("Host".localized, text: $host, prompt: Text("Domain or IP".localized))
                    .disableAutocorrection(true)
                    .focused($focusedField, equals: .host)
                    .onSubmit { focusedField = .port }

                TextField("Port".localized, text: $port, prompt: Text("9090"))
                    .disableAutocorrection(true)
                    .focused($focusedField, equals: .port)
                    .onSubmit { focusedField = .secret }

                SecureField("Secret".localized, text: $secret, prompt: Text("Optional".localized))
                    .disableAutocorrection(true)
                    .focused($focusedField, equals: .secret)
                    .onSubmit { saveServer() }

                Toggle("HTTPS", isOn: $https)
            }
            .padding(20)
        }
        .onAppear {
            focusedField = .host
        }
        #else
        NavigationView {
            Form {
                Section(header: Text("Connection".localized)) {
                    HStack(spacing: 12) {
                        Image(systemName: "network")
                            .foregroundColor(.accentColor)
                            .frame(width: 22)
                        Text("Host".localized)
                            .frame(width: 64, alignment: .leading)
                        TextField("Domain or IP".localized, text: $host)
                            #if os(iOS)
                            .keyboardType(.URL)
                            .autocapitalization(.none)
                            #endif
                            .disableAutocorrection(true)
                            .focused($focusedField, equals: .host)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .port }
                    }

                    HStack(spacing: 12) {
                        Image(systemName: "bolt.horizontal.circle")
                            .foregroundColor(.accentColor)
                            .frame(width: 22)
                        Text("Port".localized)
                            .frame(width: 64, alignment: .leading)
                        TextField("9090", text: $port)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .disableAutocorrection(true)
                            .focused($focusedField, equals: .port)
                            .submitLabel(.next)
                            .onSubmit { focusedField = .secret }
                    }
                }

                Section(header: Text("Security".localized)) {
                    HStack(spacing: 12) {
                        Image(systemName: "key.fill")
                            .foregroundColor(.secondary)
                            .frame(width: 22)
                        Text("Secret".localized)
                            .frame(width: 64, alignment: .leading)
                        SecureField("Optional".localized, text: $secret)
                            #if os(iOS)
                            .autocapitalization(.none)
                            #endif
                            .disableAutocorrection(true)
                            .focused($focusedField, equals: .secret)
                            .submitLabel(.done)
                            .onSubmit { saveServer() }
                    }

                    Toggle(isOn: $https) {
                        HStack(spacing: 12) {
                            Image(systemName: https ? "lock.fill" : "lock")
                                .foregroundColor(https ? .green : .secondary)
                                .frame(width: 22)
                            Text("HTTPS")
                        }
                    }
                }
            }
            .navigationTitle("New Server".localized)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel".localized) {
                        presentationMode.wrappedValue.dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save".localized) {
                        saveServer()
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .disabled(!canSave)
                }
            }
            #endif
        }
        #if os(iOS)
        .navigationViewStyle(StackNavigationViewStyle())
        #endif
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                focusedField = .host
            }
        }
        #endif
    }
}

#if DEBUG
struct CreateServer_Previews: PreviewProvider {
    static var previews: some View {
        CreateServer()
            .environmentObject(ServerModel())
    }
}
#endif
