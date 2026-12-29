import Foundation
import Security

// MARK: - EnableBankingConfig
//
// Configurarea credențialelor pentru Enable Banking în mod "Restricted Production".
//
// CREDENȚIALE NECESARE (din enablebanking.com/cp):
//   1. APPLICATION_ID (UUID) → kid în header JWT
//   2. PRIVATE_KEY (RSA 4096 PEM) → semnează JWT-urile
//
// Sursa în ordine de prioritate:
//   1. Info.plist key "ENABLE_BANKING_APP_ID"   + "ENABLE_BANKING_PRIVATE_KEY"
//   2. UserDefaults (debug only)
//
// Pentru pilot personal: cheia stă în bundle, criptată implicit prin iOS app sandboxing.
// Pentru production publică: NU bundle-uia cheia — folosește un backend semnătoare.

enum EnableBankingConfig {

    // MARK: - API endpoint
    static let baseURL = URL(string: "https://api.enablebanking.com")!

    // MARK: - Callback URL scheme
    // Solomon are deja registered "solomon://" scheme pentru Shortcut ingestion.
    // Aici folosim host nou "bankcallback" pentru a evita coliziuni.
    static let redirectURL = "solomon://bankcallback"

    // MARK: - Application credentials

    static var applicationID: String? {
        // 1) UserDefaults (debug override)
        if let ud = UserDefaults.standard.string(forKey: "ENABLE_BANKING_APP_ID"),
           !ud.isEmpty {
            return ud
        }
        // 2) Info.plist
        if let plist = Bundle.main.object(forInfoDictionaryKey: "ENABLE_BANKING_APP_ID") as? String,
           !plist.isEmpty {
            return plist
        }
        return nil
    }

    /// PEM-formatted RSA 4096 private key (cu BEGIN/END headers).
    static var privateKeyPEM: String? {
        // 1) UserDefaults
        if let ud = UserDefaults.standard.string(forKey: "ENABLE_BANKING_PRIVATE_KEY"),
           !ud.isEmpty {
            return ud
        }
        // 2) Bundle resource — Resources/EnableBanking/private.pem
        if let url = Bundle.main.url(forResource: "private", withExtension: "pem",
                                     subdirectory: "EnableBanking") ??
                     Bundle.main.url(forResource: "private", withExtension: "pem") {
            return try? String(contentsOf: url, encoding: .utf8)
        }
        // 3) Info.plist (mai puțin recomandat — plist devine mare)
        if let plist = Bundle.main.object(forInfoDictionaryKey: "ENABLE_BANKING_PRIVATE_KEY") as? String,
           !plist.isEmpty {
            return plist
        }
        return nil
    }

    /// True dacă ambele credențiale sunt configurate.
    static var isConfigured: Bool {
        applicationID != nil && privateKeyPEM != nil
    }
}

// MARK: - JWTSigner
//
// Generează JWT RS256 pentru autentificarea Enable Banking.
// Specificația: https://enablebanking.com/docs/api/reference/
//   Header: {typ:"JWT", alg:"RS256", kid:"<app_id>"}
//   Body:   {iss:"enablebanking.com", aud:"api.enablebanking.com", iat:N, exp:N}
//
// Max TTL: 86400s (24h). Folosim 1h pentru rotație frecventă.

enum JWTSigner {

    enum SigningError: Error, LocalizedError {
        case missingCredentials
        case invalidPEM
        case signingFailed(String)

        var errorDescription: String? {
            switch self {
            case .missingCredentials:
                return "Credențialele Enable Banking lipsesc. Verifică Info.plist."
            case .invalidPEM:
                return "Format PEM invalid pentru cheia privată RSA."
            case .signingFailed(let reason):
                return "Semnarea JWT a eșuat: \(reason)"
            }
        }
    }

    /// Generează un JWT cu validitate de 1 oră.
    static func generate(ttlSeconds: TimeInterval = 3600) throws -> String {
        guard let appID = EnableBankingConfig.applicationID,
              let pem = EnableBankingConfig.privateKeyPEM else {
            throw SigningError.missingCredentials
        }
        return try sign(appID: appID, pem: pem, ttlSeconds: ttlSeconds)
    }

    /// Variantă explicită (pentru teste / config injectat).
    static func sign(appID: String, pem: String, ttlSeconds: TimeInterval = 3600) throws -> String {
        let now = Int(Date().timeIntervalSince1970)
        let exp = now + Int(ttlSeconds)

        let header: [String: Any] = [
            "typ": "JWT",
            "alg": "RS256",
            "kid": appID
        ]
        let payload: [String: Any] = [
            "iss": "enablebanking.com",
            "aud": "api.enablebanking.com",
            "iat": now,
            "exp": exp
        ]

        let headerB64 = try base64URLEncoded(json: header)
        let payloadB64 = try base64URLEncoded(json: payload)
        let signingInput = "\(headerB64).\(payloadB64)"

        guard let inputData = signingInput.data(using: .utf8) else {
            throw SigningError.signingFailed("UTF-8 encoding failed")
        }

        let privateKey = try importPrivateKey(from: pem)

        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            privateKey,
            .rsaSignatureMessagePKCS1v15SHA256,
            inputData as CFData,
            &error
        ) as Data? else {
            let msg = (error?.takeRetainedValue() as Error?)?.localizedDescription ?? "unknown"
            throw SigningError.signingFailed(msg)
        }

        let signatureB64 = base64URLEncoded(data: signature)
        return "\(signingInput).\(signatureB64)"
    }

    // MARK: - Private helpers

    private static func base64URLEncoded(json: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
        return base64URLEncoded(data: data)
    }

    private static func base64URLEncoded(data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Importă o cheie RSA PEM (PKCS#1 sau PKCS#8) în SecKey.
    private static func importPrivateKey(from pem: String) throws -> SecKey {
        // Elimină headers + whitespace
        let lines = pem.components(separatedBy: .newlines)
        let base64Lines = lines.filter { !$0.contains("BEGIN") && !$0.contains("END") && !$0.isEmpty }
        let base64String = base64Lines.joined()
        guard let derData = Data(base64Encoded: base64String) else {
            throw SigningError.invalidPEM
        }

        // Heuristic: PKCS#8 wrapper începe cu 30 82 ... 02 01 00 30 0d 06 09 2a 86 48 86 f7 0d 01 01 01
        // Extragem cheia PKCS#1 raw din PKCS#8 dacă e cazul
        let pkcs1Data = stripPKCS8Wrapper(from: derData) ?? derData

        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrKeySizeInBits as String: 4096
        ]

        var error: Unmanaged<CFError>?
        guard let key = SecKeyCreateWithData(pkcs1Data as CFData, attributes as CFDictionary, &error) else {
            let msg = (error?.takeRetainedValue() as Error?)?.localizedDescription ?? "unknown"
            throw SigningError.signingFailed("SecKeyCreateWithData: \(msg)")
        }
        return key
    }

    /// Dacă DER-ul e PKCS#8, scoate wrapper-ul ca să rămână PKCS#1 raw.
    /// Detectare: PKCS#8 începe cu SEQUENCE → SEQUENCE care conține OID
    /// 1.2.840.113549.1.1.1 (rsaEncryption), urmat de OCTET STRING (cheia PKCS#1).
    private static func stripPKCS8Wrapper(from der: Data) -> Data? {
        // OID RSA encryption: 06 09 2A 86 48 86 F7 0D 01 01 01
        let rsaOID: [UInt8] = [0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01]
        let bytes = [UInt8](der)
        guard let oidRange = bytes.firstRange(of: rsaOID) else { return nil }

        // Caut OCTET STRING (tag 0x04) după OID
        var idx = oidRange.upperBound
        while idx < bytes.count - 2 {
            if bytes[idx] == 0x04 {
                // Length encoding
                let lenByte = bytes[idx + 1]
                var contentStart = idx + 2
                if lenByte & 0x80 != 0 {
                    // Long form length
                    let lenLen = Int(lenByte & 0x7F)
                    contentStart += lenLen
                }
                if contentStart < bytes.count {
                    return Data(bytes[contentStart..<bytes.count])
                }
            }
            idx += 1
        }
        return nil
    }
}
