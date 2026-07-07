//
//  FocusActivityAttributes.swift
//  FocusActivityWidget
//
//  Created by David Miedzybrodzki on 18/06/2026.
//

import Foundation
import ActivityKit

struct FocusActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let title: String
        let subtitle: String
        let startedAt: Date
        let endsAt: Date
        let isAutomatic: Bool
    }

    let id: String
}
