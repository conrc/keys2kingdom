import Darwin
import Foundation
import Security

private let keychainService = "com.keys2kingdom.credentials"
private let maxMessageSize = 65_536
private let allowedChromeCaller = "chrome-extension://gfongbgapmkmeffkdbfjfpchabmhdfaj/"

private struct AllowedSite {
    let name: String
    let origins: Set<String>
}

private let allowedSites: [String: AllowedSite] = [
    "proof": AllowedSite(
        name: "proof",
        origins: ["http://127.0.0.1:18765"]
    )
]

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
    guard let message = readMessage(),
          message["action"] as? String == "fill",
          let siteName = message["site"] as? String,
          let origin = message["origin"] as? String,
          let site = allowedSites[siteName],
          site.origins.contains(origin) else {
        writeMessage(["ok": false, "reason": "not_allowed"])
        exit(1)
    }

    guard let username = readItem(site: site.name, field: "username"),
          let password = readItem(site: site.name, field: "password") else {
        writeMessage(["ok": false, "reason": "missing"])
        exit(1)
    }

    writeMessage(["ok": true, "username": username, "password": password])
    exit(0)
}

private func printUsage() -> Never {
    print("usage: k2k save|remove|status <site>")
    exit(2)
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.isEmpty || arguments.first == allowedChromeCaller { runNativeHost() }
guard arguments.count == 2 else { printUsage() }

let command = arguments[0]
let siteName = arguments[1]
guard allowedSites[siteName] != nil else {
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
