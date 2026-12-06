import PlayerzAPI

/// Where the person stands with one player in «Близък кръг».
enum CircleState: Equatable {
    case none
    case member
    /// The person asked; the request's id cancels it.
    case requested(String)
    /// The player asked; the request's id answers it.
    case incoming(String)

    init(_ wire: Components.Schemas.CircleState?) {
        switch (wire?.state, wire?.requestId) {
        case ("MEMBER", _): self = .member
        case let ("REQUESTED", id?): self = .requested(id)
        case let ("INCOMING", id?): self = .incoming(id)
        // NONE, and a state a newer server adds: the card offers to ask.
        default: self = .none
        }
    }
}
