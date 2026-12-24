# Security and privacy checklist

TradeMemory holds no certification and makes no HIPAA, SOC 2 or GDPR compliance claim. Items marked done are in the code. Device features still need testing on an iPhone.

## Done in code

- [x] No passwords, keys or real credentials in the source
- [x] Session kept in Keychain, on this device only
- [x] Local data encrypted by iOS file protection and left out of backups
- [x] Development sign-in cannot compile into a Release build
- [x] Private cards filtered by membership on every read, with isolation tests
- [x] Public search and public answers use public cards only
- [x] Emails, phone numbers, street addresses and serial numbers block public posting when detected
- [x] Photos redrawn before saving, which drops location and camera details
- [x] Speech turned into text on the device only
- [x] No location permission requested
- [x] No analytics sent; the allowed event list has no free text
- [x] Reminder text names no customer, model or card
- [x] Report, block, export and account deletion in the app
- [x] No third-party packages

The detector for private details uses patterns. It will miss names and unusual formats, so the author must still check.

## Before any real user

- [ ] Server checks membership on every request, with tests for each endpoint
- [ ] Apple identity token and nonce verified on the server
- [ ] Email codes expire, work once and are rate limited
- [ ] Sessions can be revoked
- [ ] Uploads checked for type and size, and stored privately
- [ ] Deletion removes server data, and backups expire on a stated date
- [ ] Deletion revokes Sign in with Apple tokens
- [ ] Staff access to private spaces limited and logged
- [ ] Audit log cannot be edited
- [ ] Moderators and qualified reviewers named, with a response time
- [ ] Incident contact and breach process written
- [ ] Independent security test completed
- [ ] Privacy policy, terms and copyright process reviewed by a lawyer

## On a device

- [ ] Airplane mode: read, report, edit, reconnect, no duplicates
- [ ] Sign out and delete remove cards, photos and recordings
- [ ] Exported photo has no location data
- [ ] VoiceOver and largest text size on every screen
