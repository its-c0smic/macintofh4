import Foundation

var checks = 0
var failures = 0

func check(_ condition: Bool, _ label: String) {
    checks += 1
    if condition {
        print("ok   \(label)")
    } else {
        failures += 1
        print("FAIL \(label)")
    }
}

func error(_ code: Int = -1) -> NSError {
    NSError(domain: "SteamOwnershipTests", code: code)
}

let publicProfile = "<gamesList><steamID>player</steamID><games></games></gamesList>"
let ownedProfile = "<gamesList><steamID>player</steamID><games><game><appID>1293830</appID></game></games></gamesList>"

check(
    SteamOwnershipState.fromPublicProfile(xml: publicProfile, statusCode: 200, error: nil) == .notListed,
    "public profile without FH4 is not an ownership confirmation"
)
check(
    SteamOwnershipState.fromPublicProfile(xml: ownedProfile, statusCode: 200, error: nil) == .owned,
    "public profile containing FH4 confirms ownership"
)
check(
    SteamOwnershipState.fromPublicProfile(
        xml: "<gamesList><privacyState>private</privacyState></gamesList>",
        statusCode: 200,
        error: nil
    ) == .privateProfile,
    "private profile is distinguished from a public profile without FH4"
)
check(
    SteamOwnershipState.fromPublicProfile(
        xml: "<gamesList><privacyState>friendsonly</privacyState></gamesList>",
        statusCode: 200,
        error: nil
    ) == .privateProfile,
    "friends-only game details are treated as private"
)
check(
    SteamOwnershipState.fromPublicProfile(xml: publicProfile, statusCode: 503, error: nil) == .unavailable,
    "HTTP failure is not reported as a public profile without FH4"
)
check(
    SteamOwnershipState.fromPublicProfile(xml: publicProfile, statusCode: 200, error: error()) == .unavailable,
    "network error is not reported as a public profile without FH4"
)
check(
    SteamOwnershipState.fromPublicProfile(xml: nil, statusCode: 200, error: nil) == .unavailable,
    "missing profile response is unavailable"
)
check(
    SteamOwnershipState.fromPublicProfile(xml: "<html>not a Steam profile</html>", statusCode: 200, error: nil) == .unavailable,
    "non-profile response is unavailable"
)
check(
    SteamOwnershipState.fromOwnedGames(statusCode: 200, error: nil, hasGameList: true, hasGame: true) == .owned,
    "Web API game list containing FH4 confirms ownership"
)
check(
    SteamOwnershipState.fromOwnedGames(statusCode: 200, error: nil, hasGameList: true, hasGame: false) == .notListed,
    "valid Web API game list without FH4 is not listed"
)
check(
    SteamOwnershipState.fromOwnedGames(statusCode: 403, error: nil, hasGameList: false, hasGame: false) == .unavailable,
    "rejected Web API response is unavailable"
)
check(
    SteamOwnershipState.fromOwnedGames(statusCode: 200, error: error(), hasGameList: false, hasGame: false) == .unavailable,
    "Web API network failure is unavailable"
)
check(
    SteamOwnershipState.fromOwnedGames(statusCode: 200, error: nil, hasGameList: false, hasGame: false) == .unavailable,
    "malformed Web API response is unavailable"
)

print("\n\(checks - failures)/\(checks) checks passed")
exit(failures == 0 ? 0 : 1)
