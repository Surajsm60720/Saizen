internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

/// Scrolls its children sideways, and snaps to pages when someone listens for them.
final class HybridKitPager: HybridKitPagerSpec {
  typealias AllowedChildrenType = any View

  let scroll = KitSidewaysScrollView()
  var view: UIView { scroll }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  private let pagerDelegate = KitPagerDelegate()

  override init() throws {
    try super.init()
    scroll.showsHorizontalScrollIndicator = false
    scroll.showsVerticalScrollIndicator = false
    scroll.isDirectionalLockEnabled = true
    scroll.scrollsToTop = false
    scroll.delegate = pagerDelegate
    scroll.contentInsetAdjustmentBehavior = .never
    pagerDelegate.onPage = { [weak self] page in
      try? self?.onPageChange?.callSync(page)
    }
  }

  var onPageChange: (any Callback<Double, Void>)?

  func afterUpdate() throws {
    scroll.isPagingEnabled = onPageChange != nil
    scroll.setNeedsLayout()
  }
}

/// The layout engine never makes a row wider than the screen, so measure the children themselves.
/// They get their frames after `afterUpdate`, which is why this happens during layout.
final class KitSidewaysScrollView: UIScrollView {
  override func layoutSubviews() {
    super.layoutSubviews()
    let items = subviews.filter { !$0.isHidden && $0.frame.width > 0 && !isIndicator($0) }
    guard let first = items.map(\.frame.minX).min(), let last = items.map(\.frame.maxX).max() else { return }
    // The space before the first item is repeated after the last one.
    let size = CGSize(width: last + max(0, first), height: bounds.height)
    if contentSize != size { contentSize = size }
  }

  private func isIndicator(_ view: UIView) -> Bool {
    NSStringFromClass(type(of: view)).contains("ScrollIndicator")
  }
}

final class KitPagerDelegate: NSObject, UIScrollViewDelegate {
  var onPage: ((Double) -> Void)?

  func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
    emit(scrollView)
  }

  func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
    if decelerate == false {
      emit(scrollView)
    }
  }

  private func emit(_ scrollView: UIScrollView) {
    let width = max(scrollView.bounds.width, 1)
    onPage?(Double((scrollView.contentOffset.x / width).rounded()))
  }
}
