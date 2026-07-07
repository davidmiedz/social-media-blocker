//
//  AppPickerView.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 21/05/2026.
//

import SwiftUI
import FamilyControls

struct AppPickerView: View {
    @EnvironmentObject var appSelectionStore: AppSelectionStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FamilyActivityPicker(selection: $appSelectionStore.selection)
                .navigationTitle("Choose Apps")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            appSelectionStore.saveSelection()
                            dismiss()
                        }
                    }
                }
        }
    }
}

