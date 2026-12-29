import Foundation
import CryptoKit
import CommonCrypto

// MARK: - Grand entier (modPow RSA 1024 bits)

/// Grand entier non signé en limbs `UInt64` (little-endian). Suffisant pour le
/// RSA 1024 bits utilisé par l'OTP InWebo (`pow(base, 17, mod)`).
enum BigUInt {
    static func fromHex(_ hex: String) -> [UInt64] {
        var s = hex
        if s.count % 2 != 0 { s = "0" + s }
        var limbs: [UInt64] = []
        var i = s.count
        while i > 0 {
            let start = s.index(s.startIndex, offsetBy: max(0, i - 16))
            let chunk = String(s[start..<s.index(s.startIndex, offsetBy: i)])
            limbs.append(UInt64(chunk, radix: 16) ?? 0)
            i -= 16
        }
        return trim(limbs)
    }

    static func toHex(_ limbs: [UInt64]) -> String {
        let t = trim(limbs)
        guard !t.isEmpty else { return "0" }
        var out = ""
        for (idx, limb) in t.enumerated().reversed() {
            let s = String(limb, radix: 16)
            if idx != t.count - 1 {
                out += String(repeating: "0", count: 16 - s.count) + s
            } else {
                out += s
            }
        }
        return out
    }

    static func trim(_ limbs: [UInt64]) -> [UInt64] {
        var l = limbs
        while l.count > 1 && l.last == 0 { l.removeLast() }
        return l
    }

    static func compare(_ a: [UInt64], _ b: [UInt64]) -> Int {
        let ta = trim(a), tb = trim(b)
        if ta.count != tb.count { return ta.count < tb.count ? -1 : 1 }
        for i in stride(from: ta.count - 1, through: 0, by: -1) {
            if ta[i] != tb[i] { return ta[i] < tb[i] ? -1 : 1 }
        }
        return 0
    }

    static func add(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
        let n = max(a.count, b.count)
        var result = [UInt64](repeating: 0, count: n + 1)
        var carry: UInt64 = 0
        for i in 0..<n {
            let ai = i < a.count ? a[i] : 0
            let bi = i < b.count ? b[i] : 0
            let (s1, o1) = ai.addingReportingOverflow(bi)
            let (s2, o2) = s1.addingReportingOverflow(carry)
            result[i] = s2
            carry = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        result[n] = carry
        return trim(result)
    }

    static func sub(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
        // suppose a >= b
        var result = [UInt64](repeating: 0, count: a.count)
        var borrow: UInt64 = 0
        for i in 0..<a.count {
            let bi = i < b.count ? b[i] : 0
            let (d1, o1) = a[i].subtractingReportingOverflow(bi)
            let (d2, o2) = d1.subtractingReportingOverflow(borrow)
            result[i] = d2
            borrow = (o1 ? 1 : 0) + (o2 ? 1 : 0)
        }
        return trim(result)
    }

    static func mul(_ a: [UInt64], _ b: [UInt64]) -> [UInt64] {
        var result = [UInt64](repeating: 0, count: a.count + b.count)
        for i in 0..<a.count {
            var carry: UInt64 = 0
            for j in 0..<b.count {
                let (hi, lo) = a[i].multipliedFullWidth(by: b[j])
                var (s, o) = result[i + j].addingReportingOverflow(lo)
                let carryLo = o ? 1 : 0
                (s, o) = s.addingReportingOverflow(carry)
                let carryCarry = o ? 1 : 0
                result[i + j] = s
                carry = hi &+ UInt64(carryLo) &+ UInt64(carryCarry)
            }
            var k = i + b.count
            while carry != 0 {
                let (s, o) = result[k].addingReportingOverflow(carry)
                result[k] = s
                carry = o ? 1 : 0
                k += 1
            }
        }
        return trim(result)
    }

    static func mod(_ n: [UInt64], _ m: [UInt64]) -> [UInt64] {
        // r doit conserver une taille fixe (m.count + 1) : `sub` tronque le
        // résultat, sinon le décalage `r << 1` perdrait son bit de retenue.
        let rSize = m.count + 1
        var r = [UInt64](repeating: 0, count: rSize)
        for i in stride(from: n.count * 64 - 1, through: 0, by: -1) {
            // r = r << 1
            var carry: UInt64 = 0
            for k in 0..<r.count {
                let newCarry = r[k] >> 63
                r[k] = (r[k] << 1) | carry
                carry = newCarry
            }
            // bring in bit i
            if (n[i / 64] >> (UInt64(i % 64))) & 1 == 1 { r[0] |= 1 }
            if compare(r, m) >= 0 {
                var t = sub(r, m)
                while t.count < rSize { t.append(0) }
                r = t
            }
        }
        return trim(r)
    }

    static func mulMod(_ a: [UInt64], _ b: [UInt64], _ m: [UInt64]) -> [UInt64] {
        mod(mul(a, b), m)
    }

    static func powMod(_ base: [UInt64], _ exp: Int, _ m: [UInt64]) -> [UInt64] {
        var result = [UInt64(1)]
        var b = base
        var e = exp
        while e > 0 {
            if e & 1 == 1 { result = mulMod(result, b, m) }
            b = mulMod(b, b, m)
            e >>= 1
        }
        return result
    }
}

// MARK: - OAEP (SHA256)

enum OAEP {
    static func sha256(_ data: Data) -> Data { Data(SHA256.hash(data: data)) }

    static func mgf1(seed: Data, length: Int) -> Data {
        var out = Data()
        var counter: UInt32 = 0
        while out.count < length {
            var c = counter.bigEndian
            let counterBytes = withUnsafeBytes(of: &c) { Data($0) }
            out += sha256(seed + counterBytes)
            counter += 1
        }
        return out.prefix(length)
    }

    /// OAEP-pad un message (k = taille du module en octets).
    static func pad(_ message: Data, k: Int, label: Data = Data()) -> Data? {
        let hLen = 32
        guard message.count <= k - 2 * hLen - 2 else { return nil }
        let lHash = sha256(label)
        let ps = Data(repeating: 0, count: k - message.count - 2 * hLen - 2)
        let db = lHash + ps + Data([0x01]) + message
        var seed = Data(count: hLen)
        for i in 0..<hLen { seed[i] = UInt8.random(in: 0...255) }
        let dbMask = mgf1(seed: seed, length: k - hLen - 1)
        let maskedDB = xor(db, dbMask)
        let seedMask = mgf1(seed: maskedDB, length: hLen)
        let maskedSeed = xor(seed, seedMask)
        return Data([0x00]) + maskedSeed + maskedDB
    }

    /// OAEP-unpad un message encodé (EM).
    static func unpad(_ em: Data, k: Int, label: Data = Data()) -> Data? {
        let hLen = 32
        guard em.count == k else { return nil }
        let lHash = sha256(label)
        let maskedSeed = em.subdata(in: 1..<1 + hLen)
        let maskedDB = em.subdata(in: 1 + hLen..<k)
        let seedMask = mgf1(seed: maskedDB, length: hLen)
        let seed = xor(maskedSeed, seedMask)
        let dbMask = mgf1(seed: seed, length: k - hLen - 1)
        let db = xor(maskedDB, dbMask)
        guard db.prefix(hLen) == lHash else { return nil }
        var i = hLen
        while i < db.count && db[i] == 0 { i += 1 }
        guard i < db.count && db[i] == 0x01 else { return nil }
        return db.subdata(in: (i + 1)..<db.count)
    }

    static func xor(_ a: Data, _ b: Data) -> Data {
        let count = min(a.count, b.count)
        var out = Data(count: count)
        for i in 0..<count { out[i] = a[i] ^ b[i] }
        return out
    }
}

// MARK: - AES-ECB

enum AESECB {
    static func crypt(_ data: Data, key: Data, encrypt: Bool) -> Data? {
        var outLen = 0
        var out = Data(count: data.count + kCCBlockSizeAES128)
        let outCount = out.count
        let dataCount = data.count
        let keyCount = key.count
        let status = out.withUnsafeMutableBytes { outPtr in
            data.withUnsafeBytes { dataPtr in
                key.withUnsafeBytes { keyPtr in
                    CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionECBMode),
                            keyPtr.baseAddress, keyCount, nil,
                            dataPtr.baseAddress, dataCount,
                            outPtr.baseAddress, outCount, &outLen)
                }
            }
        }
        guard status == kCCSuccess else { return nil }
        return out.prefix(outLen)
    }
}

// MARK: - Client OTP InWebo

/// OTP InWebo (2FA Stellantis). Portage du projet `psa_car_controller`.
/// ⚠️ NON TESTÉ contre le vrai serveur : l'activation nécessite un SMS + PIN,
/// et le portage des constantes/tokens doit être vérifié.
@MainActor
final class InWeboOTP {
    static let shared = InWeboOTP()

    private let macid = "bb8e981582b0f31353108fb020bead1c"
    private static let defaultKfact = "9f13ba238fbabba08e85d93638e98ef5e48682a9d3e5bc325c3dd6fac8199a6ce09e9b4f373aa6a75a905c3d690f6e3335d1e8e5b748ecec3020a794149033f6ada6896db6d73b8d43b8365bbe15b9ac66f49d4e684a3628f1e9f3deda0c4e24aba771946e6085b92c5ad312477152acf8db01e6aea4b409d5ac1a05c2fd4e95"
    private let exponent = 17
    private let iwHost = "https://otp.mpsa.com"
    private let blockSize = 128

    // État initial issu du DEFAULT_TOKEN de l'intégration de référence.
    private var iwid = "0.2.11"
    private var iwTsync: String = "0"
    private var kfact = InWeboOTP.defaultKfact
    private var iwK0 = ""
    private var iwK1 = ""
    private var iwsecid = ""
    private var iwsecval = ""
    private var deviceID: String
    private var iwalea: String
    private var codepin = ""
    private var challenge = ""
    private var defi = ""
    private(set) var isActivated = false
    /// Journal expurgé des échanges avec le serveur InWebo (débug).
    private(set) var debugLog = ""

    private init() {
        deviceID = (0..<8).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        iwalea = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        load()
    }

    // MARK: - Persistance (Keychain)

    private static let stateAccount = "inwebo-otp-state"

    private struct PersistedState: Codable {
        var iwid: String
        var iwTsync: String
        var kfact: String
        var iwK0: String
        var iwK1: String
        var iwsecid: String
        var iwsecval: String
        var codepin: String
        var deviceID: String
        var iwalea: String
    }

    private func save() {
        let state = PersistedState(iwid: iwid, iwTsync: iwTsync, kfact: kfact,
                                   iwK0: iwK0, iwK1: iwK1, iwsecid: iwsecid,
                                   iwsecval: iwsecval, codepin: codepin,
                                   deviceID: deviceID, iwalea: iwalea)
        KeychainStore.save(state, account: Self.stateAccount)
        isActivated = true
    }

    private func load() {
        guard let s = KeychainStore.load(PersistedState.self, account: Self.stateAccount) else { return }
        iwid = s.iwid; iwTsync = s.iwTsync; kfact = s.kfact
        iwK0 = s.iwK0; iwK1 = s.iwK1; iwsecid = s.iwsecid
        iwsecval = s.iwsecval; codepin = s.codepin
        deviceID = s.deviceID; iwalea = s.iwalea
        isActivated = true
    }

    // MARK: - Crypto interne

    private var serial: String { "\(deviceID)/_/\(iwalea)" }

    private func generateKMA(_ pin: String) -> String {
        let raw = pin + ";" + serial
        return String(Data(SHA256.hash(data: Data(raw.utf8))).map { String(format: "%02x", $0) }.joined().prefix(32))
    }

    /// « Déchiffre » un bloc chiffré : pow(ct, e=17, n) puis OAEP-unpad (protocole InWebo).
    private func decodeOAEP(_ encHex: String, modulusHex: String) -> String {
        let modulus = BigUInt.fromHex(modulusHex)
        let enc = hexToData(encHex)
        var out = Data()
        var offset = 0
        while offset < enc.count {
            let block = enc.subdata(in: offset..<min(offset + blockSize, enc.count))
            let ct = BigUInt.fromHex(dataToHex(block))
            let em = BigUInt.powMod(ct, exponent, modulus)
            var emHex = BigUInt.toHex(em)
            // complète à blockSize octets
            if emHex.count % 2 != 0 { emHex = "0" + emHex }
            let emData = hexToData(emHex)
            let padded = emData.count < blockSize ? Data(repeating: 0, count: blockSize - emData.count) + emData : emData
            if let msg = OAEP.unpad(padded, k: blockSize) { out += msg }
            offset += blockSize
        }
        return dataToHex(out)
    }

    private func oaepEncrypt(_ data: Data, modulusHex: String) -> Data? {
        let modulus = BigUInt.fromHex(modulusHex)
        guard let padded = OAEP.pad(data, k: blockSize) else { return nil }
        let m = BigUInt.fromHex(dataToHex(padded))
        let c = BigUInt.powMod(m, exponent, modulus)
        var hex = BigUInt.toHex(c)
        if hex.count % 2 != 0 { hex = "0" + hex }
        let encryptedData = hexToData(hex)
        return encryptedData.count < blockSize ? Data(repeating: 0, count: blockSize - encryptedData.count) + encryptedData : encryptedData
    }

    // MARK: - Requêtes HTTP

    private func request(_ params: [String: String]) async throws -> [String: Any] {
        var components = URLComponents(string: iwHost + "/iwws/MAC")!
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: components.url!)
        req.setValue("Keep-Alive", forHTTPHeaderField: "Connection")
        req.setValue("otp.mpsa.com", forHTTPHeaderField: "Host")
        req.setValue("Dalvik/2.1.0 (Linux; U; Android 8.0.0; Android SDK built for x86_64 Build/OSR1.180418.004)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: req)
        let text = String(data: data, encoding: .utf8) ?? ""
        debugLog += "\n━━━ \(params["action"] ?? "?") (mode=\(params["mode"] ?? "?")) ━━━\n"
        let body = text.contains("?>") ? String(text[text.range(of: "?>")!.upperBound...]) : text
        // Parse XML minimal : extrait les balises simples.
        var result: [String: Any] = [:]
        let pattern = #"<([A-Za-z0-9_]+)>([^<]*)</\1>"#
        let regex = try NSRegularExpression(pattern: pattern)
        let range = NSRange(body.startIndex..<body.endIndex, in: body)
        for match in regex.matches(in: body, range: range) {
            guard let keyRange = Range(match.range(at: 1), in: body),
                  let valueRange = Range(match.range(at: 2), in: body) else { continue }
            let key = String(body[keyRange])
            let value = String(body[valueRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            result[key] = value
        }
        // Ni URL ni valeurs : elles contiennent le code SMS, des dérivés du PIN et les clés OTP.
        debugLog += "Statut : \(result["err"] ?? "inconnu")\n"
        debugLog += "Champs reçus : \(result.keys.sorted().joined(separator: ", "))\n"
        return result
    }

    // MARK: - Débug

    /// Efface le journal brut des échanges InWebo.
    func clearDebugLog() { debugLog = "" }

    /// Réinitialise l'état OTP (Keychain + mémoire) pour repartir d'une activation propre.
    func reset() {
        KeychainStore.delete(account: Self.stateAccount)
        iwid = "0.2.11"
        iwTsync = "0"
        kfact = Self.defaultKfact
        iwK0 = ""
        iwK1 = ""
        iwsecid = ""
        iwsecval = ""
        codepin = ""
        challenge = ""
        defi = ""
        isActivated = false
        deviceID = (0..<8).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
        iwalea = (0..<16).map { _ in String(format: "%02x", UInt8.random(in: 0...255)) }.joined()
    }

    // MARK: - Activation (une seule fois : SMS + PIN)

    func activate(smsCode: String, pin: String) async throws {
        codepin = pin
        let setup = try await request([
            "action": "ActionSetup", "mode": "activate", "id": iwid,
            "lastsync": "\(iwTsync)", "version": "Generator-1.0/0.2.11",
            "macid": macid, "code": smsCode
        ])
        guard setup["err"] as? String == "OK", let kiw = setup["Kiw"] as? String,
              let kfactValue = setup["Kfact"] as? String else {
            throw APIError.message("Réponse d'activation InWebo invalide (err=\(setup["err"] as? String ?? "inconnu"))")
        }
        kfact = kfactValue
        let decodedKiw = decodeOAEP(kiw, modulusHex: kfact)

        let kma = generateKMA(pin)
        guard let kmaEnc = oaepEncrypt(hexToData(kma), modulusHex: decodedKiw),
              let pinEnc = oaepEncrypt(Data(pin.utf8), modulusHex: decodedKiw) else {
            throw APIError.message("Chiffrement OAEP impossible")
        }
        var finalizeParams: [String: String] = [
            "action": "ActionFinalize", "mode": "activate", "id": iwid,
            "lastsync": iwTsync, "version": "Generator-1.0/0.2.11",
            "lang": "fr", "ack": "", "macid": macid,
            "serial": serial, "code": smsCode,
            "Kma": dataToHex(kmaEnc), "pin": dataToHex(pinEnc),
            "name": "Android SDK built for x86_64 / UNKNOWN"
        ]
        finalizeParams.merge(rValues(synchro: false)) { (_, new) in new }
        let finalize = try await request(finalizeParams)
        guard finalize["err"] as? String == "OK" else {
            throw APIError.message("Finalisation de l'activation InWebo échouée (err=\(finalize["err"] as? String ?? "inconnu"))")
        }
        synchro(finalize)
        if let msN = finalize["ms_n"] as? String, msN == "1" {
            try await finalizeMS(finalize)
        }
        save()
    }

    // MARK: - Génération OTP

    func generateCode() async throws -> String {
        let setup = try await request([
            "action": "ActionSetup", "mode": "otp", "id": iwid,
            "lastsync": iwTsync, "version": "Generator-1.0/0.2.11",
            "macid": macid, "sid": iwsecid
        ])
        guard setup["err"] as? String == "OK", let ch = setup["challenge"] as? String else {
            throw APIError.message("Challenge OTP InWebo invalide")
        }
        challenge = ch

        var finalizeParams: [String: String] = [
            "action": "ActionFinalize", "mode": "otp", "id": iwid,
            "lastsync": iwTsync, "version": "Generator-1.0/0.2.11",
            "lang": "fr", "ack": "", "macid": macid,
            "keytype": "0", "sid": iwsecid
        ]
        finalizeParams.merge(rValues(synchro: false)) { (_, new) in new }
        let finalize = try await request(finalizeParams)
        guard finalize["err"] as? String == "OK", let d = finalize["defi"] as? String else {
            throw APIError.message("Finalisation OTP InWebo échouée (err=\(finalize["err"] as? String ?? "inconnu"))")
        }
        defi = d

        let password = iwK1 + ":" + defi + ":" + iwsecval
        let digest = Array(SHA256.hash(data: Data(password.utf8)))
        let first = (Int64(digest[0]) << 24) | (Int64(digest[1]) << 16) | (Int64(digest[2]) << 8) | Int64(digest[3])
        let second = (Int64(digest[4]) << 24) | (Int64(digest[5]) << 16) | (Int64(digest[6]) << 8) | Int64(digest[7])
        let nb = ((first & 0x0FFF_FFFF) * 1024) + (second & 1023)
        return numberToBase36(nb)
    }

    // MARK: - Réponses de challenge (R0/R1/R2)

    /// Calcule R0/R1/R2 à la manière de `get_r()` de l'intégration de référence.
    /// `synchro` est vrai uniquement dans le flux `ms_n` (R2 inclut alors le PIN).
    private func rValues(synchro: Bool) -> [String: String] {
        let iw = iwK0
        let r0 = sha256Hex(challenge + ";" + iw + ";" + serial)
        let r1 = sha256Hex(challenge + ";" + iw + ";" + iwK1)
        let r2 = synchro
            ? sha256Hex(challenge + ";" + iw + ";" + codepin)
            : sha256Hex(challenge + ";" + iw + ";")
        return ["R0": r0, "R1": r1, "R2": r2]
    }

    /// Met à jour l'état de session à partir d'une réponse `ActionFinalize`
    /// (id, clés K0/K1 déchiffrées AES-ECB avec le KMA, Tsync).
    private func synchro(_ xml: [String: Any]) {
        let kmaKey = hexToData(generateKMA(codepin))
        if let id = xml["id"] as? String, !id.isEmpty { iwid = id }
        if let k0 = xml["K0"] as? String, !k0.isEmpty,
           let dec = AESECB.crypt(hexToData(k0), key: kmaKey, encrypt: false) {
            iwK0 = dataToHex(dec)
        }
        if let k1 = xml["K1"] as? String, !k1.isEmpty,
           let dec = AESECB.crypt(hexToData(k1), key: kmaKey, encrypt: false) {
            iwK1 = dataToHex(dec)
        }
        if let dk1 = xml["dK1"] as? String, !dk1.isEmpty {
            iwK1 = String(sha256Hex("" + iwK1 + ";" + dk1).prefix(32))
        }
        if let tsync = xml["Tsync"] as? String, !tsync.isEmpty { iwTsync = tsync }
    }

    /// Flux « ms_n » (liaison du service mobile) requis par le serveur après
    /// l'activation pour établir `iwsecid` / `iwsecval` (nécessaires à l'OTP).
    private func finalizeMS(_ activationResponse: [String: Any]) async throws {
        guard let msKey = activationResponse["ms_key"] as? String,
              let msID = activationResponse["ms_id"] as? String,
              let sid = activationResponse["s_id"] as? String,
              let challengeValue = activationResponse["challenge"] as? String else {
            throw APIError.message("Réponse ms_n InWebo incomplète")
        }
        challenge = challengeValue
        let modulus = decodeOAEP(msKey, modulusHex: kfact)
        var randomBytes = Data(count: 16)
        for i in 0..<16 { randomBytes[i] = UInt8.random(in: 0...255) }
        guard let msVal = oaepEncrypt(randomBytes, modulusHex: modulus) else {
            throw APIError.message("Chiffrement ms_n OAEP impossible")
        }
        let kmaKey = hexToData(generateKMA(codepin))
        guard let secVal = AESECB.crypt(randomBytes, key: kmaKey, encrypt: true) else {
            throw APIError.message("Chiffrement ms_n AES impossible")
        }
        iwsecval = dataToHex(secVal)
        iwsecid = sid

        var params: [String: String] = [
            "action": "ActionFinalize", "mode": "ms",
            "ms_id0": msID, "ms_val0": dataToHex(msVal),
            "macid": macid, "id": iwid, "lastsync": iwTsync, "ms_n": "1"
        ]
        params.merge(rValues(synchro: true)) { (_, new) in new }
        let xml = try await request(params)
        guard xml["err"] as? String == "OK" else {
            throw APIError.message("Finalisation ms_n InWebo échouée (err=\(xml["err"] as? String ?? "inconnu"))")
        }
        synchro(xml)
    }

    // MARK: - Helpers

    private func sha256Hex(_ s: String) -> String {
        Data(SHA256.hash(data: Data(s.utf8))).map { String(format: "%02x", $0) }.joined()
    }

    private func numberToBase36(_ n: Int64) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        var value = n
        var out = ""
        while value > 0 {
            out.append(alphabet[Int(value % 36)])
            value /= 36
        }
        return out
    }

    private func hexToData(_ hex: String) -> Data {
        var s = hex
        if s.count % 2 != 0 { s = "0" + s }
        var data = Data()
        var index = s.startIndex
        while index < s.endIndex {
            let next = s.index(index, offsetBy: 2)
            data.append(UInt8(s[index..<next], radix: 16) ?? 0)
            index = next
        }
        return data
    }

    private func dataToHex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}
