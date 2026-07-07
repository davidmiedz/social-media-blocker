import Foundation
import FamilyControls
import DeviceActivity

struct StudyScheduleBlock: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var weekdays: Set<Int>
    var startMinute: Int
    var endMinute: Int
    var isEnabled: Bool

    init(
        id: UUID = UUID(),
        title: String,
        weekdays: Set<Int>,
        startMinute: Int,
        endMinute: Int,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.title = title
        self.weekdays = weekdays
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.isEnabled = isEnabled
    }

    var detail: String {
        "\(formattedWeekdays) • \(Self.formattedTime(startMinute))-\(Self.formattedTime(endMinute))"
    }

    var formattedWeekdays: String {
        let orderedDays = weekdays.sorted()

        if orderedDays == [2, 3, 4, 5, 6] {
            return "Mon-Fri"
        }

        if orderedDays == [1, 7] {
            return "Sat-Sun"
        }

        if orderedDays == [1, 2, 3, 4, 5, 6, 7] {
            return "Every day"
        }

        return orderedDays.map(Self.shortWeekdayName).joined(separator: ", ")
    }

    func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        guard isEnabled else { return false }

        let weekday = calendar.component(.weekday, from: date)
        let minuteOfDay = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)

        if startMinute < endMinute {
            return weekdays.contains(weekday) && minuteOfDay >= startMinute && minuteOfDay < endMinute
        }

        let previousDay = Self.previousWeekday(before: weekday)
        return (weekdays.contains(weekday) && minuteOfDay >= startMinute) ||
        (weekdays.contains(previousDay) && minuteOfDay < endMinute)
    }

    func activityName(for weekday: Int) -> DeviceActivityName {
        DeviceActivityName("study-block-\(id.uuidString)-\(weekday)")
    }

    static func shortWeekdayName(_ weekday: Int) -> String {
        switch weekday {
        case 1: return "Sun"
        case 2: return "Mon"
        case 3: return "Tue"
        case 4: return "Wed"
        case 5: return "Thu"
        case 6: return "Fri"
        case 7: return "Sat"
        default: return "Day"
        }
    }

    static func formattedTime(_ minuteOfDay: Int) -> String {
        let hour = minuteOfDay / 60
        let minute = minuteOfDay % 60
        let dateComponents = DateComponents(hour: hour, minute: minute)
        let date = Calendar.current.date(from: dateComponents) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func nextWeekday(after weekday: Int) -> Int {
        weekday == 7 ? 1 : weekday + 1
    }

    static func previousWeekday(before weekday: Int) -> Int {
        weekday == 1 ? 7 : weekday - 1
    }
}

struct StudyScheduleTemplate: Identifiable, Hashable {
    let id: String
    let title: String
    let block: StudyScheduleBlock
}

@MainActor
final class StudyScheduleManager: ObservableObject {
    @Published var blocks: [StudyScheduleBlock] = [] {
        didSet { saveBlocks() }
    }

    let templates: [StudyScheduleTemplate]

    private let storageKey = "studyScheduleBlocks"
    private let center = DeviceActivityCenter()

    init() {
        templates = Self.defaultTemplates
        loadBlocks()
    }

    var hasSelectedSchedules: Bool {
        blocks.contains { $0.isEnabled }
    }

    var enabledBlocks: [StudyScheduleBlock] {
        blocks.filter { $0.isEnabled }
    }

    func isActive(at date: Date = .init()) -> Bool {
        enabledBlocks.contains { $0.contains(date) }
    }

    func addBlock(_ block: StudyScheduleBlock) {
        blocks.append(block)
    }

    func updateBlock(_ block: StudyScheduleBlock) {
        guard let index = blocks.firstIndex(where: { $0.id == block.id }) else { return }
        blocks[index] = block
    }

    func deleteBlocks(at offsets: IndexSet) {
        blocks.remove(atOffsets: offsets)
    }

    func toggleBlock(_ block: StudyScheduleBlock) {
        guard let index = blocks.firstIndex(where: { $0.id == block.id }) else { return }
        blocks[index].isEnabled.toggle()
    }

    func addTemplate(_ template: StudyScheduleTemplate) {
        var block = template.block
        block.id = UUID()
        blocks.append(block)
    }

    func reset() {
        blocks = []
        UserDefaults.standard.removeObject(forKey: storageKey)
        SharedScheduleStorage.defaults?.removeObject(forKey: storageKey)
        stopMonitoring()
        SharedScheduleStorage.setCachedSubscriptionActive(false)
    }

    func syncMonitoring(
        isSubscribed: Bool,
        isAuthorized: Bool,
        selection: FamilyActivitySelection
    ) {
        SharedScheduleStorage.setCachedSubscriptionActive(isSubscribed)

        guard isSubscribed, isAuthorized, hasSelectedSchedules, selection.hasBlockedItems else {
            stopMonitoring()
            return
        }

        stopMonitoring()

        for block in enabledBlocks {
            register(block)
        }
    }

    private func register(_ block: StudyScheduleBlock) {
        let startHour = block.startMinute / 60
        let startMinute = block.startMinute % 60
        let endHour = block.endMinute / 60
        let endMinute = block.endMinute % 60

        for weekday in block.weekdays {
            let endWeekday = block.endMinute > block.startMinute ? weekday : StudyScheduleBlock.nextWeekday(after: weekday)
            let schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(calendar: .current, weekday: weekday, hour: startHour, minute: startMinute),
                intervalEnd: DateComponents(calendar: .current, weekday: endWeekday, hour: endHour, minute: endMinute),
                repeats: true
            )

            do {
                try center.startMonitoring(block.activityName(for: weekday), during: schedule)
                debugLog("Registered automatic block: \(block.title), weekday=\(weekday)")
            } catch {
                debugLog("Failed to register automatic block \(block.title), weekday=\(weekday): \(error)")
            }
        }
    }

    private func stopMonitoring() {
        center.stopMonitoring()
        debugLog("Stopped automatic schedule monitoring")
    }

    private func saveBlocks() {
        do {
            let data = try JSONEncoder().encode(blocks)
            UserDefaults.standard.set(data, forKey: storageKey)
            SharedScheduleStorage.defaults?.set(data, forKey: storageKey)
        } catch {
            debugLog("Failed to save schedule blocks: \(error)")
        }
    }

    private func loadBlocks() {
        let data = UserDefaults.standard.data(forKey: storageKey) ?? SharedScheduleStorage.defaults?.data(forKey: storageKey)
        guard let data else { return }

        do {
            blocks = try JSONDecoder().decode([StudyScheduleBlock].self, from: data)
        } catch {
            debugLog("Failed to load schedule blocks: \(error)")
        }
    }

    private static var defaultTemplates: [StudyScheduleTemplate] {
        [
            StudyScheduleTemplate(
                id: "weekday_evenings",
                title: "Weekday evenings",
                block: StudyScheduleBlock(title: "Weekday evenings", weekdays: [2, 3, 4, 5, 6], startMinute: 18 * 60, endMinute: 21 * 60)
            ),
            StudyScheduleTemplate(
                id: "school_nights",
                title: "School nights",
                block: StudyScheduleBlock(title: "School nights", weekdays: [1, 2, 3, 4, 5], startMinute: 19 * 60, endMinute: 22 * 60)
            ),
            StudyScheduleTemplate(
                id: "weekend_mornings",
                title: "Weekend mornings",
                block: StudyScheduleBlock(title: "Weekend mornings", weekdays: [1, 7], startMinute: 9 * 60, endMinute: 12 * 60)
            ),
            StudyScheduleTemplate(
                id: "thursday_focus",
                title: "Thursday 4-8 PM",
                block: StudyScheduleBlock(title: "Thursday focus", weekdays: [5], startMinute: 16 * 60, endMinute: 20 * 60)
            )
        ]
    }
}

extension FamilyActivitySelection {
    var hasBlockedItems: Bool {
        !applicationTokens.isEmpty || !categoryTokens.isEmpty || !webDomainTokens.isEmpty
    }
}

enum SharedScheduleStorage {
    static let appGroupID = "group.com.david.socialmediablocker"
    static let familyActivitySelectionKey = "familyActivitySelection"
    static let cachedSubscriptionActiveKey = "cachedSubscriptionActive"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroupID)
    }

    static func setCachedSubscriptionActive(_ isActive: Bool) {
        defaults?.set(isActive, forKey: cachedSubscriptionActiveKey)
    }
}

private func debugLog(_ message: String) {
    #if DEBUG
    print("[StudyScheduleManager] \(message)")
    #endif
}
