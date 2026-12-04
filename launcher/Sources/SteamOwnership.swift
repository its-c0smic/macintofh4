import Foundation

/// What the launcher knows about Steam ownership after a check.
///
/// The states are deliberately distinct: a missing game in a public game list
/// is not the same as a failed request, and neither is the same as a private
/// profile. Steam applies the real ownership check when the game starts, so
/// these states describe what the launcher could confirm, not a licence
/// decision.
enum SteamOwnershipState: Equatable {
    /// The account lists Forza Horizon 4 (app 1293830).
    case owned
    /// A list was read and the game is not in it.
    case notListed
    /// The game list is private, so nothing can be read.
    case privateProfile
    /// The check could not be completed.
    case unavailable

    /// Classifies a response from the public Steam profile game list.
    static func fromPublicProfile(xml: String?, statusCode: Int, error: Error?) -> SteamOwnershipState {
        if error != nil || statusCode < 200 || statusCode >= 300 {
            return .unavailable
        }
        guard let xml, !xml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .unavailable
        }
        let lower = xml.lowercased()
        // Steam answers with an HTML error page when the request is refused.
        if lower.contains("<html") || !lower.contains("gameslist") {
            return .unavailable
        }
        if lower.contains("<privacystate>private</privacystate>")
            || lower.contains("<privacystate>friendsonly</privacystate>") {
            return .privateProfile
        }
        return xml.contains("<appID>1293830</appID>") ? .owned : .notListed
    }

    /// Classifies a response from the Steam Web API owned-games call.
    static func fromOwnedGames(statusCode: Int, error: Error?, hasGameList: Bool, hasGame: Bool) -> SteamOwnershipState {
        if error != nil || statusCode < 200 || statusCode >= 300 {
            return .unavailable
        }
        // Without a readable game list there is nothing to conclude.
        guard hasGameList else { return .unavailable }
        return hasGame ? .owned : .notListed
    }
}
