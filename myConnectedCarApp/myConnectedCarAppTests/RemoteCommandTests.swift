import Foundation
import Testing
@testable import myConnectedCarApp

/// Faux point d'entrée des jetons et compteur d'OTP consommés.
@MainActor
private final class FakeTokenServer {
    private(set) var bodies: [[String: String]] = []
    private(set) var otpCount = 0
    var refreshFailure: Error?
    var now = Date()
    let account = "test-remote-\(UUID().uuidString)"

    func makeManager() -> RemoteTokenManager {
        RemoteTokenManager(
            grant: { [self] body in
                bodies.append(body)
                if body["grant_type"] == "refresh_token", let refreshFailure { throw refreshFailure }
                return Data(#"{"access_token":"access-\#(bodies.count)","refresh_token":"refresh-\#(bodies.count)","expires_in":899}"#.utf8)
            },
            otpCode: { [self] in otpCount += 1; return "otp-\(otpCount)" },
            account: account,
            now: { [self] in now })
    }
}

@MainActor
struct RemoteTokenManagerTests {
    @Test func oneOTPServesSeveralCommands() async throws {
        let server = FakeTokenServer()
        let manager = server.makeManager()
        defer { manager.clear() }

        #expect(try await manager.accessToken() == "access-1")
        #expect(try await manager.accessToken() == "access-1")
        server.now += RemoteTokenManager.lifetime + 1
        #expect(try await manager.accessToken() == "access-2")

        #expect(server.otpCount == 1)
        #expect(server.bodies.last == ["grant_type": "refresh_token", "refresh_token": "refresh-1"])
    }

    @Test func rejectedRefreshTokenFallsBackToOTP() async throws {
        let server = FakeTokenServer()
        let manager = server.makeManager()
        defer { manager.clear() }
        _ = try await manager.accessToken()
        server.refreshFailure = APIError.http(400, "invalid_grant")
        server.now += RemoteTokenManager.lifetime + 1

        _ = try await manager.accessToken()

        #expect(server.otpCount == 2)
    }

    @Test func networkErrorDoesNotSpendAnOTP() async throws {
        let server = FakeTokenServer()
        let manager = server.makeManager()
        defer { manager.clear() }
        _ = try await manager.accessToken()
        server.refreshFailure = URLError(.timedOut)
        server.now += RemoteTokenManager.lifetime + 1

        await #expect(throws: URLError.self) { try await manager.accessToken() }

        #expect(server.otpCount == 1)
    }

    @Test func invalidatedTokenIsRefreshed() async throws {
        let server = FakeTokenServer()
        let manager = server.makeManager()
        defer { manager.clear() }
        _ = try await manager.accessToken()

        manager.invalidateAccessToken()

        #expect(try await manager.accessToken() == "access-2")
        #expect(server.otpCount == 1)
    }
}

@MainActor
struct PreconditioningTests {
    private func programs(_ json: String) throws -> [PreconditioningProgram]? {
        let status = try JSONDecoder().decode(VehicleStatus.self, from: Data("""
        {"preconditioning":{"airConditioning":{"status":"Disabled","programs":\(json)}}}
        """.utf8))
        return status.preconditioningPrograms
    }

    @Test func existingScheduleIsSentBack() throws {
        let decoded = try programs("""
        [{"slot":2,"enabled":true,"start":"PT7H30M","recurrence":"Weekly","occurence":{"day":["Mon","Fri"]}}]
        """)
        let command = try ThermalPrograms.command(from: decoded)

        #expect(command["program2"] == ThermalProgram(day: [1, 0, 0, 0, 1, 0, 0], hour: 7, minute: 30, on: 1))
        #expect(command["program1"] == .empty)
        #expect(command.count == 4)
    }

    @Test func commandFormatIsAccepted() throws {
        let decoded = try programs(#"[{"day":[0,1,0,0,0,0,0],"hour":8,"minute":5,"on":1}]"#)
        let command = try ThermalPrograms.command(from: decoded)
        #expect(command["program1"] == ThermalProgram(day: [0, 1, 0, 0, 0, 0, 0], hour: 8, minute: 5, on: 1))
    }

    @Test func unknownFormatBlocksTheCommandInsteadOfErasing() throws {
        let decoded = try programs(#"[{"heure":"07:30","actif":true}]"#)
        #expect(decoded?.first?.receivedKeys == ["actif", "heure"])
        #expect(throws: ThermalProgramError.self) { try ThermalPrograms.command(from: decoded) }
    }

    @Test func noScheduleSendsEmptySlots() throws {
        let command = try ThermalPrograms.command(from: nil)
        #expect(command.values.allSatisfy { $0 == .empty })
    }

    @Test func payloadFollowsTheReference() throws {
        let date = Date(timeIntervalSince1970: 0)
        let uuid = try #require(UUID(uuidString: "00000000-0000-0000-0000-0000000000AB"))
        let payload = RemoteCommandClient.preconditioningPayload(
            vin: "VIN", customerID: "AC-ACNT1", remoteToken: "jeton", activate: true,
            programs: ["program1": .empty], date: date, uuid: uuid)

        #expect(payload["correlation_id"] as? String == "000000000000000000000000000000ab19700101000000000")
        #expect(payload["req_date"] as? String == "1970-01-01T00:00:00Z")
        let parameters = try #require(payload["req_parameters"] as? [String: Any])
        #expect(parameters["asap"] as? String == "activate")
        #expect(JSONSerialization.isValidJSONObject(payload))
    }

    @Test func mqttPacketsAreWellFormed() {
        let publish = MQTTClient.publishPacket(topic: "a/b", payload: "x")
        #expect(Array(publish) == [0x30, 0x06, 0x00, 0x03, 0x61, 0x2F, 0x62, 0x78])
        let connect = MQTTClient.connectPacket(clientID: "c", username: "u", password: "p")
        #expect(connect.first == 0x10)
        #expect(Int(connect[connect.startIndex + 1]) == connect.count - 2)
    }
}

@MainActor
private final class FakeVehicle {
    var sent: [Bool] = []
    var report = ClimateReport(isActive: false, reportedAt: nil)
}

@MainActor
struct ClimateModelTests {
    private func makeModel(_ vehicle: FakeVehicle) -> ClimateModel {
        ClimateModel(isActive: false, send: { _, _, _, activate in vehicle.sent.append(activate) },
                     confirmationDelays: [.milliseconds(10), .milliseconds(10)], isDemo: false)
    }

    private func toggle(_ model: ClimateModel, _ vehicle: FakeVehicle) async {
        await model.toggle(vin: "VIN", customerID: "AC-ACNT1", programs: nil) { vehicle.report }
    }

    @Test func buttonFollowsTheCommandUntilTheVehicleConfirms() async {
        let vehicle = FakeVehicle()
        let model = makeModel(vehicle)

        await toggle(model, vehicle)
        #expect(model.isActive)
        #expect(model.isAwaitingConfirmation)

        vehicle.report = ClimateReport(isActive: true, reportedAt: Date())
        await model.waitForConfirmation()

        #expect(model.isActive)
        #expect(!model.isAwaitingConfirmation)
    }

    @Test func unconfirmedCommandRevertsToTheReportedState() async {
        let vehicle = FakeVehicle()
        let model = makeModel(vehicle)

        await toggle(model, vehicle)
        await model.waitForConfirmation()

        #expect(!model.isActive)
        #expect(!model.isAwaitingConfirmation)
        #expect(model.message != nil)
    }

    @Test func staleReportDoesNotConfirm() async {
        let vehicle = FakeVehicle()
        let model = makeModel(vehicle)
        await toggle(model, vehicle)

        model.update(ClimateReport(isActive: true, reportedAt: Date().addingTimeInterval(-3600)))

        #expect(model.isAwaitingConfirmation)
    }

    @Test func aSecondPressSendsTheOppositeCommand() async {
        let vehicle = FakeVehicle()
        let model = makeModel(vehicle)

        await toggle(model, vehicle)
        await toggle(model, vehicle)

        #expect(vehicle.sent == [true, false])
    }
}
