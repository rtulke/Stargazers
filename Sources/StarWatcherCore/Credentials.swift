import Foundation
import Security

/// Reads the token of an existing GitHub CLI login.
public enum GitHubCLI {
    public static var executable: URL? {
        let candidates = [
            "/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/opt/local/bin/gh",
            NSHomeDirectory() + "/.local/bin/gh",
        ]
        return candidates.first(where: FileManager.default.isExecutableFile(atPath:))
            .map { URL(filePath: $0) }
    }

    /// Returns `nil` if the CLI is missing or not logged in.
    public static func token() async -> String? {
        guard let executable else { return nil }
        return await Task.detached {
            let process = Process()
            let output = Pipe()
            process.executableURL = executable
            process.arguments = ["auth", "token", "--hostname", "github.com"]
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            let token = String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return token.isEmpty ? nil : token
        }.value
    }
}

/// Stores the personal access token in the login keychain.
public enum TokenKeychain {
    private static var query: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "com.rtulke.GithubStarWatcher",
            kSecAttrAccount: "github.com",
        ]
    }

    public static func read() -> String? {
        var query = query
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
            let data = result as? Data
        else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    public static func write(_ token: String) -> Bool {
        delete()
        var item = query
        item[kSecValueData] = Data(token.utf8)
        item[kSecAttrLabel] = "GitHub Star Watcher"
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    public static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}
