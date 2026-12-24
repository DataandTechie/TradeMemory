# App Store preparation

Use this text only when the release does what it says. Name availability and trademarks have not been checked.

## Listing

**Name**

```name
TradeMemory
```

**Subtitle**

```subtitle
Fixes proven in the field
```

**Promotional text**

```promo
Find what fixed it, who confirmed it and what wasted their time. Works without signal, and safety warnings are always free.
```

**Keywords**

```keywords
appliance repair,technician,error code,washer,dryer,refrigerator,dishwasher,field notes,troubleshoot
```

**Description**

```description
TradeMemory is a shared memory for appliance repair technicians.

Search an error code, model or symptom. See the fixes other technicians recorded, how many confirmed them, which models they tested and when. If people disagree, you see that too.

SEE THE EVIDENCE
Every fix shows counts and dates. There is no confidence score. Reports from the author are kept apart from independent ones.

KNOW WHAT FAILED
Cards list what was tried, why it did not work and which symptom misled people.

WORK WITHOUT SIGNAL
Read downloaded cards, search and report from a basement. Your report is sent when you are back online.

SAVE WHAT YOU KNOW
Speak or type a note after the job. TradeMemory sorts it into a card and asks about the gaps. It does not fill them in for you.

KEEP COMPANY KNOWLEDGE PRIVATE
Private team cards stay out of public search and public answers.

Community content is not automatically official, manufacturer-approved, or a substitute for licensed professional judgment. Follow local law and the manufacturer's instructions.
```

Category: Reference. Second choice: Business.

## Screenshots

None exist yet. They must come from the running app. `testCaptureScreenshots` in `UITests` saves them as test attachments.

| Size | Accepted portrait size | Simulator |
| --- | --- | --- |
| 6.9 inch iPhone | 1320 x 2868 | iPhone 17 Pro Max |
| 13 inch iPad | 2064 x 2752 | iPad Pro 13-inch |

Sizes are from [Apple's screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/screenshot-specifications).

| Order | Screen | Caption |
| --- | --- | --- |
| 1 | Card evidence | See who it worked for |
| 2 | Failed attempts | Skip what did not work |
| 3 | Search with sources | Answers with their sources |
| 4 | Field report | Report back in two taps |
| 5 | Capture | Turn a note into a card |
| 6 | Equipment | Scan the model label |

The test currently captures the main tabs and one card. Add steps for screens 2 and 4. Repeat the run in Spanish after the translation is reviewed.

## Privacy answers

Apple counts data as collected when it leaves the device and is kept. The development build collects nothing. These answers are for the planned release with a server, and match `PrivacyInfo.xcprivacy`.

| Data type | Linked to the user | Tracking | Purpose |
| --- | --- | --- | --- |
| Name | Yes | No | App functionality |
| Email address | Yes | No | App functionality |
| User ID | Yes | No | App functionality |
| Other user content | Yes | No | App functionality |
| Photos or videos | Yes | No | App functionality |
| Audio data | Yes | No | App functionality |

Remove photos and audio if upload is not in the release. Add product interaction if analytics are turned on.

## Review notes

- Provide a working demo account and sample cards.
- Point to report, block, contact and content filtering, which [guideline 1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content) expects for user content.
- Point to account deletion in Profile, Privacy and data.
- Explain that answers are quoted from cards.

## Before submission

- [ ] Real server and sign-in
- [ ] Privacy policy and support web addresses
- [ ] In-app contact method for support
- [ ] Subscription products, with links to terms and policy on the plan screen
- [ ] Moderation team and response time
- [ ] Age rating questionnaire
- [ ] Bundle identifier and team set
