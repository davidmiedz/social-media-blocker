import SwiftUI

struct SelectedAppsLast30DaysView: View {
    let totalDuration: TimeInterval

    private var roundedHours: Int {
        Int((totalDuration / 3600).rounded())
    }

    private var hourText: String {
        roundedHours == 1 ? "1 hour" : "\(roundedHours) hours"
    }

    var body: some View {
        VStack(spacing: 8) {
            if totalDuration <= 0 {
                Image(systemName: "hourglass")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.blue)

                Text("We'll show your app time here once Screen Time data is available.")
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("You spent")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Text(hourText)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)

                Text("on these apps in the last 30 days.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
    }
}

#Preview {
    SelectedAppsLast30DaysView(totalDuration: 12 * 3600)
}
