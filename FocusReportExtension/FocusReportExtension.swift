import DeviceActivity
import SwiftUI

@main
struct FocusReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        SelectedAppsLast30DaysReport { totalDuration in
            SelectedAppsLast30DaysView(totalDuration: totalDuration)
        }
    }
}
