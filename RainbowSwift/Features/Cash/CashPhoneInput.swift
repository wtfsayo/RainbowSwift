// Port of src/features/cash/utils/phoneNumber.ts
// Phone input: US national digits, formatted as (555) 000-1304 while editing.
import SwiftUI
import UIKit

struct CashPhoneInput: UIViewRepresentable {
  @Binding var digits: String
  let placeholder: String
  let onEdit: () -> Void
  var accessibilityID = "cash-setup-phone-input"
  var isEnabled = true

  func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
  func makeUIView(context: Context) -> UITextField {
    let input = AutoFocusField()
    input.delegate = context.coordinator
    input.keyboardType = .phonePad
    input.textContentType = .telephoneNumber
    input.font = UIFont(name: RainbowWeight.bold.rawValue, size: 17) ?? .systemFont(ofSize: 17, weight: .bold)
    input.textColor = UIColor(RColor.label)
    input.defaultTextAttributes[.kern] = 0.37
    input.placeholder = placeholder
    input.accessibilityIdentifier = accessibilityID
    return input
  }
  func updateUIView(_ input: UITextField, context: Context) {
    context.coordinator.parent = self
    input.isEnabled = isEnabled
    input.accessibilityIdentifier = accessibilityID
    let formatted = Self.format(digits)
    if input.text != formatted { input.text = formatted }
  }
  static func extractNationalDigits(_ text: String) -> String? {
    let formatting = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "().-"))
    var input = String(String.UnicodeScalarView(text.unicodeScalars.filter { !formatting.contains($0) }))
    if input.hasPrefix("+1") {
      input.removeFirst(2)
    } else if input.count == 11,
              text.range(of: #"^\s*(?:1|\(\s*1\s*\))"#, options: .regularExpression) != nil {
      input.removeFirst()
    }
    guard input.count <= 10, input.utf8.allSatisfy({ $0 >= 48 && $0 <= 57 }) else { return nil }
    return input
  }
  static func format(_ digits: String) -> String {
    guard !digits.isEmpty else { return "" }
    if digits.count <= 3 { return "(" + digits }
    if digits.count <= 6 { return "(" + String(digits.prefix(3)) + ") " + String(digits.dropFirst(3)) }
    return "(" + String(digits.prefix(3)) + ") " + String(digits.dropFirst(3).prefix(3)) + "-" + String(digits.dropFirst(6))
  }
  final class AutoFocusField: UITextField {
    private var didFocus = false
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard window != nil, !didFocus else { return }
      didFocus = true
      DispatchQueue.main.async { [weak self] in self?.becomeFirstResponder() }
    }
  }
  final class Coordinator: NSObject, UITextFieldDelegate {
    var parent: CashPhoneInput
    init(parent: CashPhoneInput) { self.parent = parent }
    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
      guard let current = textField.text, let range = Range(range, in: current) else { return false }
      let edited = current.replacingCharacters(in: range, with: string)
      guard let digits = CashPhoneInput.extractNationalDigits(edited) else { return false }
      textField.text = CashPhoneInput.format(digits)
      parent.digits = digits
      parent.onEdit()
      return false
    }
  }
}
