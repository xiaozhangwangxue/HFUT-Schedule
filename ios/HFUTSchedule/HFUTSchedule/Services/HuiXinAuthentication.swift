import Foundation

/// HuiXin 2.3.31 (upstream 4.22.1): map each PIN digit through the
/// server's fresh keyboard, then bind it to that keyboard's UUID.
struct HuiXinSecureKeyboard: Decodable {
    let numberKeyboard: String
    let uuid: String

    func encodedPassword(_ password: String) throws -> String {
        let keyboard = Array(numberKeyboard)
        guard keyboard.count == 10, !uuid.isEmpty,
              password.utf8.count == 6, password.utf8.allSatisfy({ (48...57).contains($0) }) else {
            throw CampusServiceError.invalidData("一卡通安全键盘或六位数字密码无效，请重新登录")
        }
        return password.utf8.map { String(keyboard[Int($0 - 48)]) }.joined() + "$1$" + uuid
    }
}

struct HuiXinAuthentication {
    let session: URLSession

    func login(username: String, password: String) async throws -> String {
        let keyboardURL = URL(string: "http://121.251.19.62/berserker-secure/keyboard?order=0")!
        var keyboardRequest = URLRequest(url: keyboardURL)
        keyboardRequest.cachePolicy = .reloadIgnoringLocalCacheData
        let (keyboardData, keyboardResponse) = try await session.data(for: keyboardRequest)
        try Self.validate(keyboardResponse)
        struct Envelope: Decodable { let data: HuiXinSecureKeyboard }
        let keyboard = try JSONDecoder().decode(Envelope.self, from: keyboardData).data
        let encoded = try keyboard.encodedPassword(password)

        var request = URLRequest(url: URL(string: "http://121.251.19.62/berserker-auth/oauth/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("Basic " + Data("mobile_service_platform:mobile_service_platform_secret".utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
        request.httpBody = CampusServiceClient.formBody([
            ("username", username), ("password", encoded), ("grant_type", "password"), ("logintype", "snoNew")
        ])
        let (data, response) = try await session.data(for: request)
        try Self.validate(response)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = root["access_token"] as? String, !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CampusServiceError.invalidData("慧新易校登录失败，请核对一卡通六位数字密码")
        }
        return token
    }

    private static func validate(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw CampusServiceError.invalidResponse }
        if [400, 401, 403].contains(http.statusCode) {
            throw CampusServiceError.invalidData("慧新易校登录失败，请核对一卡通六位数字密码")
        }
        guard (200..<300).contains(http.statusCode) else { throw CampusServiceError.http(http.statusCode) }
    }
}

/// Focus can request card, electricity and two balances together. Share a
/// refresh so those requests do not consume several different login keyboards.
actor HuiXinTokenRefresh {
    private var pending: Task<String, Error>?
    func token(operation: @escaping @Sendable () async throws -> String) async throws -> String {
        if let pending { return try await pending.value }
        let task = Task { try await operation() }
        pending = task
        defer { pending = nil }
        return try await task.value
    }
}
