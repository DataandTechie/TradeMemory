import SwiftUI
import TradeMemoryCore

// Domain values stay language-neutral. Their display names live here so they can be translated.

extension Trade {
    var label: LocalizedStringResource {
        switch self {
        case .applianceRepair: "Appliance repair"
        case .hvac: "HVAC"
        case .electrical: "Electrical"
        case .automotive: "Automotive"
        case .industrialMaintenance: "Industrial maintenance"
        case .construction: "Construction"
        case .restaurantEquipment: "Restaurant equipment"
        case .agriculturalEquipment: "Agricultural equipment"
        }
    }
}

extension SkillLevel {
    var label: LocalizedStringResource {
        switch self {
        case .apprentice: "Apprentice"
        case .journeyman: "Journeyman"
        case .senior: "Senior technician"
        case .master: "Master technician"
        }
    }
}

extension ProfileVisibility {
    var label: LocalizedStringResource {
        switch self {
        case .publicProfile: "Public community"
        case .teamOnly: "Private team only"
        case .both: "Both"
        }
    }
}

extension MeasurementPreference {
    var label: LocalizedStringResource {
        switch self {
        case .usCustomary: "US customary"
        case .metric: "Metric"
        }
    }
}

extension Hazard {
    var label: LocalizedStringResource {
        switch self {
        case .electrical: "Electrical"
        case .gas: "Gas"
        case .refrigerant: "Refrigerant"
        case .moving: "Moving parts"
        case .heat: "Heat"
        case .water: "Water"
        case .chemical: "Chemical"
        }
    }
    var symbol: String {
        switch self {
        case .electrical: "bolt.fill"
        case .gas: "flame.fill"
        case .refrigerant: "snowflake"
        case .moving: "gearshape.2.fill"
        case .heat: "thermometer.high"
        case .water: "drop.fill"
        case .chemical: "testtube.2"
        }
    }
}

extension FieldOutcome {
    var label: LocalizedStringResource {
        switch self {
        case .workedExactly: "Worked exactly"
        case .workedWithModification: "Worked with modification"
        case .didNotWork: "Did not work"
        case .unsafeOrInaccurate: "Unsafe or inaccurate"
        case .needsMoreInformation: "Needs more information"
        }
    }
    var symbol: String {
        switch self {
        case .workedExactly: "checkmark.circle.fill"
        case .workedWithModification: "wrench.adjustable.fill"
        case .didNotWork: "xmark.circle.fill"
        case .unsafeOrInaccurate: "exclamationmark.triangle.fill"
        case .needsMoreInformation: "questionmark.circle.fill"
        }
    }
}

extension EvidenceSummary.Standing {
    var label: LocalizedStringResource {
        switch self {
        case .safetyConcern: "Safety concern reported"
        case .unconfirmed: "Not confirmed yet"
        case .singleConfirmation: "Confirmed by one technician"
        case .confirmed: "Confirmed in the field"
        case .mixed: "Technicians disagree"
        case .notWorking: "Reported as not working"
        }
    }
    var symbol: String {
        switch self {
        case .safetyConcern: "exclamationmark.triangle.fill"
        case .unconfirmed: "circle.dashed"
        case .singleConfirmation: "checkmark.circle"
        case .confirmed: "checkmark.circle.fill"
        case .mixed: "arrow.left.arrow.right.circle"
        case .notWorking: "xmark.circle"
        }
    }
    var tint: Color {
        switch self {
        case .safetyConcern: Theme.onCaution
        case .unconfirmed: Theme.ink
        case .singleConfirmation, .confirmed: Theme.confirmed
        case .mixed, .notWorking: Theme.disputed
        }
    }
}

extension GroundedAnswer.Basis {
    var label: LocalizedStringResource {
        switch self {
        case .expertReviewed: "Expert reviewed"
        case .fieldConfirmed: "Confirmed in the field"
        case .disagreement: "Technicians disagree"
        case .communityOpinion: "Community opinion, not confirmed"
        }
    }
}

extension GroundedAnswer.Passage.Kind {
    var label: LocalizedStringResource {
        switch self {
        case .warning: "Warning"
        case .diagnosticStep: "Check"
        case .solution: "Fix"
        case .failedAttempt: "Tried and failed"
        }
    }
}

extension FeedFilter {
    var label: LocalizedStringResource {
        switch self {
        case .recommended: "For you"
        case .newest: "Newest"
        case .mostConfirmed: "Most confirmed"
        case .expertReviewed: "Expert reviewed"
        case .regional: "Regional rules"
        case .unresolved: "Unresolved"
        }
    }
}

extension FeedItem.Reason {
    var label: LocalizedStringResource {
        switch self {
        case .followedBrand(let brand): "You follow \(brand)"
        case .followedExpert: "From someone you follow"
        case .recentlyConfirmed: "Confirmed recently"
        case .matchesInterest(let category): "Your interest: \(category)"
        case .newInTrade: "In your trade"
        }
    }
}

extension CardComment.Kind {
    var label: LocalizedStringResource {
        switch self {
        case .comment: "Comment"
        case .correction: "Correction"
        case .question: "Question"
        }
    }
}

extension ContentReport.Reason {
    var label: LocalizedStringResource {
        switch self {
        case .unsafeInstructions: "Unsafe instructions"
        case .inaccurate: "Inaccurate"
        case .privateInformation: "Shows private information"
        case .copyright: "Copied without permission"
        case .harassment: "Harassment"
        case .spam: "Spam"
        }
    }
}

extension KnowledgeCard.Status {
    var label: LocalizedStringResource {
        switch self {
        case .draft: "Draft"
        case .inReview: "Waiting for expert review"
        case .published: "Published"
        case .removed: "Removed"
        }
    }
}

extension Role {
    var label: LocalizedStringResource {
        switch self {
        case .owner: "Owner"
        case .admin: "Admin"
        case .expert: "Expert"
        case .technician: "Technician"
        case .apprentice: "Apprentice"
        case .viewer: "Viewer"
        }
    }
}

extension SearchField {
    var label: LocalizedStringResource {
        switch self {
        case .errorCode: "Error code"
        case .model: "Model"
        case .brand: "Brand"
        case .title: "Title"
        case .symptom: "Symptom"
        case .part: "Part"
        case .tool: "Tool"
        case .procedure: "Procedure"
        case .failedAttempt: "Failed attempt"
        case .author: "Author"
        case .category: "Category"
        case .tag: "Tag"
        case .trade: "Trade"
        }
    }
}

extension Badge {
    var title: LocalizedStringResource {
        switch kind {
        case .verifiedQualification: "Verified qualification"
        case .fieldProven: "Field proven"
        case .failureTeacher: "Failure teacher"
        case .trustedCorrector: "Trusted corrector"
        case .steadyContributor: "Steady contributor"
        }
    }
    /// The counted reason. Every badge can explain itself.
    var explanation: LocalizedStringResource {
        switch kind {
        case .verifiedQualification: "Qualifications checked by a reviewer: \(count) of \(required)"
        case .fieldProven: "Different technicians who confirmed these fixes: \(count) of \(required)"
        case .failureTeacher: "Failed attempts documented on confirmed cards: \(count) of \(required)"
        case .trustedCorrector: "Corrections accepted on other people's cards: \(count) of \(required)"
        case .steadyContributor: "Months with a contribution: \(count) of \(required)"
        }
    }
}

extension PublishIssue {
    var label: LocalizedStringResource {
        switch self {
        case .missingTitle: "Add a title."
        case .missingProblem: "Describe the problem."
        case .missingEquipment: "Add the equipment brand and category."
        case .missingSolution: "Add a solution, or record what failed."
        case .missingWarning(.electrical): "This mentions electrical work. Add an electrical warning."
        case .missingWarning(.gas): "This mentions gas work. Add a gas warning."
        case .missingWarning(.refrigerant): "This mentions refrigerant. Add a refrigerant warning."
        case .missingWarning: "Add the missing safety warning."
        case .privateDetails(.email): "Remove the email address before sharing publicly."
        case .privateDetails(.phoneNumber): "Remove the phone number before sharing publicly."
        case .privateDetails(.streetAddress): "Remove the street address before sharing publicly."
        case .privateDetails(.serialNumber): "Remove the serial number before sharing publicly."
        case .notPermitted: "Only the author can publish this card."
        }
    }
}

extension FieldNoteDraft.Gap {
    var label: LocalizedStringResource {
        switch self {
        case .brand: "Which brand is it?"
        case .model: "What is the model number?"
        case .problem: "What was the problem?"
        case .solution: "What finally worked?"
        case .whyItFailed: "Why did the first attempt fail?"
        case .safetyWarning: "What should others watch out for?"
        }
    }
}

extension PlaybookRun.StepError {
    var label: LocalizedStringResource {
        switch self {
        case .safetyChecksIncomplete: "Confirm every safety check first."
        case .previousStepsIncomplete: "Finish the earlier steps first."
        case .photoRequired: "This step needs a photo."
        case .stepsIncomplete: "Finish every step first."
        case .unknownStep, .notAwaitingApproval, .notAllowedToApprove: "That action is not available."
        }
    }
}

extension CardField {
    var label: LocalizedStringResource {
        switch self {
        case .title: "Title"
        case .problem: "Problem"
        case .equipment: "Equipment"
        case .errorCode: "Error code"
        case .symptoms: "Symptoms"
        case .diagnosticSteps: "Diagnostic steps"
        case .solution: "Solution"
        case .parts: "Parts"
        case .tools: "Tools"
        case .estimatedMinutes: "Estimated time"
        case .warnings: "Safety warnings"
        case .documents: "Documents"
        case .regionalNotes: "Regional notes"
        case .failedAttempts: "Failed attempts"
        case .media: "Photos and recordings"
        case .tags: "Tags"
        case .trade: "Trade"
        }
    }
}
