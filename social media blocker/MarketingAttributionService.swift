import Foundation
import CloudKit

actor MarketingAttributionService {
    static let shared = MarketingAttributionService()

    private static let containerIdentifier = "iCloud.com.davidmiedzybrodzki.focusstudyapp"
    private static let recordType = "MarketingAttribution"
    private static let maxReferralSourceLength = 80
    private static let hasSubmittedReferralSourceKey = "has_submitted_referral_source"

    private init() {}

    func submitReferralSource(_ referralSource: String) async {
        let cleanedReferralSource = referralSource
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanedReferralSource.isEmpty else {
            return
        }

        guard !UserDefaults.standard.bool(forKey: Self.hasSubmittedReferralSourceKey) else {
            return
        }

        let didSave = await saveReferralSource(cleanedReferralSource)

        if didSave {
            UserDefaults.standard.set(true, forKey: Self.hasSubmittedReferralSourceKey)
        }
    }

    private func saveReferralSource(_ referralSource: String) async -> Bool {
        let safeReferralSource = String(referralSource.prefix(Self.maxReferralSourceLength))

        let record = CKRecord(recordType: Self.recordType)
        record["referralSource"] = safeReferralSource as CKRecordValue
        record["questionKey"] = "where_did_you_hear_about_us" as CKRecordValue
        record["submittedAt"] = Date() as CKRecordValue
        record["appVersion"] = appVersion as CKRecordValue
        record["buildNumber"] = buildNumber as CKRecordValue

        do {
            let container = CKContainer(identifier: Self.containerIdentifier)
            _ = try await container.publicCloudDatabase.save(record)

            #if DEBUG
            print("Saved referral source to CloudKit: \(safeReferralSource)")
            #endif

            return true
        } catch {
            #if DEBUG
            print("CloudKit referral source save failed safely: \(error.localizedDescription)")
            #endif

            return false
        }
    }

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "unknown"
    }
}
