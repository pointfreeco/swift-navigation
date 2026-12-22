#if canImport(SwiftUI)
  import SwiftUI
  import SwiftUINavigation
  import XCTest

  @available(iOS 16, macOS 13, tvOS 16, watchOS 9, *)
  final class NavigationDestinationTests: XCTestCase {
    // NB: This is a compile-time test: every call must resolve to a single overload.
    @MainActor
    func testOverloadResolution() {
      struct HashableItem: Hashable { var id = 0 }
      struct Item { var id = 0 }

      let hashable = Binding<HashableItem?>.constant(HashableItem())
      let item = Binding<Item?>.constant(Item())

      _ = EmptyView()
        .navigationDestination(item: item) { _ in Text("Ignored") }
        .navigationDestination(item: item) { item in Text(verbatim: "\(item)") }
        .navigationDestination(item: item) { $item in
          TextField("", value: $item.id, format: .number)
        }

      if #available(iOS 17, macOS 14, tvOS 17, watchOS 10, *) {
        _ = EmptyView()
          .navigationDestination(item: hashable) { _ in Text("Ignored") }
          .navigationDestination(item: hashable) { item in Text(verbatim: "\(item)") }
          .navigationDestination(item: hashable) { $item in
            TextField("", value: $item.id, format: .number)
          }
      }
    }
  }
#endif
