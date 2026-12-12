import Foundation

@main
struct ReminderTests {
    static func main() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        func at(_ day: Int, _ hour: Int, _ minute: Int, _ second: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute, second: second))!
        }
        func check(_ ok: Bool, _ name: String) {
            print(ok ? "통과  \(name)" : "실패  \(name)")
            if !ok { exit(1) }
        }

        var medicine = Reminder(title: "강아지 약", dueAt: at(12, 21, 0), createdAt: at(12, 20, 0))
        let all = AlertPlan.upcoming(for: medicine, now: at(12, 20, 0))
        check(all.map(\.fireAt) == [at(12, 20, 45), at(12, 20, 50), at(12, 20, 55), at(12, 21, 0)],
              "따로 고르지 않으면 15·10·5분 전과 정시, 모두 4번")
        var picked = medicine
        picked.alertMinutes = [30, 0]
        check(AlertPlan.upcoming(for: picked, now: at(12, 20, 0)).map(\.fireAt) == [at(12, 20, 30), at(12, 21, 0)], "고른 때에만 알림 (30분 전, 정시)")
        check(MenuBarText.text(for: [picked], now: at(12, 20, 30)) == "강아지 약 30분 남음", "30분 전을 고르면 메뉴바도 30분 전부터 표시")
        picked.alertMinutes = [30]
        check(AlertPlan.upcoming(for: picked, now: at(12, 20, 50)).isEmpty, "고른 알림이 모두 지났으면 울릴 알림 없음")
        let old = #"{"id":"B9FB1985-8DEA-4610-A71C-BB2F2EBEE6DF","title":"옛 할 일","dueAt":1,"createdAt":0}"#
        check((try? JSONDecoder().decode(Reminder.self, from: Data(old.utf8)))?.alerts == [15, 10, 5, 0], "전에 저장한 할 일도 읽을 수 있음")
        check(Set(all.map(\.id)).count == 4, "알림 4개의 id가 서로 다름")
        check(AlertPlan.upcoming(for: medicine, now: at(12, 20, 52)).count == 2, "이미 지난 예고는 예약하지 않음")
        check(AlertPlan.upcoming(for: medicine, now: at(12, 21, 0)).isEmpty, "정한 시간 뒤에는 다시 울리지 않음")

        check(MenuBarText.text(for: [medicine], now: at(12, 20, 44)) == nil, "15분보다 많이 남으면 아이콘만")
        check(MenuBarText.text(for: [medicine], now: at(12, 20, 45)) == "강아지 약 15분 남음", "15분 전부터 남은 시간 표시")
        check(MenuBarText.text(for: [medicine], now: at(12, 20, 59, 30)) == "강아지 약 1분 남음", "남은 초는 올림")
        check(MenuBarText.text(for: [medicine], now: at(12, 21, 0)) == "강아지 약 할 시간", "정한 시간 표시")
        let laundry = Reminder(title: "세탁기", dueAt: at(12, 21, 10), createdAt: at(12, 20, 0))
        check(MenuBarText.text(for: [medicine, laundry], now: at(12, 21, 5)) == "세탁기 5분 남음", "지난 일보다 다가오는 일을 먼저 표시")

        check(AlertPlan.spoken(for: [medicine], after: at(12, 20, 54, 59), through: at(12, 20, 55)) == ["강아지 약. 마무리 할 시간입니다. 5분 남았습니다."], "시간이 되면 할 일 이름과 문구를 읽음")
        check(AlertPlan.spoken(for: [medicine], after: at(12, 20, 55), through: at(12, 20, 55, 1)).isEmpty, "같은 알림을 두 번 읽지 않음")
        check(AlertPlan.spoken(for: [medicine], after: at(12, 20, 40), through: at(12, 20, 58)).isEmpty, "Mac이 잠든 사이 지난 알림은 읽지 않음")

        medicine.doneAt = at(12, 20, 50)
        check(AlertPlan.upcoming(for: medicine, now: at(12, 20, 51)).isEmpty, "끝낸 일은 알리지 않음")
        check(MenuBarText.text(for: [medicine], now: at(12, 20, 51)) == nil, "끝낸 일은 메뉴바에서 사라짐")

        check(DueTime.next(matching: at(1, 21, 0), after: at(12, 20, 0), calendar: calendar) == at(12, 21, 0), "아직 안 지난 시각은 오늘")
        check(DueTime.next(matching: at(1, 9, 0), after: at(12, 20, 0), calendar: calendar) == at(13, 9, 0), "이미 지난 시각은 내일")
        let late = at(12, 21, 0)
        check(DueTime.edited(from: late, to: late, now: at(12, 21, 10), calendar: calendar) == late, "지난 할 일의 이름만 고치면 시간은 그대로")
        check(DueTime.edited(from: late, to: at(12, 21, 30), now: at(12, 21, 10), calendar: calendar) == at(12, 21, 30), "시각을 바꾸면 새 시각으로")
        print("모두 통과했어요.")
    }
}
