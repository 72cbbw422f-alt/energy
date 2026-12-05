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
Sleep-stage source selection is also isolated in the Foundation-only `SleepStageSourceSelection` helper. A source is ranked by union-covered time within the detected session, not by the sum of raw sample durations, so overlapping duplicate stage records cannot inflate its coverage score. Ties are resolved by classified-stage union coverage and then source identifier. Only one source is rendered; overlapping records within that source are clipped to a non-overlapping timeline. Earlier starts take precedence; identical starts prefer the widest interval, with stage name as a final deterministic tie-break, so results do not depend on HealthKit sample ordering. This remains a deterministic source-selection heuristic, not a claim that the selected source is medically more accurate.


The sleep-history interval pipeline is isolated in the Foundation-only `SleepIntervalProcessing` helper and covered by deterministic checks. It merges overlapping and exactly contiguous asleep intervals across sources before grouping sessions; gaps of 90 minutes or less remain within one session, while longer gaps split sessions. Invalid and zero-length intervals are discarded. The history then assigns each complete session to its wake date and sums separate sessions that end on the same date. This is a union-of-time calculation, not a sum of duplicate source records. The latest-session detector and sleep-regularity calculation now call this same helper as well, so all three features share one overlap-merging and 90-minute session-boundary policy rather than maintaining separate implementations.


- Detect the latest sleep session by merging duplicate asleep intervals across sources and splitting sessions at gaps longer than 90 minutes.
- Show latest-session asleep duration separately from recorded in-bed duration; never infer in-bed time when Health has not recorded it.
- Sleep-stage timeline is scoped to the detected latest session; select one source rather than mixing conflicting stage classifications.
- Merge overlapping asleep intervals from multiple HealthKit sources before calculating duration; never sum duplicate time ranges.
- Resolve any residual overlaps in the selected timeline and disclose that source selection in the UI.
- Sleep history accepts only fully ended HealthKit asleep intervals. An interval whose end is after the query's captured cutoff is excluded rather than clipped to the current time; this prevents an in-progress sleep sample from being promoted into a completed night, history bar, average or regularity observation.
- Sleep history groups deduplicated asleep intervals into sessions using a 90-minute gap threshold. For night-history bars, 7-day/30-day averages and sleep/recovery association, only the longest session of at least three hours per local wake date is retained; shorter naps and additional same-date sessions do not inflate night totals. The separate interval aggregation helper can still sum all sessions when a total-sleep measure is explicitly required.
- 7-day and 30-day average sleep duration use inclusive local-calendar-day windows ending today. Only recorded principal-sleep wake dates contribute; missing dates are omitted rather than treated as zero, duplicate dates count once, and future/invalid durations are rejected.
- The 7-day trend always reserves seven calendar positions. Missing records appear as gaps rather than disappearing or becoming zero-height data bars.
- Sleep regularity estimates typical bedtime and wake time from the median timing of deduplicated main sleep sessions over the rolling 30-day window. Only one qualifying session is retained per local wake date: the longest asleep duration wins, with later end time as a deterministic tie-break. This prevents a second long sleep period on the same date from inflating the number of nights.
- Sessions shorter than three hours are excluded from regularity estimates to reduce nap contamination; at least three distinct qualifying wake dates are required before clock-time estimates appear. The latest principal-sleep summary uses the same three-hour minimum asleep-duration gate and selects the qualifying session with the latest end time; short naps remain in sleep history but cannot replace the main-sleep summary.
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

The user-supplied three-screen LUMA reference image (home energy ring with sunrise/mountain landscape, sleep wave/timeline, and recovery ring with metric/trend panels) is the visual north star for every screen. Match its composition, atmosphere and premium editorial hierarchy rather than treating the palette alone as sufficient. Its example scores and sample measurements are illustrative artwork only and must never be copied into live data.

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

### Current visual implementation progress
- `LUMA/EnergyOrb.swift` now uses a warm horizon, layered mountain silhouettes, atmospheric orbital ring and restrained amber glow to move the central visualization toward the supplied reference. When the Body Battery score is unavailable, the UI explicitly says the model is being validated and does not display a fabricated value or a misleading empty 0% gauge.
- `HomeView` now uses a centered LUMA identity, three compact signal panels (sleep, HRV, resting heart rate), a recovery-context banner and a daily-focus panel with the approved dark/glass/amber visual language. Supporting teal is limited to a contextual recovery accent.
- The supplied reference shows additional recovery and sleep visualizations; the current implementation is still a partial visual translation, not a pixel-identical reproduction. Sleep and Recovery screens still need a dedicated design pass, and the final result requires a built iOS app and device review.

- The Sleep screen has been restructured around a latest-night hero, sleep-stage timeline, seven-/30-day history, and sleep-regularity panel. All values remain bound to HealthStore outputs; empty history is described as missing records, not zero.
- The Recovery screen now uses a decorative amber/teal orbital motif around the actual HRV reading, followed by separate HRV/resting-heart-rate signal cards, 30-day histories, personal baselines and the clearly qualified experimental same-date association. The orbital arc is decorative only and is not a recovery score or readiness gauge.
- Navigation now exposes five destinations: Today, Sleep, Recovery, Trends and More. Trends reuses existing sleep/HRV/resting-heart-rate history data; More provides access to settings. These are native SwiftUI tab items, not a custom pixel-matched bottom bar.
- Navigation labels and the notification settings screen are now Swedish. The settings view uses the same dark glass/amber system, distinct icon-led schedule rows, saving feedback and concise permission status. Notification save removes the previous LUMA requests before authorization checks, so disabling all schedules or encountering denied permission cannot leave the old scheduled reminders active. The morning/afternoon/evening notification copy is localized.
- Sleep-stage timeline labels are localized (deep sleep, light sleep, REM, other). Timeline segments are sorted and clipped to the observed time window; invalid/zero-length segments are excluded and the bar is clipped to its capsule track.
- HRV/resting-heart-rate 30-day mini charts use a per-series local display range with explicit observed minimum/maximum labels rather than a zero-based scale that compresses normal day-to-day variation. Missing dates remain visible as gaps and are never treated as zero. The displayed min/max are descriptive chart bounds, not clinical thresholds; comparisons between different chart series should not be inferred from their bar heights.
- The seven-day sleep chart now shows a recorded-night coverage count and a compact whole-hour label above each recorded bar. Exact minutes remain available through VoiceOver accessibility labels; missing nights are shown with a dash and a gap, not as zero sleep.
- The 30-day recovery charts now show four date anchors (start, approximately day 11, approximately day 21 and today) to make the horizontal time axis easier to interpret on a phone.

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

## 4. Body Battery model — specification before implementation

Body Battery remains intentionally disabled in the app until the model has been calibrated and tested against real device histories. This section defines the engineering contract; it does not authorize displaying a provisional or synthetic score.

### 4.1 Inputs and roles

- Sleep duration: primary overnight recharge context, calculated from deduplicated asleep intervals. Time in bed must never substitute for asleep duration.
- HRV (SDNN): personal recovery signal. Compare only with the user's own sufficiently populated history and preserve measurement recency.
- Resting heart rate: complementary personal recovery signal. Interpret direction and magnitude relative to the user's own baseline; do not apply population cut-offs.
- Activity/workouts: future strain inputs. They are not yet implemented as a validated load series and must not be inferred from step count or a single workout record.
- Heart rate: contextual signal only until a defensible workload/strain method exists. A raw heart-rate sample is not, by itself, a measure of energy drain.
- Sleep stages, bedtime regularity and time in bed: contextual descriptors. Do not assign arbitrary stage multipliers or treat regularity as a direct physiological recharge quantity.

### 4.2 Processing pipeline

1. Validate units, timestamps, source identity and sample interval before accepting a measurement.
2. Deduplicate overlapping HealthKit records before calculating durations or daily summaries.
3. Aggregate dense quantity samples to daily robust summaries so one device's sampling frequency cannot dominate.
4. Calculate each signal's personal reference distribution from dated history. Keep HRV and resting-heart-rate coverage independent.
5. Normalize deviations against that person's observed variability, not population norms. Use robust dispersion estimates and guard against zero/near-zero dispersion.
6. Apply signal-specific freshness and coverage checks. A stale or absent signal is marked unavailable; it is never silently replaced with zero or carried forward as if measured now.
7. Combine only valid contributions using a versioned, documented model. Missing inputs reduce confidence and coverage; they do not get redistributed into larger weights without an explicitly tested rule.
8. Bound the final estimate to 0–100 and smooth only the display trajectory. Preserve the unsmoothed calculation and source timestamps for debugging.

### 4.3 Model output contract

The calculation layer must return a structured result rather than an integer alone:

- Optional score (nil until all release gates pass).
- Confidence/coverage descriptor with the contributing signals listed.
- Model version.
- Calculation timestamp and latest contributing measurement timestamp per signal.
- Explicit unavailable reasons, such as insufficient personal history, stale measurement, unsupported data or incomplete permissions.
- A trace of normalized signal contributions so QA can explain why a score changed.

The UI must distinguish “not enough history” from “no recent reading” and from “signal unavailable on this device”. No score should be rendered as 0 when the model cannot calculate it.

### 4.4 Calibration and release gates

- Do not select fixed weights by intuition. Candidate weights must be calibrated against representative, consented Apple Watch histories and reviewed for stability across users and device/source combinations.
- Evaluate whether the score responds plausibly to sleep restriction, recovery trends and recorded activity without overreacting to isolated noisy samples.
- Run retrospective replay on dated histories; the same input data and model version must always produce the same result.
- Test missing-data cases independently: HRV only, resting heart rate only, sleep only, activity only, stale readings, conflicting sources and days with no samples.
- Verify that a model update does not create unexplained score jumps; version every behavior-changing revision.
- Document limitations and avoid medical, diagnostic or readiness claims. This is a wellness estimate, not a clinical measurement.

### 4.5 Current implementation boundary

The current app collects sleep, HRV, resting heart rate and heart rate. It does not yet collect a validated activity-load series, and no Body Battery score is calculated. The existing seven-day threshold is only for provisional display of individual recovery baselines; it is not sufficient evidence to enable the combined energy score. No arbitrary weights, population thresholds or synthetic values may be added to bridge missing data.

A first isolated preprocessing primitive now exists in `LUMA/BodyBatteryModel.swift` as `BodyBatteryModelV1` (version `0.1.0-precalibration`). The Foundation-only file is part of the app target and is intentionally independent of HealthKit. It:
- Deduplicates the dated daily history to one value per calendar day.
- Uses the median and median absolute deviation (MAD), scaled by 1.4826, for a robust personal reference and normalized deviation.
- Collapses multiple records on a calendar day to that day's median, so duplicate timestamps or sampling density cannot choose the reference value.
- Excludes the latest measurement's calendar day from its own reference history, preventing same-day data leakage and keeping the comparison anchored to completed prior days.
- Rejects invalid/non-positive values and future-dated history.
- Requires 14 distinct completed history days and a latest measurement no older than 48 hours before exposing a normalized deviation.
- Restricts the reference sample to the 30 calendar days immediately preceding the latest measurement day; older history cannot satisfy the 14-day coverage gate.
- Accepts an injected calendar in the calculation helper so date-boundary behavior can be tested deterministically.
- Returns explicit availability diagnostics; a flat/near-flat history is marked invalid rather than dividing by zero.

These 14-day and 48-hour gates are conservative engineering defaults for this isolated prototype, not clinically validated thresholds. The helper is not connected to the UI, does not combine signals, does not assign weights, and cannot produce a Body Battery score. The normalization direction is intentionally neutral: positive and negative deviations are diagnostics, not good/bad labels.

A standalone deterministic check runner lives at `QA/BodyBatteryModelChecks.swift`. It covers 13/14-day boundaries, duplicate-day coverage, same-day leakage, a single extreme historical outlier, stale and future readings, flat history, and independent HRV/resting-heart-rate availability when one signal is missing.

The model also exposes `BodyBatteryModelV1.assess(...)`, which reports each recovery signal independently, including its availability reason, latest timestamp, normalized deviation when valid, and count of completed history days. Missing HRV does not invalidate resting-heart-rate data, or vice versa. This is input-quality reporting only; it is not a combined score or a confidence percentage. Run it from the repository root with:

```sh
swiftc LUMA/BodyBatteryModel.swift QA/BodyBatteryModelChecks.swift -o /tmp/luma-model-checks
/tmp/luma-model-checks
```

This runner is separate from the iOS app target. It is designed to execute on a machine with the Swift compiler and does not require HealthKit or Xcode.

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


The input assessment now also exposes a neutral relationship diagnostic for the two normalized signals: both above their own medians, both below, opposing directions, one signal exactly at its median, only one comparable signal, or no comparable signals. These labels describe arithmetic direction only; they do not classify a pattern as good, bad, healthy or unhealthy, and they do not create a composite score. The standalone checks include synthetic opposing-direction and matching-direction cases.

A separate descriptive trend helper, `BodyBatteryModelV1.assessTrend(...)`, compares daily medians across two adjacent seven-calendar-day periods immediately before a reference day. Each period needs at least four distinct days with valid measurements. It returns the two medians, their arithmetic difference, observed-day counts and a neutral increased/decreased/unchanged/insufficient-coverage status. It does not interpret direction as beneficial or harmful, smooth the values, or feed a Body Battery score. QA covers rising, unchanged and insufficient-coverage cases.


## HealthKit recovery source aggregation

Daily HRV and resting-heart-rate values are aggregated in two stages. LUMA first calculates a median for each source on each calendar day, then calculates the median of those source-level medians. This prevents a source that writes many more samples from automatically dominating the day's value. Samples with invalid/non-positive values, future timestamps or an empty source bundle identifier are excluded. This remains a descriptive aggregation policy; it does not assert that different sources are clinically equivalent or that one source is more accurate. The contributing source set can change over time, so source composition remains a limitation when comparing days.

## Sleep and recovery association — experimental descriptive analysis

`BodyBatteryModelV1.assessSleepRecoveryAssociation(...)` accepts paired daily observations keyed by wake date and calculates Spearman rank correlation between sleep duration and a recovery daily median. It is intentionally descriptive, not causal, diagnostic or a Body Battery input. The reference window is 30 calendar days; at least 10 distinct paired wake dates are required. Duplicate entries on one wake date are collapsed to daily medians. Invalid/non-positive values and future observations are excluded. If either variable has no variation, no coefficient is returned. The output exposes the coefficient and paired-night count only; it does not label the relationship as good or bad. The check runner covers positive, inverse, duplicate-date, insufficient-pair and no-variation cases.

The pairing boundary is now explicit in `BodyBatteryModelV1.pairSleepWithSameDateRecovery(...)`. It joins a sleep summary and a recovery daily median only when their local calendar-day keys are identical. Sleep summaries use the calendar date on which the deduplicated sleep session ends (wake date); HRV/resting-heart-rate daily medians use the calendar date of each HealthKit quantity sample's `endDate`. The helper does not shift recovery values to the previous day, does not fill missing dates, and collapses duplicate same-day inputs to medians.

Important limitation: a recovery daily median can include measurements from any time during that calendar day. An exact wake-date join is therefore a transparent same-date association, not proof that the recovery measurement occurred after waking or represents overnight recovery. Do not label it as a night-specific physiological response. A stricter overnight analysis would require a separately defined and validated time window using individual sample timestamps.

The same-date pairing helper is now connected in `HealthStore.refresh()` for two independent comparisons: sleep duration versus HRV daily median, and sleep duration versus resting-heart-rate daily median. Each comparison is calculated separately; one missing signal does not invalidate the other. The Recovery screen labels both as experimental same-date associations and displays Spearman rho only when at least 10 paired dates are available. It explicitly warns that the recovery median can include samples from any time of day. This remains descriptive, is not a night-specific response or causal effect, and is not an input to Body Battery. The standalone check runner verifies exact-date matching, omission of dates missing either input, exclusion of unmatched extra recovery dates, and median collapse of duplicate same-day inputs.

## HealthKit change observation and background delivery

After the user completes the Health access flow, LUMA starts retained HKObserverQuery instances for the requested sleep, HRV, resting-heart-rate and heart-rate sample types. Observer callbacks schedule a main-actor refresh and release the HealthKit completion handler when that refresh finishes; the handler is also released on the observer error path or if the HealthStore has been deallocated. The existing refresh coordinator coalesces overlapping observer-triggered work into a follow-up refresh rather than starting parallel snapshots. Its in-progress guard is released with a defer-protected cleanup path, so an early exit cannot leave future refresh requests permanently queued. LUMA requests hourly background delivery for each observed type and aggregates the setup responses so a late success for one type cannot hide a failure for another. Observer-query registration is single-shot per HealthStore instance, but background-delivery registration is tracked independently per sample type. Failed or incomplete background-delivery registrations are retried on subsequent refresh/foreground opportunities without creating duplicate observer queries or overlapping registration requests. Retry setup is gated behind completion of the Health access flow. The Xcode target now declares the HealthKit capability, points both Debug and Release at the explicit Info.plist and entitlement file, and includes the HealthKit background mode in that plist. Background delivery remains best-effort: iOS scheduling, HealthKit authorization, signing/provisioning, device state and OS policy determine whether and when callbacks arrive. Foreground activation and calendar/time changes remain independent refresh paths. A successful enableBackgroundDelivery callback is not proof that future background delivery will occur; validate on a physical device and inspect the signed app's effective entitlements.

HealthKit sample-query failures are tracked separately from empty query results. LUMA exposes a compact data-query status on the home screen and records which query groups failed (sleep history, regularity, latest sleep, stages, recovery history or latest recovery reading). Each query callback carries the UUID of the refresh cycle that launched it; delayed callbacks from an older cycle are ignored after a newer refresh begins, preventing stale failures from contaminating the new cycle. A failed state exposes a manual HealthKit retry action on the home screen, while foreground activation continues to trigger automatic refreshes. An empty successful query remains a missing-data state rather than a technical error. Before presenting empty-result messaging, the refresh yields to queued main-actor diagnostic callbacks and then replaces affected sleep/recovery descriptions with explicit HealthKit query-error wording; sleep-stage, regularity and latest-reading freshness labels are also marked unavailable when their corresponding query fails. Query failures do not fabricate measurements or turn missing values into zero. This is diagnostic feedback; HealthKit read authorization still cannot be inferred from the absence of samples. The callback-generation guard and retry control are source-level changes and still require an iOS build and physical-device validation.

## Local calendar and timezone refresh lifecycle

Sleep samples remain absolute HealthKit timestamps; wake-date grouping is always recomputed with the device's current local calendar. The app requests a refresh when it becomes active, when the system timezone changes, when the calendar day changes, and when the system reports a significant time change. HealthStore.refresh() coalesces overlapping requests rather than running concurrent snapshots.

A refresh also checks the active calendar identifier, local timezone identifier, current GMT offset, and local day after its asynchronous HealthKit queries finish. If any of these changed during the fetch, the snapshot is immediately fetched again so one published state cannot mix dates grouped under different local calendar contexts. The timezone regression check assigns the same absolute sleep session to different expected wake dates in UTC and America/Los_Angeles. Device-level validation across timezone changes and midnight remains required.


Sleep samples remain absolute HealthKit timestamps; wake-date grouping is always recomputed with the device's current local calendar. The app requests a refresh when it becomes active, when the system timezone changes, when the calendar day changes, and when the system reports a significant time change. HealthStore.refresh() coalesces overlapping requests rather than running concurrent snapshots.

A refresh also checks the active calendar identifier, local timezone identifier, current GMT offset, and local day after its asynchronous HealthKit queries finish. If any of these changed during the fetch, the snapshot is immediately fetched again so one published state cannot mix dates grouped under different local calendar contexts. The timezone regression check assigns the same absolute sleep session to different expected wake dates in UTC and America/Los_Angeles. Device-level validation across timezone changes and midnight remains required.
