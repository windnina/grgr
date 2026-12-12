import Foundation

// MARK: - Errors

enum GitHubError: LocalizedError {
    case fileNotFound
    case invalidResponse
    case httpError(Int)
    case saveFailed

    var errorDescription: String? {
        switch self {
        case .fileNotFound:    return "파일을 찾을 수 없어요"
        case .invalidResponse: return "잘못된 응답"
        case .httpError(let c): return "HTTP 오류: \(c)"
        case .saveFailed:      return "저장 실패"
        }
    }
}

// MARK: - Service

final class GitHubService {
    private let token: String
    private let owner: String
    private let repo: String

    init(token: String, owner: String, repo: String) {
        self.token = token
        self.owner = owner
        self.repo = repo
    }

    private var commonHeaders: [String: String] {
        [
            "Authorization": "token \(token)",
            "Accept": "application/vnd.github.v3+json",
            "Content-Type": "application/json"
        ]
    }

    // MARK: - Fetch

    /// Returns decoded content data + current SHA (nil if file is new)
    func fetchFile(path: String) async throws -> (Data, String?) {
        guard let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/contents/\(path)") else {
            throw GitHubError.invalidResponse
        }

        var request = URLRequest(url: url)
        commonHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GitHubError.invalidResponse }

        if http.statusCode == 404 { throw GitHubError.fileNotFound }
        guard http.statusCode == 200 else { throw GitHubError.httpError(http.statusCode) }

        guard
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let b64 = json["content"] as? String
        else { throw GitHubError.invalidResponse }

        let sha = json["sha"] as? String
        let clean = b64.replacingOccurrences(of: "\n", with: "")
        guard let content = Data(base64Encoded: clean) else { throw GitHubError.invalidResponse }

        return (content, sha)
    }

    // MARK: - Save

    /// Creates or updates a file. Returns new SHA.
    /// 409 충돌 시 최신 SHA를 재조회 후 1회 자동 재시도.
    @discardableResult
    func saveFile(path: String, content: Data, sha: String?, message: String) async throws -> String {
        return try await _saveFile(path: path, content: content, sha: sha, message: message, retrying: false)
    }

    private func _saveFile(path: String, content: Data, sha: String?, message: String, retrying: Bool) async throws -> String {
        guard let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/contents/\(path)") else {
            throw GitHubError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        commonHeaders.forEach { request.setValue($1, forHTTPHeaderField: $0) }

        var body: [String: Any] = [
            "message": message,
            "content": content.base64EncodedString()
        ]
        if let sha { body["sha"] = sha }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (respData, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw GitHubError.invalidResponse }

        // 409/422 충돌 — 로컬 SHA가 오래됨. 최신 SHA 재조회 후 1회 재시도
        // GitHub Contents API: SHA 불일치 시 409 또는 422 반환
        if (http.statusCode == 409 || http.statusCode == 422) && !retrying {
            let (_, latestSHA) = try await fetchFile(path: path)
            return try await _saveFile(path: path, content: content, sha: latestSHA, message: message, retrying: true)
        }

        guard (200...201).contains(http.statusCode) else { throw GitHubError.saveFailed }

        // Parse new SHA from response
        if let json = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
           let fileContent = json["content"] as? [String: Any],
           let newSHA = fileContent["sha"] as? String {
            return newSHA
        }
        return sha ?? ""
    }
}

// MARK: - JSON helpers (ISO8601 dates)

extension JSONEncoder {
    static var iso8601: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }
}

extension JSONDecoder {
    static var iso8601: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}
