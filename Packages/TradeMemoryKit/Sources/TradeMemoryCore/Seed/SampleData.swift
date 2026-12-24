import Foundation

/// Fictional people, brands, models and codes for development and previews.
/// Repair content is general trade knowledge written for this sample. It is not a service procedure.
public enum SampleData {
    public static let currentUserID = EntityID<UserProfile>(uuid(1))
    public static let publicSpaceID = EntityID<Space>(uuid(100))
    public static let companySpaceID = EntityID<Space>(uuid(101))
    /// A company the sample user does not belong to. It must never appear anywhere in the app.
    public static let otherCompanySpaceID = EntityID<Space>(uuid(102))

    static let rosaID = EntityID<UserProfile>(uuid(2))
    static let deshawnID = EntityID<UserProfile>(uuid(3))
    static let mikaID = EntityID<UserProfile>(uuid(4))
    static let tomaszID = EntityID<UserProfile>(uuid(5))
    static let leilaID = EntityID<UserProfile>(uuid(6))

    static func uuid(_ value: UInt32) -> UUID {
        withUnsafeBytes(of: value.bigEndian) { bytes in
            UUID(uuid: (0x7A, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, bytes[0], bytes[1], bytes[2], bytes[3]))
        }
    }

    public static func snapshot(now: Date) -> RemoteSnapshot {
        func daysAgo(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

        let profiles = [
            UserProfile(
                id: rosaID, displayName: "Rosa (sample)", skillLevel: .master, subdivisionCode: "US-TX",
                languageCodes: ["en", "es"],
                qualifications: [Qualification(
                    id: EntityID(uuid(700)), title: "Sample refrigerant handling certificate", trade: .applianceRepair,
                    status: .verified)],
                joinedAt: daysAgo(700)),
            UserProfile(id: deshawnID, displayName: "Deshawn (sample)", skillLevel: .senior, joinedAt: daysAgo(500)),
            UserProfile(id: mikaID, displayName: "Mika (sample)", skillLevel: .journeyman, joinedAt: daysAgo(300)),
            UserProfile(id: tomaszID, displayName: "Tomasz (sample)", skillLevel: .senior, joinedAt: daysAgo(280)),
            UserProfile(id: leilaID, displayName: "Leila (sample)", skillLevel: .apprentice, joinedAt: daysAgo(90)),
        ]
        let spaces = [
            Space(id: publicSpaceID, name: "Appliance Repair Community", kind: .publicCommunity, trade: .applianceRepair),
            Space(id: companySpaceID, name: "Sample Service Co.", kind: .companyWorkspace, trade: .applianceRepair),
            Space(id: otherCompanySpaceID, name: "Another Sample Co.", kind: .companyWorkspace, trade: .applianceRepair),
        ]
        let memberships = [
            Membership(userID: currentUserID, spaceID: companySpaceID, role: .technician),
            Membership(userID: rosaID, spaceID: companySpaceID, role: .owner),
            Membership(userID: rosaID, spaceID: publicSpaceID, role: .expert),
            Membership(userID: tomaszID, spaceID: otherCompanySpaceID, role: .owner),
        ]

        var cards: [KnowledgeCard] = []
        var confirmations: [FieldConfirmation] = []
        var reviews: [ExpertReview] = []
        var comments: [CardComment] = []

        func add(
            _ number: UInt32, by author: EntityID<UserProfile>, in space: EntityID<Space> = publicSpaceID, age: Double,
            _ content: CardContent
        ) -> KnowledgeCard {
            let card = KnowledgeCard(
                id: EntityID(uuid(1_000 + number)), authorID: author, spaceID: space, status: .published, content: content,
                createdAt: daysAgo(age))
            cards.append(card)
            return card
        }
        func confirm(
            _ card: KnowledgeCard, _ who: EntityID<UserProfile>, _ outcome: FieldOutcome, age: Double, model: String,
            _ note: String = ""
        ) {
            confirmations.append(FieldConfirmation(
                cardID: card.id, revisionID: card.current.id, technicianID: who, outcome: outcome, modelTested: model,
                note: note, createdAt: daysAgo(age)))
        }
        func review(_ card: KnowledgeCard, age: Double) {
            reviews.append(ExpertReview(
                cardID: card.id, revisionID: card.current.id,
                reviewerID: card.authorID == rosaID ? deshawnID : rosaID, outcome: .approved, createdAt: daysAgo(age)))
        }

        let powerOff = SafetyWarning(
            hazard: .electrical, text: "Disconnect power and verify it is off with a meter before opening any panel.")

        let dishwasher = add(1, by: rosaID, age: 60, CardContent(
            title: "Dishwasher stops with water in the tub, code E21",
            problem: "Cycle stops partway and water stays in the bottom of the tub.",
            equipment: EquipmentRef(brand: "Samplecraft", model: "SDW-4200", category: "Dishwasher"), errorCode: "E21",
            symptoms: ["Standing water after the cycle", "Pump hums but little water moves", "Sour smell"],
            diagnosticSteps: [
                "Bail out the water and remove the lower filter.",
                "Check the pump inlet for glass, seeds and labels.",
                "Check that the drain hose is not kinked and rises above the sink drain connection.",
                "If there is a sink air gap, open its cap and check for debris.",
            ],
            solution: [
                "Clean the filter and clear the pump inlet by hand, using cut-resistant gloves.",
                "Clear the air gap and the hose connection at the disposer.",
                "Run a drain cycle and confirm the tub empties.",
            ],
            tools: ["Wet vacuum", "Cut-resistant gloves", "Flashlight"], estimatedMinutes: 35,
            warnings: [powerOff, SafetyWarning(hazard: .water, text: "Expect leftover water when the hose comes off.")],
            failedAttempts: [FailedAttempt(
                id: EntityID(uuid(801)), tried: "Replaced the drain pump first.",
                whyItFailed: "The old pump was fine. The air gap was packed with food debris.",
                misleadingSymptom: "The pump hummed, which sounded like a seized motor.",
                whatWorked: "Clearing the air gap restored full flow.",
                avoid: "Do not order a pump until the whole drain path is clear.")],
            tags: ["drain", "standing water"]))
        confirm(dishwasher, deshawnID, .workedExactly, age: 3, model: "SDW-4200")
        confirm(dishwasher, mikaID, .workedWithModification, age: 12, model: "SDW-4100", "No air gap here. The hose was kinked behind the cabinet.")
        confirm(dishwasher, tomaszID, .workedExactly, age: 25, model: "SDW-4200")
        review(dishwasher, age: 20)

        let dryer = add(2, by: deshawnID, age: 90, CardContent(
            title: "Electric dryer tumbles but gives no heat",
            problem: "Drum turns normally and air is cool for the whole cycle.",
            equipment: EquipmentRef(brand: "Demovolt", model: "DV-730E", category: "Dryer"),
            symptoms: ["Clothes stay wet", "Weak airflow at the outside vent", "No heat on any setting"],
            diagnosticSteps: [
                "Check airflow at the outside vent hood.",
                "With power disconnected, test the thermal fuse for continuity.",
                "Test the heating element for continuity and for a short to its housing.",
            ],
            solution: [
                "Clear or replace the restricted vent run before fitting any part.",
                "Replace the open thermal fuse with the manufacturer's specified part.",
                "Run a timed cycle and confirm strong airflow and normal cycling.",
            ],
            parts: [Part(name: "Thermal fuse")], tools: ["Multimeter", "Vent brush"], estimatedMinutes: 50,
            warnings: [powerOff, SafetyWarning(hazard: .heat, text: "A blown thermal fuse usually has a cause. Find it, or it can overheat again.")],
            failedAttempts: [FailedAttempt(
                id: EntityID(uuid(802)), tried: "Replaced only the thermal fuse.",
                whyItFailed: "The new fuse opened within days because the vent was still blocked.",
                misleadingSymptom: "Heat came back at once, so the job looked finished.",
                whatWorked: "Cleaning the full vent run and then replacing the fuse.",
                avoid: "Never leave without checking airflow outside.")],
            tags: ["no heat", "vent"]))
        confirm(dryer, rosaID, .workedExactly, age: 6, model: "DV-730E")
        confirm(dryer, mikaID, .workedExactly, age: 30, model: "DV-700E")
        review(dryer, age: 40)

        let fridge = add(3, by: rosaID, age: 120, CardContent(
            title: "Refrigerator section warm while freezer is cold",
            problem: "Fresh food section slowly warms over several days. Freezer still holds temperature.",
            equipment: EquipmentRef(brand: "Testora", model: "TR-26F", category: "Refrigerator"),
            symptoms: ["Heavy frost on the freezer back panel", "Fan noise changes when the door opens"],
            diagnosticSteps: [
                "Look for a solid sheet of frost behind the freezer panel.",
                "With power disconnected, test the defrost heater and defrost sensor against the tech sheet values.",
                "Start a manual defrost from service mode, if the tech sheet gives one.",
            ],
            solution: [
                "Defrost the evaporator fully with the power off and protect the floor from water.",
                "Replace the defrost part that tested bad.",
                "Confirm the next defrost cycle runs before closing the job.",
            ],
            parts: [Part(name: "Defrost heater"), Part(name: "Defrost sensor")],
            tools: ["Multimeter", "Steamer", "Towels"], estimatedMinutes: 90,
            warnings: [powerOff, SafetyWarning(hazard: .refrigerant, text: "This job stays outside the sealed system. Do not open refrigerant lines unless you are certified and equipped.")],
            regionalNotes: [RegionalNote(
                regionCode: "US",
                text: "Federal rules prohibit intentionally venting most refrigerants. Check EPA Section 608 before any sealed-system work.",
                sourceURL: URL(string: "https://www.epa.gov/section608/prohibition-venting-refrigerants"))],
            failedAttempts: [FailedAttempt(
                id: EntityID(uuid(803)), tried: "Assumed low refrigerant because the section was warm.",
                whyItFailed: "A cold freezer pointed to an airflow problem, not a charge problem.",
                misleadingSymptom: "Warm fresh food section.", whatWorked: "Finding the frost sheet and a failed defrost heater.",
                avoid: "Do not reach for sealed-system work before checking frost and airflow.")],
            tags: ["defrost", "airflow"]))
        confirm(fridge, deshawnID, .workedExactly, age: 9, model: "TR-26F")
        confirm(fridge, tomaszID, .workedWithModification, age: 45, model: "TR-22F", "The sensor was bad and the heater was good.")
        review(fridge, age: 60)

        let washer = add(4, by: mikaID, age: 35, CardContent(
            title: "Front-load washer will not drain, code F09",
            problem: "Cycle stops before spin with water behind the door.",
            equipment: EquipmentRef(brand: "Samplecraft", model: "SWF-900", category: "Washer"), errorCode: "F09",
            symptoms: ["Door stays locked", "Water visible in the drum"],
            diagnosticSteps: ["Drain the remaining water at the service hose.", "Open the pump filter and look for coins and fabric."],
            solution: ["Remove the obstruction from the pump filter.", "Check that the impeller turns freely.", "Run a rinse and spin."],
            tools: ["Shallow pan", "Towels"], estimatedMinutes: 25,
            warnings: [powerOff, SafetyWarning(hazard: .water, text: "Water from a stopped hot cycle can scald. Let it cool first.")],
            tags: ["drain", "pump filter"]))
        confirm(washer, leilaID, .workedExactly, age: 2, model: "SWF-900")

        let oven = add(5, by: rosaID, age: 200, CardContent(
            title: "Gas oven slow to heat, igniter glows but burner is late",
            problem: "Oven takes far longer than normal to reach temperature.",
            equipment: EquipmentRef(brand: "Demovolt", model: "DG-510", category: "Range"),
            symptoms: ["Igniter glows for a long time before the burner lights", "Oven temperature runs low"],
            diagnosticSteps: ["Watch how long the igniter glows before ignition.", "Measure igniter current and compare it with the tech sheet."],
            solution: ["Replace a weak igniter with the manufacturer's specified part.", "Check every gas joint you disturbed for leaks before use."],
            parts: [Part(name: "Oven igniter")], tools: ["Clamp meter", "Leak detection solution"], estimatedMinutes: 45,
            warnings: [powerOff, SafetyWarning(hazard: .gas, text: "Shut off the gas supply first. Gas work needs a qualified person and may need a license where you are.")],
            failedAttempts: [FailedAttempt(
                id: EntityID(uuid(804)), tried: "Ruled out the igniter because it was glowing.",
                whyItFailed: "It glowed, but drew too little current to open the gas valve quickly.",
                misleadingSymptom: "A bright glow.", whatWorked: "Measuring current rather than judging by eye.",
                avoid: "Do not replace the gas valve on the glow test alone.")],
            tags: ["slow heat"]))
        confirm(oven, deshawnID, .workedExactly, age: 15, model: "DG-510")
        confirm(oven, tomaszID, .workedExactly, age: 80, model: "DG-500")
        review(oven, age: 100)

        let iceMaker = add(6, by: tomaszID, age: 50, CardContent(
            title: "Ice maker stops filling",
            problem: "Ice maker cycles but the mold stays dry.",
            equipment: EquipmentRef(brand: "Testora", model: "TR-26F", category: "Refrigerator"),
            symptoms: ["No water sound during the fill", "Ice plug in the fill tube"],
            diagnosticSteps: ["Check the fill tube for an ice plug.", "Check household water pressure and the filter."],
            solution: ["Thaw the fill tube.", "Replace the inlet valve if it seeps after closing."],
            parts: [Part(name: "Water inlet valve")], tools: ["Steamer"], estimatedMinutes: 40,
            warnings: [powerOff], tags: ["ice maker"]))
        confirm(iceMaker, mikaID, .workedExactly, age: 21, model: "TR-26F")
        confirm(iceMaker, deshawnID, .didNotWork, age: 11, model: "TR-26F", "The tube froze again in a week. The filter was restricting flow.")
        comments.append(CardComment(
            cardID: iceMaker.id, revisionID: iceMaker.current.id, authorID: deshawnID, kind: .correction,
            text: "Check the filter before replacing the valve. Low flow lets the tube freeze.", createdAt: daysAgo(11)))

        _ = add(7, by: mikaID, age: 5, CardContent(
            title: "Dishwasher keypad works only when the door is warm",
            problem: "Buttons fail on a cold start and work again after a hot cycle. Not solved yet.",
            equipment: EquipmentRef(brand: "Samplecraft", model: "SDW-4100", category: "Dishwasher"),
            symptoms: ["Keypad dead in the morning", "Normal after a cycle"],
            diagnosticSteps: ["Reseated the ribbon cable with power disconnected."],
            warnings: [powerOff],
            failedAttempts: [FailedAttempt(
                id: EntityID(uuid(805)), tried: "Replaced the keypad.", whyItFailed: "The fault returned the next morning.",
                misleadingSymptom: "The keypad looked worn.", avoid: "Do not order a keypad on this symptom alone.")],
            tags: ["intermittent"]))

        let disputed = add(8, by: leilaID, age: 14, CardContent(
            title: "Dryer no heat: quick fuse swap",
            problem: "No heat on an electric dryer.",
            equipment: EquipmentRef(brand: "Demovolt", model: "DV-700E", category: "Dryer"),
            symptoms: ["No heat"], diagnosticSteps: ["Test the thermal fuse with power disconnected."],
            solution: ["Replace the thermal fuse and return the dryer to service."],
            parts: [Part(name: "Thermal fuse")], tools: ["Multimeter"], estimatedMinutes: 20, warnings: [powerOff],
            tags: ["no heat"]))
        confirm(disputed, deshawnID, .unsafeOrInaccurate, age: 10, model: "DV-700E", "This skips the vent check. A blocked vent can overheat the dryer again.")

        _ = add(9, by: rosaID, in: companySpaceID, age: 8, CardContent(
            title: "Van stock list for dishwasher drain calls",
            problem: "Second visits caused by missing small parts.",
            equipment: EquipmentRef(brand: "Samplecraft", model: "SDW-4200", category: "Dishwasher"),
            symptoms: ["Return visit for a clamp or hose"], solution: ["Carry two hose clamps, one drain hose and one air gap cap."],
            tags: ["van stock"]))

        _ = add(10, by: tomaszID, in: otherCompanySpaceID, age: 8, CardContent(
            title: "CONFIDENTIAL sample from another company",
            problem: "Dishwasher drain E21 internal pricing note.",
            equipment: EquipmentRef(brand: "Samplecraft", model: "SDW-4200", category: "Dishwasher"), errorCode: "E21",
            solution: ["This text must never appear for anyone outside Another Sample Co."]))

        let questions = [
            CommunityQuestion(
                id: EntityID(uuid(900)), spaceID: publicSpaceID, authorID: leilaID,
                title: "Washer shakes only on small loads. Where do you start?",
                details: "Floor is level and the shipping bolts are out. Large loads spin fine.",
                equipment: EquipmentRef(brand: "Samplecraft", model: "SWF-900", category: "Washer"), createdAt: daysAgo(1)),
            CommunityQuestion(
                id: EntityID(uuid(901)), spaceID: publicSpaceID, authorID: mikaID,
                title: "Has anyone solved a cold-start keypad fault?",
                details: "Keypad and ribbon are already ruled out.",
                equipment: EquipmentRef(brand: "Samplecraft", model: "SDW-4100", category: "Dishwasher"), createdAt: daysAgo(4)),
        ]

        let playbooks = [Playbook(
            id: EntityID(uuid(950)), authorID: rosaID, spaceID: publicSpaceID, title: "Dryer airflow check",
            summary: "A first-visit routine that finds vent problems before any part is ordered.",
            tools: ["Flashlight", "Vent brush", "Multimeter"],
            safetyChecks: [
                SafetyWarning(hazard: .electrical, text: "Power is disconnected and verified off with a meter."),
                SafetyWarning(hazard: .gas, text: "If this is a gas dryer, the gas supply is shut off and I am qualified to work on it."),
            ],
            steps: [
                Playbook.Step(id: EntityID(uuid(951)), title: "Inspect the outside vent", instructions: "Check that the hood opens freely and is clear of lint.", requiresPhoto: true),
                Playbook.Step(id: EntityID(uuid(952)), title: "Inspect the hose behind the dryer", instructions: "Look for crushed or long flexible hose. Note the total run."),
                Playbook.Step(id: EntityID(uuid(953)), title: "Clean the vent run", instructions: "Brush the full run and collect the lint.", requiresPhoto: true, isCheckpoint: true),
                Playbook.Step(id: EntityID(uuid(954)), title: "Confirm airflow", instructions: "Restore power, run on air only and confirm strong flow at the hood."),
            ],
            requiresSeniorApproval: true)]

        return RemoteSnapshot(
            profiles: profiles, spaces: spaces, memberships: memberships, cards: cards, confirmations: confirmations,
            reviews: reviews, comments: comments, questions: questions, playbooks: playbooks)
    }
}
