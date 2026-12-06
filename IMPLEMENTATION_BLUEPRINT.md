## Independent recovery query diagnostics

HealthKit query failures are tracked independently for HRV history and resting-heart-rate history. A failure in one stream must not mark the other stream as failed: coverage labels, trend diagnostics and the shared recovery warning now preserve that distinction, while still allowing the available signal to contribute its own history.

## Recovery chart window and units

The 30-day HRV and resting-heart-rate charts derive coverage, minimum/maximum display bounds and plotted values only from the exact 30 local calendar dates represented by their bars. The HealthKit history query may include an additional boundary day to make its date predicate inclusive; that extra record cannot affect the visible chart scale or coverage. Each chart explicitly labels its displayed values and VoiceOver readings with the correct unit (HRV in ms, resting heart rate in bpm). Missing dates remain gaps rather than zero values. Daily history is expected to contain one source-balanced median per date from the HealthStore aggregation layer; the chart does not invent or combine duplicate daily values.


## Recovery history query calendar window

The HRV and resting-heart-rate history query now starts at local midnight 29 calendar days before today for a 30-day inclusive display window, and ends at the current instant. This matches the 30 dates represented by the trend/recovery charts and keeps coverage counts and provisional baseline summaries from including an unintended 31st local date when a rolling `now - 30 days` interval crosses calendar boundaries. The source-balanced daily aggregation and omission of missing days remain unchanged.


## HealthKit query failure ordering

Each HealthKit sample-query callback now handles an error by scheduling one MainActor task that records the failed query and resumes that query's continuation with its type-appropriate empty result. The awaiting refresh therefore cannot proceed to interpret the failed query's empty result before the diagnostic has been recorded. Successful query processing is unchanged. This improves ordering for the six sleep/recovery query paths; it does not make HealthKit authorization introspectable, nor does it validate behavior on a signed iOS build or physical device.


## Health authorization request serialization

The HealthStore now ignores repeated authorization-flow invocations while a HealthKit authorization request is already in progress. This prevents rapid repeated UI actions from starting overlapping system permission requests. The guard is released with `defer` on both success and failure. It does not infer read authorization from HealthKit query results; HealthKit intentionally does not expose that state for read permissions.


## Sleep processing input validation

Sleep-session grouping rejects a non-finite or negative maximum inter-interval gap instead of allowing an invalid configuration to merge or split sessions unpredictably. Sleep-stage source resolution rejects non-finite or non-positive analysis windows before clipping source records. These guards protect the pure processing layer from malformed inputs; they do not replace device-level HealthKit validation.


## Recovery timestamp and trend-window validation

Recovery normalization now rejects non-finite reference times, sample timestamps and sample ages before calendar grouping or age classification. Source-balanced daily aggregation and same-date sleep/recovery pairing reject non-finite dates as well as invalid values. The adjacent seven-day trend calculation validates its reference/current timestamps and handles calendar date arithmetic failure as insufficient coverage rather than force-unwrapping a missing date. These checks prevent malformed timestamps from entering baselines or causing a trend calculation to trap.


## Latest recovery reading freshness and timestamp validation

The latest HRV and resting-heart-rate queries use a captured query-time boundary and validate each returned sample before exposing it: the start and end timestamps must be finite, the end must not precede the start, the end must not be in the future, and the converted value must be finite and positive. The UI retains valid historical readings for transparency but labels readings older than 48 hours as outdated; invalid or future timestamps receive explicit diagnostic freshness labels. This 48-hour display threshold matches the recovery model's latest-sample freshness limit. It does not imply that HealthKit read authorization is granted, that background delivery is guaranteed, or that the app has been tested on a signed build or physical device.


## Expanded pure-model QA coverage

The standalone `QA/BodyBatteryModelChecks.swift` validation harness now contains 56 named checks. Six additional checks cover non-finite reference and history timestamps in recovery normalization, invalid sleep-session merge gaps, invalid sleep-stage analysis windows, and non-finite timestamps in source-balanced recovery aggregation. The checks are committed as source-level QA coverage; they have not been executed in this environment, and this update does not claim an Xcode build, simulator run, signed IPA, or physical-device validation.


## Pairing and trend edge-case QA

The standalone model-check harness now contains 59 named checks. Three additional checks verify that non-finite and future-dated sleep/recovery inputs cannot contaminate same-date pairing, and that non-finite reference timestamps suppress trend and sleep/recovery association results rather than producing a coefficient. These are committed QA cases, not execution results; they still require running in a Swift-capable validation environment.


## Cross-source sleep de-duplication QA

The standalone model-check harness now contains 61 named checks. Two additional cases cover duplicate and nested sleep samples from multiple HealthKit sources, verifying that overlapping source records do not inflate asleep duration and that the result is independent of sample order. These checks are committed source coverage only; they have not been executed and do not represent an Xcode build or device test.


## Sleep-stage timeline boundary QA

The standalone model-check harness now contains 63 named checks. Two additional cases verify that resolved sleep-stage intervals are clipped to the selected sleep-session window, remain strictly positive, and form a non-overlapping timeline. These are committed source-level checks only; they have not been executed and do not establish an Xcode build or device validation.


## Recovery presentation and query diagnostics

The recovery overview no longer uses a decorative partial circular arc that could be mistaken for a quantified recovery score. The central value remains the measured HRV reading, and the UI explicitly states that no combined recovery score is available yet. HRV chart accents use the warm gold palette.

Latest HRV and resting-heart-rate query failures are tracked independently. A failed HRV query no longer automatically marks a missing resting-heart-rate reading as a query failure, and vice versa. Both failure types are included in the recovery diagnostic state and localized labels. These changes are source-reviewed only; they have not been built or executed in Xcode and have not been validated on a physical device.


## Recovery history coverage diagnostics

The 30-day HRV and resting-heart-rate coverage line now distinguishes a successful query with zero recorded days from a failed history query. When the shared recovery-history query fails, both history coverage labels explicitly report a retrieval failure instead of displaying a misleading 0/30 count. A failure of only the latest HRV or resting-heart-rate reading does not erase successfully retrieved historical coverage. Source-level change only; no Xcode build or device test has been performed.


## Recovery baseline and chart window separation

The recovery history query now fetches 31 inclusive local calendar dates: the 30 completed dates before today plus today. The 30-day chart properties are filtered to today and the preceding 29 dates, so their coverage remains aligned with the visible chart window. Provisional baseline summaries and observed ranges use only the 30 completed dates before today; the incomplete current date is not allowed to shift the reference median or range. Same-wake-date sleep/recovery pairing can still use the full 31-date query. This corrects the prior one-day-short baseline input without expanding the chart to 31 dates. Source-reviewed only; no Xcode build, simulator, signed IPA, or physical-device validation has been performed.


## Recovery coverage timestamp hardening

Completed-day coverage now explicitly rejects non-finite historical timestamps before calendar-day grouping, matching the validation already applied by normalization and trend calculations. A source-level QA case verifies that a malformed timestamp cannot inflate the number of completed history days. The standalone validation harness now contains 64 named checks; these have not been executed in this environment.


## Recovery trend summaries surfaced in the Trends tab

The existing adjacent-seven-day trend model is now connected to the HealthStore and displayed in the Trends tab for HRV and resting heart rate. Each comparison uses two adjacent seven-calendar-day windows, excludes the current incomplete date, and requires at least four distinct observed days in each window. The UI reports only increased, decreased, unchanged, or insufficient coverage, together with the observed-day counts. It does not label a direction as good or bad and does not present it as a clinical assessment. The underlying model QA already covers rising, falling, flat and sparse trend cases. The new UI wiring is source-reviewed only; no Xcode build, simulator, signed IPA, or physical-device validation has been performed.


## Trend query-failure state and sparse-history QA

The Trends tab now distinguishes a failed shared recovery-history query from a successful query with too few observations. On query failure, both trend labels explicitly say that trend data could not be retrieved from Apple Health; they no longer imply that the user simply has zero recorded days. A new source-level QA case verifies that duplicate samples, the incomplete reference day, and future-dated samples cannot distort the two-week trend's direction or day coverage. The standalone harness now contains 65 named checks; these are source-level checks and have not been executed.


## Visual system alignment across detail screens

The sleep, recovery, trends and More screens now share the same detail-header treatment with a restrained amber icon tile. Recovery's measured-HRV hero and signal cards use warmer gradients and subtle gold borders; trends and Apple Health status cards use the same low-contrast surface treatment. No metric semantics or HealthKit calculations were changed in this visual pass. Source-reviewed only; no Xcode build, simulator, signed IPA, or physical-device validation has been performed.


## Swedish interface and HealthKit permission copy

The HealthStore's initial states, recovery summaries, baseline/coverage labels, pairing diagnostics, sleep-timing status and background-monitoring states have been localized to Swedish. The More screen's status mapping now uses the same localized monitoring values, and the HealthKit read-permission explanation in Info.plist is Swedish. This is a presentation/localization pass; HealthKit permissions, data access behavior and calculations were not changed. Source-reviewed only; no Xcode build or device validation has been performed.


## Final Swedish status-copy pass

Remaining visible English section labels in the HealthKit status panels and the initial health-data timestamp have been localized. The dynamic update timestamp already uses Swedish wording for both complete and partial refreshes. This does not change data retrieval, authorization, or scheduling behavior. Source review only; the project has not been compiled or run on device.


## Sleep session selection scope correction

A source review found that `representativeSessionsPerWakeDate` had been declared with `static` at file scope rather than inside a type, which is invalid Swift. The function is now enclosed in an `extension SleepSessionSelection`, matching its existing call site in `SleepHistoryAggregation`. The correction is committed on `main`. The standalone model-check harness still contains 65 named checks. This is a source-level correction only: no Xcode build, simulator run, signed IPA, or physical-device validation has been performed.


## Automated build and model QA workflow

A GitHub Actions workflow has been added at `.github/workflows/ios-build.yml`. On pushes and pull requests targeting `main`, and on manual dispatch, it runs the standalone model-check harness with the Swift 5 language mode and builds the LUMA target for the generic iOS Simulator destination with code signing disabled. This provides a reproducible macOS/Xcode build path without requiring an Apple Developer signing identity. The workflow file is committed, but no workflow run result has been observed yet; the build and all 65 model checks remain unverified until the first successful run.


## First verified macOS QA and iOS Simulator build

GitHub Actions run #10 completed successfully for commit `3daae99f7a0d7f2494228b09ea85e772ca244f24` (2026-12-05). The workflow compiled and ran all 65 standalone BodyBattery model checks successfully, then built the full `LUMA` Xcode scheme for the generic iOS Simulator destination with code signing disabled. Xcode reported `BUILD SUCCEEDED`.

The build-preparation pass also corrected the following findings:
- Moved `representativeSessionsPerWakeDate` into an extension of `SleepSessionSelection` so its declaration is valid Swift.
- Corrected two QA fixtures whose date arithmetic accidentally placed data inside the tested rolling window / on the next local calendar day.
- Aligned the trend duplicate-sample test with the model's daily-median input contract.
- Preserved contiguous sleep interval boundaries while still merging genuinely overlapping intervals; updated the corresponding test expectations to match wake-date grouping.
- Renamed local asynchronous history tasks in `HealthStore.performRefresh()` to avoid shadowing the published `hrvHistory` property.
- Removed deprecated `HKCategoryValueSleepAnalysis.asleep` references, retaining `asleepUnspecified`.
- Qualified the system time-zone notification as `Notification.Name.NSSystemTimeZoneDidChange`.

The successful run proves source compilation for the iOS Simulator and the 65 model checks. It does not create a signed device IPA, execute the app on a physical iPhone, or validate live HealthKit authorization/data on hardware. Remaining warnings were Xcode's legacy headermap-style warning and the expected App Intents metadata extraction notice because the app has no AppIntents framework dependency.


## Swedish recovery and sleep metric copy completion

A follow-up source review found several English helper strings still visible in the Swedish recovery interface. Updated the recovery association label, baseline comparison, daily-median baseline summary, observed-range summary, and duration formatting to Swedish. Calculation inputs and thresholds are unchanged. This is a presentation-only change; the new commit still requires the automated model QA and iOS Simulator build to confirm compilation.


## Recovery baseline display aligned with model statistics

A consistency review found that the HealthStore's descriptive baseline and percentage comparison used the arithmetic mean of daily medians, while `BodyBatteryModelV1.normalize` uses the median of daily medians and MAD for robust normalization. Updated both displayed baseline center and percentage comparison to use the median, filtering invalid/non-positive values. The baseline label now distinguishes a preliminary median at 7–13 observed days from the model's 14-day minimum-history threshold. No score calculation or threshold was enabled; `bodyBattery` remains deliberately unavailable pending calibration. This change requires the automated QA and simulator build.


## Defensive observed-range summary and HealthKit read-access guidance

The recovery observed-range summary now filters non-finite and non-positive daily values before sorting and percentile interpolation, and its displayed coverage count uses only the remaining valid values. Settings now explain where HealthKit read permissions for LUMA can be reviewed and clarify an important platform privacy limitation: HealthKit does not disclose to an app whether a user denied read access. Consequently, an empty query result cannot be presented as proof that no health records exist; it may also reflect unavailable read access. This is explanatory UI only and does not infer or claim authorization state. The change requires the iOS Simulator build to confirm compilation; no signed-device or live HealthKit permission test is claimed.


## HealthKit authorization-request failure status

If the system authorization request itself throws an error, HealthStore now exposes an explicit failed-request status in the Apple Health diagnostics view and resets the last-fetch label to indicate that no successful data fetch has occurred. This is intentionally distinct from an empty HealthKit query result: the app reports a failed authorization flow only when the request throws, and does not infer denied read permission from missing samples. The change requires the iOS Simulator build; live authorization behavior still requires device testing.


## Latest valid HealthKit recovery measurement

The latest HRV and resting-heart-rate queries now inspect the full recent seven-day sample window and select the newest valid positive finite reading. Previously, a single newest but malformed record could be returned by a limit-one query and cause the signal to appear missing even when an older valid reading existed in the same window. The query remains bounded to seven days; no stale measurement is promoted and the body-battery score remains disabled pending calibration. Automated model QA and the iOS Simulator build passed for this change; live HealthKit behavior still requires device testing.


## Deterministic selection of latest valid recovery measurement

Latest HRV and resting-heart-rate selection is now extracted into a pure model helper shared by HealthStore and model QA. The helper chooses the newest finite, positive, non-future reading. Invalid or future-dated newer records are skipped, while an older valid record remains eligible so the normalization layer can explicitly classify it as stale when it exceeds the 48-hour freshness limit. Two model checks cover invalid/future-record filtering and an invalid reference clock. The HealthKit query continues to inspect only the recent seven-day window. Automated model QA and the iOS Simulator build are required for this change; live HealthKit behavior still requires device testing.


## Overflow-safe median aggregation

Shared median calculations now average the two middle values as half of each value before addition. This avoids an intermediate overflow for even-sized arrays containing very large finite positive values, while preserving the median result. Recovery normalization, source-balanced daily aggregation, same-date sleep/recovery pairing, Spearman preparation, and trend summaries use the shared implementation. A deterministic QA case covers two `Double.greatestFiniteMagnitude` values. The test is committed and requires the next GitHub Actions run; this does not change model thresholds or enable a body-battery score.


## Overflow-safe sleep averages

The sleep-history average now uses an incremental mean rather than summing every daily duration before division. This preserves a finite average when each input duration is valid but the intermediate total would overflow. A deterministic model check covers two maximum finite durations. Ordinary sleep values and the rule of counting each wake date once are unchanged; this is defensive aggregation hardening, not a change to sleep interpretation.

## Sleep average timestamp validation

Sleep-average aggregation now validates the reference clock, normalized calendar-day boundaries, and each wake-date timestamp before calendar grouping. Non-finite dates are excluded rather than being passed into calendar arithmetic, and an invalid reference clock returns no summary. Two deterministic model checks cover malformed wake dates and a non-finite reference time. Valid sleep durations, inclusive calendar-window behavior, and daily de-duplication are unchanged.

## Sleep/recovery association date validation

The descriptive sleep/recovery association now validates its normalized calendar-day boundaries and rejects non-finite wake-date timestamps before grouping observations by local date. Calendar-window construction failure returns an insufficient-pairs result instead of silently substituting the reference date as the window start. A model check verifies that malformed wake dates cannot change the paired-night count or Spearman coefficient. The ten-pair minimum and non-causal interpretation are unchanged.

## Overflow-safe sleep duration aggregation

Sleep-session duration aggregation now validates each interval duration and stops a session summary if its accumulated total becomes non-finite. Daily history aggregation applies the same guard; if combining separate sessions for a wake date would overflow, that date is omitted rather than exposing an infinite total. A deterministic QA case covers an interval whose finite endpoints produce a non-finite duration. Normal sleep data and wake-date grouping are unchanged.

## In-bed interval union

Time-in-bed aggregation now uses a shared interval-union helper. Overlapping and contiguous in-bed samples are merged before duration is measured, preventing duplicate source records from inflating time in bed. Invalid timestamps and non-positive intervals are ignored, and a non-finite union total is rejected. The complete in-bed intervals remain intact around the main sleep session so time spent falling asleep and awake in bed is not discarded. QA covers overlap, contiguous boundaries, malformed dates, and overflow.


## Sleep regularity clock and query-window validation

Sleep regularity now computes representative bedtime and wake time with a midnight-aware median. Clock values before noon are unwrapped into the following day before the median is calculated, then normalized back to local minutes since midnight; this avoids a false noon result when otherwise consistent nights straddle midnight. Invalid clock components are excluded, and no typical time is shown when no valid values remain. The regularity query also validates its positive day-window and calendar start date rather than silently replacing a failed date calculation with the current time. Four deterministic model checks cover midnight crossing, invalid clock values, and empty valid input. The HealthKit integration still requires a simulator build and device-level validation.


## Principal sleep duration overflow guard

Representative principal-sleep selection now uses the shared validated interval-duration aggregator instead of summing raw interval durations directly. A session whose duration total overflows is excluded from principal-sleep summaries and sleep-regularity observations, rather than allowing an infinite duration to qualify. The selected session's outer timestamps are also checked for finite values. A deterministic QA case covers an interval with finite endpoints whose elapsed duration is not representable. This is defensive input validation; the three-hour minimum principal-session threshold is unchanged.


## Principal sleep session boundary QA

Latest principal-sleep selection now rejects non-finite outer session timestamps before creating a summary. Session-grouping QA explicitly covers a gap of exactly 90 minutes versus a gap one second longer, preserving the configured merge boundary. Additional checks verify that a two-hour sleep episode is excluded from principal-sleep selection while remaining available to general sleep history, and that malformed session boundaries are rejected. The existing three-hour principal-sleep threshold and 90-minute session gap are unchanged.


## Sleep-history calendar query validation

The sleep-history HealthKit query now captures one reference timestamp and validates the requested day count, visible-window start, and extra preceding-day query boundary before constructing the predicate. Failed calendar calculations return no history rather than silently substituting the current date and producing a misleading window. The query still includes the previous local calendar day so sessions beginning before the visible range can be assigned in full to their local wake date. Completed intervals are evaluated against the same captured query timestamp, avoiding a moving end boundary during one refresh. Existing model QA covers wake-date grouping across midnight, midnight as an exact session endpoint, and both daylight-saving transitions; the HealthStore query-window integration requires the iOS Simulator build and device-level HealthKit validation.


## Wake-date validation before sleep-history grouping

General sleep-history aggregation now validates the final interval's wake timestamp before passing it to calendar-day grouping. It also rejects a non-finite first-visible-day boundary and validates the normalized wake date. This prevents malformed timestamps from reaching calendar arithmetic or creating an invalid history bucket. A deterministic model QA case covers a non-finite wake date; valid sessions continue to be assigned to their local wake date.


## Principal sleep calendar-boundary and overnight pairing QA

Principal sleep-history aggregation now rejects a non-finite first-visible-day boundary and validates the normalized local wake date before emitting a night. A deterministic pairing test covers a session beginning before midnight and ending after midnight: the sleep duration is paired only with recovery data recorded on the local wake date, never the bedtime date. This preserves the explicit same-calendar-date pairing contract without shifting recovery measurements backward to an inferred overnight window.


## Overflow-safe recovery summary medians

The HealthStore's displayed baseline and percentage-deviation summaries now use the same shared overflow-safe median helper as the model. This closes a remaining presentation-layer path where adding two very large finite middle values could overflow before division, even though the underlying model aggregation was already protected. No thresholds, freshness rules, or score availability changed.


## Single refresh time and calendar snapshot

Each HealthStore refresh now captures one reference timestamp and one local Calendar snapshot before starting HealthKit queries. The latest sleep session, sleep history, sleep regularity, latest HRV/resting-heart-rate readings, and both daily recovery-history queries all use those same references for their query predicates and date calculations. Trend and sleep/recovery association windows also use the captured refresh timestamp. This prevents a refresh that crosses local midnight from combining sleep data from one date window with recovery data from the next. The existing refresh coordinator still detects a calendar, time-zone, or day change during the asynchronous work and schedules a fresh pass. Automated model QA and the iOS Simulator build are required for this integration change; live HealthKit behavior still requires device testing.


The sleep-average display also receives the refresh's captured reference date and Calendar. This closes the remaining date-boundary inconsistency in which the HealthKit sleep-history query could use one refresh snapshot while the 7-/30-day average independently evaluated `.now` and `.current` after the query completed. The source-balanced daily HRV and resting-heart-rate medians, trend assessments, exact-wake-date sleep/recovery pairing, and association assessments also receive that same captured timestamp and Calendar explicitly; no model helper in this refresh path falls back to its own `.now` or `.current` defaults.


## Latest recovery-analysis guards and executed QA

Sleep-stage source coverage now rejects non-finite or non-positive interval durations and stops accumulating when a finite total cannot be represented. Recovery trend and sleep/recovery association calculations reject a reference date later than the captured current time; both return their existing insufficient-coverage/insufficient-pairs state without publishing a result. The QA harness now contains 91 named checks, including explicit future-reference-date regression cases and an extreme sleep-stage coverage case. GitHub Actions run `47675427900` executed the model checks and completed the iOS Simulator build successfully. This is CI and simulator evidence only; it is not signed-device or live HealthKit validation.


## Distinct latest-sleep and sleep-stage query failures

The latest sleep-session query and the sleep-stage query now have separate published failure states. A failed latest-session fetch no longer appears as an ordinary absence of a recent sleep session, and a failed sleep-stage fetch no longer appears as an empty stage timeline. The stage summary also identifies when stage evaluation could not proceed because the latest session itself was unavailable. The change was compiled and model QA passed in GitHub Actions run 47682531378; follow-up wording refinement is being validated separately. This is CI and simulator evidence only, not live HealthKit or physical-device validation.


## Sleep-stage source tie-break QA and CI validation

Sleep-stage source selection now has a regression case for two sources with identical union coverage and classified-stage coverage but different stage labels. The case verifies that the lexicographically stable source identifier determines the selected timeline and that reversing input-record order leaves the result unchanged. The QA harness currently contains 92 named checks. GitHub Actions run 47687334400 completed successfully: the Swift model checks and iOS Simulator build both passed. This does not establish signed IPA availability, physical-device behavior, or live HealthKit authorization and background-delivery behavior.
