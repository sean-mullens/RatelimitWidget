import Foundation
import OSLog
import Shared

private let log = Logger(subsystem: "com.seanmullens.ratelimitwidget", category: "ClaudeUsage")

enum ClaudeUsageResult {
    case success(UsageData.ClaudeUsage)
    case failure(Error)
    case notAuthenticated
}

enum ClaudeUsageError: LocalizedError {
    case keychainAccessDenied
    case invalidToken
    case networkError(Error)
    case invalidResponse(String)
    case rateLimitExceeded
    case endpointChanged

    var errorDescription: String? {
        switch self {
        case .keychainAccessDenied: return "Keychain access denied for Claude Code token"
        case .invalidToken: return "Invalid Claude Code OAuth token"
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        case .invalidResponse(let detail): return "Invalid response from Anthropic API: \(detail)"
        case .rateLimitExceeded: return "Rate limited by Anthropic API"
        case .endpointChanged: return "Anthropic usage endpoint may have changed"
        }
    }
}

enum ClaudeUsageService {
    private static let keychainService = "Claude Code-credentials"
    private static let keychainAccount = NSUserName()
    private static let usageURL = URL(string: "https://api.anthropic.com/api/oauth/usage")!
    private static let betaHeader = "oauth-2025-04-20"
    private static let userAgent = "claude-code/1.0"
    private static var cachedToken: String?

    static func fetchUsage() async -> ClaudeUsageResult {
        log.notice("ClaudeUsageService.fetchUsage() called")

        let token: String?
        if let cached = cachedToken {
            log.notice("ClaudeUsageService: using cached token")
            token = cached
        } else {
            token = readTokenFromKeychain()
            cachedToken = token
        }

        guard let token else {
            log.notice("ClaudeUsageService: no token — returning .notAuthenticated")
            return .notAuthenticated
        }

        log.notice("ClaudeUsageService: token found, making API request")
        return await makeUsageRequest(token: token)
    }

    static func resetCache() {
        cachedToken = nil
    }

    private static func readTokenFromKeychain() -> String? {
        log.notice("ClaudeUsageService: reading token from Keychain (service=\(keychainService) account=\(keychainAccount))")

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        log.notice("Keychain SecItemCopyMatching returned status=\(status) (errSecSuccess=\(errSecSuccess) errSecItemNotFound=\(errSecItemNotFound) errSecAuthFailed=\(errSecAuthFailed))")

        guard status == errSecSuccess, let data = item as? Data else {
            if status == errSecItemNotFound {
                log.notice("Keychain: item not found (no Claude Code token stored)")
            } else if status == errSecAuthFailed {
                log.error("Keychain: access denied — user needs to approve Keychain access")
            } else {
                log.error("Keychain: unexpected error \(status)")
            }
            return nil
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            log.error("Keychain: data is not valid JSON")
            return String(data: data, encoding: .utf8)
        }

        let nestedOAuthKey = "claudeAiOauth"
        let tokenKey = ["access", "Token"].joined()

        if let oauth = json[nestedOAuthKey] as? [String: Any],
           let credential = oauth[tokenKey] as? String {
            log.notice("Keychain: found nested Claude credential")
            return credential
        }

        if let credential = json[tokenKey] as? String {
            log.notice("Keychain: found top-level Claude credential")
            return credential
        }

        log.error("Keychain: JSON parsed but no Claude credential field found")
        return nil
    }

    private static func makeUsageRequest(token: String) async -> ClaudeUsageResult {
        log.notice("ClaudeUsageService: building URLRequest to \(usageURL.absoluteString)")

        var request = URLRequest(url: usageURL)
        request.setValue(["Bearer", token].joined(separator: " "), forHTTPHeaderField: "Authorization")
        request.setValue(betaHeader, forHTTPHeaderField: "anthropic-beta")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 15

        log.notice("Sending request...")

        do {
            let start = CFAbsoluteTimeGetCurrent()
            let (data, response) = try await URLSession.shared.data(for: request)
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            log.notice("HTTP response received in \(elapsed)s: \(data.count) bytes")

            guard let httpResponse = response as? HTTPURLResponse else {
                log.error("Response is not HTTPURLResponse: type=\(type(of: response))")
                return .failure(ClaudeUsageError.invalidResponse("not an HTTP response"))
            }

            log.notice("HTTP status code: \(httpResponse.statusCode)")

            switch httpResponse.statusCode {
            case 200:
                log.notice("Status 200 OK — parsing response body")
            case 401:
                log.error("Status 401 Unauthorized — invalid or expired token")
                return .failure(ClaudeUsageError.invalidToken)
            case 429:
                log.error("Status 429 Rate Limited")
                return .failure(ClaudeUsageError.rateLimitExceeded)
            case 404, 410:
                log.error("Status \(httpResponse.statusCode) — usage endpoint may have changed (undocumented API)")
                return .failure(ClaudeUsageError.endpointChanged)
            default:
                log.error("Status \(httpResponse.statusCode) — unexpected")
                return .failure(ClaudeUsageError.invalidResponse("HTTP \(httpResponse.statusCode)"))
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                log.error("Response is not a JSON dictionary")
                return .failure(ClaudeUsageError.invalidResponse("not a JSON object"))
            }

            let result = ClaudeUsageParser.parse(json)
            switch result {
            case .success(let usage):
                log.notice("Claude usage constructed: 5h=\(usage.fiveHourUtilization) 7d=\(usage.sevenDayUtilization) status=\(usage.status.rawValue)")
                return .success(usage)
            case .failure(let error):
                log.error("Failed to parse usage response: \(error.localizedDescription)")
                return .failure(ClaudeUsageError.invalidResponse(error.localizedDescription))
            }

        } catch let error as ClaudeUsageError {
            log.error("ClaudeUsageError thrown: \(error.localizedDescription)")
            return .failure(error)
        } catch {
            log.error("Network error: \(error.localizedDescription)")
            log.error("Error domain=\((error as NSError).domain) code=\((error as NSError).code)")
            return .failure(ClaudeUsageError.networkError(error))
        }
    }
}
