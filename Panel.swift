// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UIKit
import AVFoundation
import UserNotifications

@MainActor
@objc(LTPanel)
public final class LTPanel: NSObject {
    static let shared = LTPanel()
    private let windows = NSHashTable<UIWindow>.weakObjects()

    @objc public static func install() {
        StickerSchedule.shared.install()
        let center = NotificationCenter.default
        center.addObserver(shared, selector: #selector(keyWindow(_:)),
                           name: UIWindow.didBecomeKeyNotification, object: nil)
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for window in scene.windows where window.isKeyWindow {
                shared.attach(window)
            }
        }
        UserDefaults.standard.register(defaults: ["LuTok.save": true])
        center.addObserver(shared, selector: #selector(background(_:)),
                           name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    @objc private func keyWindow(_ notification: Notification) {
        if let window = notification.object as? UIWindow { attach(window) }
    }

    @objc private func background(_ notification: Notification) {
        for window in windows.allObjects { Self.stopHiddenVideo(in: window) }
    }

    private func attach(_ window: UIWindow) {
        guard window.windowLevel == .normal, !windows.contains(window) else { return }
        windows.add(window)
        let tap = UITapGestureRecognizer(target: self, action: #selector(open(_:)))
        tap.numberOfTouchesRequired = 3
        tap.numberOfTapsRequired = 2
        tap.cancelsTouchesInView = false
        window.addGestureRecognizer(tap)
    }

    @objc(addButtonTo:) public static func addButton(to view: UIView) {
        guard view.viewWithTag(44203601) == nil else { return }
        var config = UIButton.Configuration.glass()
        config.image = UIImage(systemName: "slider.horizontal.3")
        config.cornerStyle = .capsule
        let button = UIButton(configuration: config)
        button.tag = 44203601
        button.accessibilityLabel = "Настройки LuTok"
        button.addTarget(shared, action: #selector(open(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(equalToConstant: 46),
            button.heightAnchor.constraint(equalToConstant: 46),
            button.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 12),
            button.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 62)
        ])
    }

    @objc(addCollabTo:) public static func addCollab(to view: UIView) {
        guard view.viewWithTag(44203602) == nil else { return }
        var config = UIButton.Configuration.glass()
        config.image = UIImage(systemName: "person.2.fill")
        config.title = "Соавторы"
        config.imagePadding = 6
        let button = UIButton(configuration: config)
        button.tag = 44203602
        button.addTarget(shared, action: #selector(collab(_:)), for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(button)
        NSLayoutConstraint.activate([
            button.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -12),
            button.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 54),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44)
        ])
    }

    private func findCollab(in view: UIView) -> UIView? {
        guard !view.isHidden, view.alpha > 0 else { return nil }
        let name = NSStringFromClass(type(of: view))
        if name == "TTKNewPublishCollabEntranceTableViewCell" || name == "TTKPublishPageItemCollabView" {
            return view
        }
        for child in view.subviews {
            if let result = findCollab(in: child) { return result }
        }
        return nil
    }

    @objc private func collab(_ button: UIButton) {
        guard let view = button.superview else { return }
        if let item = findCollab(in: view) {
            if let cell = item as? UITableViewCell,
               let table = cell.ancestor(UITableView.self),
               let index = table.indexPath(for: cell),
               let delegate = table.delegate,
               delegate.responds(to: #selector(UITableViewDelegate.tableView(_:didSelectRowAt:))) {
                delegate.tableView?(table, didSelectRowAt: index)
                return
            }
            if item.accessibilityActivate() { return }
            if let control = item as? UIControl, control.isEnabled {
                control.sendActions(for: .touchUpInside)
                return
            }
        }
        let alert = UIAlertController(title: "Соавторы",
            message: "Штатная кнопка TikTok недоступна на этом экране. Проверьте раздел отметок людей и доступ аккаунта к соавторству.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Готово", style: .cancel))
        view.ancestorController()?.present(alert, animated: true)
    }

    @objc private func open(_ sender: Any) {
        let view = (sender as? UIGestureRecognizer)?.view ?? (sender as? UIView)
        guard var root = view?.window?.rootViewController else { return }
        while let next = root.presentedViewController { root = next }
        guard !(root is UIHostingController<Settings>), !root.isBeingDismissed, !root.isBeingPresented else { return }
        let panel = UIHostingController(rootView: Settings())
        panel.modalPresentationStyle = .pageSheet
        root.present(panel, animated: true)
    }

    @objc(stopHiddenVideoIn:) public static func stopHiddenVideo(in view: UIView?) {
        guard let view, UserDefaults.standard.bool(forKey: "LuTok.save") else { return }
        func pause(_ layer: CALayer) {
            if let player = (layer as? AVPlayerLayer)?.player,
               !player.isExternalPlaybackActive {
                player.pause()
            }
            layer.sublayers?.forEach(pause)
        }
        pause(view.layer)
    }
}

private struct Region: Identifiable {
    let id: String
    let mcc: String
    let mnc: String
    var name: String {
        Locale(identifier: "ru").localizedString(forRegionCode: id) ?? id
    }

    static let all = [
        Region(id: "FI", mcc: "244", mnc: "05"),
        Region(id: "DE", mcc: "262", mnc: "01"),
        Region(id: "FR", mcc: "208", mnc: "01"),
        Region(id: "GB", mcc: "234", mnc: "15"),
        Region(id: "US", mcc: "310", mnc: "260"),
        Region(id: "JP", mcc: "440", mnc: "10"),
        Region(id: "KZ", mcc: "401", mnc: "01"),
        Region(id: "RU", mcc: "250", mnc: "01"),
        Region(id: "SE", mcc: "240", mnc: "01"),
        Region(id: "PL", mcc: "260", mnc: "01")
    ].sorted { $0.name < $1.name }
}

private struct Settings: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("LuTok.save") private var save = true
    @AppStorage("LuTok.hour") private var hour = 19
    @State private var country = UserDefaults.standard.dictionary(forKey: "LuTok.region")?["code"] as? String ?? ""
    @State private var message = ""
    @State private var busy = false
    private let reminderID = "org.lutok.streak"

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Страна оператора", selection: $country) {
                        Text("Системная").tag("")
                        ForEach(Region.all) { region in
                            Text(region.name).tag(region.id.lowercased())
                        }
                    }
                    .onChange(of: country) { _, value in
                        let defaults = UserDefaults.standard
                        if let r = Region.all.first(where: { $0.id.lowercased() == value }) {
                            defaults.set(["code": value, "mcc": r.mcc, "mnc": r.mnc], forKey: "LuTok.region")
                        } else {
                            defaults.removeObject(forKey: "LuTok.region")
                        }
                    }
                } footer: {
                    Text("После смены перезапустите TikTok. Подмена данных SIM и региона магазина зависит от версии клиента. IP и регион аккаунта сохраняются.")
                }
                Section {
                    Toggle("Пауза скрытых видео", isOn: $save)
                } footer: {
                    Text("Останавливает AVPlayer при уходе с экрана ролика, если клиент использует совместимый проигрыватель.")
                }
                Section {
                    NavigationLink("Расписание стикеров") { StickerSettings() }
                } header: {
                    Label("Серия", systemImage: "flame")
                }
                Section("Напоминания") {
                    Picker("Час уведомления", selection: $hour) {
                        ForEach(0..<24, id: \.self) { value in
                            Text(String(format: "%02d:00", value)).tag(value)
                        }
                    }
                    Button("Напоминать каждый день") { schedule() }
                    Button("Отключить напоминание", role: .destructive) {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderID])
                        message = "Напоминание отключено"
                    }
                    if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
                } footer: {
                    Text("Уведомление работает независимо от автоотправки.")
                }
                .disabled(busy)
            }
            .navigationTitle("LuTok")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") { dismiss() }.buttonStyle(.glassProminent)
                }
            }
        }
    }

    private func schedule() {
        busy = true
        Task {
            defer { busy = false }
            let center = UNUserNotificationCenter.current()
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    message = "Разрешите уведомления LuTok в настройках iOS."
                    return
                }
                let content = UNMutableNotificationContent()
                content.title = "Серия в TikTok"
                content.body = "Отправьте стикер в чате."
                let trigger = UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: hour, minute: 0), repeats: true)
                try await center.add(UNNotificationRequest(identifier: reminderID, content: content, trigger: trigger))
                message = String(format: "Ежедневно в %02d:00", hour)
            } catch {
                message = error.localizedDescription
            }
        }
    }
}

extension UIView {
    func ancestor<T: UIView>(_ type: T.Type) -> T? {
        var current = superview
        while let node = current {
            if let matched = node as? T { return matched }
            current = node.superview
        }
        return nil
    }

    func ancestorController() -> UIViewController? {
        var current: UIResponder? = self
        while let node = current {
            if let controller = node as? UIViewController { return controller }
            current = node.next
        }
        return nil
    }
}

@MainActor
extension LTPanel {
    // Match the exact username in the active chat header, never a display name.
    func recipient(for cell: UICollectionViewCell) -> String? {
        guard let window = cell.window, window.isKeyWindow,
              UIApplication.shared.applicationState == .active else { return nil }
        var parent = cell.ancestorController()
        while let controller = parent {
            let name = NSStringFromClass(type(of: controller))
            if name == "AWEIMChatPanelViewController" || name == "AWEIMChatPanelContainerViewController" {
                guard let title = controller.navigationItem.title ?? controller.title,
                      title.range(of: "^@[a-zA-Z0-9._]+$", options: .regularExpression) != nil else { return nil }
                return title.lowercased()
            }
            parent = controller.parent
        }
        return nil
    }

    func stickerID(_ cell: UICollectionViewCell) -> String? {
        guard let id = cell.accessibilityIdentifier,
              !id.isEmpty, id.count < 150, let label = cell.accessibilityLabel,
              !label.isEmpty else { return nil }
        return id + "|" + label
    }

    @objc func bindSticker(_ gesture: UILongPressGestureRecognizer) {
        guard gesture.state == .began, let cell = gesture.view as? UICollectionViewCell,
              let controller = cell.ancestorController(), controller.presentedViewController == nil else { return }
        guard let user = recipient(for: cell), let id = stickerID(cell), let label = cell.accessibilityLabel else {
            let alert = UIAlertController(title: "Автостикер",
                message: "TikTok не показал точное имя @пользователя или идентификатор стикера.",
                preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Закрыть", style: .cancel))
            controller.present(alert, animated: true)
            return
        }
        let alert = UIAlertController(title: "Добавить стикер для " + user,
            message: "Выберите время и получателей в настройках LuTok. Добавление не отправляет стикер.",
            preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        alert.addAction(UIAlertAction(title: "Добавить", style: .default) { _ in
            StickerSchedule.shared.add(id: id, label: label, user: user)
        })
        controller.present(alert, animated: true)
    }
}

extension LTPanel {
    @objc(prepareSticker:) public static func prepareSticker(_ cell: UICollectionViewCell) {
        guard cell.window != nil else { return }
        StickerSchedule.shared.register(cell)
        if !(cell.gestureRecognizers ?? []).contains(where: { $0.name == "LuTok.sticker" }) {
            let gesture = UILongPressGestureRecognizer(target: shared, action: #selector(bindSticker(_:)))
            gesture.name = "LuTok.sticker"
            gesture.minimumPressDuration = 1.0
            cell.addGestureRecognizer(gesture)
        }
    }
}
