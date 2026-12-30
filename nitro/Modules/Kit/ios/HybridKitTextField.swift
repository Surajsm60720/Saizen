internal import NitroModules
internal import NitroUIRenderer
internal import UIKit

final class HybridKitTextField: HybridKitTextFieldSpec {
  typealias AllowedChildrenType = Never

  let field: UITextField
  var view: UIView { field }
  let layoutNode: LayoutNode
  var parentReference: (any HybridViewSpec)?
  var gestureRecognizers: [any HybridGestureRecognizerSpec] = []
  private let fieldDelegate = KitTextFieldDelegate()

  override init() throws {
    let field = UITextField()
    self.field = field
    layoutNode = LayoutNode(measure: { width, widthMode, height, heightMode in
      let size = CGSize(width: 160, height: 36)
      return KitMeasure.fitting(size, width: width, widthMode: widthMode, height: height, heightMode: heightMode)
    })
    try super.init()
    field.delegate = fieldDelegate
    field.textColor = .white
    field.tintColor = .white
    field.font = UIFont.preferredFont(forTextStyle: .body)
    field.adjustsFontForContentSizeCategory = true
    field.addAction(UIAction { [weak self] _ in
      guard let self else { return }
      let next = field.text ?? ""
      self.text = next
      try? self.onChange?.callSync(next)
    }, for: .editingChanged)
    fieldDelegate.onSubmit = { [weak self] text in
      try? self?.onSubmit?.callSync(text)
    }
  }

  var text: String = "" {
    didSet {
      if field.text != text {
        field.text = text
      }
    }
  }

  var placeholder: String = "" {
    didSet {
      field.attributedPlaceholder = NSAttributedString(
        string: placeholder,
        attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.3)]
      )
    }
  }

  var textAlign: String = "end" {
    didSet {
      field.textAlignment = textAlign == "start" || textAlign == "left" ? .left : .right
    }
  }

  var keyboard: String = "default" {
    didSet {
      switch keyboard {
      case "url":
        field.keyboardType = .URL
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.returnKeyType = .go
      case "email":
        field.keyboardType = .emailAddress
        field.autocapitalizationType = .none
        field.returnKeyType = .done
      case "number":
        field.keyboardType = .decimalPad
        field.returnKeyType = .done
      default:
        field.keyboardType = .default
        field.autocapitalizationType = .sentences
        field.returnKeyType = .done
      }
    }
  }

  var enabled: Bool = true {
    didSet { field.isEnabled = enabled }
  }

  var onChange: (any Callback<String, Void>)?
  var onSubmit: (any Callback<String, Void>)?
}

final class KitTextFieldDelegate: NSObject, UITextFieldDelegate {
  var onSubmit: ((String) -> Void)?

  func textFieldShouldReturn(_ textField: UITextField) -> Bool {
    onSubmit?(textField.text ?? "")
    textField.resignFirstResponder()
    return true
  }
}
