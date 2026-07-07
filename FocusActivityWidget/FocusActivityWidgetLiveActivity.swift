//
//  FocusActivityWidgetLiveActivity.swift
//  FocusActivityWidget
//
//  Created by David Miedzybrodzki on 18/06/2026.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct FocusActivityWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            FocusActivityLockScreenView(context: context)
                .activityBackgroundTint(Color(.systemBackground))
                .activitySystemActionForegroundColor(Color.accentColor)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(context.isProofRequired ? "Proof" : (context.state.isAutomatic ? "Auto" : "Focus"), systemImage: context.isProofRequired ? "checkmark.seal" : (context.state.isAutomatic ? "calendar.badge.clock" : "timer"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)

                        Text(context.titleText)
                            .font(.headline)
                            .lineLimit(1)
                    }
                }

                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(context.isProofRequired ? "Required" : "Remaining")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)

                        if context.isProofRequired {
                            Image(systemName: "lock.fill")
                                .font(.headline)
                                .foregroundStyle(Color.accentColor)
                        } else {
                            Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                                .font(.headline.monospacedDigit())
                        }
                    }
                }

                DynamicIslandExpandedRegion(.bottom) {
                    if context.isProofRequired {
                        Label("Submit Study Proof", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(Color.accentColor)
                    } else {
                        ProgressView(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                            .tint(Color.accentColor)
                    }
                }
            } compactLeading: {
                Image(systemName: context.isProofRequired ? "checkmark.seal" : (context.state.isAutomatic ? "calendar.badge.clock" : "timer"))
                    .foregroundStyle(Color.accentColor)
            } compactTrailing: {
                if context.isProofRequired {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                        .font(.caption2.monospacedDigit())
                        .frame(maxWidth: 44)
                }
            } minimal: {
                Image(systemName: "lock.fill")
                    .foregroundStyle(Color.accentColor)
            }
            .keylineTint(Color.accentColor)
        }
    }
}

private struct FocusActivityLockScreenView: View {
    let context: ActivityViewContext<FocusActivityAttributes>

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: context.isProofRequired ? "checkmark.seal" : (context.state.isAutomatic ? "calendar.badge.clock" : "timer"))
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 42, height: 42)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.accentColor.opacity(0.14))
                    }

                VStack(alignment: .leading, spacing: 3) {
                    Text(context.titleText)
                        .font(.headline)
                        .lineLimit(1)

                    Text(context.subtitleText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                if context.isProofRequired {
                    Image(systemName: "lock.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.accentColor)
                } else {
                    Text(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                        .font(.title3.monospacedDigit().weight(.bold))
                }
            }

            if context.isProofRequired {
                Label("Submit Study Proof", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
            } else {
                ProgressView(timerInterval: context.state.startedAt...context.state.endsAt, countsDown: true)
                    .tint(Color.accentColor)
            }
        }
        .padding()
    }
}

private extension ActivityViewContext where Attributes == FocusActivityAttributes {
    var isProofRequired: Bool {
        state.isAwaitingProof || (!state.isAutomatic && isStale)
    }

    var titleText: String {
        isProofRequired ? "Submit Study Proof" : state.title
    }

    var subtitleText: String {
        isProofRequired ? "Submit proof to unblock your apps" : state.subtitle
    }
}

extension FocusActivityAttributes {
    fileprivate static var preview: FocusActivityAttributes {
        FocusActivityAttributes(id: "preview")
    }
}

extension FocusActivityAttributes.ContentState {
    fileprivate static var manualPreview: FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(
            title: "Focus Session",
            subtitle: "Manual focus running",
            startedAt: .now,
            endsAt: .now.addingTimeInterval(25 * 60),
            isAutomatic: false,
            isAwaitingProof: false
        )
    }

    fileprivate static var automaticPreview: FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(
            title: "Weekend mornings",
            subtitle: "Automatic focus active",
            startedAt: .now,
            endsAt: .now.addingTimeInterval(90 * 60),
            isAutomatic: true,
            isAwaitingProof: false
        )
    }

    fileprivate static var awaitingProofPreview: FocusActivityAttributes.ContentState {
        FocusActivityAttributes.ContentState(
            title: "Submit Study Proof",
            subtitle: "Submit proof to unblock your apps",
            startedAt: .now,
            endsAt: .now,
            isAutomatic: false,
            isAwaitingProof: true
        )
    }
}

#Preview("Manual Focus", as: .content, using: FocusActivityAttributes.preview) {
    FocusActivityWidgetLiveActivity()
} contentStates: {
    FocusActivityAttributes.ContentState.manualPreview
    FocusActivityAttributes.ContentState.automaticPreview
    FocusActivityAttributes.ContentState.awaitingProofPreview
}
