# Architecture

```
App (SwiftUI, device features)
  -> TradeMemoryFeatures (observable view models)
       -> TradeMemoryCore (models, rules, search, sync, protocols)
```

Core and Features import no Apple interface framework, so their rules can be tested without a simulator. `CompositionRoot` is the only place that picks implementations.

## Main rules in code

| Rule | File in `TradeMemoryCore` |
| --- | --- |
| Who counts as evidence, and which label shows | `Rules/Evidence.swift` |
| Who may read, edit, review or publish | `Rules/Permissions.swift` |
| What blocks publishing or needs an expert | `Rules/PublishingRules.swift` |
| Which cards an answer may quote | `Search/GroundedAnswer.swift` |
| How two edits combine | `Sync/ThreeWayMerge.swift` |

## Data model

- **Space** has members, each with one role: owner, admin, expert, technician, apprentice or viewer.
- **Knowledge card** belongs to one space and has a list of **revisions** that never change once made.
- **Field confirmation** and **expert review** point to one revision. Older reports carry forward only while the procedure is unchanged.
- **Comment** is a comment, correction or question on a card.
- **Equipment** and **playbook runs** belong to one technician and stay on the phone.
- **Outbox item** is a change waiting to be sent.

On the phone, SwiftData stores each record as one row of JSON. Core types stay independent of the database, and new optional fields need no migration.

## Sync

1. A change is saved to the phone and the outbox in one commit.
2. Each operation has a fixed identifier, so sending it twice has one effect.
3. An edit carries the full revision it started from. The server merges fields that do not overlap.
4. Where both people changed one field, both versions are kept and the author chooses.
5. Sign-out and deletion stop a running sync before erasing.

## Navigation

| Tab | Leads to |
| --- | --- |
| Home | Card, field report, content report |
| Search | Answer with sources, card |
| Capture | Note, voice, photos, draft, editor |
| Equipment | Label scan, machine history, related cards |
| Profile | Reputation, playbooks, spaces, sync, plan, privacy and data |

## Server to build

Use a dedicated API over a relational database, not CloudKit. Six roles, moderation, audit and private search must be enforced on a server. The app's own filter is a second check, never the only one.

To connect it, implement `AuthService` and `KnowledgeServer`, then replace the `#error` in `CompositionRoot.swift`. `MockServer.swift` shows the expected behavior.

If a server-side language model is added, it may choose and order quotes only from cards the reader can open. The app should reject any text that does not match a cited card. Keep the model key on the server. Tell users which provider receives data and ask first.
