internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitPager: HybridKitPagerSpec {
  typealias AllowedChildrenType = any View

  let scroll = UIScrollView()
  var view: UIView { scroll }
  let layoutNode = LayoutNode()
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  private let pagerDelegate = KitPagerDelegate()

  override init() throws {
    try super.init()
    scroll.isPagingEnabled = true
    scroll.showsHorizontalScrollIndicator = false
    scroll.showsVerticalScrollIndicator = false
    scroll.alwaysBounceHorizontal = true
    scroll.delegate = pagerDelegate
    scroll.contentInsetAdjustmentBehavior = .never
    pagerDelegate.onPage = { [weak self] page in
      try? self?.onPageChange?.callSync(page)
    }
  }

  var onPageChange: (any Callback<Double, Void>)?

  func afterUpdate() throws {
    var maxX: CGFloat = 0
    var maxY: CGFloat = scroll.bounds.height
    for child in scroll.subviews {
      maxX = max(maxX, child.frame.maxX)
      maxY = max(maxY, child.frame.maxY)
    }
    scroll.contentSize = CGSize(width: max(maxX, scroll.bounds.width), height: maxY)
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
