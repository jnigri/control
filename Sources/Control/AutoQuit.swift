import AppKit

struct QuitSchedule {
    struct Entry {
        let bundle: String
        let date: Date
    }

    var pending = [pid_t: Entry]()

    mutating func left(_ pid: pid_t, bundle: String, minutes: Int, now: Date) {
        guard minutes > 0, bundle != "com.apple.finder", bundle != "local.control" else { return }
        pending[pid] = Entry(bundle: bundle, date: now.addingTimeInterval(Double(minutes) * 60))
    }

    mutating func resume(_ rules: [String: Int], now: Date) {
        for (pid, entry) in pending {
            guard let minutes = rules[entry.bundle] else { pending[pid] = nil; continue }
            left(pid, bundle: entry.bundle, minutes: minutes, now: now)
        }
    }

    mutating func takeDue(now: Date, front: pid_t?, visible: Set<pid_t>, rules: [String: Int]) -> [pid_t] {
        var requests = [pid_t]()
        for (pid, entry) in pending {
            guard pid != front, let minutes = rules[entry.bundle] else { pending[pid] = nil; continue }
            guard entry.date <= now else { continue }
            if visible.contains(pid) { left(pid, bundle: entry.bundle, minutes: minutes, now: now) }
            else {
                pending[pid] = nil
                requests.append(pid)
            }
        }
        return requests
    }
}

let autoQuit = AutoQuit()

final class AutoQuit {
    private var schedule = QuitSchedule()
    private var instances = [pid_t: NSRunningApplication]()
    private var timer: Timer?
    private var rules = [String: Int]()
    private var suspended = false
    private var stopped: Bool { paused || config.pauseAutoQuit == true }

    var preview: String {
        if stopped { return "Auto Quit paused" }
        let lines = schedule.pending.sorted { $0.value.date < $1.value.date }.compactMap { pid, entry -> String? in
            guard let name = instances[pid]?.localizedName else { return nil }
            return name + " · " + entry.date.formatted(date: .omitted, time: .shortened)
        }
        return lines.isEmpty ? "No pending quits" : lines.joined(separator: "\n")
    }

    func start() {
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didDeactivateApplicationNotification,
                     NSWorkspace.didTerminateApplicationNotification] {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let self, !self.rules.isEmpty,
                      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.activationPolicy == .regular, app != NSRunningApplication.current,
                      let bundle = app.bundleIdentifier, let minutes = self.rules[bundle] else { return }
                let pid = app.processIdentifier
                if note.name == NSWorkspace.didDeactivateApplicationNotification {
                    self.schedule.left(pid, bundle: bundle, minutes: minutes, now: Date())
                    self.instances[pid] = app
                } else { self.schedule.pending[pid] = nil }
                self.arm()
            }
        }
    }

    func configure() {
        let next = config.autoQuit ?? [:]
        if rules != next || (suspended && !stopped) { schedule.resume(next, now: Date()) }
        rules = next
        suspended = stopped
        arm()
    }

    private func arm() {
        timer?.invalidate()
        instances = instances.filter { schedule.pending[$0.key] != nil }
        if settingsWindow.window?.isVisible == true { settingsWindow.updateLauncher() }
        guard !stopped, let date = schedule.pending.values.map(\.date).min() else { return }
        timer = Timer.scheduledTimer(withTimeInterval: max(0.1, date.timeIntervalSinceNow), repeats: false) {
            [weak self] _ in self?.check()
        }
    }

    private func check() {
        guard !stopped else { return }
        let visible = config.keepVisible == false ? Set<pid_t>() :
            Set(visibleDesks().flatMap { $0.desk.windows.map { pid(of: $0) } })
        let workspace = NSWorkspace.shared
        let due = schedule.takeDue(now: Date(), front: workspace.frontmostApplication?.processIdentifier,
                                   visible: visible, rules: rules)
        for pid in due {
            guard let app = instances[pid], !app.isTerminated, !app.isActive,
                  workspace.frontmostApplication != app, !stopped, app != NSRunningApplication.current,
                  let bundle = app.bundleIdentifier, bundle != "com.apple.finder", rules[bundle] != nil else { continue }
            // Drop the deadline even on refusal. A new deactivation starts the next timer.
            app.terminate()
        }
        arm()
    }
}
