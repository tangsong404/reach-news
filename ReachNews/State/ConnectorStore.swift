import Foundation
import Observation

// MARK: - 连接器与当前用户的连接状态
//
// 所有状态都以当前登录用户为准；身份变化时由 AppEnvironment 调用 reset()。
// 凭据值只写，不在本存储、视图或任何缓存中出现。

@MainActor
@Observable
final class ConnectorStore {
    private(set) var connectors: [Connector] = []
    private(set) var isLoading = false
    private(set) var error: APIError?

    private(set) var detail: ConnectorCredentials?
    private(set) var isLoadingDetail = false
    private(set) var detailError: APIError?

    private(set) var isSaving = false
    private(set) var saveError: APIError?
    private(set) var isUnbinding = false
    private(set) var unbindError: APIError?

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored var onUnauthorized: (() -> Void)?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var detailGeneration = 0

    init(client: APIClient) {
        self.client = client
    }

    /// 登出、切换账号或重新登录时丢弃全部连接状态缓存。
    func reset() {
        generation += 1
        detailGeneration += 1
        connectors = []
        isLoading = false
        error = nil
        detail = nil
        isLoadingDetail = false
        detailError = nil
        isSaving = false
        saveError = nil
        isUnbinding = false
        unbindError = nil
    }

    func clearSaveError() {
        saveError = nil
    }

    func clearUnbindError() {
        unbindError = nil
    }

    func clearDetailError() {
        detailError = nil
    }

    func connector(id: String) -> Connector? {
        connectors.first { $0.id == id }
    }

    /// 频道当前选择的连接器中，有 keys 且未全部连接的那些。
    func unconfiguredConnectors(for ids: [String]) -> [Connector] {
        ids.compactMap { connector(id: $0) }.filter(\.requiresConnection)
    }

    func load() async {
        guard !isLoading else { return }
        let requestGeneration = generation
        isLoading = true
        error = nil
        defer {
            if requestGeneration == generation { isLoading = false }
        }
        do {
            let loaded = try await client.connectors()
            guard requestGeneration == generation else { return }
            connectors = loaded
        } catch {
            guard requestGeneration == generation else { return }
            let normalized = normalize(error)
            record(normalized)
            guard requestGeneration == generation else { return }
            self.error = normalized
        }
    }

    func loadDetail(id: String) async {
        let requestGeneration = generation
        detailGeneration += 1
        let requestDetailGeneration = detailGeneration
        isLoadingDetail = true
        detailError = nil
        defer {
            if requestGeneration == generation,
               requestDetailGeneration == detailGeneration {
                isLoadingDetail = false
            }
        }
        do {
            let loaded = try await client.connectorCredentials(id: id)
            guard requestGeneration == generation,
                  requestDetailGeneration == detailGeneration else { return }
            detail = loaded
            if let index = connectors.firstIndex(where: { $0.id == id }) {
                connectors[index].keys = loaded.keys
                connectors[index].connected = loaded.connected
            }
        } catch {
            guard requestGeneration == generation,
                  requestDetailGeneration == detailGeneration else { return }
            let normalized = normalize(error)
            record(normalized)
            guard requestGeneration == generation,
                  requestDetailGeneration == detailGeneration else { return }
            detailError = normalized
            if normalized.isConnectorUnavailable {
                connectors.removeAll { $0.id == id }
                detail = nil
            } else if shouldRefresh(normalized) {
                await load()
            }
        }
    }

    @discardableResult
    func saveCredential(connectorID: String, key: String, value: String) async -> Bool {
        guard !isSaving else { return false }
        let requestGeneration = generation
        isSaving = true
        saveError = nil
        defer {
            if requestGeneration == generation { isSaving = false }
        }
        do {
            let result = try await client.updateConnectorCredential(id: connectorID, key: key, value: value)
            guard requestGeneration == generation else { return false }
            applyKey(connectorID: connectorID, key: key, configured: result.configured)
            await load()
            if detail?.id == connectorID { await loadDetail(id: connectorID) }
            return requestGeneration == generation
        } catch {
            guard requestGeneration == generation else { return false }
            let normalized = normalize(error)
            record(normalized)
            guard requestGeneration == generation else { return false }
            saveError = normalized
            await handleMutationError(normalized, connectorID: connectorID)
            return false
        }
    }

    @discardableResult
    func unbindCredential(connectorID: String, key: String) async -> Bool {
        guard !isUnbinding else { return false }
        let requestGeneration = generation
        isUnbinding = true
        unbindError = nil
        defer {
            if requestGeneration == generation { isUnbinding = false }
        }
        do {
            let result = try await client.deleteConnectorCredential(id: connectorID, key: key)
            guard requestGeneration == generation else { return false }
            applyKey(connectorID: connectorID, key: key, configured: result.configured)
            await load()
            if detail?.id == connectorID { await loadDetail(id: connectorID) }
            return requestGeneration == generation
        } catch {
            guard requestGeneration == generation else { return false }
            let normalized = normalize(error)
            record(normalized)
            guard requestGeneration == generation else { return false }
            unbindError = normalized
            await handleMutationError(normalized, connectorID: connectorID)
            return false
        }
    }

    private func applyKey(connectorID: String, key: String, configured: Bool) {
        if let index = connectors.firstIndex(where: { $0.id == connectorID }),
           let keyIndex = connectors[index].keys.firstIndex(where: { $0.key == key }) {
            connectors[index].keys[keyIndex].configured = configured
            connectors[index].connected = connectors[index].keys.isEmpty
                || connectors[index].keys.allSatisfy(\.configured)
        }
        if var current = detail, current.id == connectorID,
           let keyIndex = current.keys.firstIndex(where: { $0.key == key }) {
            current.keys[keyIndex].configured = configured
            detail = current
        }
    }

    private func handleMutationError(_ error: APIError, connectorID: String) async {
        if error == .unauthorized {
            return
        }
        guard let code = error.errorCode else { return }
        switch code {
        case .invalidCredential:
            return // 保留用户输入，等待修正。
        case .credentialNotPermitted, .invalidCredentialKey:
            await load()
            if detail?.id == connectorID { await loadDetail(id: connectorID) }
        case .skillDisabled, .skillDeleted, .collectorRoleRequired, .shellEntrypointRequired,
             .collectorUnavailable, .skillApprovalRequired:
            detailError = error
            await load()
        case .skillNotFound, .notFound:
            detailError = error
            connectors.removeAll { $0.id == connectorID }
            if detail?.id == connectorID { detail = nil }
        default:
            return
        }
    }

    private func shouldRefresh(_ error: APIError) -> Bool {
        guard let code = error.errorCode else { return false }
        switch code {
        case .credentialNotPermitted, .invalidCredentialKey, .skillDisabled, .skillDeleted,
             .collectorRoleRequired, .shellEntrypointRequired, .collectorUnavailable,
             .skillApprovalRequired:
            return true
        default:
            return false
        }
    }

    private func normalize(_ error: Error) -> APIError {
        (error as? APIError) ?? .transport(error.localizedDescription)
    }

    private func record(_ error: APIError) {
        if error == .unauthorized {
            reset()
            onUnauthorized?()
        }
    }
}

extension APIError {
    var isConnectorUnavailable: Bool {
        self == .notFound || errorCode == .skillNotFound
    }

    var blocksConnectorEntry: Bool {
        guard let code = errorCode else { return false }
        switch code {
        case .skillDisabled, .skillDeleted, .collectorRoleRequired, .shellEntrypointRequired,
             .collectorUnavailable, .skillApprovalRequired:
            return true
        default:
            return false
        }
    }
}
