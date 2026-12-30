internal import UIKit

final class KitColorPickerDelegate: NSObject, UIColorPickerViewControllerDelegate {
  var onFinish: ((UIColor?) -> Void)?
  private var finished = false

  func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
    finish(viewController.selectedColor)
  }

  func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
    if continuously == false {
      // Keep the latest committed color; finish still reports it on dismiss.
    }
  }

  func finish(_ color: UIColor?) {
    guard finished == false else { return }
    finished = true
    onFinish?(color)
  }
}
