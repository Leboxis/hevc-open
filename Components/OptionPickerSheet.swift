import SwiftUI

struct PickerOption: Identifiable, Hashable {
    let id: String
    let label: String
    let icon: String
}

struct OptionPickerSheet: View {
    let title: String
    let options: [PickerOption]
    let selectedID: String
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    Button {
                        onSelect(option.id)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: option.icon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.blue)
                                .frame(width: 24)

                            Text(option.label)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)

                            Spacer(minLength: 8)

                            if option.id == selectedID {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(Theme.blue)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < options.count - 1 {
                        Divider()
                            .overlay(Theme.stroke)
                            .padding(.leading, 52)
                    }
                }
            }
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
            .padding(.horizontal, 16)

            Spacer(minLength: 0)
        }
        .padding(.top, 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .presentationDetents([.height(CGFloat(options.count) * 58 + 132)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.background)
        .presentationCornerRadius(32)
    }
}
