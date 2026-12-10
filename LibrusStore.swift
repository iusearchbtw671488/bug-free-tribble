import Foundation
import Combine
import Security
import UserNotifications

enum DiarySection: String, CaseIterable, Identifiable, Hashable, Codable {
    case grade, note, attendance, timetable, homework, agenda, message, announcement, realization
    case justification, trip, schoolFile, library, freeDay, substitution, luckyNumber
    var id: String { rawValue }

    func title(_ language: AppLanguage) -> String {
        switch (self, language) {
        case (.grade, .polish): "Oceny"
        case (.grade, .english): "Grades"
        case (.note, .polish): "Uwagi"
        case (.note, .english): "Behaviour notes"
        case (.attendance, .polish): "Frekwencja"
        case (.attendance, .english): "Attendance"
        case (.timetable, .polish): "Plan lekcji"
        case (.timetable, .english): "Timetable"
        case (.homework, .polish): "Zadania domowe"
        case (.homework, .english): "Homework"
        case (.agenda, .polish): "Terminarz"
        case (.agenda, .english): "Agenda"
        case (.message, .polish): "Wiadomości"
        case (.message, .english): "Messages"
        case (.announcement, .polish): "Ogłoszenia"
        case (.announcement, .english): "Announcements"
        case (.realization, .polish): "Zrealizowane lekcje"
        case (.realization, .english): "Completed lessons"
        case (.justification, .polish): "Usprawiedliwienia"
        case (.justification, .english): "Absence justifications"
        case (.trip, .polish): "Wycieczki szkolne"
        case (.trip, .english): "School trips"
        case (.schoolFile, .polish): "Pliki szkoły"
        case (.schoolFile, .english): "School documents"
        case (.library, .polish): "Biblioteka"
        case (.library, .english): "Library"
        case (.freeDay, .polish): "Dni wolne"
        case (.freeDay, .english): "Days off"
        case (.substitution, .polish): "Zastępstwa"
        case (.substitution, .english): "Substitutions"
        case (.luckyNumber, .polish): "Szczęśliwy numerek"
        case (.luckyNumber, .english): "Lucky number"
        }
    }
}

struct DiaryEntry: Identifiable, Codable {
    let id: String
    let section: DiarySection
    let title: String
    let subtitle: String
    let date: String
    let details: [String: String]

}

private struct FetchedDiaryData {
    let entries: [DiaryEntry]
    let loadedSections: Set<DiarySection>
    let unavailableSections: Set<DiarySection>
}

@MainActor
final class LibrusStore: ObservableObject {
    @Published private(set) var entries: [DiaryEntry] = []
    @Published private(set) var isConnected = false
    @Published private(set) var isLoading = false
    @Published private(set) var lastSync: Date?
    @Published private(set) var weekStart = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
    @Published private(set) var unavailableSections: Set<DiarySection> = []
    @Published private(set) var recentChanges: [DiaryEntry] = []
    @Published var errorMessage: String?
    @Published private(set) var username = ""

    private var service: LibrusService?
    private let keychain = LibrusCredentialStore()
    private let seenKey = "seenLibrusEntryIDs"
    private let changesKey = "recentLibrusChanges"
    private let syncInterval: TimeInterval = 15 * 60
    private var syncTask: Task<Void, Never>?
    private var connectionGeneration = 0

    init() {
        if let data = UserDefaults.standard.data(forKey: changesKey),
           let saved = try? JSONDecoder().decode([DiaryEntry].self, from: data) {
            recentChanges = saved.filter(Self.isNotificationEvent)
        }
    }

    func restoreSession() async {
        guard let credentials = keychain.read() else { return }
        await signIn(username: credentials.username, password: credentials.password, remember: true)
    }

    func signIn(username: String, password: String, remember: Bool) async {
        guard !isLoading else { return }
        connectionGeneration += 1
        let generation = connectionGeneration
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoading = true
        errorMessage = nil
        let client = LibrusService()
        do {
            try await client.signIn(username: cleanUsername, password: password)
            guard generation == connectionGeneration else { await client.logout(); return }
            service = client
            self.username = cleanUsername
            isConnected = true
            if let previous = keychain.read()?.username, previous != cleanUsername {
                UserDefaults.standard.removeObject(forKey: seenKey)
                UserDefaults.standard.removeObject(forKey: changesKey)
                recentChanges = []
            }
            if remember { keychain.save(username: cleanUsername, password: password) }
            else { keychain.delete() }
            isLoading = false
            await sync(notify: false)
        } catch {
            await client.logout()
            if generation == connectionGeneration {
                service = nil
                isConnected = false
                errorMessage = error.localizedDescription
            }
        }
        if generation == connectionGeneration { isLoading = false }
    }

    func signOut() async {
        connectionGeneration += 1
        syncTask?.cancel()
        if let service { await service.logout() }
        service = nil
        isConnected = false
        isLoading = false
        username = ""
        entries = []
        recentChanges = []
        errorMessage = nil
        keychain.delete()
        UserDefaults.standard.removeObject(forKey: seenKey)
        UserDefaults.standard.removeObject(forKey: changesKey)
    }

    func sync(notify: Bool = true) async {
        guard let service, !isLoading else { return }
        let generation = connectionGeneration
        isLoading = true
        defer { if generation == connectionGeneration { isLoading = false } }
        do {
            let fetched = try await Self.fetchEntries(using: service, weekStart: weekStart)
            guard generation == connectionGeneration, isConnected else { return }
            guard !fetched.loadedSections.isEmpty else { throw LibrusServiceError.invalidResponse }
            let current = entries.filter { !fetched.loadedSections.contains($0.section) } + fetched.entries
            unavailableSections = fetched.unavailableSections
            let oldIDs = Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? [])
            let newEntries = current.filter { !oldIDs.contains($0.id) }
            entries = current.sorted { $0.date.localizedStandardCompare($1.date) == .orderedDescending }
            lastSync = Date()
            errorMessage = nil
            UserDefaults.standard.set(Array(Set(current.map(\.id)).suffix(2000)), forKey: seenKey)
            let alertEntries = notify && !oldIDs.isEmpty ? newEntries.filter(Self.isNotificationEvent) : []
            if !alertEntries.isEmpty {
                var ids = Set<String>()
                recentChanges = (alertEntries + recentChanges).filter { ids.insert($0.id).inserted }.prefix(50).map { $0 }
                if let data = try? JSONEncoder().encode(recentChanges) {
                    UserDefaults.standard.set(data, forKey: changesKey)
                }
                let rawLanguage = UserDefaults.standard.string(forKey: "appLanguage") ?? AppLanguage.polish.rawValue
                await LocalDiaryNotifications.send(alertEntries, language: AppLanguage(rawValue: rawLanguage) ?? .polish)
            }
        } catch {
            if generation == connectionGeneration { errorMessage = error.localizedDescription }
        }
    }

    func startForegroundSync() {
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(self?.syncInterval ?? 900))
                guard !Task.isCancelled else { break }
                await self?.sync()
            }
        }
    }

    func entries(in section: DiarySection) -> [DiaryEntry] {
        entries.filter { $0.section == section }
    }

    private static func isNotificationEvent(_ entry: DiaryEntry) -> Bool {
        switch entry.section {
        case .grade, .note, .substitution:
            return true
        case .attendance:
            let presence = (entry.details["Presence"] ?? "").lowercased()
            if ["true", "1", "yes", "tak"].contains(presence) { return false }
            if ["false", "0", "no", "nie"].contains(presence) { return true }
            let title = entry.title.lowercased()
            return ["nieobec", "spóź", "absen", "late"].contains { title.contains($0) }
        default:
            return false
        }
    }

    func shiftWeek(by amount: Int) async {
        guard let service, !isLoading,
              let shifted = Calendar(identifier: .iso8601).date(byAdding: .weekOfYear, value: amount, to: weekStart) else { return }
        let generation = connectionGeneration
        let newWeekStart = Calendar(identifier: .iso8601).dateInterval(of: .weekOfYear, for: shifted)?.start ?? shifted
        isLoading = true
        defer { if generation == connectionGeneration { isLoading = false } }
        do {
            let date = Self.apiDate(newWeekStart)
            let json = try await service.getJSON("/gateway/api/2.0/Timetables?weekStart=" + date)
            var lookups: [String: [String: [String: Any]]] = [:]
            for (endpoint, root) in [("Subjects", "Subjects"), ("Users", "Users"), ("Classrooms", "Classrooms")] {
                if let payload = try? await service.getReferenceJSON("/gateway/api/2.0/" + endpoint) {
                    var values: [String: [String: Any]] = [:]
                    for row in Self.array(payload, key: root) {
                        if let id = Self.string(row["Id"]) { values[id] = row }
                    }
                    lookups[endpoint] = values
                }
            }
            let entries = Self.timetableRows(json).enumerated().compactMap {
                Self.makeEntry(section: .timetable, row: $0.element, index: $0.offset, lookups: lookups)
            }
            guard generation == connectionGeneration else { return }
            weekStart = newWeekStart
            self.entries = self.entries.filter { $0.section != .timetable } + entries
            unavailableSections.remove(.timetable)
        } catch {
            if generation == connectionGeneration { errorMessage = error.localizedDescription }
        }
    }

    func loadFullMessage(_ entry: DiaryEntry) async -> String? {
        guard entry.section == .message, let service,
              let messageId = entry.details["Message ID"],
              let mailbox = entry.details["Mailbox"] else { return nil }
        do {
            let payload = try await service.getMessages(path: "\(mailbox)/messages/\(messageId)")
            guard let object = payload as? [String: Any] else { return nil }
            let message = (object["data"] as? [String: Any]) ?? object
            guard let encoded = message["Message"] as? String,
                  let data = Data(base64Encoded: encoded),
                  let source = String(data: data, encoding: .utf8) else { return nil }
            return Self.cleanMessage(source)
        } catch {
            return nil
        }
    }

    private static func fetchEntries(using service: LibrusService, weekStart: Date) async throws -> FetchedDiaryData {
        let base = "/gateway/api/2.0/"
        _ = try await service.getJSON(base + "Me")
        let endpoints: [(DiarySection, String, String)] = [
            (.grade, "Grades", "Grades"),
            (.grade, "PointGrades", "Grades"),
            (.grade, "DescriptiveGrades", "Grades"),
            (.grade, "BaseTextGrades", "Grades"),
            (.grade, "BehaviourGrades/Points", "Grades"),
            (.note, "Notes", "Notes"),
            (.attendance, "Attendances", "Attendances"),
            (.justification, "Justifications", "data"),
            (.homework, "HomeWorkAssignments", "HomeWorkAssignments"),
            (.agenda, "HomeWorks", "HomeWorks"),
            (.announcement, "SchoolNotices", "SchoolNotices"),
            (.realization, "Realizations", "Realizations"),
            (.trip, "SchoolTrips", "Data"),
            (.schoolFile, "SchoolFiles", "Data"),
            (.library, "EbiblioLendings", "lendings"),
            (.freeDay, "SchoolFreeDays", "SchoolFreeDays"),
            (.substitution, "Calendars/Substitutions", "Substitutions")
        ]
        var responses: [DiarySection: [[String: Any]]] = [:]
        var loadedSections = Set<DiarySection>()
        for (section, endpoint, root) in endpoints {
            do {
                let json = try await service.getJSON(base + endpoint)
                responses[section, default: []] += array(json, key: root)
                loadedSections.insert(section)
            } catch {
                // A school/account may not expose every module. Other sections still load.
            }
        }

        if let json = try? await service.getJSON(base + "Timetables?weekStart=" + apiDate(weekStart)) {
            responses[.timetable] = timetableRows(json)
            loadedSections.insert(.timetable)
        }
        var allMessages: [[String: Any]] = []
        var messagesLoaded = false
        for mailbox in ["inbox", "outbox", "notes", "alerts", "substitutions", "absences", "justifications"] {
            let path = mailbox == "outbox" ? "/outbox/messages?limit=50" : "/\(mailbox)/messages?limit=50"
            if let json = try? await service.getMessages(path: path) {
                messagesLoaded = true
                var rows = array(json, key: "data")
                for index in rows.indices { rows[index]["_mailbox"] = mailbox }
                allMessages += rows
            }
        }
        if messagesLoaded {
            responses[.message] = allMessages
            loadedSections.insert(.message)
        }
        if let json = try? await service.getJSON(base + "LuckyNumbers"),
           let object = json as? [String: Any], let number = object["LuckyNumber"] as? [String: Any] {
            responses[.luckyNumber] = [number]
            loadedSections.insert(.luckyNumber)
        }

        var lookups: [String: [String: [String: Any]]] = [:]
        for (endpoint, root) in [("Subjects", "Subjects"), ("Users", "Users"), ("Classrooms", "Classrooms"),
                                  ("Grades/Categories", "Categories"), ("Grades/Comments", "Comments"),
                                  ("PointGrades/Comments", "Comments"), ("DescriptiveGrades/Comments", "Comments"),
                                  ("BehaviourGrades/Points/Comments", "Comments"),
                                  ("Notes/Categories", "Categories"), ("Attendances/Types", "Types"),
                                  ("Lessons", "Lessons")] {
            if let json = try? await service.getReferenceJSON(base + endpoint) {
                var values: [String: [String: Any]] = [:]
                for row in array(json, key: root) {
                    if let id = string(row["Id"]) { values[id] = row }
                }
                lookups[endpoint] = values
            }
        }

        var result: [DiaryEntry] = []
        for (section, rows) in responses {
            for (index, row) in rows.enumerated() {
                if let entry = makeEntry(section: section, row: row, index: index, lookups: lookups) { result.append(entry) }
            }
        }
        let expected = Set([DiarySection.grade, .note, .attendance, .timetable, .homework, .agenda,
                            .message, .announcement, .realization, .justification, .trip, .schoolFile,
                            .library, .freeDay, .substitution, .luckyNumber])
        return FetchedDiaryData(entries: result, loadedSections: loadedSections,
                                unavailableSections: expected.subtracting(loadedSections))
    }

    private static func makeEntry(section: DiarySection, row: [String: Any], index: Int,
                                  lookups: [String: [String: [String: Any]]]) -> DiaryEntry? {
        func lookup(_ path: String, _ id: String?) -> [String: Any]? {
            guard let id else { return nil }
            return lookups[path]?[id]
        }
        func refId(_ value: Any?) -> String? {
            if let ref = value as? [String: Any] { return string(ref["Id"]) }
            return string(value)
        }
        func personName(_ row: [String: Any]?) -> String {
            guard let row else { return "" }
            return [string(row["FirstName"]), string(row["LastName"])].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        }

        var title = ""
        var subtitle = ""
        var date = string(row["Date"]) ?? string(row["AddDate"]) ?? ""
        var details = row.reduce(into: [String: String]()) { result, pair in
            if let value = pair.value as? String { result[pair.key] = value }
            else if let value = pair.value as? NSNumber { result[pair.key] = value.stringValue }
        }

        switch section {
        case .grade:
            let subjectId = refId(row["Subject"])
            let categoryId = refId(row["Category"])
            let teacherId = refId(row["AddedBy"])
            let category = lookup("Grades/Categories", categoryId)
            let subjectName = string(lookup("Subjects", subjectId)?["Name"])
            let categoryName = string(category?["Name"])
            title = string(row["Grade"]) ?? string(row["Value"]) ?? "—"
            subtitle = [subjectName, categoryName].compactMap { $0 }.joined(separator: " · ")
            details["Subject"] = subjectName ?? ""
            details["Teacher"] = personName(lookup("Users", teacherId))
            details["Category"] = string(category?["Name"]) ?? ""
            details["Weight"] = string(category?["Weight"]) ?? ""
            let commentIds = (row["Comments"] as? [[String: Any]] ?? []).compactMap { refId($0) }
            let commentEndpoints = ["Grades/Comments", "PointGrades/Comments", "DescriptiveGrades/Comments", "BehaviourGrades/Points/Comments"]
            details["Comments"] = commentIds.flatMap { id in commentEndpoints.compactMap { string(lookup($0, id)?["Text"]) } }.joined(separator: "\n")
        case .note:
            title = string(row["Text"]) ?? ""
            let teacherId = refId(row["Teacher"])
            let categoryId = refId(row["Category"])
            subtitle = personName(lookup("Users", teacherId))
            details["Teacher"] = subtitle
            details["Category"] = string(lookup("Notes/Categories", categoryId)?["CategoryName"]) ?? ""
            details["Sentiment"] = string(row["Positive"]) ?? ""
        case .attendance:
            let typeId = refId(row["Type"])
            let type = lookup("Attendances/Types", typeId)
            let lessonId = refId(row["Lesson"])
            let lesson = lookup("Lessons", lessonId)
            let subjectId = refId(lesson?["Subject"])
            title = string(type?["Name"]) ?? "Attendance"
            subtitle = string(lookup("Subjects", subjectId)?["Name"]) ?? ""
            details["Subject"] = subtitle
            details["Lesson"] = string(row["LessonNo"]) ?? ""
            details["Presence"] = string(type?["IsPresenceKind"]) ?? ""
        case .timetable:
            let subjectId = refId(row["Subject"])
            let teacherId = refId(row["Teacher"])
            let roomId = refId(row["Classroom"])
            title = string(lookup("Subjects", subjectId)?["Name"]) ?? "Lesson"
            subtitle = [string(row["HourFrom"]), personName(lookup("Users", teacherId)), string(lookup("Classrooms", roomId)?["Name"])].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            date = string(row["Date"]) ?? date
            details["Teacher"] = personName(lookup("Users", teacherId))
            details["Room"] = string(lookup("Classrooms", roomId)?["Name"]) ?? ""
            details["Original teacher"] = personName(lookup("Users", refId(row["OrgTeacher"])))
            details["LessonNo"] = string(row["LessonNo"]) ?? ""
            details["HourFrom"] = string(row["HourFrom"]) ?? ""
            details["HourTo"] = string(row["HourTo"]) ?? ""
            let substitutionFlag = string(row["IsSubstitutionClass"])?.lowercased() ?? ""
            details["IsSubstitutionClass"] = ["true", "1", "yes", "tak"].contains(substitutionFlag) ? "true" : "false"
            details["Original subject"] = string(row["OrgSubjectName"])
                ?? string((row["OrgSubject"] as? [String: Any])?["Name"])
                ?? string(lookup("Subjects", refId(row["OrgSubject"]))?["Name"]) ?? ""
        case .homework:
            title = string(row["Topic"]) ?? "Homework"
            subtitle = string(row["Text"]) ?? ""
            details["Teacher"] = personName(lookup("Users", refId(row["Teacher"])))
            details["Due date"] = string(row["DueDate"]) ?? ""
        case .agenda:
            let categoryName = string(row["CategoryName"]) ?? ""
            let content = string(row["Content"]) ?? string(row["Text"]) ?? ""
            let categoryIsTest = ["sprawdzian", "kartkówka", "test", "exam", "quiz"].contains {
                categoryName.localizedCaseInsensitiveContains($0)
            }
            title = categoryIsTest ? categoryName : (content.isEmpty ? (categoryName.isEmpty ? "Agenda" : categoryName) : content)
            subtitle = categoryIsTest ? content : (string(row["Date"]) ?? "")
            details["Time"] = string(row["TimeFrom"]) ?? ""
            details["Category"] = categoryName
            details["Description"] = string(row["Description"]) ?? string(row["Details"]) ?? content
            details["Subject"] = string(lookup("Subjects", refId(row["Subject"]))?["Name"]) ?? ""
            details["LessonNo"] = string(row["LessonNo"]) ?? ""
        case .message:
            title = string(row["topic"]) ?? string(row["Topic"]) ?? "Message"
            let sender = string(row["senderName"]) ?? [string(row["senderFirstName"]), string(row["senderLastName"])].compactMap { $0 }.joined(separator: " ")
            subtitle = [sender, string(row["sendDate"])].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            details["Content"] = ""
            details["Mailbox"] = string(row["_mailbox"]) ?? "inbox"
            details["Message ID"] = string(row["messageId"]) ?? string(row["id"]) ?? ""
        case .announcement:
            title = string(row["Subject"]) ?? string(row["Title"]) ?? "Announcement"
            subtitle = string(row["Date"]) ?? ""
            details["Content"] = string(row["Content"]) ?? string(row["Text"]) ?? ""
        case .realization:
            title = string(row["Topic"]) ?? "Lesson"
            let lessonId = refId(row["Lesson"])
            let lesson = lookup("Lessons", lessonId)
            let subjectName = string(lookup("Subjects", refId(lesson?["Subject"]))?["Name"]) ?? ""
            subtitle = [subjectName, string(row["Date"])].compactMap { $0 }.joined(separator: " · ")
            details["Subject"] = subjectName
        case .justification:
            title = string(row["messageFromParent"]) ?? "Absence justification"
            subtitle = string(row["justificationStatus"]) ?? ""
            date = string(row["postDate"]) ?? string(row["dateFrom"]) ?? date
            details["Date from"] = string(row["dateFrom"]) ?? ""
            details["Date to"] = string(row["dateTo"]) ?? ""
            details["Status"] = subtitle
        case .trip:
            title = string(row["destination"]) ?? "School trip"
            subtitle = [string(row["termFrom"]), string(row["termTo"])].compactMap { $0 }.joined(separator: " – ")
            details["Route"] = string(row["route"]) ?? ""
            details["Coordinator"] = [string(row["coordinatorName"]), string(row["creatorName"]), string(row["creatorLastName"])].compactMap { $0 }.joined(separator: " ")
        case .schoolFile:
            title = string(row["displayName"]) ?? "School document"
            subtitle = string(row["addedOnDate"]) ?? ""
            details["File status"] = string(row["fileStatus"]) ?? ""
            details["Download path"] = string(row["downloadUrl"]) ?? ""
        case .library:
            title = string(row["title"]) ?? "Book"
            subtitle = string(row["author"]) ?? ""
            date = string(row["lendedAt"]) ?? date
            details["Due date"] = string(row["dueDate"]) ?? ""
        case .freeDay:
            title = string(row["Name"]) ?? "Day off"
            subtitle = [string(row["DateFrom"]), string(row["DateTo"])].compactMap { $0 }.joined(separator: " – ")
        case .substitution:
            let cancelled = (row["IsCancelled"] as? Bool == true) || string(row["IsCancelled"]) == "1"
            let subjectName = string(row["SubjectName"])
                ?? string((row["Subject"] as? [String: Any])?["Name"])
                ?? string(lookup("Subjects", refId(row["Subject"]))?["Name"])
            title = cancelled ? "Cancelled lesson" : (subjectName ?? "Substitution")
            let substitutionTeacher = personName(lookup("Users", refId(row["Teacher"])))
            subtitle = [string(row["HourFrom"]), string(row["ClassroomSymbol"])].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            details["Date"] = string(row["Date"]) ?? ""
            details["Lesson"] = string(row["LessonNo"]) ?? ""
            details["Room"] = string(row["ClassroomSymbol"]) ?? ""
            details["OrgDate"] = string(row["OrgDate"]) ?? ""
            details["OrgLessonNo"] = string(row["OrgLessonNo"]) ?? ""
            details["Original subject"] = string(row["OrgSubjectName"])
                ?? string((row["OrgSubject"] as? [String: Any])?["Name"])
                ?? string(lookup("Subjects", refId(row["OrgSubject"]))?["Name"]) ?? ""
            details["Original teacher"] = personName(lookup("Users", refId(row["OrgTeacher"])))
            details["Teacher"] = substitutionTeacher
            details["HourFrom"] = string(row["HourFrom"]) ?? ""
            details["HourTo"] = string(row["HourTo"]) ?? ""
        case .luckyNumber:
            title = string(row["LuckyNumber"]) ?? "—"
            subtitle = string(row["LuckyNumberDay"]) ?? ""
        }

        if title.isEmpty { return nil }
        let rawId = string(row["Id"]) ?? string(row["id"]) ?? "\(section.rawValue)-\(index)-\(date)-\(title)"
        return DiaryEntry(id: "\(section.rawValue)-\(rawId)", section: section, title: title,
                          subtitle: subtitle, date: date, details: details)
    }

    private static func array(_ json: Any, key: String) -> [[String: Any]] {
        guard let object = json as? [String: Any] else { return [] }
        if let rows = object[key] as? [[String: Any]] { return rows }
        if let data = object["data"] as? [[String: Any]], key == "data" { return data }
        return []
    }

    private static func timetableRows(_ json: Any) -> [[String: Any]] {
        guard let object = json as? [String: Any], let timetable = object["Timetable"] as? [String: Any] else { return [] }
        var result: [[String: Any]] = []
        for (date, slotsValue) in timetable {
            guard let slots = slotsValue as? [Any] else { continue }
            for slot in slots {
                guard let lessons = slot as? [[String: Any]] else { continue }
                for lesson in lessons {
                    var row = lesson
                    row["Date"] = date
                    row["SubjectName"] = (lesson["Subject"] as? [String: Any])?["Name"]
                    row["TeacherName"] = (lesson["Teacher"] as? [String: Any])?["Name"]
                    row["ClassroomName"] = (lesson["Classroom"] as? [String: Any])?["Name"]
                    result.append(row)
                }
            }
        }
        return result
    }

    private static func string(_ value: Any?) -> String? {
        guard let value, !(value is NSNull) else { return nil }
        if let string = value as? String { return string }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }

    private static func apiDate(_ date: Date) -> String {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone.current
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 2026, components.month ?? 1, components.day ?? 1)
    }

    private static func cleanMessage(_ source: String) -> String {
        var text = source
        if let range = text.range(of: "<![CDATA["), let end = text.range(of: "]]>", range: range.upperBound..<text.endIndex) {
            text = String(text[range.upperBound..<end.lowerBound])
        }
        text = text.replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "</p>", with: "\n\n", options: .caseInsensitive)
        if let regex = try? NSRegularExpression(pattern: "<[^>]+>", options: [.dotMatchesLineSeparators]) {
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "")
        }
        return text.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct Credentials: Codable { let username: String; let password: String }

private struct LibrusCredentialStore {
    private let service = "pl.diary.librus.credentials"
    private let account = "synergia"

    func save(username: String, password: String) {
        guard let data = try? JSONEncoder().encode(Credentials(username: username, password: password)) else { return }
        delete()
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        SecItemAdd(query as CFDictionary, nil)
    }

    func read() -> Credentials? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return try? JSONDecoder().decode(Credentials.self, from: data)
    }

    func delete() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
    }
}

private enum LocalDiaryNotifications {
    static func send(_ entries: [DiaryEntry], language: AppLanguage) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        var authorized = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        if settings.authorizationStatus == .notDetermined {
            authorized = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
        guard authorized else { return }
        for entry in entries.prefix(8) {
            let content = UNMutableNotificationContent()
            content.title = entry.section.title(language)
            content.body = "\(entry.title) · \(entry.subtitle)"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("vorzik-notification.caf"))
            let request = UNNotificationRequest(identifier: entry.id, content: content, trigger: nil)
            try? await center.add(request)
        }
    }
}
