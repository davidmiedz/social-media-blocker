import DeviceActivity
import SwiftUI

extension DeviceActivityReport.Context {
    static let selectedAppsLast30Days = Self("selectedAppsLast30Days")
}

struct SelectedAppsLast30DaysReport: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context = .selectedAppsLast30Days
    let content: (TimeInterval) -> SelectedAppsLast30DaysView

    func makeConfiguration(
        representing data: DeviceActivityResults<DeviceActivityData>
    ) async -> TimeInterval {
        var totalDuration: TimeInterval = 0

        for await day in data {
            for await segment in day.activitySegments {
                totalDuration += segment.totalActivityDuration
            }
        }

        return totalDuration
    }
}
