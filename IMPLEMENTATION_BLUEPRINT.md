undefined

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
