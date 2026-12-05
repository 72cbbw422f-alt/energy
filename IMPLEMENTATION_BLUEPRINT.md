# LUMA — implementation blueprint

## 1. Experience architecture

### Home
The home screen is an editorial, immersive status view rather than a grid of ordinary statistic cards.

- Dominant animated Body Battery visualization.
- Current energy value and a short plain-language status.
- Small, carefully composed sleep and recovery summaries.
- A contextual daily insight based only on available measurements.
- Last synchronization time.

### Sleep
- Detect the latest sleep session by merging duplicate asleep intervals across sources and splitting sessions at gaps longer than 90 minutes.
- Show latest-session asleep duration separately from recorded in-bed duration; never infer in-bed time when Health has not recorded it.
- Sleep-stage timeline is scoped to the detected latest session; select one source rather than mixing conflicting stage classifications.
- Merge overlapping asleep intervals from multiple HealthKit sources before calculating duration; never sum duplicate time ranges.
- Resolve any residual overlaps in the selected timeline and disclose that source selection in the UI.
- Sleep history groups deduplicated asleep intervals into sessions using a 90-minute gap threshold and assigns each complete session to its wake date.
- 7-day and 30-day average sleep duration are calculated from recorded nights only; missing nights are omitted, not treated as zero.
- The 7-day trend always reserves seven calendar positions. Missing records appear as gaps rather than disappearing or becoming zero-height data bars.
- Sleep regularity estimates typical bedtime and wake time from the median timing of deduplicated main sleep sessions over the rolling 30-day window.
- Sessions shorter than three hours are excluded from regularity estimates to reduce nap contamination; at least three qualifying nights are required before clock-time estimates appear.
- Bedtime clock values are normalized across midnight before calculating the median. These are descriptive patterns, not sleep-health targets.
- No fabricated stage estimates when samples are unavailable.

### Recovery
- HRV and resting heart rate with a rolling 30-day mean of per-day medians; each calendar day contributes at most one value so high-frequency sampling does not dominate.
- Show distinct days with valid readings out of the 30-day window.
- Show the actual age of each latest HRV and resting-heart-rate sample; never present a reading as current without its measurement recency.
- Require at least seven distinct days for each signal before showing its provisional mean or deviation; HRV and resting-heart-rate readiness are evaluated independently.
- Report recovery baseline readiness accurately: show a partial baseline when only one signal reaches seven distinct days, and full personal baselines only when both do. Historical readings count as available recovery history even if the latest-sample window has no fresh reading.
- Show the latest HRV and resting-heart-rate values as neutral percentage deviations from their rolling 30-day mean of daily medians once that signal has at least seven distinct days.
- Display HRV and resting-heart-rate data coverage separately. A percentage deviation is descriptive only and must not be labeled as a recovery improvement or deterioration.
- Preserve calendar dates for daily HRV and resting-heart-rate medians and display separate 30-day history charts.
- Once at least 14 distinct days are available, show the central 80% of observed daily medians (10th–90th percentile) as a descriptive personal range. Explicitly label it as observed data, not a clinical or target range.
- Charts reserve all 30 calendar positions; missing days remain visibly empty and are never plotted as zero. Each day contributes its median so dense sampling does not dominate the trend.
- Additional signals only when supported by device data and permissions.
- Explain deviations without diagnosing illness.
- Distinguish a missing reading from a concerning reading.

### Body Battery
- Range: 0–100.
- Replenishment primarily during sleep and quiet recovery.
- Drain influenced by activity and physiological strain signals where available.
- Smooth, time-based curve; do not imply continuous measurement when samples are sparse.
- Display confidence/data coverage and avoid false precision.

## 2. Visual system — non-negotiable

The approved LUMA concept image is the visual north star for every screen.

### Palette
- Background: near-black / midnight.
- Primary energy: warm amber, copper and orange glow.
- Text: warm white and muted cool grey.
- Supporting tones: restrained charcoal and translucent dark surfaces.

### Composition
- Large, expressive data visualization before secondary metrics.
- Organic curves, layered gradients, atmospheric depth and subtle bloom.
- Premium typography with clear hierarchy.
- Glass-like surfaces used sparingly.
- Motion should feel calm, fluid and purposeful.

### Prohibited drift
- No generic health-dashboard template.
- No bright green accent system.
- No dense grids of identical cards.
- No default SF Symbols-only visual identity.
- No replacing the approved look with a conventional Apple Health clone.

## 3. HealthKit data mapping

Read only the types required and only after explicit user authorization.

Potential inputs, subject to availability:
- Sleep analysis and sleep stages.
- Heart rate variability (SDNN).
- Resting heart rate.
- Heart rate.
- Respiratory rate.
- Wrist temperature, if supported by the device and data source.
- Active energy and workouts.

Important: availability varies by device, source, permissions and OS version. The UI must gracefully handle unavailable types.

## 4. Body Battery model — initial proposal

The first model should be a transparent estimate, not a black box.

- Establish a rolling personal baseline after enough valid history exists.
- Normalize each input against that person's baseline rather than population thresholds.
- Use sleep/recovery signals for recharge and activity/strain signals for drain.
- Cap the score at 0 and 100.
- Reduce confidence when key inputs are missing or stale.
- Show a provisional state until enough history exists.
- Version the algorithm so changes can be compared during QA.

Do not ship arbitrary medical thresholds. Initial weights must be calibrated against real device data and clearly documented.

## 5. Notifications

Initial schedule:
- Morning: sleep and overnight recovery summary.
- Afternoon: energy check-in when useful.
- Evening: daily load and recovery-oriented wind-down summary.

Requirements:
- User-controlled schedule and categories.
- Request notification permission contextually.
- Avoid duplicate notifications.
- Do not send misleading alerts when HealthKit data is missing or stale.
- Notification content should be concise and privacy-conscious.

## 6. QA acceptance criteria

- App remains useful when HealthKit permission is denied.
- Missing samples never appear as zero.
- Sleep stages reconcile with source samples and time ranges.
- HRV comparisons use consistent units and measurement context.
- Body Battery curve is deterministic for the same input data and model version.
- Notifications respect settings and do not duplicate after relaunch.
- All screens preserve the approved visual language.
- Test with real Apple Watch data, including incomplete nights and days with no workout.

## 7. Build constraints

The project should remain compatible with the current iPhone-first sideloading workflow. Keep the first milestone independent of a paid Apple Developer account where technically possible. HealthKit entitlements, signing and device deployment constraints must be verified early; do not claim HealthKit works in a build until it has been tested on-device.
