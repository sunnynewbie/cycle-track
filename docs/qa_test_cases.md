# Cycle Track — Manual QA Test Cases

Written from the rider's point of view: every step is something a person taps,
sees, or types on their phone. Run these on a real Android device (BLE and
GPS behavior can't be trusted on an emulator) before a release.

Legend: **Pre** = preconditions, **Steps** = numbered actions, **Expected** =
what should be on screen afterward.

## 1. Ride tracking — cycling

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| RIDE-01 | Start a bike ride | Location permission granted, GPS on, app on Ride tab, idle | 1. Check the link under the button says "Switch to run or walk". 2. Tap **Start Ride**. | Button area switches to Pause/Finish controls; the header title reads "Recording"; distance/speed readouts begin updating as GPS fixes arrive. |
| RIDE-02 | Pause and resume | Ride in progress | 1. Tap **Pause**. 2. Wait a few seconds. 3. Tap **Resume**. | While paused, distance/duration stop advancing and status reads "Paused". After resuming, they continue from where they left off (no jump or reset). |
| RIDE-03 | Finish and save | Ride in progress with at least a few GPS fixes | 1. Tap **Finish**. 2. In the "Finish Ride?" dialog, tap **Finish & Save**. | Returns to the idle Ride tab; distance/duration reset to zero for the next ride; the ride now appears at the top of History with correct distance/duration. |
| RIDE-04 | Discard instead of saving | Ride in progress | 1. Tap **Finish**. 2. Tap **Discard**. | Returns to idle Ride tab; nothing was added to History. |
| RIDE-05 | "Keep Riding" cancels the dialog | Ride in progress | 1. Tap **Finish**. 2. Tap **Keep Riding**. | Dialog closes; ride keeps recording exactly as before (status still "Recording", timer did not reset). |
| RIDE-06 | GPS drift / noise is filtered | Ride in progress, stationary indoors or standing still outside | Leave the phone stationary for 30–60 seconds while "recording". | Distance barely increases (ideally stays near 0) despite small GPS jitter — no sudden multi-meter jumps from noise. |
| RIDE-07 | Recording view and full screen | Ride in progress | 1. Look at the screen while recording. 2. Tap **Show all stats**, then back. 3. Tap **Pause**. 4. Turn on **Full-Screen GPS Mode** in Settings, return to Ride. | While recording, the tabs are hidden and only speed, distance and time show beside the current kilometer, which fills with yellow. All stats open and close with Pause/Finish always visible. Pausing by hand brings the tabs back; an auto-pause does not. Full screen also hides the system bars until **Exit full screen** is tapped. |

## 2. Ride tracking — Run/Walk

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| RUN-01 | Switch to Run/Walk before starting | Idle Ride tab | Tap **Switch to run or walk** under the Start button. | The Start button changes to **Start Run/Walk** and the link to "Switch to bicycle ride". |
| RUN-02 | Activity can't change while recording | Run/Walk ride in progress | Look for the activity link. | It is not shown while recording — the activity can't be changed mid-ride. |
| RUN-03 | Slow walking still counts as movement | Run/Walk ride in progress, walking slowly (~1–2 km/h) | Walk a short, slow loop for a minute. | Distance/duration advance; the ride isn't treated as "not moving" the way it would be at the same speed in cycling mode. |
| RUN-04 | Saved Run/Walk ride is tagged correctly | Finished and saved a Run/Walk ride | Open the ride from History. | Detail screen's title reads "Run / Walk" (not "Bicycle Ride"); the History row says "Run / Walk" under the date. |
| RUN-05 | Calories differ sensibly from cycling | Two short rides of similar duration/speed, one cycling, one Run/Walk | Compare the Calories figure on each ride's detail screen. | Values are plausible for each activity (not identical, not wildly off) — Run/Walk uses a different calorie model than cycling. |

## 3. History

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| HIST-01 | Empty state | No rides saved yet (fresh install or all rides deleted) | Open History tab. | Shows a "No Rides Yet" empty state, not a blank screen or crash. |
| HIST-02 | New ride appears at the top | At least one existing ride in History | Record and save a new ride. | New ride is the first (topmost) row; older rides remain below it, unaffected. |
| HIST-03 | Weekly/monthly stats update | A ride saved today | Open History tab. | "This Week" and "This Month" cards reflect the new ride's distance/duration — not stuck at zero. |
| HIST-04 | Streak tracking | Rides saved on consecutive days | Open History tab after riding two days in a row. | Streak count reflects the consecutive days correctly. |
| HIST-05 | Open a ride's detail | Any saved ride | Tap a ride row. | Navigates to that ride's detail screen with matching distance/duration/date. |

## 4. Ride detail & export

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| DET-01 | Detail metrics match what was recorded | A ride just saved, with known approximate values | Open its detail screen. | Distance, duration, avg/max speed, elevation gain/loss, and calories all look reasonable and consistent with what was observed live. |
| DET-02 | Route map renders | A ride with GPS points | Open its detail screen. | A route trace is drawn; for a ride with no points, an empty-state message is shown instead (no crash, no blank canvas with no explanation). |
| DET-03 | Hill profile and effort | A saved ride with hills and varying speed | 1. Open its detail screen. 2. Drag along the **Hills** chart. 3. Scroll to **Effort**. | The chart shows the hills, colored by effort. Dragging shows distance, speed, height and riding time at that point and marks it on the route map; the reading stays after lifting the finger. Effort lists the time in each zone in the same colors. |
| DET-04 | Export action sheet | Any saved ride's detail screen | Tap the share icon. | Action sheet offers **GPX (route only)**, **TCX (route + lap stats)**, and **Cancel**. |
| DET-05 | Cancel export | Export action sheet open | Tap **Cancel**. | Sheet dismisses; no share sheet/file dialog appears afterward. |
| DET-06 | Export as GPX | Export action sheet open | Tap **GPX (route only)**. | Native share sheet opens with a `.gpx` file named like `cycle_track_ride_<timestamp>.gpx` (or `cycle_track_run_walk_<timestamp>.gpx` for Run/Walk); opening the file in a text viewer shows valid GPX XML with track points. |
| DET-07 | Export as TCX | Export action sheet open | Tap **TCX (route + lap stats)**. | Share sheet opens with a `.tcx` file; contents include a `<Lap>` with summary stats (distance, calories, max speed) and the route's track points. |
| DET-08 | Export failure is handled | Simulate a share failure (e.g. revoke storage permission, or test on a device without a share target) | Attempt an export. | An "Export Failed" alert appears with a readable message — app does not crash or hang. |
| DET-09 | Delete a ride | Any saved ride's detail screen | 1. Tap the delete (trash) icon. 2. Confirm in the "Delete Ride?" dialog. | Returns to History; the ride and its GPS points are gone — reopening History doesn't show it, even after restarting the app. |
| DET-10 | Cancel a delete | Delete confirmation dialog open | Tap **Cancel** in the dialog. | Dialog closes; the ride is untouched and still appears in History. |

## 5. Units & settings

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| SET-01 | Toggle km ↔ mi | Settings tab | In **Ride options → Units**, tap "mi" (or "km" to switch back). | All distance/speed/elevation readouts across Ride tab, History, and ride detail screens switch units immediately and consistently — no mixed units on screen. |
| SET-02 | Units persist across restart | Units set to miles | Force-close and reopen the app. | App reopens still showing miles, not reset to km. |
| SET-03 | Edit rider weight | Settings tab | 1. Tap the Weight row. 2. Enter a new value (e.g. 82). 3. Tap Save. | Settings row updates to show "82 kg"; subsequent rides' calorie calculations use the new weight. |
| SET-04 | Weight input validation | Weight edit dialog open | Enter an invalid value (empty, 0, or a huge absurd number) and tap Save. | App either rejects the input with a clear message or clamps to a sane value — it does not crash or silently store garbage. |
| SET-05 | Location permission row | Settings tab, location permission previously denied | Open Settings. | Permission row visibly shows "denied"/"off" status with an action to grant it, matching the OS's actual permission state. |
| SET-06 | Notification permission row | Settings tab | Open Settings. | Notification permission status/row matches the OS's actual state, with a working link to the system settings page if denied. |
| SET-07 | Kilometer announcements | Media volume up, **Announce Kilometers** on (default) | 1. Start a ride and lock the phone. 2. Ride past 1 km (or 1 mile). | The phone says the distance, time and average speed once per km/mile; music gets quieter while it talks, then returns. |
| SET-08 | Ride event announcements | **Announce Ride Events** on (default) | Start, pause, resume and finish a ride. | Each is spoken; finishing also reads distance, time and average speed. |
| SET-09 | Turn announcements off | Settings tab, **Voice** section | 1. Turn one switch off. 2. Record a ride. 3. Restart the app. | Only that kind goes silent, and the switch stays off after a restart. Turning it back on plays a short sample. |

## 6. Error handling & edge cases

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| ERR-01 | Location permission denied | Location permission denied in OS settings | Tap **Start Ride**. | Ride does not start (stays idle); an error banner appears explaining location is required, with a working **Open Settings** button that opens the OS app-settings page. |
| ERR-02 | GPS turned off | Location permission granted, but device GPS/location services off | Tap **Start Ride**. | A clear "GPS is off" (or similar) message appears with a path to turn it on — not a silent failure or indefinite spinner. |
| ERR-03 | GPS lost mid-ride | Ride in progress | Move somewhere GPS can't reach it (e.g. deep indoors, a tunnel) for a minute, then return to open sky. | Ride keeps recording without crashing; once GPS returns, tracking resumes and distance doesn't show an absurd jump from the gap. |
| ERR-04 | App killed mid-ride | Ride in progress for at least a minute | Force-close the app (not just backgrounding it), then reopen it. | At minimum, the app reopens cleanly to the idle Ride tab without crashing; note and file a bug if any in-progress ride data is unexpectedly lost (verify against the team's expected behavior for this case). |
| ERR-05 | Very short ride | Idle Ride tab | Tap Start, then within 1–2 seconds tap Finish → Finish & Save. | App doesn't crash; either a minimal ride is saved or it's silently skipped as "too short" — verify which is the intended behavior and that it's consistent. |
| ERR-06 | Backgrounding during a ride | Ride in progress | Switch to another app for a minute, then switch back. | Live notification (if present) continues to show ride progress while backgrounded; returning to the app shows continuous, correctly-accumulated tracking — not a reset or a frozen display. |

## 7. Accessibility & display

| ID | Title | Pre | Steps | Expected |
|----|-------|-----|-------|----------|
| ACC-01 | Large text scaling | OS text-size/display-scale set to maximum | Open each tab (Ride, History, Settings) and a ride detail screen. | Text enlarges without being clipped, overlapping, or causing a layout overflow error. |
| ACC-02 | Screen reader labels | TalkBack (or similar) enabled | Swipe through the Ride tab's metrics and buttons. | Each control and metric announces a meaningful label (e.g. "Distance: 0.00 km", "Start Ride button") — not generic/unlabeled. |
| ACC-03 | Dark mode | Device dark mode on | Open each tab and a ride detail screen. | All screens render legibly in dark theme — no unreadable dark-on-dark or light-on-light text, no leftover light-mode flash on cold start. |
| ACC-04 | Rotation / different screen sizes | — | Test on at least one small phone and one large phone/tablet-ish device if available. | Layout adapts without clipped buttons or unreachable controls; Start/Pause/Finish stay pinned and visible on the Ride tab without scrolling. |

## 8. Regression checklist (run before every release)

- [ ] Record and save a cycling ride end-to-end (RIDE-01, RIDE-03)
- [ ] Record and save a Run/Walk ride end-to-end (RUN-01, RUN-04)
- [ ] Discard a ride and confirm it's not saved (RIDE-04)
- [ ] Export a saved ride as both GPX and TCX, verify file contents (DET-06, DET-07)
- [ ] Delete a ride and confirm it's gone after restart (DET-09)
- [ ] Toggle units and confirm consistency across all screens (SET-01)
- [ ] Deny location permission and confirm the error/recovery path (ERR-01)
- [ ] Confirm weekly/monthly History stats update after a new ride (HIST-03)
