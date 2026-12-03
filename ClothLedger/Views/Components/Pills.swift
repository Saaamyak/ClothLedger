import SwiftUI

/// Uppercase tracked status badge: IN WASH / RETURNED / DISCREPANCY.
struct StatusPill: View {
    let status: BatchStatus

    var body: some View {
        PillShape(text: status.label, foreground: foreground, fill: fill, border: border)
            .accessibilityLabel("Status: \(status.name)")
    }

    private var foreground: Color { status == .inWash ? Theme.brass : Theme.text }
    private var fill: Color {
        switch status {
        case .inWash: .clear
        case .returned: Theme.sage
        case .discrepancy: Theme.oxblood
        }
    }
    private var border: Color { status == .inWash ? Theme.brass : .clear }
}

/// PAID / UNPAID badge.
struct PaidPill: View {
    let isPaid: Bool

    var body: some View {
        PillShape(text: isPaid ? "PAID" : "UNPAID",
                  foreground: isPaid ? Theme.muted : Theme.text,
                  fill: isPaid ? .clear : Theme.oxblood.opacity(0.25),
                  border: isPaid ? Theme.hairline : Theme.oxblood)
            .accessibilityLabel(isPaid ? "Paid" : "Unpaid")
    }
}

private struct PillShape: View {
    let text: String
    let foreground: Color
    let fill: Color
    let border: Color

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .tracking(1.1)
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .frame(minHeight: 22)
            .background(fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(border, lineWidth: 1))
    }
}
