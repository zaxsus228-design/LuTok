// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import UIKit

struct StickerRecipe: Codable, Identifiable {
    let id: String
    let label: String
    var people: [String]
    var selected: Set<String>
    var hour: Int
    var minute: Int
    var enabled: Bool

    func next(after now: Date, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute, second: 0),
                          matchingPolicy: .nextTime, repeatedTimePolicy: .first)
    }

    var time: String { String(format: "%02d:%02d", hour, minute) }
}

@MainActor
final class StickerSchedule: NSObject, ObservableObject {
    static let shared = StickerSchedule()
    private let key = "LuTok.schedule.v2"
    private let cells = NSHashTable<UICollectionViewCell>.weakObjects()
    private var timer: Timer?
    private var generation = 0
    @Published private(set) var recipes: [StickerRecipe] = []
    @Published private(set) var lastAttempt: String?

    func install() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: key) {
            recipes = (try? JSONDecoder().decode([StickerRecipe].self, from: data)) ?? []
        }
        let center = NotificationCenter.default
        for event in [UIApplication.didBecomeActiveNotification, UIApplication.significantTimeChangeNotification] {
            center.addObserver(self, selector: #selector(rearm), name: event, object: nil)
        }
        center.addObserver(self, selector: #selector(stop), name: UIApplication.willResignActiveNotification, object: nil)
        rearm()
    }

    func register(_ cell: UICollectionViewCell) { cells.add(cell) }

    func add(id: String, label: String, user: String) {
        if let index = recipes.firstIndex(where: { $0.id == id }) {
            if !recipes[index].people.contains(user) {
                recipes[index].people.append(user)
                recipes[index].people.sort()
            }
        } else {
            recipes.append(StickerRecipe(id: id, label: label, people: [user], selected: [],
                                         hour: 0, minute: 0, enabled: false))
        }
        save()
    }

    func update(_ recipe: StickerRecipe) {
        guard let index = recipes.firstIndex(where: { $0.id == recipe.id }) else { return }
        recipes[index] = recipe
        save()
    }

    func remove(_ id: String) {
        recipes.removeAll { $0.id == id }
        save()
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(recipes), forKey: key)
        rearm()
    }

    @objc private func stop() {
        generation += 1
        timer?.invalidate()
        timer = nil
    }

    @objc private func rearm() {
        stop()
        guard UIApplication.shared.applicationState == .active else { return }
        let now = Date()
        let jobs = recipes.filter { $0.enabled && !$0.selected.isEmpty }
        guard let next = jobs.compactMap({ $0.next(after: now) }).min() else { return }
        let due = jobs.filter { $0.next(after: now) == next }
        let revision = generation
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, revision == self.generation, UIApplication.shared.applicationState == .active else { return }
                if (0..<60).contains(Date().timeIntervalSince(next)) {
                    self.send(due, date: next)
                }
                self.rearm()
            }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func send(_ jobs: [StickerRecipe], date: Date) {
        let defaults = UserDefaults.standard
        var attempted = Set<String>()
        for job in jobs {
            for cell in cells.allObjects {
                guard let user = LTPanel.shared.recipient(for: cell), job.selected.contains(user),
                      LTPanel.shared.stickerID(cell) == job.id,
                      let list = cell.ancestor(UICollectionView.self),
                      let index = list.indexPath(for: cell), list.visibleCells.contains(cell),
                      let delegate = list.delegate,
                      delegate.responds(to: #selector(UICollectionViewDelegate.collectionView(_:didSelectItemAt:))) else { continue }
                let key = "LuTok.sent." + user
                if let previous = defaults.object(forKey: key) as? Date,
                   Calendar.current.isDate(previous, inSameDayAs: date) { continue }
                defaults.set(date, forKey: key)
                attempted.insert(user)
                delegate.collectionView?(list, didSelectItemAt: index)
            }
        }
        let missed = jobs.reduce(into: Set<String>()) { $0.formUnion($1.selected) }.subtracting(attempted)
        var lines: [String] = []
        if !attempted.isEmpty { lines.append("Попытка отправки: " + attempted.sorted().joined(separator: ", ")) }
        if !missed.isEmpty { lines.append("Пропущено: " + missed.sorted().joined(separator: ", ")) }
        lastAttempt = lines.joined(separator: "\n")
    }
}

@MainActor
struct StickerSettings: View {
    @ObservedObject private var schedule = StickerSchedule.shared
    var body: some View {
        Form {
            Section {
                ForEach(schedule.recipes) { recipe in
                    NavigationLink {
                        RecipeEditor(recipe: recipe)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(recipe.label)
                            Text(recipe.enabled ? recipe.time + " · " + recipe.selected.sorted().joined(separator: ", ")
                                 : "Выключено").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                if schedule.recipes.isEmpty {
                    Text("Откройте личный чат и удерживайте нужный стикер. Повторите в других чатах, чтобы добавить получателей.")
                }
            } footer: {
                Text("Таймер работает только в активном LuTok. В указанное время должна быть открыта панель нужного чата с выбранным стикером. В фоне отправки нет.")
            }
            if let result = schedule.lastAttempt {
                Section("Последний запуск") { Text(result) }
            }
        }
        .navigationTitle("Расписание стикеров")
    }
}

@MainActor
private struct RecipeEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var recipe: StickerRecipe
    @State private var time: Date

    init(recipe: StickerRecipe) {
        _recipe = State(initialValue: recipe)
        _time = State(initialValue: Calendar.current.date(bySettingHour: recipe.hour,
                                                           minute: recipe.minute, second: 0, of: Date()) ?? Date())
    }

    var body: some View {
        Form {
            Section("Каждый день") {
                DatePicker("Время", selection: $time, displayedComponents: .hourAndMinute)
                Toggle("Включено", isOn: $recipe.enabled)
            }
            Section("Получатели") {
                ForEach(recipe.people, id: \.self) { user in
                    Toggle(user, isOn: Binding(get: { recipe.selected.contains(user) }, set: { selected in
                        if selected { recipe.selected.insert(user) }
                        else { recipe.selected.remove(user) }
                    }))
                }
            }
            Button("Сохранить") {
                recipe.hour = Calendar.current.component(.hour, from: time)
                recipe.minute = Calendar.current.component(.minute, from: time)
                StickerSchedule.shared.update(recipe)
                dismiss()
            }
            .disabled(recipe.enabled && recipe.selected.isEmpty)
            .buttonStyle(.glassProminent)
            Button("Удалить расписание", role: .destructive) {
                StickerSchedule.shared.remove(recipe.id)
                dismiss()
            }
        }
        .navigationTitle(recipe.label)
    }
}
