import PlayerzAPI

extension Components.Schemas.TeamPlayer: @retroactive Identifiable {
    public var id: String { memberId }
}

extension Components.Schemas.TeamPosition: @retroactive Identifiable {
    public var id: Int { index }
}
