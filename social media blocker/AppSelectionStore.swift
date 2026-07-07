//
//  AppSelectionStore.swift
//  social media blocker
//
//  Created by David Miedzybrodzki on 21/05/2026.
//

import Foundation
import Combine
import FamilyControls

final class AppSelectionStore: ObservableObject {
    @Published var selection = FamilyActivitySelection() {
        didSet { saveSelection() }
    }

    init() {
        loadSelection()
    }

    func saveSelection() {
        do {
            let data = try JSONEncoder().encode(selection)
            UserDefaults.standard.set(data, forKey: SharedScheduleStorage.familyActivitySelectionKey)
            SharedScheduleStorage.defaults?.set(data, forKey: SharedScheduleStorage.familyActivitySelectionKey)
        } catch {
            print("Failed to save selection: \(error)")
        }
    }

    func resetSelection() {
        selection = FamilyActivitySelection()
        UserDefaults.standard.removeObject(forKey: SharedScheduleStorage.familyActivitySelectionKey)
        SharedScheduleStorage.defaults?.removeObject(forKey: SharedScheduleStorage.familyActivitySelectionKey)
    }

    private func loadSelection() {
        let data = UserDefaults.standard.data(forKey: SharedScheduleStorage.familyActivitySelectionKey) ??
        SharedScheduleStorage.defaults?.data(forKey: SharedScheduleStorage.familyActivitySelectionKey)

        guard let data else { return }

        do {
            selection = try JSONDecoder().decode(FamilyActivitySelection.self, from: data)
        } catch {
            print("Failed to load selection: \(error)")
        }
    }
}
