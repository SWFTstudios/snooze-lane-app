# Snoozelane release checks

## Automated checks

Run the SnoozeLaneTests target from the Xcode workspace and run `node --test functions/wakeUpCall.test.js`. The Swift tests exercise the location rules independently of MapKit. The Node tests use a fake phone service.

## Device checks before release

Use an iPhone and a test account with a verified number you control. Starting inside a radius can initiate a real billable call and use a trip. Use a staging Firebase project with a test phone provider for repeated runs.

1. Install CocoaPods dependencies with `pod install`, open `SnoozeLane.xcworkspace`, and resolve Swift packages. Confirm the app target includes Arrival.wav and ArrivalAlarm.swift. Verify the Firebase project, signing, notification permissions and background location capability.
2. Sign in, swipe through the three onboarding pages, and check the last button opens the map. Deny precise location and verify the alarm panel links to Settings and prevents starting. Disable notification sounds and verify the warning.
3. Select a place using search, a saved stop, and a long press. Verify each pin and radius matches the panel. Set a 500 m radius and test a route from 1 km to 750 m to 500 m. Expect 250 m remaining at 750 m and a single arrival at the boundary. Check a second route starting inside the radius.
4. Repeat with the phone locked and notifications and sounds enabled. Verify the chime, a single call request to the signed-in number, one trip in history and one usage increment. Check the screen after unlocking. With networking disabled after starting, verify local arrival still works and the call failure is displayed.
5. Cancel before crossing. Verify no alert or charge to the trip allowance. Start a new trip immediately after dismissal and verify no stale arrival. Test large text, a small screen and landscape on the map, settings, history, sound library and subscription sheets.

Active trips require the app process to stay alive. Force quitting or restarting ends tracking. Sound depends on iOS notification volume, Silent mode and Focus. Region detection depends on device permissions and GPS coverage. A successful call request means the provider accepted it, not that the rider answered.
