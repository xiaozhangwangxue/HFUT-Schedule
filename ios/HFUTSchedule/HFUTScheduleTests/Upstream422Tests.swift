import XCTest
import UIKit
@testable import HFUTSchedule

final class HuiXinAuthenticationTests: XCTestCase {
    override func tearDown() { HuiXinFixtureProtocol.handler = nil; super.tearDown() }

    func testNewKeyboardMapsDigitsInForwardDirection() throws {
        let keyboard = HuiXinSecureKeyboard(numberKeyboard: "F*w6)%b~xe", uuid: "fixture-id")
        XCTAssertEqual(try keyboard.encodedPassword("012909"), "F*weFe$1$fixture-id")
    }

    func testInvalidKeyboardOrPINCannotBeSubmitted() {
        for keyboard in ["", "123", "12345678901"] {
            XCTAssertThrowsError(try HuiXinSecureKeyboard(numberKeyboard: keyboard, uuid: "id").encodedPassword("123456"))
        }
        for password in ["12345", "1234567", "12345X", "１２３４５６"] {
            XCTAssertThrowsError(try HuiXinSecureKeyboard(numberKeyboard: "0123456789", uuid: "id").encodedPassword(password))
        }
        XCTAssertThrowsError(try HuiXinSecureKeyboard(numberKeyboard: "0123456789", uuid: "").encodedPassword("123456"))
    }

    func testLoginFetchesFreshKeyboardThenSubmitsSnoNewEncodedForm() async throws {
        let lock = NSLock()
        var paths: [String] = []
        HuiXinFixtureProtocol.handler = { request in
            lock.lock(); paths.append(request.url!.path); lock.unlock()
            if request.url!.path == "/berserker-secure/keyboard" {
                XCTAssertEqual(request.url!.query, "order=0")
                XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
                return (200, #"{"code":200,"data":{"numberKeyboard":"F*w6)%b~xe","uuid":"fixture-id"}}"#)
            }
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertTrue(request.value(forHTTPHeaderField: "Authorization")!.hasPrefix("Basic "))
            let body = Self.body(request)
            let parts = URLComponents(string: "http://fixture/?" + body)!.queryItems!
            let fields = Dictionary(uniqueKeysWithValues: parts.map { ($0.name, $0.value ?? "") })
            XCTAssertEqual(fields["logintype"], "snoNew")
            XCTAssertEqual(fields["password"], "F*weFe$1$fixture-id")
            XCTAssertEqual(fields["username"], "fixture-student")
            XCTAssertFalse(body.contains("012909"))
            return (200, #"{"access_token":"fixture-access"}"#)
        }
        let token = try await HuiXinAuthentication(session: session()).login(username: "fixture-student", password: "012909")
        XCTAssertEqual(token, "fixture-access")
        XCTAssertEqual(paths, ["/berserker-secure/keyboard", "/berserker-auth/oauth/token"])
    }

    func testRejectedLoginDoesNotBecomeSuccessfulToken() async throws {
        HuiXinFixtureProtocol.handler = { request in
            if request.url!.path.contains("keyboard") { return (200, #"{"data":{"numberKeyboard":"0123456789","uuid":"id"}}"#) }
            return (400, #"{"error":"invalid_grant"}"#)
        }
        do {
            _ = try await HuiXinAuthentication(session: session()).login(username: "fixture", password: "123456")
            XCTFail("Rejected credentials must throw")
        } catch { XCTAssertTrue(error.localizedDescription.contains("密码")) }
    }

    func testConcurrentBalanceRequestsShareRefreshAndFailuresCanRetry() async throws {
        let refresh = HuiXinTokenRefresh(), counter = RefreshCounter()
        let values = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    try await refresh.token {
                        await counter.increment()
                        try await Task.sleep(for: .milliseconds(50))
                        return "fixture"
                    }
                }
            }
            var values: [String] = []; for try await value in group { values.append(value) }; return values
        }
        XCTAssertEqual(values, Array(repeating: "fixture", count: 8))
        let count = await counter.count
        XCTAssertEqual(count, 1)
        do { _ = try await refresh.token { throw URLError(.notConnectedToInternet) }; XCTFail() } catch { }
        let recovered = try await refresh.token { "recovered" }
        XCTAssertEqual(recovered, "recovered")
    }

    func testCurrentFeeNumbersAndPhoneAutofillRejectRetiredNumbers() {
        XCTAssertEqual(HuiXinFeeKind.electricHefei(building: "a", room: "b").itemID, 408)
        XCTAssertEqual(HuiXinFeeKind.electricXuancheng(room: "101").itemID, 414)
        XCTAssertEqual(HuiXinFeeKind.networkHefei.itemID, 413)
        XCTAssertEqual(HuiXinFeeKind.networkXuancheng.itemID, 417)
        XCTAssertEqual(HuiXinFeeKind.bathingHefei(phone: "").itemID, 410)
        XCTAssertEqual(HuiXinFeeKind.bathingXuancheng(phone: "").itemID, 445)
        XCTAssertEqual(HuiXinFeeKind.laundryHefei(phone: "").itemID, 416)
        for id in [222, 223, 26] {
            XCTAssertNil(HuiXinPhoneAutofill(phone: "13800138000", itemID: id,
                url: URL(string: "http://121.251.19.62/charge-app/?id=\(id)")!))
        }
    }

    func testJSONAuthenticationCodesAreRecognizedWithoutMessage() {
        XCTAssertTrue(CampusServiceClient.isAuthenticationFailure(["code": 401]))
        XCTAssertTrue(CampusServiceClient.isAuthenticationFailure(["code": "403"]))
        XCTAssertFalse(CampusServiceClient.isAuthenticationFailure(["code": 200, "msg": "操作成功"]))
    }

    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [HuiXinFixtureProtocol.self]
        return URLSession(configuration: config)
    }
    private static func body(_ request: URLRequest) -> String {
        if let data = request.httpBody { return String(decoding: data, as: UTF8.self) }
        guard let stream = request.httpBodyStream else { return "" }
        stream.open(); defer { stream.close() }
        var data = Data(), buffer = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(buffer, count: n) }
        return String(decoding: data, as: UTF8.self)
    }
}

private actor RefreshCounter { var count = 0; func increment() { count += 1 } }

@MainActor final class HuiXinURLSessionTests: XCTestCase {
    func testPortalAndChargeValidateExistingTokenBeforeOpeningWebPage() async throws {
        let token = MemoryHuiXinToken("fixture-existing")
        defer { HuiXinFixtureProtocol.handler = nil }
        HuiXinFixtureProtocol.handler = { request in
            XCTAssertEqual(request.url!.path, "/berserker-app/ykt/tsm/getCampusCards")
            XCTAssertEqual(request.value(forHTTPHeaderField: "synjones-auth"), "bearer fixture-existing")
            return (200, #"{"data":{"card":[]}}"#)
        }
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [HuiXinFixtureProtocol.self]
        let client = CampusServiceClient(configuration: config, huiXinTokenStorage: token.storage)
        let portal = try await client.huiXinPortalURL()
        let charge = try await client.huiXinChargeURL(itemID: 416)
        let payCode = try await client.huiXinPayCodeURL()
        XCTAssertEqual(payCode.path, "/plat/pay")
        XCTAssertEqual(URLComponents(url: payCode, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "fixture-existing")
        XCTAssertEqual(URLComponents(url: portal, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "fixture-existing")
        let fields = Dictionary(uniqueKeysWithValues: URLComponents(url: charge, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(fields["id"], "416"); XCTAssertEqual(fields["token"], "fixture-existing")
    }

    func testOldTokenRejectedInJSONIsReplacedBeforeCreatingPortalURL() async throws {
        let token = MemoryHuiXinToken("fixture-old")
        let oldStudent = UserDefaults.standard.object(forKey: "academicStudentInfo")
        defer {
            UserDefaults.standard.set(oldStudent, forKey: "academicStudentInfo")
            HuiXinFixtureProtocol.handler = nil
        }
        UserDefaults.standard.removeObject(forKey: "academicStudentInfo")
        HuiXinFixtureProtocol.handler = { request in
            if request.url!.path == "/berserker-app/ykt/tsm/getCampusCards" {
                if request.value(forHTTPHeaderField: "synjones-auth") == "bearer fixture-old" { return (200, #"{"code":401}"#) }
                XCTAssertEqual(request.value(forHTTPHeaderField: "synjones-auth"), "bearer fixture-new")
                return (200, #"{"data":{"card":[]}}"#)
            }
            XCTAssertEqual(request.url!.host, "cas.hfut.edu.cn")
            return (200, "synjones-auth=fixture-new")
        }
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [HuiXinFixtureProtocol.self]
        let portal = try await CampusServiceClient(configuration: config, huiXinTokenStorage: token.storage).huiXinPortalURL()
        XCTAssertEqual(URLComponents(url: portal, resolvingAgainstBaseURL: false)?.queryItems?.first?.value, "fixture-new")
        XCTAssertEqual(token.read(), "fixture-new")
    }
}

private final class MemoryHuiXinToken: @unchecked Sendable {
    private let lock = NSLock()
    private var value: String
    init(_ value: String) { self.value = value }
    func read() -> String { lock.lock(); defer { lock.unlock() }; return value }
    func write(_ value: String) { lock.lock(); defer { lock.unlock() }; self.value = value }
    var storage: HuiXinTokenStorage { .init(read: { self.read() }, write: { self.write($0) }) }
}

private final class HuiXinFixtureProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (Int, String))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        do {
            let (status, body) = try Self.handler!(request)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8)); client?.urlProtocolDidFinishLoading(self)
        } catch { client?.urlProtocol(self, didFailWithError: error) }
    }
    override func stopLoading() { }
}

@MainActor final class Upstream422EventTests: XCTestCase {
    private func file() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("events.json") }
    private func event(_ title: String = "示例日程") -> CustomEvent { CustomEvent(title: title, start: Date(timeIntervalSince1970: 1000), end: Date(timeIntervalSince1970: 2000)) }

    func testGroupRoundTripEditRemovalAndSingleDeletion() throws {
        let url = file(); defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = CustomEventStore(fileURL: url), one = event(), two = event()
        XCTAssertTrue(store.saveGroup([one, two], replacing: []))
        XCTAssertEqual(Set(store.events.compactMap(\.groupID)).count, 1)
        let restored = CustomEventStore(fileURL: url)
        XCTAssertEqual(restored.group(for: restored.events[0]).count, 2)
        var changed = restored.events; changed[0].title = "新标题"; changed[1].title = "新标题"
        XCTAssertTrue(restored.saveGroup(changed, replacing: Set(changed.map(\.id))))
        XCTAssertTrue(restored.remove(changed[0].id))
        XCTAssertEqual(restored.events.count, 1)
        XCTAssertTrue(restored.removeGroup(for: restored.events[0]))
        XCTAssertTrue(restored.events.isEmpty)
    }

    func testInvalidGroupIsAtomicAndUnrelatedEventSurvives() {
        let url = file(); defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = CustomEventStore(fileURL: url), original = event(), unrelated = event("另一日程")
        XCTAssertTrue(store.save(original)); XCTAssertTrue(store.save(unrelated))
        XCTAssertFalse(store.saveGroup([event("")], replacing: [original.id]))
        XCTAssertEqual(Set(store.events.map(\.id)), [original.id, unrelated.id])
        XCTAssertFalse(store.saveGroup([unrelated], replacing: [original.id]))
        XCTAssertEqual(store.events.count, 2)
    }

    func testRemovingTimePartKeepsOtherGroupsAndClearsSingleGroupID() {
        let url = file(); defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = CustomEventStore(fileURL: url), a = event(), b = event(), c = event()
        XCTAssertTrue(store.save(c)); XCTAssertTrue(store.saveGroup([a, b], replacing: []))
        XCTAssertTrue(store.saveGroup([store.events.first { $0.id == a.id }!], replacing: [a.id, b.id]))
        XCTAssertEqual(Set(store.events.map(\.id)), [a.id, c.id])
        XCTAssertNil(store.events.first { $0.id == a.id }?.groupID)
    }

    func testIndependentTimetableAppearanceBacksUpAndRejectsInvalidValues() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        defaults.set("dark", forKey: AppSettingsKey.timetableAppearance)
        XCTAssertEqual(BackupPreferences.capture(from: defaults)[AppSettingsKey.timetableAppearance], .string("dark"))
        XCTAssertNil(BackupPreferences.normalized([AppSettingsKey.timetableAppearance: .string("invalid")])[AppSettingsKey.timetableAppearance])
    }

    func testAcademicLayoutUsesSchoolPeriodNamesAndTimes() throws {
        let data = Data(#"{"nameZh":"翡翠湖课表布局","courseUnitList":[{"nameZh":"第一节","startTime":800,"endTime":845,"startTimeText":"08:00","endTimeText":"08:45"}]}"#.utf8)
        let value = try JSONDecoder().decode(AcademicWorkRest.self, from: data)
        XCTAssertEqual(value.title, "翡翠湖作息")
        XCTAssertEqual(value.courseUnitList.first?.startTimeText, "08:00")
    }

    func testRoutineCacheIsIsolatedByStudentAndSemester() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        let student = AcademicStudentInfo(studentID: "fixture-a", name: "示例", fields: [:])
        defaults.set(try JSONEncoder().encode(student), forKey: "academicStudentInfo")
        let value = try JSONDecoder().decode(AcademicWorkRest.self, from: Data(#"{"courseUnitList":[]}"#.utf8))
        value.cache(semesterID: 1, defaults: defaults)
        XCTAssertEqual(AcademicWorkRest.cached(semesterID: 1, defaults: defaults)?.title, "教务作息")
        XCTAssertNil(AcademicWorkRest.cached(semesterID: 2, defaults: defaults))
        defaults.set(try JSONEncoder().encode(AcademicStudentInfo(studentID: "fixture-b", name: "示例", fields: [:])), forKey: "academicStudentInfo")
        XCTAssertNil(AcademicWorkRest.cached(semesterID: 1, defaults: defaults))
    }

    func testLargeBackgroundIsDecodedToBoundedDisplaySize() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".jpg")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 2000), format: format).image { context in
            UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 4000, height: 2000))
        }
        try XCTUnwrap(image.jpegData(compressionQuality: 0.8)).write(to: url)
        let decoded = try XCTUnwrap(DisplayImageDecoder.image(at: url, maximumPixelSize: 1000)?.cgImage)
        XCTAssertEqual(decoded.width, 1000); XCTAssertEqual(decoded.height, 500)
    }

    func testCampusCardAvailableBalanceRoundsFloatingPointOverflow() {
        let card = HuiXinCard(account: "10001", name: "校园卡", balance: 10.1, unsettledAmount: 0.2,
                              autoTransferLimit: 0, autoTransferAmount: 0)
        XCTAssertEqual(card.availableBalance, 10.3)
        XCTAssertEqual(String(format: "%.2f", card.availableBalance), "10.30")

        let negativeUnsettled = HuiXinCard(account: "10002", name: "校园卡", balance: 12.34, unsettledAmount: -0.04,
                                           autoTransferLimit: 0, autoTransferAmount: 0)
        XCTAssertEqual(negativeUnsettled.availableBalance, 12.3)
    }

    func testDuplicatingTimePartCreatesIndependentCopyAndSavesAsGroup() {
        let url = file(); defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let store = CustomEventStore(fileURL: url)
        let original = CustomEvent(title: "实验课", detail: "带实验报告", location: "格物楼",
                                   start: Date(timeIntervalSince1970: 1_760_000_000),
                                   end: Date(timeIntervalSince1970: 1_760_003_600),
                                   kind: .event, groupID: "g1")
        let duplicate = original.duplicatedTimePart()
        XCTAssertNotEqual(duplicate.id, original.id)
        XCTAssertEqual(duplicate.start, original.start)
        XCTAssertEqual(duplicate.end, original.end)
        XCTAssertEqual(duplicate.location, original.location)
        XCTAssertEqual(duplicate.detail, original.detail)
        XCTAssertEqual(duplicate.groupID, original.groupID)
        XCTAssertTrue(store.saveGroup([original, duplicate], replacing: []))
        XCTAssertEqual(store.events.count, 2)
        XCTAssertEqual(Set(store.events.compactMap(\.groupID)).count, 1)
    }

    func testSemesterTitleFormattingAndNextSemesterVisibility() {
        XCTAssertEqual(AcademicPortal.semesterTitle(for: 354), "2026~2027学年上学期")
        XCTAssertEqual(AcademicPortal.semesterTitle(for: 374), "2026~2027学年下学期")
        XCTAssertEqual(AcademicPortal.shortSemesterTitle(for: 374), "26~27下")
        XCTAssertEqual(AcademicPortal.nextSemesterID - AcademicPortal.automaticSemesterID, 20)

        // 模拟用户曾设置过本学期(2026-09-07)的手动开学日，随后切到下学期(2027-03-01开学)课表
        let defaults = UserDefaults.standard
        let oldAuto = defaults.object(forKey: AppSettingsKey.autoTermStart)
        let oldManualStart = defaults.object(forKey: AppSettingsKey.manualTermStart)
        let oldManualSemester = defaults.object(forKey: AppSettingsKey.manualSemesterID)
        defer {
            if let oldAuto { defaults.set(oldAuto, forKey: AppSettingsKey.autoTermStart) } else { defaults.removeObject(forKey: AppSettingsKey.autoTermStart) }
            if let oldManualStart { defaults.set(oldManualStart, forKey: AppSettingsKey.manualTermStart) } else { defaults.removeObject(forKey: AppSettingsKey.manualTermStart) }
            if let oldManualSemester { defaults.set(oldManualSemester, forKey: AppSettingsKey.manualSemesterID) } else { defaults.removeObject(forKey: AppSettingsKey.manualSemesterID) }
        }

        defaults.set(false, forKey: AppSettingsKey.autoTermStart)
        defaults.set(374, forKey: AppSettingsKey.manualSemesterID)
        let staleTermStart = ScheduleCalendar.isoDate("2026-09-07")!
        defaults.set(staleTermStart.timeIntervalSince1970, forKey: AppSettingsKey.manualTermStart)

        let nextTermCourse = Course(
            name: "数据结构", teacher: "示例教师", location: "翠三教201",
            weekday: 1, startTime: "08:00", endTime: "09:40", colorIndex: 0,
            weekIndices: [1, 2], dates: ["2027-03-01", "2027-03-08"], source: "academic"
        )
        let derived = ScheduleCalendar.termStart(from: [nextTermCourse])
        XCTAssertEqual(derived.map(HolidayCalendarStore.key), "2027-03-01")
        let week1 = ScheduleCalendar.courses([nextTermCourse], in: 1)
        XCTAssertEqual(week1.map(\.name), ["数据结构"])
    }
}
