internal import UIKit

final class KitSearchDelegate: NSObject, UISearchResultsUpdating, UISearchBarDelegate {
  var onChange: ((String) -> Void)?
  var onSubmit: ((String) -> Void)?
  var onCancel: (() -> Void)?
  var last = ""

  private func report(_ text: String) {
    guard text != last else { return }
    last = text
    onChange?(text)
  }

  func updateSearchResults(for searchController: UISearchController) {
    report(searchController.searchBar.text ?? "")
  }

  func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
    onSubmit?(searchBar.text ?? "")
  }

  func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
    onCancel?()
  }

  func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
    report(searchText)
  }
}
