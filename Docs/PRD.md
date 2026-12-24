# Product requirements

## Problem

A technician who meets a fault for the first time can find manuals and opinions. It is hard to find out who tried a fix, on which model, and what failed first. That knowledge leaves when a senior technician does.

## Users

| User | Job to be done |
| --- | --- |
| Field technician (first) | Fix this machine now, often without signal |
| Senior technician | Pass on knowledge without writing a manual |
| Apprentice | Follow a procedure safely and learn why |
| Small shop owner | Keep company knowledge private and usable |

## Release 1 requirements

1. **Evidence.** A card shows counts by outcome, dates and tested models. It never shows a confidence score. The author's own report is not independent. Each technician counts once.
2. **Disagreement is visible.** Failed and modified repairs appear beside successes. An unresolved safety report overrides every positive label.
3. **Failure first.** What did not work comes before the solution.
4. **Capture.** A typed or spoken note becomes a draft that contains only what the note said. Gaps become questions.
5. **Offline.** Reading, searching, reporting and writing work without signal. A report is sent once. Conflicting edits keep both versions until a person chooses.
6. **Privacy.** Private cards never appear in public search or in public answers. New equipment is private.
7. **Safety.** Gas and refrigerant cards, and any step that may defeat a safety device, need expert review before publishing.
8. **Answers.** An answer quotes cards and cites them. With too little evidence it says so.
9. **Account control.** Export and deletion are in the app and always free.
10. **Access.** English and Spanish, Dynamic Type, VoiceOver, light and dark.

## Not in release 1

Dispatch, invoicing, manuals hosting, homeowner advice, direct messages, advertising, and automatic publishing by AI.

## Measures

| Question | Measure |
| --- | --- |
| Do technicians find an answer? | Share of searches that open a card |
| Do they report back? | Field reports per opened card |
| Is evidence building? | Cards with two or more independent confirmations |
| Is it safe? | Time from a safety report to a decision |

Set targets after the closed beta gives a baseline.

## Plans

Reading, safety warnings, field reports, unsafe-content reports, export and deletion are always free. Professional adds unlimited offline cards. Small team adds a private space and roles. No prices are set.

The split is defined in `Plans.swift`, but no screen enforces the paid limits yet. Do not sell a plan before that is built.
