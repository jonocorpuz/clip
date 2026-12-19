//
//  PillPicker.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// A segmented choice where the selected option is a coral-on-ink pill
///
/// Unselected options sit as muted text on a light track, matching the record screen's ink controls.
struct PillPicker<Option: Hashable>: View {
    let options: [Option]
    let selected: Option
    let label: (Option) -> String
    let action: (Option) -> Void

    var body: some View {
        HStack(spacing: PickerConst.spacing) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selected

                Button {
                    action(option)
                } label: {
                    Text(label(option))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(isSelected ? Color.clipCoral : Color.clipSubtle)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, PickerConst.verticalPadding)
                        .background {
                            if isSelected {
                                Capsule().fill(Color.clipInk)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(PickerConst.trackInset)
        .background(Color.clipBackground, in: Capsule())
        .animation(.spring(duration: 0.25), value: selected)
    }
}

/// Spacing for `PillPicker`
///
/// - Note: Outside the view because generic types can't hold static stored properties
private struct PickerConst {
    static let spacing: CGFloat = 4
    static let verticalPadding: CGFloat = 10
    static let trackInset: CGFloat = 4
}

#Preview {
    @Previewable @State var rate = FrameRate.fps120

    PillPicker(options: FrameRate.allCases, selected: rate, label: \.label) { rate = $0 }
        .padding()
        .background(Color.clipCard)
}
