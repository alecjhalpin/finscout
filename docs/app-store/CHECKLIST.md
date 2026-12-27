# App Store launch checklist

## Launch blockers
- [ ] **Owner:** Apple Developer Program membership and team ID
- [ ] **Owner:** name and trademark clearance. "FinScout" is a working title and nobody has searched the registers
- [ ] **Owner:** bundle identifier on a domain you own (`dev.finscout.app` is a placeholder)
- [ ] **Owner:** legal check of DNR data use before launch, or written permission from Georgia DNR
- [ ] **Owner:** a named person to review the Georgia rules, or a decision to launch with rules for reference only
- [ ] **Owner:** legal review of the rule-check wording and the privacy policy
- [ ] **Owner:** public support page and privacy policy address
- [ ] **Owner:** tests on a physical iPhone, listed below
- [ ] Open every bundled official link once and fix the dead ones
- [ ] Final screenshots from a signed release build, without demo data

## Physical iPhone tests
Camera focus, light, zoom and capture; photo import from iCloud; location allowed, refused and approximate; forecast and places without signal; reading the screen in sun and with wet hands; VoiceOver through one full catch; memory and battery over a day; photo length estimate against a real ruler on at least 20 fish.

## App Store Connect
- Category: Sports. Secondary: Navigation or Reference
- Age rating: no objectionable content expected; answer the questionnaire at submission
- Privacy label: "Data Not Collected" matches the current code. Check it again if anything is added
- Export compliance: uses only standard HTTPS
- Review note: no account is needed; explain that "Cannot verify" is the correct answer while rules await review
- Built with Xcode 27 and the iOS 27 SDK; minimum iOS 18

## TestFlight plan
1. Internal: the owner's phone, one week, using the list above.
2. External: 10 to 20 Georgia anglers, four weeks. Ask them to compare places and rule rows with the official pages.
3. Stop the test if a rule check gives a positive answer that is wrong, if data is lost, or if a private position leaks.

## Paid features
None are built. The brief proposes a subscription. Pricing, what stays free and StoreKit products need the owner's decision. Rules, sources and safety information should stay free.
