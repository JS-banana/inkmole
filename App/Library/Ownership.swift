import Foundation

nonisolated struct SpaceKey: Hashable, Sendable {
    let id: UUID
    let generation: UUID
}

/// A local owner. Neither a WebKit container nor a remote login is a profile ID.
nonisolated struct ProfileKey: Hashable, Sendable {
    let space: SpaceKey
    let id: UUID
    let site: Site
}

nonisolated enum RecordOrigin: Hashable, Sendable {
    /// The existing development table has no trustworthy account or route columns.
    case unlinked
    case account(ProfileKey, ConversationRoute)
}

nonisolated struct TurnReference: Hashable, Sendable {
    let conversation: ConversationKey
    let localID: String
}

nonisolated enum ReadScope: Equatable, Sendable {
    case unlinked
    case profiles(SpaceKey, [Site: ProfileKey])
    case locked

    func includes(_ key: ConversationKey) -> Bool {
        switch (self, key.origin) {
        case (.unlinked, .unlinked): true
        case let (.profiles(space, active), .account(owner, route)):
            owner.space == space && active[owner.site] == owner && key.site == owner.site.rawValue &&
            (route == .standard || owner.site == .chatGPT)
        default: false
        }
    }
}

/// Opaque synthetic identity evidence supplied by the host. Pages cannot construct it.
nonisolated struct AccountPrincipal: Equatable, Sendable {
    let subject: UUID
    let organization: UUID?
}

nonisolated struct AccountProfile: Equatable, Sendable {
    let key: ProfileKey
    let dataStoreID: UUID
    let principal: AccountPrincipal
}

nonisolated enum IdentityStatus: Equatable, Sendable {
    case verified, unknown, changed

    var explanation: String? {
        switch self {
        case .verified: nil
        case .unknown: "身份未确认。当前仅可浏览，未开启本地保存。"
        case .changed: "当前登录或组织与原档案不一致。已停止保存，请重新核实账号。"
        }
    }
}
