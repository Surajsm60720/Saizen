internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitSearchField: HybridKitSearchFieldSpec {
  typealias AllowedChildrenType = Never

  let bar: UISearchBar
  var view: UIView { bar }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  private let fieldDelegate = KitSearchDelegate()

  override init() throws {
    let bar = UISearchBar()
    self.bar = bar
    layoutNode = LayoutNode(measure: { width, widthMode, height, heightMode in
      let size = CGSize(width: 320, height: 44)
      return KitMeasure.fitting(size, width: width, widthMode: widthMode, height: height, heightMode: heightMode)
    })
    try super.init()
    bar.searchBarStyle = .minimal
    bar.delegate = fieldDelegate
    bar.autocapitalizationType = .none
    fieldDelegate.onChange = { [weak self] text in
      self?.text = text
      try? self?.onChange?.callSync(text)
    }
    fieldDelegate.onSubmit = { [weak self] text in
      try? self?.onSubmit?.callSync(text)
      self?.bar.resignFirstResponder()
    }
    fieldDelegate.onCancel = { [weak self] in
      try? self?.onCancel?.callSync(())
    }
  }

  var text: String = "" {
    didSet {
      if bar.text != text {
        bar.text = text
      }
    }
  }

  var placeholder: String = "" {
    didSet { bar.placeholder = placeholder }
  }

  var onChange: (any Callback<String, Void>)?
  var onSubmit: (any Callback<String, Void>)?
  var onCancel: (any Callback<(), Void>)?

  func focus() throws {
    _ = bar.becomeFirstResponder()
  }
}
