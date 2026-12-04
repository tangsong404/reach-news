import Foundation
import Observation

// MARK: - 日报详情
//
// 详情页按需拉素材（列表里不带正文），并记住每个素材的加载状态。
// content 只解析，永不渲染。

@MainActor
@Observable
final class BriefDetailStore {
    private(set) var brief: Brief

    @ObservationIgnored private let client: APIClient

    init(brief: Brief, client: APIClient) {
        self.brief = brief
        self.client = client
    }

    var channelID: String { brief.channelID }

}

// MARK: - 收藏
//
// 仅本机集合，不同步服务端。

@MainActor
@Observable
final class SavedStore {
    private(set) var savedIDs: Set<String>

    @ObservationIgnored private let storage: SavedBriefsStoring

    init(storage: SavedBriefsStoring) {
        self.storage = storage
        self.savedIDs = storage.savedBriefIDs
    }

    func isSaved(_ briefID: String) -> Bool {
        savedIDs.contains(briefID)
    }

    func toggle(_ briefID: String) {
        savedIDs = storage.toggle(briefID)
    }
}

// MARK: - 频道颜色（仅本机）

@MainActor
@Observable
final class ChannelColorStore {
    private(set) var assignments: [String: Int]

    @ObservationIgnored private let storage: ChannelColorStoring

    init(storage: ChannelColorStoring) {
        self.storage = storage
        self.assignments = storage.assignments
    }

    /// 本地设置的颜色索引；未设置时返回 nil，由视图回退到按 id 的稳定色。
    func colorIndex(for channelID: String) -> Int? {
        assignments[channelID]
    }

    /// 实际使用的索引（含回退），用于取色与展示当前选中项。
    func effectiveIndex(for channelID: String) -> Int {
        assignments[channelID] ?? ChannelTint.fallbackIndex(for: channelID)
    }

    /// 频道的显示色：订阅色（服务端）优先，其次本地色板，最后按 id 稳定回退。
    /// 订阅色是空字符串或不在色板内时按「未设置」处理，不显示空色点。
    func displayIndex(for channel: Channel) -> Int {
        if let index = ChannelTint.paletteIndex(for: channel.subscriptionColor) {
            return index
        }
        return effectiveIndex(for: channel.id)
    }

    func setColorIndex(_ index: Int, for channelID: String) {
        storage.setColorIndex(index, for: channelID)
        assignments = storage.assignments
    }

    /// 新建频道时挑一个当前用得最少的颜色。
    func suggestedIndex() -> Int {
        ChannelTint.leastUsedIndex(among: Array(assignments.values))
    }

    func forget(_ channelID: String) {
        storage.remove(channelID)
        assignments = storage.assignments
    }
}
