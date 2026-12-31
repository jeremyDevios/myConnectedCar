import CryptoKit
import Foundation
import Testing
@testable import myConnectedCarApp

private func data(hex: String) -> Data {
    var result = Data()
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        result.append(UInt8(hex[index..<next], radix: 16) ?? 0)
        index = next
    }
    return result
}

private func hex(_ data: Data) -> String {
    data.map { String(format: "%02x", $0) }.joined()
}

private func sha256Hex(_ text: String) -> String {
    hex(Data(SHA256.hash(data: Data(text.utf8))))
}

@MainActor
struct CryptoTests {
    @Test func powModMatchesReference() {
        let result = BigUInt.powMod(BigUInt.fromHex(Vectors.base), 17, BigUInt.fromHex(Vectors.modulus))
        #expect(BigUInt.toHex(result) == Vectors.power)
    }

    @Test func oaepUnpadsReferenceBlock() {
        let message = OAEP.unpad(data(hex: Vectors.oaepBlock), k: 128)
        #expect(message == Data("bonjour InWebo".utf8))
    }

    @Test func oaepRoundTrip() throws {
        let padded = try #require(OAEP.pad(Data("1234".utf8), k: 128))
        #expect(OAEP.unpad(padded, k: 128) == Data("1234".utf8))
    }
}

/// Faux serveur InWebo : rejoue le déroulé et note les paramètres reçus.
@MainActor
private final class FakeInWebo {
    private(set) var requests: [[String: String]] = []
    var asksForSecondExchange = false
    var rejectsActivation = false
    private var otpFinalizations = 0
    private let pin: String

    init(pin: String) { self.pin = pin }

    func answer(_ params: [String: String]) throws -> String {
        requests.append(params)
        let mode = params["mode"]
        if params["action"] == "ActionSetup" {
            if mode == "activate" {
                if rejectsActivation { return xml("ActionSetup", ["err": "NOK"]) }
                return xml("ActionSetup", ["err": "OK", "Kiw": Vectors.encryptedModulus, "Kfact": Vectors.modulus])
            }
            return xml("ActionSetup", ["err": "OK", "challenge": "challenge-otp"])
        }
        switch mode {
        case "activate":
            // K0 / K1 sont chiffrés avec la clé dérivée du PIN et du numéro de série.
            let kma = data(hex: String(sha256Hex(pin + ";" + (params["serial"] ?? "")).prefix(32)))
            let k1 = try #require(AESECB.crypt(Data(repeating: 0x11, count: 16), key: kma, encrypt: true))
            return xml("ActionFinalize", ["err": "OK", "id": "identifiant-serveur", "K1": hex(k1),
                                          "ms_n": "1", "ms_key": Vectors.encryptedModulus,
                                          "ms_id": "ms-1", "s_id": "service-1", "challenge": "challenge-ms"])
        case "ms":
            return xml("ActionFinalize", ["err": "OK"])
        default:
            otpFinalizations += 1
            var fields = ["err": "OK", "defi": "defi-\(otpFinalizations)"]
            if asksForSecondExchange && otpFinalizations == 1 { fields["J"] = "1" }
            return xml("ActionFinalize", fields)
        }
    }

    private func xml(_ root: String, _ fields: [String: String]) -> String {
        let body = fields.map { "<\($0.key)>\($0.value)</\($0.key)>" }.joined()
        return "<?xml version=\"1.0\"?><\(root)>\(body)</\(root)>"
    }

    func finalizations(mode: String) -> [[String: String]] {
        requests.filter { $0["action"] == "ActionFinalize" && $0["mode"] == mode }
    }
}

@MainActor
struct InWeboOTPTests {
    private let account = "test-otp-\(UUID().uuidString)"

    private func makeClient(_ server: FakeInWebo) -> InWeboOTP {
        InWeboOTP(stateAccount: account) { try server.answer($0) }
    }

    private func r2(_ challenge: String, pin: String) -> String {
        // K0 n'est pas fourni par le faux serveur : il reste vide.
        sha256Hex(challenge + ";;" + pin)
    }

    @Test func activationStartsWithAnEmptyIdentifier() async throws {
        defer { KeychainStore.delete(account: account) }
        let server = FakeInWebo(pin: "1234")
        try await makeClient(server).activate(smsCode: "000000", pin: "1234")

        #expect(server.requests.first?["id"] == "")
        #expect(server.finalizations(mode: "activate").first?["R2"] == r2("", pin: ""))
        // La liaison « ms » inclut le PIN et reprend l'identifiant attribué par le serveur.
        let link = try #require(server.finalizations(mode: "ms").first)
        #expect(link["R2"] == r2("challenge-ms", pin: "1234"))
        #expect(link["id"] == "identifiant-serveur")
    }

    @Test func codeGenerationKeepsThePINAfterReload() async throws {
        defer { KeychainStore.delete(account: account) }
        let server = FakeInWebo(pin: "1234")
        try await makeClient(server).activate(smsCode: "000000", pin: "1234")

        let restored = makeClient(server) // Relu depuis le Keychain.
        #expect(restored.isActivated)
        let code = try await restored.generateCode()

        #expect(!code.isEmpty)
        let otp = try #require(server.finalizations(mode: "otp").last)
        #expect(otp["R2"] == r2("challenge-otp", pin: "1234"))
        #expect(otp["sid"] == "service-1")
    }

    @Test func secondExchangeIsDoneWhenRequested() async throws {
        defer { KeychainStore.delete(account: account) }
        let server = FakeInWebo(pin: "1234")
        let client = makeClient(server)
        try await client.activate(smsCode: "000000", pin: "1234")
        server.asksForSecondExchange = true

        _ = try await client.generateCode()

        #expect(server.finalizations(mode: "otp").count == 2)
    }

    @Test func failedActivationKeepsThePreviousOne() async throws {
        defer { KeychainStore.delete(account: account) }
        let server = FakeInWebo(pin: "1234")
        let client = makeClient(server)
        try await client.activate(smsCode: "000000", pin: "1234")
        server.rejectsActivation = true

        await #expect(throws: APIError.self) { try await client.activate(smsCode: "111111", pin: "9999") }

        #expect(client.isActivated)
        _ = try await client.generateCode()
        #expect(server.finalizations(mode: "otp").last?["sid"] == "service-1")
    }

    @Test func parsesEmptyAndSelfClosingTags() throws {
        let result = try InWeboOTP.parse("<?xml version=\"1.0\"?><ActionFinalize><err>OK</err><J/><ack></ack></ActionFinalize>")
        #expect(result["err"] == "OK")
        #expect(result["J"] == "")
        #expect(result["ack"] == "")
    }
}
