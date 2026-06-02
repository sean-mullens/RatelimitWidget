import Foundation
import OSLog
import Shared

private let log = Logger(subsystem: "com.seanmullens.ratelimitwidget", category: "CodexUsage")

enum CodexUsageResult {
    case success(UsageData.CodexUsage)
    case failure(Error)
    case notConfigured
}

enum CodexUsageError: LocalizedError {
    case authFileNotFound
    case invalidAuthFile
    case networkError(Error)
    case invalidResponse
    case rateLimitExceeded

    var errorDescription: String? {
        switch self {
        case .authFileNotFound: return "Codex auth file not found at ~/.codex/auth.json"
        case .invalidAuthFile: return "Invalid Codex auth file format"
        case .networkError(let error): return "Network error: \(error.localizedDescription)"
        case .invalidResponse: return "Invalid response from Codex API"
        case .rateLimitExceeded: return "Rate limited by Codex API"
        }
    }
}

enum CodexUsageService {
    private static let authPaths = [
        "~/.codex/auth.json",
        "~/.openai/auth.json",
    ]

    private static let usageURL = URL(string: "https://chatgpt.com/backend-api/wham/usage")!
    private static var cachedToken: String?

    static func fetchUsage() async -> CodexUsageResult {
        log.notice("CodexUsageService.fetchUsage() called")

        let token: String?
        if let cached = cachedToken {
            log.notice("CodexUsageService: using cached token")
            token = cached
        } else {
            token = readAuthToken()
            cachedToken = token
        }

        guard let token else {
            log.notice("CodexUsageService: no auth token — returning .notConfigured")
            return .notConfigured
        }

        log.notice("CodexUsageService: token found, making API request")
        return await fetchUsageWithToken(token)
    }

    static func resetCache() {
        cachedToken = nil
    }

    private static func readAuthToken() -> String? {
        log.notice("CodexUsageService: searching for auth token")

        for pathPattern in authPaths {
            let path = (pathPattern as NSString).expandingTildeInPath
            let exists = FileManager.default.fileExists(atPath: path)
            log.notice("Checking configured auth path: exists=\(exists)")

            guard FileManager.default.fileExists(atPath: path) else {
                continue
            }

            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: path))
                let auth = try CodexAuth(data: data)

                if let credential = auth.bestToken {
                    log.notice("Found Codex credential in configured auth file")
                    return credential
                } else {
                    log.warning("Configured auth file decoded but no supported credential field found")
                }
            } catch {
                log.error("Failed to read/decode configured auth file: \(error.localizedDescription)")
            }
        }

        log.notice("No valid token found in any auth path")
        return nil
    }

    private static func fetchUsageWithToken(_ token: String) async -> CodexUsageResult {
        log.notice("Building URLRequest for \(usageURL.absoluteString)")

        var request = URLRequest(url: usageURL)
        request.setValue(["Bearer", token].joined(separator: " "), forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15

        log.notice("Sending request to ChatGPT WHAM usage API...")

        do {
            let start = CFAbsoluteTimeGetCurrent()
            let (data, response) = try await URLSession.shared.data(for: request)
            let elapsed = CFAbsoluteTimeGetCurrent() - start

            log.notice("WHAM response received in \(elapsed)s: \(data.count) bytes")

            guard let httpResponse = response as? HTTPURLResponse else {
                log.error("Response is not HTTPURLResponse: type=\(type(of: response))")
                return .failure(CodexUsageError.invalidResponse)
            }

            log.notice("WHAM HTTP status: \(httpResponse.statusCode)")

            switch httpResponse.statusCode {
            case 200:
                log.notice("Status 200 OK — parsing WHAM response")
            case 401:
                log.error("Status 401 Unauthorized — invalid token")
                return .failure(CodexUsageError.invalidAuthFile)
            case 429:
                log.error("Status 429 Rate Limited")
                return .failure(CodexUsageError.rateLimitExceeded)
            default:
                log.error("Status \(httpResponse.statusCode) — unexpected")
                return .failure(CodexUsageError.invalidResponse)
            }

            let result = CodexUsageParser.parse(data)
            guard case .success(let usage) = result else {
                log.error("WHAM JSON decode failed")
                return .failure(CodexUsageError.invalidResponse)
            }

            log.notice("Codex usage constructed: plan=\(usage.planType ?? "nil") 5h=\(String(describing: usage.fiveHourUtilization)) 7d=\(String(describing: usage.weeklyUtilization)) limited=\(String(describing: usage.isRateLimited)) reset=\(String(describing: usage.resetDate))")
            return .success(usage)

        } catch let error as CodexUsageError {
            log.error("CodexUsageError: \(error.localizedDescription)")
            return .failure(error)
        } catch {
            log.error("Network error: \(error.localizedDescription)")
            log.error("Error domain=\((error as NSError).domain) code=\((error as NSError).code)")
            return .failure(CodexUsageError.networkError(error))
        }
    }
}

private struct CodexAuth {
    let bestToken: String?

    init(data: Data) throws {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            self.bestToken = nil
            return
        }

        let oauthKey = ["oauth", "Token"].joined()
        let accessKey = ["access", "Token"].joined()
        let topLevelToken = json["token"] as? String
        let topLevelAPIKey = json["OPENAI_API_KEY"] as? String
        let oauthCredential = json[oauthKey] as? String
        let tokens = json["tokens"] as? [String: Any]
        let nestedCredential = tokens?[accessKey] as? String
        let nestedSnakeCaseCredential = tokens?["access_token"] as? String
        let nestedIDToken = tokens?["id_token"] as? String
        self.bestToken = oauthCredential
            ?? topLevelToken
            ?? nestedCredential
            ?? nestedSnakeCaseCredential
            ?? nestedIDToken
            ?? topLevelAPIKey
    }
}
