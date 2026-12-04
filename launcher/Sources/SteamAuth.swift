import AppKit
import Foundation
import Network

final class SteamAuth: ObservableObject {
    enum Phase: Equatable {
        case idle
        case waiting
        case verifying
        case signedIn
        case failed(String)
    }

    @Published var phase: Phase = .idle
    @Published var steamID: String = ""
    @Published var playerName: String = ""
    @Published var ownsGame: Bool? = nil
    @Published var ownership: SteamOwnershipState = .unavailable
    @Published var hint: String = ""
    @Published var apiKey: String = ""

    private var listener: NWListener?
    private var port: UInt16 = 0
    private var timeout: DispatchWorkItem?
    var signedIn: Bool { phase == .signedIn }
    var log: ((String) -> Void)?

    func signIn(apiKey: String) {
        self.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        phase = .waiting
        hint = ""
        timeout?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.phase == .waiting || self.phase == .verifying else { return }
            self.stopListener()
            self.phase = .failed("Steam sign-in timed out. Start it again when you are ready.")
        }
        timeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: work)
        do {
            let l = try NWListener(using: .tcp, on: .any)
            listener = l
            l.newConnectionHandler = { [weak self] conn in self?.handle(conn) }
            l.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    guard let raw = l.port?.rawValue else { return }
                    DispatchQueue.main.async {
                        self.port = raw
                        self.openBrowser()
                    }
                case .failed(let err):
                    DispatchQueue.main.async {
                        self.phase = .failed("Local callback failed: " + err.localizedDescription)
                    }
                default:
                    break
                }
            }
            l.start(queue: .global(qos: .userInitiated))
        } catch {
            phase = .failed("Could not listen on 127.0.0.1: " + error.localizedDescription)
        }
    }

    func signOut() {
        timeout?.cancel()
        stopListener()
        phase = .idle
        steamID = ""
        playerName = ""
        ownsGame = nil
        ownership = .unavailable
        hint = ""
    }

    private func openBrowser() {
        let realm = "http://127.0.0.1:" + String(port)
        var comps = URLComponents(string: "https://steamcommunity.com/openid/login")!
        comps.queryItems = [
            URLQueryItem(name: "openid.ns", value: "http://specs.openid.net/auth/2.0"),
            URLQueryItem(name: "openid.mode", value: "checkid_setup"),
            URLQueryItem(name: "openid.return_to", value: realm + "/openid/callback"),
            URLQueryItem(name: "openid.realm", value: realm),
            URLQueryItem(name: "openid.identity", value: "http://specs.openid.net/auth/2.0/identifier_select"),
            URLQueryItem(name: "openid.claimed_id", value: "http://specs.openid.net/auth/2.0/identifier_select")
        ]
        guard let url = comps.url else { return }
        log?("opening Steam sign-in in your browser")
        NSWorkspace.shared.open(url)
    }

    private func handle(_ conn: NWConnection) {
        conn.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            if case .ready = state {
                conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, _, _ in
                    guard let data, let text = String(data: data, encoding: .utf8) else {
                        conn.cancel()
                        return
                    }
                    self.respond(conn)
                    self.parseRequest(text)
                }
            } else if case .failed = state {
                conn.cancel()
            }
        }
        conn.start(queue: .global(qos: .userInitiated))
    }

    private func respond(_ conn: NWConnection) {
        let html = "<html><head><meta charset=\"utf-8\"><title>MacintoFH4</title></head>"
            + "<body style=\"font-family:-apple-system;background:#111;color:#eee;padding:48px\">"
            + "<h2>Signed in.</h2><p>You can close this tab and return to MacintoFH4.</p></body></html>"
        let body = html.data(using: .utf8) ?? Data()
        var head = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\n"
        head += "Content-Length: " + String(body.count) + "\r\nConnection: close\r\n\r\n"
        var out = head.data(using: .utf8) ?? Data()
        out.append(body)
        conn.send(content: out, completion: .contentProcessed { _ in conn.cancel() })
    }

    private func parseRequest(_ text: String) {
        timeout?.cancel()
        guard let line = text.components(separatedBy: "\r\n").first else { return }
        let parts = line.components(separatedBy: " ")
        guard parts.count >= 2 else { return }
        let target = parts[1]
        guard let qIndex = target.firstIndex(of: "?") else { return }
        let query = String(target[target.index(after: qIndex)...])
        var params: [String: String] = [:]
        for pair in query.components(separatedBy: "&") {
            let kv = pair.components(separatedBy: "=")
            if kv.count == 2,
               let k = kv[0].removingPercentEncoding,
               let v = kv[1].removingPercentEncoding {
                params[k] = v
            }
        }
        stopListener()
        DispatchQueue.main.async { self.phase = .verifying }
        verify(params)
    }

    private func stopListener() {
        listener?.cancel()
        listener = nil
    }

    private func verify(_ params: [String: String]) {
        guard params["openid.mode"] == "id_res" else {
            DispatchQueue.main.async { self.phase = .failed("Steam did not return a sign-in response.") }
            return
        }
        var items: [URLQueryItem] = []
        for (k, v) in params where k.hasPrefix("openid.") && k != "openid.mode" {
            items.append(URLQueryItem(name: k, value: v))
        }
        items.append(URLQueryItem(name: "openid.mode", value: "check_authentication"))

        var body = items.map { item -> String in
            let k = item.name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? item.name
            let v = (item.value ?? "").addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
            return k + "=" + v
        }.joined(separator: "&")

        var req = URLRequest(url: URL(string: "https://steamcommunity.com/openid/login")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = body.data(using: .utf8)
        body = ""

        URLSession.shared.dataTask(with: req) { [weak self] data, _, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async { self.phase = .failed("Verification failed: " + error.localizedDescription) }
                return
            }
            let text = String(data: data ?? Data(), encoding: .utf8) ?? ""
            guard text.contains("is_valid:true") else {
                DispatchQueue.main.async { self.phase = .failed("Steam rejected the sign-in response.") }
                return
            }
            let claimed = params["openid.claimed_id"] ?? ""
            let id = claimed.components(separatedBy: "/").last ?? ""
            guard id.count > 10 else {
                DispatchQueue.main.async { self.phase = .failed("Steam returned an unexpected account id.") }
                return
            }
            self.log?("Steam id " + id + " verified")
            DispatchQueue.main.async {
                self.steamID = id
                self.phase = .signedIn
            }
            self.checkOwnership(steamID: id)
        }.resume()
    }

    func refreshOwnership() {
        guard !steamID.isEmpty else { return }
        checkOwnership(steamID: steamID)
    }

    func applyAPIKey() {
        apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if apiKey.isEmpty {
            hint = "Paste a key from steamcommunity.com/dev/apikey, or leave it empty to use your public profile."
            return
        }
        refreshOwnership()
    }

    private func checkOwnership(steamID: String) {
        if !apiKey.isEmpty {
            var req = URLRequest(url: URL(string: "https://api.steampowered.com/IPlayerService/GetOwnedGames/v1/")!)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.timeoutInterval = 20
            var form = URLComponents()
            form.queryItems = [URLQueryItem(name: "key", value: apiKey),
                               URLQueryItem(name: "steamid", value: steamID),
                               URLQueryItem(name: "include_appinfo", value: "0"),
                               URLQueryItem(name: "include_played_free_games", value: "1")]
            req.httpBody = form.percentEncodedQuery?.data(using: .utf8)
            URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
                guard let self else { return }
                let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
                var hasGameList = false
                var hasGame = false
                if let data,
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let responseObject = obj["response"] as? [String: Any],
                   let games = responseObject["games"] as? [[String: Any]] {
                    hasGameList = true
                    hasGame = games.contains { ($0["appid"] as? Int) == 1293830 }
                }
                let state = SteamOwnershipState.fromOwnedGames(statusCode: statusCode, error: error, hasGameList: hasGameList, hasGame: hasGame)
                DispatchQueue.main.async {
                    self.applyOwnershipState(state, apiKeyRejected: statusCode == 401 || statusCode == 403)
                }
            }.resume()
            return
        }

        let url = "https://steamcommunity.com/profiles/" + steamID + "/games?tab=all&xml=1"
        var req = URLRequest(url: URL(string: url)!)
        req.timeoutInterval = 20
        URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
            guard let self else { return }
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            let text = String(data: data ?? Data(), encoding: .utf8)
            let name = Self.name(from: text ?? "")
            let state = SteamOwnershipState.fromPublicProfile(xml: text, statusCode: statusCode, error: error)
            DispatchQueue.main.async {
                if !name.isEmpty { self.playerName = name }
                self.applyOwnershipState(state, apiKeyRejected: false)
            }
        }.resume()
    }

    private func applyOwnershipState(_ state: SteamOwnershipState, apiKeyRejected: Bool) {
        ownership = state
        switch state {
        case .owned:
            ownsGame = true
            hint = ""
        case .notListed:
            ownsGame = false
            hint = "Forza Horizon 4 was not found in this account's public Steam game list. If your profile is private, paste a Steam Web API key."
        case .privateProfile:
            ownsGame = nil
            hint = "Your Steam game details are private. Steam verifies ownership when the game starts, or paste a Steam Web API key."
        case .unavailable:
            ownsGame = nil
            if apiKeyRejected {
                hint = "Steam rejected the API key. Create a new one at steamcommunity.com/dev/apikey."
            } else {
                hint = "Could not verify ownership right now. Steam verifies ownership when the game starts, or try again later."
            }
        }
    }

    private static func name(from xml: String) -> String {
        guard let start = xml.range(of: "<steamID><![CDATA[") else { return "" }
        guard let end = xml.range(of: "]]></steamID>", range: start.upperBound..<xml.endIndex) else { return "" }
        return String(xml[start.upperBound..<end.lowerBound])
    }
}
