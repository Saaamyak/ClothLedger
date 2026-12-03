import SwiftUI

/// Fast-count tile: tap anywhere adds one; the − button appears once the count is above zero.
struct GarmentTile: View {
    let name: String
    let count: Int
    let onAdd: () -> Void
    let onRemove: () -> Void

    private var active: Bool { count > 0 }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.radius, style: .continuous) }

    var body: some View {
        Button(action: onAdd) {
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.subheadline)
                    .foregroundStyle(active ? Theme.text : Theme.muted)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading)
                    .padding(.trailing, 18)
                Spacer(minLength: 0)
                Text("\(count)")
                    .font(Theme.serif(.title2))
                    .monospacedDigit()
                    .foregroundStyle(active ? Theme.brass : Theme.muted)
                    .contentTransition(.numericText(value: Double(count)))
            }
            .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(active ? Theme.activeTile : Theme.card, in: shape)
            .overlay(shape.strokeBorder(active ? Theme.brass : Theme.hairline, lineWidth: 1))
            .overlay(alignment: .topTrailing) {
                Image(systemName: "plus")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(active ? Theme.brass : Theme.muted.opacity(0.6))
                    .padding(10)
            }
            .contentShape(shape)
        }
        .buttonStyle(TilePressStyle())
        .overlay(alignment: .bottomTrailing) {
            if active {
                Button(action: onRemove) { Image(systemName: "minus") }
                    .buttonStyle(WalnutIconButtonStyle(size: 38))
                    .padding(6)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityLabel("Remove one \(name)")
            }
        }
        .animation(.snappy(duration: 0.2), value: active)
        .animation(.snappy(duration: 0.2), value: count)
        .sensoryFeedback(.increase, trigger: count)
        .accessibilityLabel(name)
        .accessibilityValue("\(count)")
        .accessibilityHint("Tap to add one")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onAdd()
            case .decrement: if count > 0 { onRemove() }
            @unknown default: break
            }
        }
    }
}

private struct TilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
