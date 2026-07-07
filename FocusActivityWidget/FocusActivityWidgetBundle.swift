//
//  FocusActivityWidgetBundle.swift
//  FocusActivityWidget
//
//  Created by David Miedzybrodzki on 18/06/2026.
//

import WidgetKit
import SwiftUI

@main
struct FocusActivityWidgetBundle: WidgetBundle {
    var body: some Widget {
        FocusActivityWidget()
        FocusActivityWidgetControl()
        FocusActivityWidgetLiveActivity()
    }
}
