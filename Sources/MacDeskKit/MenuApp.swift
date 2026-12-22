import AppKit
import Darwin
import ServiceManagement

@MainActor
final class MenuApp: NSObject, NSApplicationDelegate, NSMenuDelegate {
    static let authorName = "Aleksandr Pylaev"
    static let licenseName = "MIT"
    static let repositoryURL = URL(string: "https://github.com/aleksandr88p/MacDeskKit")!

    let controller: Controller
    private let menu = NSMenu()
    private var item: NSStatusItem?
    private var countdown: NSMenuItem?
    private var menuTimer: Timer?
    private var settingsWindow: NSWindow?
    private var aboutWindow: NSWindow?
    private var reportWindow: NSWindow?
    private var reportTask: Task<Void, Never>?
    private let verify: Bool
    private let brand = Bundle.main.url(forResource: "MenuMark", withExtension: "pdf").flatMap(NSImage.init(contentsOf:))
    private var menuIcon: NSImage?
    private var menuIconCaffeine: NSImage?

    init(controller: Controller, verify: Bool) {
        self.controller = controller
        self.verify = verify
    }

    private var t: Text { controller.text }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.item = item
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        controller.changed = { [weak self] in self?.refreshIcon() }
        controller.start()
        refreshIcon()
        print("READY menu_bar=\(item.button != nil) profile=\(controller.preferences.profile.rawValue)")
        fflush(stdout)
        if verify { verifyApplication() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuTimer?.invalidate()
        reportTask?.cancel()
        controller.stop()
        if let item { NSStatusBar.system.removeStatusItem(item) }
    }

    static func appVersion(bundle: Bundle = .main) -> String {
        if let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return version
        }
        return "dev"
    }

    private func refreshIcon() {
        guard let button = item?.button else { return }
        let preferences = controller.preferences
        let caffeineActive = controller.caffeine != nil
        let icon: NSImage?
        if caffeineActive {
            icon = menuIconCaffeine ?? Self.menuBarImage(brand: brand, caffeineActive: true)
            menuIconCaffeine = icon
        } else {
            icon = menuIcon ?? Self.menuBarImage(brand: brand, caffeineActive: false)
            menuIcon = icon
        }
        button.image = icon
        button.title = icon == nil ? (caffeineActive ? "MDK•" : "MDK") : ""
        button.toolTip = Self.toolTip(
            profile: preferences.profile,
            paused: preferences.paused,
            caffeine: controller.caffeine,
            expiry: controller.expiry,
            dockState: controller.dock.state,
            cursorPortalState: controller.cursorPortal.state,
            text: t
        )
    }

    static func menuBarImage(brand: NSImage?, caffeineActive: Bool = false) -> NSImage? {
        guard let brand else { return nil }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            brand.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
            if caffeineActive {
                NSColor.black.setFill()
                NSBezierPath(ovalIn: NSRect(x: 14, y: 14, width: 3.5, height: 3.5)).fill()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "MacDeskKit"
        return image
    }

    static func toolTip(
        profile: Profile,
        paused: Bool,
        caffeine: CaffeineMode?,
        expiry: Date?,
        dockState: DockLock.State,
        cursorPortalState: CursorPortal.State? = nil,
        text: Text
    ) -> String {
        let header = paused
            ? text("MacDeskKit · \(profile.rawValue) (пауза)", "MacDeskKit · \(profile.rawValue) (paused)")
            : "MacDeskKit · \(profile.rawValue)"
        let caffeineLine: String
        if let mode = caffeine {
            if let expiry {
                let format = DateFormatter()
                format.locale = Locale(identifier: text("ru", "en"))
                format.dateStyle = .none
                format.timeStyle = .short
                let until = format.string(from: expiry)
                caffeineLine = text(
                    "Caffeine: \(mode.title(text)) (до \(until))",
                    "Caffeine: \(mode.title(text)) (until \(until))"
                )
            } else {
                caffeineLine = text(
                    "Caffeine: \(mode.title(text)) (бессрочно)",
                    "Caffeine: \(mode.title(text)) (until turned off)"
                )
            }
        } else {
            caffeineLine = text("Caffeine: выключен", "Caffeine: off")
        }
        let dockLine = "Dock Lock: \(dockStatus(dockState, text: text))"
        var lines = [header, caffeineLine, dockLine]
        if let cursorPortalState {
            lines.append("Cursor Portal: \(cursorPortalStatus(cursorPortalState, text: text))")
        }
        return lines.joined(separator: "\n")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        buildMenu()
    }

    func menuWillOpen(_ menu: NSMenu) {
        var needsRebuild = false
        if controller.preferences.dockEnabled {
            controller.refreshDock()
            needsRebuild = true
        }
        if controller.preferences.cursorPortalEnabled {
            controller.refreshCursorPortal()
            needsRebuild = true
        }
        if needsRebuild { buildMenu() }
        if controller.expiry != nil {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.updateCountdown() }
            }
            menuTimer?.invalidate()
            menuTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func menuDidClose(_ menu: NSMenu) {
        menuTimer?.invalidate()
        menuTimer = nil
        countdown = nil
    }

    private func buildMenu() {
        menu.removeAllItems()
        let prefs = controller.preferences
        let profiles = NSMenu()
        for profile in Profile.allCases {
            command(profile.rawValue, in: profiles, selected: prefs.profile == profile) { [weak self] in
                self?.controller.update { $0.profile = profile }
            }
        }
        submenu(t("Профиль: \(prefs.profile.rawValue)", "Profile: \(prefs.profile.rawValue)"), profiles)

        if controller.caffeine != nil {
            countdown = command("", selected: true) { [weak self] in
                self?.controller.stopCaffeine()
            }
            updateCountdown()
        } else {
            countdown = nil
            let quickTitle = t("Включить Caffeine", "Start Caffeine")
                + " · \(prefs.lastManualCaffeineMode.title(t)), \(durationTitle(prefs.lastManualCaffeineMinutes))"
            command(quickTitle, enabled: !prefs.paused) { [weak self] in
                self?.controller.startLastManualCaffeine()
            }
        }

        let caffeine = NSMenu()
        for mode in CaffeineMode.allCases {
            let durations = NSMenu()
            for minutes in [15, 30, 60, 120, 240] {
                let title = minutes < 60 ? t("\(minutes) мин", "\(minutes) min") : t("\(minutes / 60) ч", "\(minutes / 60) h")
                command(title, in: durations, enabled: !prefs.paused) { [weak self] in
                    self?.controller.startCaffeine(mode, minutes: minutes)
                }
            }
            command(t("Бессрочно", "Until turned off"), in: durations, enabled: !prefs.paused) { [weak self] in
                self?.controller.startCaffeine(mode, minutes: nil)
            }
            command(t("Свой таймер…", "Custom timer…"), in: durations, enabled: !prefs.paused) { [weak self] in
                self?.customTimer(mode)
            }
            submenu(mode.title(t), durations, in: caffeine)
        }
        command(t("Выключить Caffeine", "Turn off Caffeine"), in: caffeine, enabled: controller.caffeine != nil) { [weak self] in
            self?.controller.stopCaffeine()
        }
        submenu("Caffeine", caffeine)

        let policies = NSMenu()
        for policy in LidPolicy.allCases {
            command(policy.title(t), in: policies, selected: prefs.lidPolicy == policy) { [weak self] in
                self?.controller.update { $0.lidPolicy = policy }
            }
        }
        submenu(t("Крышка: \(prefs.effectiveLidPolicy.title(t))", "Lid: \(prefs.effectiveLidPolicy.title(t))"), policies)
        command(t("Усыпить сейчас", "Sleep Now")) { [weak self] in self?.controller.sleepNow() }

        menu.addItem(.separator())
        command("Dock Lock · " + dockStatus(), selected: prefs.dockEnabled) { [weak self] in
            guard let self else { return }
            controller.setDockEnabled(!prefs.dockEnabled)
        }
        command("Cursor Portal · " + cursorPortalStatus(), selected: prefs.cursorPortalEnabled) { [weak self] in
            guard let self else { return }
            controller.setCursorPortalEnabled(!prefs.cursorPortalEnabled)
        }
        if let issue = controller.lastIssue {
            let entry = label(t("Последняя ошибка", "Last error"), in: menu)
            entry.toolTip = issue
        }

        let reports = NSMenu()
        for hours in [10, 24] {
            command(t("Отчёт за \(hours) ч…", "\(hours)-hour report…"), in: reports) { [weak self] in
                self?.showReport(hours: hours, copyOnLoad: false)
            }
        }
        command(t("Скопировать отчёт за 24 часа", "Copy 24-hour report"), in: reports) { [weak self] in
            self?.showReport(hours: 24, copyOnLoad: true)
        }
        submenu(t("Отчёты", "Reports"), reports)
        menu.addItem(.separator())
        command(prefs.paused ? t("Возобновить", "Resume") : t("Пауза", "Pause")) { [weak self] in
            self?.controller.update { $0.paused.toggle() }
        }
        command(t("Настройки…", "Settings…"), key: ",") { [weak self] in self?.showSettings() }
        command(t("О MacDeskKit", "About MacDeskKit")) { [weak self] in self?.showAbout() }
        command(t("Выйти из MacDeskKit", "Quit MacDeskKit"), key: "q") { NSApp.terminate(nil) }
    }

    private func dockStatus() -> String {
        Self.dockStatus(controller.dock.state, text: t)
    }

    static func dockStatus(_ state: DockLock.State, text: Text) -> String {
        switch state {
        case .off: text("выключен", "off")
        case .waiting: text("ожидает подходящую конфигурацию", "waiting for a supported display setup")
        case .permission: text("нужно разрешение", "permission required")
        case .unavailable: text("перехват недоступен", "event tap unavailable")
        case .active: text("перехват активен", "event tap active")
        }
    }

    private func cursorPortalStatus() -> String {
        Self.cursorPortalStatus(controller.cursorPortal.state, text: t)
    }

    static func cursorPortalStatus(_ state: CursorPortal.State, text: Text) -> String {
        switch state {
        case .off: text("выключен", "off")
        case .waiting: text("ожидает подходящую конфигурацию", "waiting for a supported display setup")
        case .permission: text("нужно разрешение", "permission required")
        case .unavailable: text("перехват недоступен", "event tap unavailable")
        case .active: text("активен", "active")
        }
    }

    private func durationTitle(_ minutes: Int?) -> String {
        guard let minutes else { return t("бессрочно", "until turned off") }
        if minutes < 60 { return t("\(minutes) мин", "\(minutes) min") }
        let hours = minutes / 60
        let rem = minutes % 60
        if rem == 0 { return t("\(hours) ч", "\(hours) h") }
        return t("\(hours) ч \(rem) мин", "\(hours) h \(rem) min")
    }

    private func updateCountdown() {
        guard let countdown else { return }
        guard let mode = controller.caffeine else {
            countdown.title = t("Caffeine выключен", "Caffeine off")
            countdown.state = .off
            return
        }
        countdown.state = .on
        if let expiry = controller.expiry {
            let remaining = max(0, Int(ceil(expiry.timeIntervalSinceNow)))
            let time = String(format: "%d:%02d:%02d", remaining / 3600, remaining / 60 % 60, remaining % 60)
            countdown.title = "Caffeine · \(mode.title(t)) · \(time)"
        } else {
            countdown.title = "Caffeine · \(mode.title(t)) · " + t("бессрочно", "until turned off")
        }
    }

    private func customTimer(_ mode: CaffeineMode) {
        let alert = NSAlert()
        alert.messageText = t("Таймер Caffeine", "Caffeine timer")
        alert.informativeText = t("От 1 до 10 080 минут.", "Enter 1 to 10,080 minutes.")
        let field = NSTextField(string: "45")
        field.frame.size = NSSize(width: 190, height: 24)
        field.formatter = nil
        alert.accessoryView = field
        alert.addButton(withTitle: t("Включить", "Start"))
        alert.addButton(withTitle: t("Отмена", "Cancel"))
        alert.window.initialFirstResponder = field
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let minutes = Int(field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...10080).contains(minutes) else {
            notice(t("Укажи целое число от 1 до 10 080.", "Enter a whole number from 1 to 10,080."))
            return
        }
        controller.startCaffeine(mode, minutes: minutes)
    }

    private func showSettings() {
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 445),
                              styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        window.title = t("Настройки MacDeskKit", "MacDeskKit Settings")

        let prefs = controller.preferences
        let language = NSPopUpButton()
        language.addItems(withTitles: [t("Системный", "System"), "Русский", "English"])
        language.selectItem(at: Language.allCases.firstIndex(of: prefs.language) ?? 0)
        language.target = self
        language.action = #selector(changeLanguage(_:))
        let delay = NSPopUpButton()
        delay.addItems(withTitles: (0...30).map { "\($0) " + t("с", "s") })
        delay.selectItem(at: prefs.sleepDelay)
        delay.target = self
        delay.action = #selector(changeDelay(_:))
        let battery = checkbox(
            t("Выключать Caffeine при переходе на батарею", "Turn off Caffeine on battery"),
            enabled: prefs.stopOnBattery, action: #selector(changeBattery(_:))
        )
        let retry = checkbox(
            t("Повторять сон после полного пробуждения с закрытой крышкой", "Retry after full wake with the lid closed"),
            enabled: prefs.retryOnWake, action: #selector(changeRetry(_:))
        )
        retry.toolTip = t(
            "Реагирует только на нежелательные полные пробуждения при закрытой крышке. Штатный DarkWake не затрагивается.",
            "Acts only on unwanted full wakes while the lid is closed. Normal DarkWake is left alone."
        )
        let retryInterval = NSPopUpButton()
        retryInterval.addItems(withTitles: Preferences.retryIntervalOptions.map { minutes in
            let base = t("\(minutes) мин", "\(minutes) min")
            return minutes == Preferences.defaultRetryIntervalMinutes
                ? base + t(" (рекомендуется)", " (recommended)")
                : base
        })
        retryInterval.selectItem(at: Preferences.retryIntervalOptions.firstIndex(of: prefs.retryIntervalMinutes) ?? 3)
        retryInterval.target = self
        retryInterval.action = #selector(changeRetryInterval(_:))
        let retryIntervalTip = t(
            "Пауза перед повторным запросом сна после нежелательного полного пробуждения. Рекомендуется 10 мин. Применяется со следующей сессии закрытой крышки.",
            "Delay before retrying sleep after an unwanted full wake. Recommended: 10 min. Applies starting from the next closed-lid session."
        )
        retryInterval.toolTip = retryIntervalTip
        let retryIntervalRow = row(t("Интервал повтора сна", "Sleep retry interval"), retryInterval)
        retryIntervalRow.toolTip = retryIntervalTip

        let retryMaxAttempts = NSPopUpButton()
        retryMaxAttempts.addItems(withTitles: Preferences.retryMaxAttemptsOptions.map { count in
            if count == 0 {
                return t("0 (отключены)", "0 (disabled)")
            }
            return count == Preferences.defaultRetryMaxAttempts
                ? "\(count)" + t(" (рекомендуется)", " (recommended)")
                : "\(count)"
        })
        retryMaxAttempts.selectItem(at: Preferences.retryMaxAttemptsOptions.firstIndex(of: prefs.retryMaxAttempts) ?? 3)
        retryMaxAttempts.target = self
        retryMaxAttempts.action = #selector(changeRetryMaxAttempts(_:))
        let retryAttemptsTip = t(
            "Максимум повторных запросов сна за одну сессию закрытой крышки. 0 отключает повторы, не влияя на первоначальный сон при закрытии крышки. Рекомендуется 5. Применяется со следующей сессии.",
            "Maximum sleep retries per continuous closed-lid session. 0 disables retries without affecting initial lid-close sleep. Recommended: 5. Applies on the next session."
        )
        retryMaxAttempts.toolTip = retryAttemptsTip
        let retryMaxAttemptsRow = row(t("Максимум повторов за сессию", "Max retries per session"), retryMaxAttempts)
        retryMaxAttemptsRow.toolTip = retryAttemptsTip

        let retryWarning = NSTextField(wrappingLabelWithString: t(
            "Рекомендуется: 10 мин и 5 попыток. Слишком короткий интервал или большой лимит могут вызвать частые циклы сна и пробуждения; слишком длинный — увеличить время бодрствования с закрытой крышкой. Изменения действуют со следующей сессии.",
            "Recommended: 10 min and 5 attempts. Too short an interval or too high a limit can cause frequent sleep/wake cycles; too long an interval leaves the Mac awake longer with the lid closed. Changes apply on the next session."
        ))
        retryWarning.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        retryWarning.textColor = .secondaryLabelColor
        retryWarning.preferredMaxLayoutWidth = 460

        let resetRetry = NSButton(
            title: t("Сбросить параметры повтора", "Reset retry defaults"),
            target: self,
            action: #selector(resetRetrySettings)
        )
        resetRetry.toolTip = t(
            "Вернуть рекомендуемые значения: 10 мин и 5 попыток.",
            "Restore recommended defaults: 10 min and 5 attempts."
        )
        let service = SMAppService.mainApp
        let login = checkbox(t("Запускать при входе", "Launch at login"),
                             enabled: service.status == .enabled || service.status == .requiresApproval,
                             action: #selector(changeLogin(_:)))
        let dockSetting = checkbox(t("Dock Lock (экспериментальный)", "Dock Lock (experimental)"),
                                   enabled: prefs.dockEnabled, action: #selector(changeDock(_:)))
        let portalSetting = checkbox(t("Cursor Portal (переход между мониторами)", "Cursor Portal (cross-display cursor)"),
                                     enabled: prefs.cursorPortalEnabled, action: #selector(changeCursorPortal(_:)))
        let reset = NSButton(title: t("Сбросить настройки…", "Reset settings…"),
                             target: self, action: #selector(resetSettings))
        let stack = NSStackView(views: [
            row(t("Язык", "Language"), language),
            row(t("Задержка сна при закрытии крышки", "Lid sleep delay"), delay),
            battery, retry, retryIntervalRow, retryMaxAttemptsRow, retryWarning, resetRetry,
            login, dockSetting, portalSetting, reset
        ])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        setContent(window, stack)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func showAbout() {
        let window: NSWindow
        if let aboutWindow {
            window = aboutWindow
        } else {
            window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 320, height: 240),
                styleMask: [.titled, .closable],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.center()
            aboutWindow = window
        }
        window.title = t("О MacDeskKit", "About MacDeskKit")

        let iconImage = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
            .flatMap(NSImage.init(contentsOf:)) ?? NSApp.applicationIconImage
        let iconView = NSImageView(image: iconImage ?? NSImage())
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 64),
            iconView.heightAnchor.constraint(equalToConstant: 64)
        ])

        let nameLabel = NSTextField(labelWithString: "MacDeskKit")
        nameLabel.font = .systemFont(ofSize: 16, weight: .semibold)

        let version = Self.appVersion()
        let versionLabel = NSTextField(labelWithString: t("Версия \(version)", "Version \(version)"))
        versionLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        versionLabel.textColor = .secondaryLabelColor

        let authorLabel = NSTextField(labelWithString: t("Автор: \(Self.authorName)", "Author: \(Self.authorName)"))
        authorLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)

        let licenseLabel = NSTextField(labelWithString: t("Лицензия: \(Self.licenseName)", "License: \(Self.licenseName)"))
        licenseLabel.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        licenseLabel.textColor = .secondaryLabelColor

        let githubButton = ActionButton("GitHub · github.com/aleksandr88p/MacDeskKit") {
            NSWorkspace.shared.open(Self.repositoryURL)
        }
        githubButton.bezelStyle = .inline

        let stack = NSStackView(views: [iconView, nameLabel, versionLabel, authorLabel, licenseLabel, githubButton])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.setCustomSpacing(10, after: iconView)
        stack.setCustomSpacing(10, after: versionLabel)
        stack.setCustomSpacing(12, after: licenseLabel)
        setContent(window, stack)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func showReport(hours: Int, copyOnLoad: Bool) {
        reportTask?.cancel()
        let window = reportWindow ?? NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 720, height: 480),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false
        )
        if reportWindow == nil { window.center() }
        window.isReleasedWhenClosed = false
        reportWindow = window
        window.title = t("Отчёт MacDeskKit за \(hours) ч", "MacDeskKit \(hours)-hour report")
        let scroll = NSTextView.scrollableTextView()
        scroll.borderType = .bezelBorder
        guard let report = scroll.documentView as? NSTextView else { return }
        report.isEditable = false
        report.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        report.textContainerInset = NSSize(width: 8, height: 8)
        report.string = t("Читаю системный журнал…", "Reading the system log…")
        let copy = ActionButton(t("Скопировать", "Copy")) { [weak self, weak report] in
            guard let self, let report else { return }
            self.copyReport(report.string)
        }
        copy.isEnabled = false
        let stack = NSStackView(views: [scroll, copy])
        stack.orientation = .vertical
        stack.alignment = .trailing
        stack.spacing = 10
        scroll.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 170).isActive = true
        setContent(window, stack)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()

        let text = t
        let data = controller.reportInput(hours: hours)
        reportTask = Task { [weak self, weak report, weak copy] in
            let value = await Task.detached(priority: .utility) {
                SleepLog.report(
                    hours: hours,
                    text: text,
                    ownEvents: data.events,
                    initialLidClosedAt: data.initialLidClosedAt,
                    initialRetryConfig: data.initialRetryConfig,
                    journalError: data.issue
                )
            }.value
            guard !Task.isCancelled else { return }
            report?.string = value
            copy?.isEnabled = true
            if copyOnLoad { self?.copyReport(value) }
        }
    }

    private func copyReport(_ report: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
    }

    private func setContent(_ window: NSWindow, _ stack: NSStackView) {
        let content = NSView(frame: NSRect(origin: .zero, size: window.contentLayoutRect.size))
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: content.bottomAnchor, constant: -16)
        ])
        if window === reportWindow {
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16).isActive = true
        }
        window.contentView = content
    }

    private func row(_ title: String, _ control: NSControl) -> NSStackView {
        let row = NSStackView(views: [NSTextField(labelWithString: title), control])
        row.orientation = .horizontal
        row.spacing = 10
        return row
    }

    private func checkbox(_ title: String, enabled: Bool, action: Selector) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: action)
        button.state = enabled ? .on : .off
        return button
    }

    @objc private func changeLanguage(_ sender: NSPopUpButton) {
        guard Language.allCases.indices.contains(sender.indexOfSelectedItem) else { return }
        controller.update { $0.language = Language.allCases[sender.indexOfSelectedItem] }
        showSettings()
        if aboutWindow?.isVisible == true { showAbout() }
    }

    @objc private func changeDelay(_ sender: NSPopUpButton) {
        controller.update { $0.sleepDelay = max(0, sender.indexOfSelectedItem) }
    }

    @objc private func changeBattery(_ sender: NSButton) {
        controller.update { $0.stopOnBattery = sender.state == .on }
    }

    @objc private func changeRetry(_ sender: NSButton) {
        controller.update { $0.retryOnWake = sender.state == .on }
    }

    @objc private func changeRetryInterval(_ sender: NSPopUpButton) {
        guard Preferences.retryIntervalOptions.indices.contains(sender.indexOfSelectedItem) else { return }
        let minutes = Preferences.retryIntervalOptions[sender.indexOfSelectedItem]
        controller.update { $0.retryIntervalMinutes = minutes }
    }

    @objc private func changeRetryMaxAttempts(_ sender: NSPopUpButton) {
        guard Preferences.retryMaxAttemptsOptions.indices.contains(sender.indexOfSelectedItem) else { return }
        let count = Preferences.retryMaxAttemptsOptions[sender.indexOfSelectedItem]
        controller.update { $0.retryMaxAttempts = count }
    }

    @objc private func resetRetrySettings() {
        controller.resetRetryDefaults()
        showSettings()
    }

    @objc private func changeDock(_ sender: NSButton) {
        controller.setDockEnabled(sender.state == .on)
    }

    @objc private func changeCursorPortal(_ sender: NSButton) {
        controller.setCursorPortalEnabled(sender.state == .on)
    }

    @objc private func changeLogin(_ sender: NSButton) {
        do {
            if sender.state == .on {
                try SMAppService.mainApp.register()
                if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            notice(error.localizedDescription)
            showSettings()
        }
    }

    @objc private func resetSettings() {
        let alert = NSAlert()
        alert.messageText = t("Сбросить настройки MacDeskKit?", "Reset MacDeskKit settings?")
        alert.addButton(withTitle: t("Сбросить", "Reset"))
        alert.addButton(withTitle: t("Отмена", "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        controller.stopCaffeine()
        controller.update { $0 = Preferences() }
        let service = SMAppService.mainApp
        if service.status == .enabled || service.status == .requiresApproval {
            do { try service.unregister() } catch { notice(error.localizedDescription) }
        }
        showSettings()
    }

    private func notice(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "MacDeskKit"
        alert.informativeText = message
        alert.runModal()
    }

    private func submenu(_ title: String, _ contents: NSMenu, in target: NSMenu? = nil) {
        let owner = target ?? menu
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        contents.autoenablesItems = false
        owner.addItem(item)
        owner.setSubmenu(contents, for: item)
    }

    @discardableResult
    private func label(_ title: String, in target: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        target.addItem(item)
        return item
    }

    @discardableResult
    private func command(_ title: String, in target: NSMenu? = nil, selected: Bool = false,
                         enabled: Bool = true, key: String = "", perform: @escaping () -> Void) -> NSMenuItem {
        let entry = CommandItem(title: title, action: #selector(runCommand(_:)), keyEquivalent: key)
        entry.target = self
        entry.perform = perform
        entry.isEnabled = enabled
        entry.state = selected ? .on : .off
        (target ?? menu).addItem(entry)
        return entry
    }

    @objc private func runCommand(_ sender: CommandItem) {
        sender.perform?()
    }

    private func verifyApplication() {
        buildMenu()
        guard item?.button?.image != nil, menu.items.count >= 8 else { verificationFailed("menu") }
        controller.update { $0.profile = .work }
        guard controller.caffeine == .display, controller.power.assertionIDs.count == 2,
              controller.power.assertionIDs.allSatisfy({ IOPMAssertionExists($0) }) else {
            verificationFailed("display and system assertions")
        }
        let original = controller.power.assertionIDs
        controller.update { $0.profile = .background }
        guard controller.caffeine == .system, controller.power.assertionIDs.count == 1,
              original.filter({ IOPMAssertionExists($0) }).count == 1 else { verificationFailed("system assertion") }
        controller.update { $0.paused = true }
        guard controller.power.assertionIDs.isEmpty, original.allSatisfy({ !IOPMAssertionExists($0) }) else {
            verificationFailed("pause releases assertions")
        }
        let data = controller.reportInput(hours: 24)
        let report = SleepLog.report(
            hours: 24,
            text: Text(language: .english),
            ownEvents: data.events,
            initialLidClosedAt: data.initialLidClosedAt,
            initialRetryConfig: data.initialRetryConfig,
            journalError: data.issue
        )
        guard report.contains("System events"), report.contains("power_assertion"),
              report.contains("Current power assertions"), !report.contains("System log unavailable.") else {
            verificationFailed("system report")
        }
        print("VERIFIED menu, Caffeine, assertion release, and local system report")
        NSApp.terminate(nil)
    }

    private func verificationFailed(_ step: String) -> Never {
        controller.stop()
        print("VERIFICATION FAILED: \(step)")
        exit(1)
    }
}

@MainActor
private final class CommandItem: NSMenuItem {
    var perform: (() -> Void)?
}

@MainActor
private final class ActionButton: NSButton {
    private let perform: () -> Void

    init(_ title: String, perform: @escaping () -> Void) {
        self.perform = perform
        super.init(frame: .zero)
        self.title = title
        bezelStyle = .rounded
        target = self
        action = #selector(invoke)
    }

    required init?(coder: NSCoder) { nil }
    @objc private func invoke() { perform() }
}
