# Arrival alarm verification

## Reproducible checks

See [.github/workflows/release-checks.yml](../.github/workflows/release-checks.yml) for the exact commands. Run pod install --deployment, then use SnoozeLane.xcworkspace with Xcode 26 for the device Release build, SnoozeLaneTests and fresh simulator login UI test. CI exports the simulator attachments.

In functions, run npm ci with Node 22. Start an isolated Firestore emulator using ../firestore.rules and project demo-snooze. Run FIRESTORE_EMULATOR_HOST=127.0.0.1:8899 npm test with its matching port. Omitting the emulator skips integration coverage. The tests use a fake call provider, test credentials and local signed webhook fixtures.

## Physical iPhone and staging gates

Use a staging account and designated test phone. A live provider can charge for each call. Use test ads. Run on iOS 17 and the latest supported iOS, including a small screen. Record results before marking each gate complete.

- [ ] Fresh install, SMS verification, onboarding, logout and account switching. Confirm no previous rider’s stops, trip activity, counters or subscription are visible. Check all screens with large text, VoiceOver, dark appearance and landscape.
- [ ] Deny and revoke precise location, sound and alert permissions. Verify Settings links and warnings. Restore permissions and test When In Use and Always separately. Check Health, Contacts and advertising consent denial.
- [ ] Choose a stop by search, pin and saved place. Add, edit, reorder and remove a saved stop. Check the map radius. For a 500 m radius approach from 1 km to 750 m to 500 m. Expect 250 m remaining at 750 m, then a single arrival. Test starting inside, a poor GPS fix, tunnel, rapid crossing, GPS and region events together, and cancellation before entry.
- [ ] Repeat with the phone locked, a meditation playing, silent mode, Focus, low power, Bluetooth and Background App Refresh disabled. Check the local sound, haptic and one notification, audio pause, one trip log and one usage increment on provider acceptance. Verify that ending tracking removes the monitored region and pending notification.
- [ ] Verify foreground, background and OS relaunch after first unlock. Recovery is scoped to the rider and a saved trip up to 12 hours old. Test an expired snapshot, reboot, force quit and a powered-off phone. iOS may prevent callbacks. Never promise a wake-up after force quit, lost GPS, disabled permissions or loss of power. See [Apple background location guidance](https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background).
- [ ] Disable networking after starting. Verify the local notification independently and a clear unconfirmed call status when the app runs. Restore service before and after expiry. Confirm no delayed redial for stale trips. Online, test a second device, double tap, concurrent requests, callback replay and a second trip inside the 120-second per-account cooldown.
- [ ] Verify the real Twilio voice prompt and callback status for human, voicemail, busy, no answer, failed and canceled calls. Expect at most one retry for machine detection, busy or no answer within 90 seconds. Verify Done suppresses pending retries when acknowledged. It cannot recall a call already handed to the phone network. Machine detection can misclassify answers. A completed call cannot prove the rider woke up.
- [ ] Check free allowance at midnight in the stored time zone, daylight saving, travel, expired plan fallback and package limits. Verify no second debit on retry. Review ambiguous transport failures against signed provider callbacks and provider logs.

See the [release gates](release-readiness.md) for deployment, App Store and billing checks.
