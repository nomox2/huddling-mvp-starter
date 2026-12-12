import SwiftUI

@main
struct ReminderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = ReminderStore.shared

    var body: some Scene {
        MenuBarExtra {
            ContentView().environmentObject(store)
        } label: {
            Image(systemName: "bell")
            if let text = MenuBarText.text(for: store.reminders, now: store.now) {
                Text(text)
            }
        }
        .menuBarExtraStyle(.window)
    }
}

/// 메뉴바 아이콘은 자리가 모자라면 가려질 수 있다. 그래도 쓸 수 있게, 앱을 열면 같은 화면을 창으로 띄운다.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        showWindow()
    }

    // 이미 켜진 앱을 다시 열었을 때 불린다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow()
        return false
    }

    private func showWindow() {
        if window == nil {
            let content = NSHostingController(rootView: ContentView().environmentObject(ReminderStore.shared))
            let window = NSWindow(contentViewController: content)
            window.title = "리마인더 MVP"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.setContentSize(content.view.fittingSize) // 크기가 정해진 뒤에 가운데로 옮긴다.
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: ReminderStore
    @State private var title = ""
    @State private var time = Date().addingTimeInterval(30 * 60)
    @State private var alerts = AlertPlan.defaultMinutes
    @State private var editing: Reminder? // 비어 있으면 새 할 일을 적는 중
    @State private var confirmingQuit = false
    @FocusState private var titleFocused: Bool

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 지금 적고 있는 할 일의 시간.
    private var draftDue: Date {
        let now = Date()
        if let editing { return DueTime.edited(from: editing.dueAt, to: time, now: now) }
        return DueTime.next(matching: time, after: now)
    }

    /// 지금 적고 있는 할 일을 저장하면 실제로 울릴 알림.
    private var draftAlerts: Set<Int> {
        let now = Date()
        let draft = Reminder(title: trimmedTitle, dueAt: draftDue, createdAt: now, alertMinutes: alerts)
        return Set(AlertPlan.upcoming(for: draft, now: now).map(\.minutesBefore))
    }

    private var canSubmit: Bool {
        guard !trimmedTitle.isEmpty, !alerts.isEmpty else { return false }
        // 이미 지난 할 일도 시간을 그대로 두고 이름은 고칠 수 있다.
        return !draftAlerts.isEmpty || draftDue == editing?.dueAt
    }

    private var alertNotice: String? {
        if alerts.isEmpty { return "알림을 하나 이상 골라 주세요." }
        let missed = alerts.subtracting(draftAlerts)
        if missed.isEmpty { return nil }
        return "\(AlertPlan.labels(missed)) 알림은 이미 지나서 울리지 않아요."
    }

    private func alertBinding(_ minutes: Int) -> Binding<Bool> {
        Binding {
            alerts.contains(minutes)
        } set: { isOn in
            if isOn { alerts.insert(minutes) } else { alerts.remove(minutes) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            form
            if store.notificationsBlocked { permissionNotice }
            if let message = store.errorMessage {
                Text(message).font(.caption).foregroundStyle(.red)
            }
            Divider()
            list
            Divider()
            Toggle("음성으로 읽어 주기", isOn: $store.speechEnabled)
            quitControl
        }
        .padding(14)
        .frame(width: 350)
        .onAppear {
            titleFocused = true
            confirmingQuit = false
            if editing == nil && trimmedTitle.isEmpty { alerts = store.alertMinutes }
            Task { await store.refreshPermission() }
        }
    }

    // 이미 맞춘 알람으로 오해하지 않도록, 시간은 할 일을 적기 시작한 뒤에만 보여 준다.
    private var form: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(editing == nil ? "새 할 일" : "할 일 수정").font(.headline)
            TextField("할 일 (예: 강아지 약)", text: $title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)
                .onSubmit(submit)
                .onChange(of: trimmedTitle.isEmpty) { _, isEmpty in
                    if !isEmpty && editing == nil { time = Date().addingTimeInterval(30 * 60) }
                }
            if !trimmedTitle.isEmpty || editing != nil {
                HStack {
                    Text("언제 할까요?")
                    Spacer()
                    Text(dayLabel(draftDue))
                        .foregroundStyle(.secondary)
                    DatePicker("할 시간", selection: $time, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                Text("언제 알릴까요?")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), spacing: 6) {
                    ForEach(AlertPlan.steps.map(\.minutesBefore).reversed(), id: \.self) { minutes in
                        Toggle(AlertPlan.label(minutes), isOn: alertBinding(minutes))
                    }
                }
                if let alertNotice {
                    Text(alertNotice).font(.caption).foregroundStyle(.red)
                }
                HStack {
                    if editing != nil {
                        Button(action: resetForm) { Text("취소").frame(maxWidth: .infinity) }
                    }
                    Button(action: submit) { Text("확인").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canSubmit)
                }
            }
        }
    }

    // 따로 뜨는 확인 창은 메뉴바 창을 닫아 버릴 수 있어서, 같은 자리에서 묻는다.
    @ViewBuilder private var quitControl: some View {
        if confirmingQuit {
            VStack(alignment: .leading, spacing: 6) {
                Text("정말 종료할까요?")
                Text("알림은 오지만, 음성과 메뉴바의 남은 시간은 나오지 않아요.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("취소") { confirmingQuit = false }
                    Button("종료", role: .destructive) { NSApp.terminate(nil) }
                }
            }
        } else {
            Button("앱 종료") { confirmingQuit = true }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionNotice: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("알림이 꺼져 있어서 시간이 되어도 알려 줄 수 없어요.").font(.caption)
            Button("알림 설정 열기") { store.openNotificationSettings() }.font(.caption)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.notificationsBlocked ? "적어 둔 할 일" : "알림 예약됨").font(.headline)
            if store.active.isEmpty {
                Text("적어 둔 할 일이 없어요.").foregroundStyle(.secondary)
            }
            ForEach(store.active) { reminder in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(reminder.title).lineLimit(2)
                        Text(status(reminder)).font(.caption).foregroundStyle(.secondary)
                            .fixedSize() // 시간은 "…"로 줄이지 않는다.
                    }
                    Spacer()
                    Button("수정") { startEditing(reminder) }
                    Button("끝냄") {
                        store.markDone(reminder)
                        if editing?.id == reminder.id { resetForm() }
                    }
                    Button {
                        store.delete(reminder)
                        if editing?.id == reminder.id { resetForm() }
                    } label: { Image(systemName: "trash") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("\(reminder.title) 지우기")
                }
            }
        }
    }

    private func startEditing(_ reminder: Reminder) {
        editing = reminder
        title = reminder.title
        time = reminder.dueAt
        alerts = reminder.alerts
        titleFocused = true
    }

    private func submit() {
        guard canSubmit else { return }
        if let editing {
            store.update(editing, title: trimmedTitle, dueAt: draftDue, alerts: alerts)
        } else {
            store.add(title: trimmedTitle, dueAt: draftDue, alerts: alerts)
        }
        resetForm()
    }

    private func resetForm() {
        editing = nil
        title = ""
        alerts = store.alertMinutes
        titleFocused = true
    }

    private func status(_ reminder: Reminder) -> String {
        let left = DueTime.minutesLeft(until: reminder.dueAt, now: store.now)
        let suffix = left == 0 ? "할 시간이에요" : left < 60 ? "\(left)분 남음" : "\(left / 60)시간 \(left % 60)분 남음"
        return "\(dayLabel(reminder.dueAt)) \(clock(reminder.dueAt)) · \(suffix)"
    }

    private func clock(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "ko_KR"))
        )
    }

    private func dayLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "오늘" }
        if calendar.isDateInTomorrow(date) { return "내일" }
        return date.formatted(.dateTime.month().day().locale(Locale(identifier: "ko_KR")))
    }
}
