import SwiftUI

public extension View {
  func hidesTabBar(_ hides: Bool = true) -> some View {
    toolbarVisibility(hides ? .hidden : .automatic, for: .tabBar)
      .preference(key: TabBarHiddenKey.self, value: hides)
  }

  func onTabBarHiddenChange(_ action: @escaping (Bool) -> Void) -> some View {
    onPreferenceChange(TabBarHiddenKey.self, perform: action)
  }
}

private enum TabBarHiddenKey: PreferenceKey {
  static let defaultValue = false

  static func reduce(value: inout Bool, nextValue: () -> Bool) {
    value = value || nextValue()
  }
}
