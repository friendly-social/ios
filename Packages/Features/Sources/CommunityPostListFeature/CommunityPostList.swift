import SwiftUI

package struct CommunityPostList<Item: Identifiable, Header: View, Row: View, Footer: View>: View {
  private let items: [Item]
  private let header: () -> Header
  private let row: (Item) -> Row
  private let footer: () -> Footer

  package init(
    _ items: [Item],
    @ViewBuilder header: @escaping () -> Header,
    @ViewBuilder row: @escaping (Item) -> Row,
    @ViewBuilder footer: @escaping () -> Footer
  ) {
    self.items = items
    self.header = header
    self.row = row
    self.footer = footer
  }

  package var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: Constants.spacing) {
        header()
        ForEach(items) { item in
          VStack(spacing: Constants.spacing) {
            row(item)
            Divider()
          }
        }
        footer()
      }
    }
  }
}

private enum Constants {
  static let spacing: CGFloat = 0
}
