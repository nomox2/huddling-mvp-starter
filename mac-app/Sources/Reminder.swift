import Foundation

/// 할 일 하나. 화면이나 알림과 상관없는 계산만 이 파일에 둔다.
struct Reminder: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var dueAt: Date
    var createdAt: Date
    var doneAt: Date?
    /// 몇 분 전에 알릴지. 이 값이 없던 때 저장한 할 일은 기본값을 쓴다.
    var alertMinutes: Set<Int>?

    var alerts: Set<Int> { alertMinutes ?? AlertPlan.defaultMinutes }
}

struct PlannedAlert: Equatable {
    let id: String
    let minutesBefore: Int
    let fireAt: Date
    let message: String
}

enum AlertPlan {
    static let defaultMinutes: Set<Int> = [15, 10, 5, 0]

    /// PRD '지킬 것' 2번: 고른 때에 한 번씩만 알리고, 정한 시간 뒤에는 알리지 않는다.
    static let steps: [(minutesBefore: Int, message: String)] = [
        (30, "30분 남았습니다."),
        (15, "슬슬 준비하세요. 15분 남았습니다."),
        (10, "준비하세요, 10분 남았습니다"),
        (5, "마무리 할 시간입니다. 5분 남았습니다."),
        (0, "시간이 됐습니다. 하던 일은 잠시 멈추세요."),
    ]

    static func label(_ minutesBefore: Int) -> String {
        minutesBefore == 0 ? "정시" : "\(minutesBefore)분 전"
    }

    /// 예: "15분 전, 5분 전, 정시"
    static func labels(_ minutes: some Sequence<Int>) -> String {
        minutes.sorted(by: >).map(label).joined(separator: ", ")
    }

    static func ids(for reminder: Reminder) -> [String] {
        steps.map { "\(reminder.id.uuidString)-\($0.minutesBefore)" }
    }

    /// 앞으로 울릴 알림만 돌려준다. 끝낸 일이나 이미 지난 알림은 빠진다.
    static func upcoming(for reminder: Reminder, now: Date) -> [PlannedAlert] {
        guard reminder.doneAt == nil else { return [] }
        return zip(ids(for: reminder), steps).compactMap { id, step in
            let fireAt = reminder.dueAt.addingTimeInterval(-Double(step.minutesBefore) * 60)
            guard reminder.alerts.contains(step.minutesBefore), fireAt > now else { return nil }
            return PlannedAlert(id: id, minutesBefore: step.minutesBefore, fireAt: fireAt, message: step.message)
        }
    }

    /// 지난 확인 뒤로 시간이 된 알림을 음성으로 읽을 문장으로 바꾼다.
    /// Mac이 잠들었다 깨면 남은 시간이 틀리므로, 30초 넘게 지난 알림은 읽지 않는다.
    static func spoken(for reminders: [Reminder], after last: Date, through now: Date) -> [String] {
        reminders.flatMap { reminder in
            upcoming(for: reminder, now: last)
                .filter { $0.fireAt <= now && now.timeIntervalSince($0.fireAt) <= 30 }
                .map { "\(reminder.title). \($0.message)" }
        }
    }
}

enum DueTime {
    /// 고른 시각이 오늘 이미 지났으면 내일로 잡는다.
    static func next(matching time: Date, after now: Date, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime) ?? time
    }

    /// 수정할 때 시각을 바꾸지 않았으면 원래 시간을 지킨다. (지난 할 일의 이름만 고쳤는데 내일로 밀리지 않게)
    static func edited(from original: Date, to time: Date, now: Date, calendar: Calendar = .current) -> Date {
        calendar.isDate(original, equalTo: time, toGranularity: .minute)
            ? original : next(matching: time, after: now, calendar: calendar)
    }

    static func minutesLeft(until due: Date, now: Date) -> Int {
        max(0, Int((due.timeIntervalSince(now) / 60).rounded(.up)))
    }
}

enum MenuBarText {
    /// 첫 알림 때부터 남은 시간을 보여 준다. 그 전에는 아이콘만 보인다.
    static func text(for reminders: [Reminder], now: Date) -> String? {
        let active = reminders.filter { $0.doneAt == nil }.sorted { $0.dueAt < $1.dueAt }
        // 다가오는 할 일을 지난 할 일보다 먼저 보여 준다.
        let next = active.first {
            $0.dueAt > now && DueTime.minutesLeft(until: $0.dueAt, now: now) <= $0.alerts.max() ?? 0
        }
        if let next {
            return "\(short(next.title)) \(DueTime.minutesLeft(until: next.dueAt, now: now))분 남음"
        }
        if let late = active.last(where: { $0.dueAt <= now }) {
            return "\(short(late.title)) 할 시간"
        }
        return nil
    }

    private static func short(_ title: String) -> String {
        title.count > 10 ? title.prefix(10) + "…" : title
    }
}
