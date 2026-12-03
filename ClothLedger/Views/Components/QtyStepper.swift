import SwiftUI

/// Compact − value + stepper with walnut buttons and monospaced digits.
struct QtyStepper: View {
    let value: Int
    let range: ClosedRange<Int>
    var valueColor: Color = Theme.text
    var label: String = "Quantity"
    let onChange: (Int) -> Void

    var body: some View {
        HStack(spacing: 2) {
            Button { onChange(max(range.lowerBound, value - 1)) } label: {
                Image(systemName: "minus")
            }
            .buttonStyle(WalnutIconButtonStyle())
            .disabled(value <= range.lowerBound)
            .accessibilityLabel("Decrease \(label)")

            Text("\(value)")
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(valueColor)
                .frame(minWidth: 34)
                .contentTransition(.numericText(value: Double(value)))
                .accessibilityHidden(true)

            Button { onChange(min(range.upperBound, value + 1)) } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(WalnutIconButtonStyle())
            .disabled(value >= range.upperBound)
            .accessibilityLabel("Increase \(label)")
        }
        .animation(.snappy(duration: 0.2), value: value)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .contain)
        .accessibilityValue("\(value)")
    }
}
