import AppKit

/// View Options, the same items in the same order in the toolbar's button and in the View menu.
@MainActor enum ListViewMenu {
  static func items(_ state: SidebarState, _ notes: NotesModel) -> [NSMenuItem] {
    func choice(_ title: String, checked: @escaping @MainActor () -> Bool, run: @escaping @MainActor () -> Void) -> ActionItem {
      let item = ActionItem(title, run: run)
      item.checked = checked
      item.state = checked() ? .on : .off
      return item
    }
    func section(_ title: String, _ items: [NSMenuItem]) -> [NSMenuItem] { [.sectionHeader(title: title)] + items }
    if notes.showingTasks {
      let defaults = UserDefaults.standard
      func sorting() -> TaskSorting { TaskSorting(rawValue: defaults.string(forKey: AppConfig.taskSortKey) ?? "") ?? .due }
      func reversed() -> Bool { defaults.bool(forKey: AppConfig.taskSortReversedKey) }
      func completed() -> Bool { defaults.object(forKey: AppConfig.showsCompletedKey) as? Bool ?? true }
      var menu = section("Sort By", TaskSorting.allCases.map { sort in
        choice(sort.rawValue, checked: { sorting() == sort }) { defaults.set(sort.rawValue, forKey: AppConfig.taskSortKey) }
      })
      menu.append(.separator())
      for (index, backwards) in [false, true].enumerated() {
        let item = choice(sorting().directions[index], checked: { reversed() == backwards }) {
          defaults.set(backwards, forKey: AppConfig.taskSortReversedKey)
        }
        item.retitle = { sorting().directions[index] }
        menu.append(item)
      }
      menu.append(.separator())
      menu.append(choice("Show Completed", checked: completed) { defaults.set(!completed(), forKey: AppConfig.showsCompletedKey) })
      menu.append(.separator())
      menu.append(choice("Past Reminders", checked: { state.showsPastReminders }) { state.showsPastReminders.toggle() })
      return menu
    }
    let inBook = notes.scopeIsBook

    var menu: [NSMenuItem] = section("Show", TypeFilter.allCases.map { filter in
      choice(filter.rawValue, checked: { notes.typeFilter == filter }) { Task { await notes.setTypeFilter(filter) } }
    })
    if notes.typeFilter == .stickies {
      let any = choice("Any Color", checked: { notes.colorFilter == nil }) { Task { await notes.setColorFilter(nil) } }
      let papers = Sticky.papers.map { paper in
        let item = choice(paper.name, checked: { notes.colorFilter == paper }) { Task { await notes.setColorFilter(paper) } }
        item.image = StickyMenu.swatch(paper)
        return item as NSMenuItem
      }
      menu += section("Color", [any] + papers)
    }
    let nested = choice("Include Nested Notes", checked: { state.preferences.includeNested }) {
      state.preferences.includeNested.toggle()
      let include = state.preferences.includeNested
      Task { await notes.setIncludesNested(include) }
    }
    nested.available = { if case .binder = notes.scope { !notes.showingDeleted } else { false } }
    menu += [nested, .separator()]

    menu += section("Group By", ListGrouping.allCases.filter { !($0 == .book && inBook) }.map { group in
      choice(group.rawValue, checked: { state.grouping.effective(inBook: notes.scopeIsBook) == group }) { state.preferences.choose(grouping: group) }
    })
    // Always offered: notes without a creation date are grouped under Unknown.
    menu += section("Sort By", ListSorting.allCases.map { sort in
      choice(sort == .created ? "Date Created" : sort.rawValue, checked: { state.sorting == sort }) { state.preferences.choose(sorting: sort, inBook: notes.scopeIsBook) }
    })
    menu.append(.separator())
    for (index, reversed) in [false, true].enumerated() {
      let item = choice(state.sorting.directions[index], checked: { state.preferences.reversed == reversed }) { state.preferences.reversed = reversed }
      item.retitle = { state.sorting.directions[index] }
      menu.append(item)
    }
    menu.append(.separator())
    menu += section("Density", ListDensity.allCases.map { density in
      choice(density.rawValue, checked: { state.preferences.density == density }) { state.preferences.density = density }
    })
    menu.append(choice("Show Dates", checked: { state.preferences.showDates }) { state.preferences.showDates.toggle() })
    return menu
  }
}

/// The View menu's copy of View Options.
@MainActor final class ListOptionsMenu: NSObject, NSMenuDelegate {
  static var owner: UInt8 = 0
  private unowned let library: Library
  init(_ library: Library) { self.library = library }
  func menuNeedsUpdate(_ menu: NSMenu) {
    menu.removeAllItems()
    for item in ListViewMenu.items(library.sidebar, library.notes) { menu.addItem(item) }
  }
}
