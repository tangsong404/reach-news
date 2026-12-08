import Foundation
import Observation

/// Loads only IDs explicitly attributed to this connector by this brief's sections.
@MainActor
@Observable
final class BriefConnectorLinksStore {
    private(set) var materials: [String: Material] = [:]
    private(set) var loadingIDs: Set<String> = []
    private(set) var failedIDs: Set<String> = []
    let brief: Brief
    @ObservationIgnored private let client: APIClient

    init(brief: Brief, client: APIClient) {
        self.brief = brief
        self.client = client
    }

    func load(connectorID: String) async {
        for id in brief.materialIDs(connectorID: connectorID) {
            guard !Task.isCancelled else { return }
            guard materials[id] == nil, !failedIDs.contains(id) else { continue }
            await loadOne(id)
        }
    }

    func retry(id: String, connectorID: String) async {
        guard brief.materialIDs(connectorID: connectorID).contains(id) else { return }
        await loadOne(id)
    }

    private func loadOne(_ id: String) async {
        guard !loadingIDs.contains(id) else { return }
        loadingIDs.insert(id)
        defer { loadingIDs.remove(id) }
        do {
            let item = try await client.material(briefID: brief.id, materialID: id)
            guard item.id == id, ["http", "https"].contains(item.url.scheme?.lowercased() ?? ""),
                  item.url.host != nil, item.url.user == nil, item.url.password == nil else {
                failedIDs.insert(id)
                return
            }
            materials[id] = item
            failedIDs.remove(id)
        } catch {
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled { return }
            failedIDs.insert(id)
        }
    }
}
