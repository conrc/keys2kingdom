import Darwin
import Foundation
import Security

private let keychainService = "com.keys2kingdom.credentials"
private let maxMessageSize = 65_536
private let allowedChromeCaller = "chrome-extension://gfongbgapmkmeffkdbfjfpchabmhdfaj/"
private let extensionPublicKey = "MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAt0xfsLZe8cnsK+MCFunuSkirtCEsllZh/IaC7Jjy+xxFF1d6WR7SHtYDF/FI1IvraPAodEUHjErqAVmxc+ihfAe+qfTEtXDgLD2IzUWavGjkNgcrKreEMKsXdyEuH3SsewExJOTFL/UW0eT8opjKwG+Kg9jpQqIRU/kLHb/iFyTUvTqM3f7JAXVar2M2eACYL8zPNSCIYIvbMKxmqSy9zNgydanSwTq6hqnw7wzuSe2crkoj3XzjYNoAwhT/W+jjoGIoRknpz9yyy4rSs9NK75cbaTjD6opOIfB4Rb/GrSrfKa2t1YumekmITe23uBcd/e/1bpZ1XX9fSKOxnl5EbwIDAQAB"

private struct Profile: Codable {
    let version: Int
    let sites: [SiteRule]
}

private struct SiteRule: Codable {
    let id: String
    let origins: [String]
    let usernameSelector: String
    let passwordSelector: String
    let formSelector: String
}

private enum ProfileError: Error {
    case invalid
}

private func installDirectory() -> URL {
    FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Keys2Kingdom", isDirectory: true)
}

private func installedProfileURL() -> URL {
    installDirectory().appendingPathComponent("extension/profile.json")
}

private func isSafeSelector(_ selector: String) -> Bool {
    !selector.isEmpty
        && selector.utf8.count <= 512
        && !selector.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
}

private func checkedOrigin(_ value: String) -> URLComponents? {
    guard !value.contains("*"),
          let parts = URLComponents(string: value),
          let scheme = parts.scheme?.lowercased(),
          let host = parts.host?.lowercased(),
          parts.user == nil,
          parts.password == nil,
          parts.query == nil,
          parts.fragment == nil,
          parts.path.isEmpty || parts.path == "/",
          scheme == "https" || (scheme == "http" && (host == "127.0.0.1" || host == "localhost")) else {
        return nil
    }

    var normalized = URLComponents()
    normalized.scheme = scheme
    normalized.host = host
    normalized.port = parts.port
    return normalized.string == value ? normalized : nil
}

private func chromeMatch(for origin: String) -> String? {
    guard let parts = checkedOrigin(origin),
          let scheme = parts.scheme,
          let host = parts.host else { return nil }
    return "\(scheme)://\(host)/*"
}

private func validate(_ profile: Profile) throws -> Profile {
    guard profile.version == 1,
          !profile.sites.isEmpty,
          profile.sites.count <= 50 else { throw ProfileError.invalid }

    var ids = Set<String>()
    for site in profile.sites {
        guard site.id.range(of: "^[a-z0-9][a-z0-9_-]{0,63}$", options: .regularExpression) != nil,
              ids.insert(site.id).inserted,
              !site.origins.isEmpty,
              site.origins.count <= 10,
              Set(site.origins).count == site.origins.count,
              site.origins.allSatisfy({ checkedOrigin($0) != nil }),
              isSafeSelector(site.usernameSelector),
              isSafeSelector(site.passwordSelector),
              isSafeSelector(site.formSelector) else {
            throw ProfileError.invalid
        }
    }
    return profile
}

private func loadProfile(from url: URL) throws -> Profile {
    let data = try Data(contentsOf: url, options: [.mappedIfSafe])
    return try validate(JSONDecoder().decode(Profile.self, from: data))
}

private func loadInstalledProfile() -> Profile? {
    try? loadProfile(from: installedProfileURL())
}

private func generatedManifest(for profile: Profile) throws -> Data {
    let matches = Array(Set(profile.sites.flatMap { site in
        site.origins.compactMap(chromeMatch)
    })).sorted()
    guard !matches.isEmpty else { throw ProfileError.invalid }

    let manifest: [String: Any] = [
        "manifest_version": 3,
        "name": "Keys2Kingdom",
        "version": "0.2.0",
        "description": "Opens approved login pages with values kept in the local macOS Keychain.",
        "key": extensionPublicKey,
        "permissions": ["nativeMessaging"],
        "background": ["service_worker": "service-worker.js"],
        "content_scripts": [[
            "matches": matches,
            "js": ["content.js"],
            "run_at": "document_idle",
            "all_frames": true
        ]],
        "web_accessible_resources": [[
            "resources": ["profile.json"],
            "matches": matches
        ]]
    ]
    return try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
}

private func installProfile(from source: URL) -> Bool {
    do {
        let profile = try loadProfile(from: source)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let profileData = try encoder.encode(profile)
        let manifestData = try generatedManifest(for: profile)
        let extensionDirectory = installedProfileURL().deletingLastPathComponent()
        try FileManager.default.createDirectory(at: extensionDirectory, withIntermediateDirectories: true)
        try profileData.write(to: installedProfileURL(), options: .atomic)
        try manifestData.write(to: extensionDirectory.appendingPathComponent("manifest.json"), options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: installedProfileURL().path)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: extensionDirectory.appendingPathComponent("manifest.json").path)
        return true
    } catch {
        return false
    }
}

private func itemQuery(site: String, field: String) -> [String: Any] {
    [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: keychainService,
        kSecAttrAccount as String: "\(site).\(field)"
    ]
}

private func saveItem(site: String, field: String, value: String) -> Bool {
    let query = itemQuery(site: site, field: field)
    let changes: [String: Any] = [
        kSecValueData as String: Data(value.utf8),
        kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    ]
    let updated = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
    if updated == errSecSuccess { return true }
    guard updated == errSecItemNotFound else { return false }

    var newItem = query
    for (key, value) in changes { newItem[key] = value }
    return SecItemAdd(newItem as CFDictionary, nil) == errSecSuccess
}

private func readItem(site: String, field: String) -> String? {
    var query = itemQuery(site: site, field: field)
    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne
    var result: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
          let data = result as? Data else { return nil }
    return String(data: data, encoding: .utf8)
}

private func removeItem(site: String, field: String) -> Bool {
    let status = SecItemDelete(itemQuery(site: site, field: field) as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
}

@_silgen_name("readpassphrase")
private func readpassphrase(
    _ prompt: UnsafePointer<CChar>,
    _ buffer: UnsafeMutablePointer<CChar>,
    _ length: Int,
    _ flags: Int32
) -> UnsafeMutablePointer<CChar>?

private func readHiddenPassword() -> String? {
    var buffer = [CChar](repeating: 0, count: 4096)
    defer {
        buffer.withUnsafeMutableBytes { bytes in
            if let address = bytes.baseAddress { memset(address, 0, bytes.count) }
        }
    }
    let result = "Password: ".withCString { prompt in
        buffer.withUnsafeMutableBufferPointer { storage in
            readpassphrase(prompt, storage.baseAddress!, storage.count, 0)
        }
    }
    guard result != nil else { return nil }
    return String(cString: buffer)
}

private func readMessage() -> [String: Any]? {
    let input = FileHandle.standardInput
    let header = input.readData(ofLength: 4)
    guard header.count == 4 else { return nil }
    let length = header.withUnsafeBytes { bytes in
        UInt32(littleEndian: bytes.loadUnaligned(as: UInt32.self))
    }
    guard length > 0, length <= maxMessageSize else { return nil }
    let body = input.readData(ofLength: Int(length))
    guard body.count == Int(length),
          let value = try? JSONSerialization.jsonObject(with: body),
          let message = value as? [String: Any] else { return nil }
    return message
}

private func writeMessage(_ value: [String: Any]) {
    guard let body = try? JSONSerialization.data(withJSONObject: value),
          body.count <= maxMessageSize else { return }
    var length = UInt32(body.count).littleEndian
    FileHandle.standardOutput.write(Data(bytes: &length, count: 4))
    FileHandle.standardOutput.write(body)
}

private func runNativeHost() -> Never {
    guard let profile = loadInstalledProfile(),
          let message = readMessage(),
          message["action"] as? String == "fill",
          let siteName = message["site"] as? String,
          let origin = message["origin"] as? String,
          let site = profile.sites.first(where: { $0.id == siteName }),
          site.origins.contains(origin) else {
        writeMessage(["ok": false, "reason": "not_allowed"])
        exit(1)
    }

    guard let username = readItem(site: site.id, field: "username"),
          let password = readItem(site: site.id, field: "password") else {
        writeMessage(["ok": false, "reason": "missing"])
        exit(1)
    }

    writeMessage(["ok": true, "username": username, "password": password])
    exit(0)
}

private func printUsage() -> Never {
    print("usage: k2k install-profile|validate-profile <file> | save|remove|status <site>")
    exit(2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == allowedChromeCaller { runNativeHost() }
guard arguments.count == 2 else { printUsage() }

let command = arguments[0]
let value = arguments[1]

if command == "validate-profile" {
    do {
        let profile = try loadProfile(from: URL(fileURLWithPath: value))
        print("profile_valid=true sites=\(profile.sites.count)")
        exit(0)
    } catch {
        print("profile_valid=false")
        exit(1)
    }
}

if command == "install-profile" {
    let installed = installProfile(from: URL(fileURLWithPath: value))
    print("profile_installed=\(installed)")
    exit(installed ? 0 : 1)
}

let siteName = value
guard let profile = loadInstalledProfile(),
      profile.sites.contains(where: { $0.id == siteName }) else {
    print("site_allowed=false")
    exit(2)
}

switch command {
case "save":
    print("Username: ", terminator: "")
    guard let username = readLine(strippingNewline: true), !username.isEmpty,
          let password = readHiddenPassword(), !password.isEmpty else {
        print("saved=false site=\(siteName)")
        exit(1)
    }
    let usernameSaved = saveItem(site: siteName, field: "username", value: username)
    let passwordSaved = saveItem(site: siteName, field: "password", value: password)
    if !usernameSaved || !passwordSaved {
        _ = removeItem(site: siteName, field: "username")
        _ = removeItem(site: siteName, field: "password")
    }
    let saved = usernameSaved && passwordSaved
    print("saved=\(saved) site=\(siteName)")
    exit(saved ? 0 : 1)

case "remove":
    let removed = removeItem(site: siteName, field: "username")
        && removeItem(site: siteName, field: "password")
    print("removed=\(removed) site=\(siteName)")
    exit(removed ? 0 : 1)

case "status":
    let ready = readItem(site: siteName, field: "username") != nil
        && readItem(site: siteName, field: "password") != nil
    print("ready=\(ready) site=\(siteName)")
    exit(ready ? 0 : 1)

default:
    printUsage()
}
