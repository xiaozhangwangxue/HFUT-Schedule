import Foundation

struct AcademicWorkRest: Codable {
    let nameZh: String
    let courseUnitList: [AcademicPeriodTime]
    var title: String { nameZh.replacingOccurrences(of: "课表布局", with: "作息") }

    private enum CodingKeys: String, CodingKey { case nameZh, courseUnitList }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        nameZh = try values.decodeIfPresent(String.self, forKey: .nameZh) ?? "教务作息"
        courseUnitList = try values.decode([AcademicPeriodTime].self, forKey: .courseUnitList)
    }

    static func cached(semesterID: Int, defaults: UserDefaults = .standard) -> Self? {
        guard let key = cacheKey(semesterID: semesterID, defaults: defaults), let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    func cache(semesterID: Int, defaults: UserDefaults = .standard) {
        guard let key = Self.cacheKey(semesterID: semesterID, defaults: defaults) else { return }
        defaults.set(try? JSONEncoder().encode(self), forKey: key)
    }
    private static func cacheKey(semesterID: Int, defaults: UserDefaults) -> String? {
        guard let data = defaults.data(forKey: "academicStudentInfo"),
              let student = try? JSONDecoder().decode(AcademicStudentInfo.self, from: data), !student.studentID.isEmpty else { return nil }
        return "academicWorkRestV2.\(student.studentID).\(semesterID)"
    }
}

extension AcademicClient {
    func fetchWorkRest(semesterID: Int) async throws -> AcademicWorkRest {
        let context = try await loadStudentContext()
        let data = try await get("for-std/course-table/get-data", query: [
            URLQueryItem(name: "bizTypeId", value: "\(context.bizTypeID)"),
            URLQueryItem(name: "semesterId", value: "\(semesterID)"),
            URLQueryItem(name: "dataId", value: "\(context.studentID)")
        ])
        let term = try JSONDecoder().decode(AcademicTermResponse.self, from: data)
        guard let layout = term.timeTableLayoutId else { throw AcademicClientError.invalidData("教务暂未公布本学期作息") }
        let result = try await fetchWorkRest(layoutID: layout)
        result.cache(semesterID: semesterID)
        return result
    }

    func fetchWorkRest(layoutID: Int) async throws -> AcademicWorkRest {
        let body = try JSONSerialization.data(withJSONObject: ["timeTableLayoutId": layoutID])
        let data = try await request("ws/schedule-table/timetable-layout", method: "POST", body: body)
        struct Envelope: Decodable { let result: AcademicWorkRest }
        let result = try JSONDecoder().decode(Envelope.self, from: data).result
        UserDefaults.standard.set(try JSONEncoder().encode(result), forKey: "academicWorkRest.layout.\(layoutID)")
        return result
    }
}
