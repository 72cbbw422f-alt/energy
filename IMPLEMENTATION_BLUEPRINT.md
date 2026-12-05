undefined

## Recovery chart window and units

The 30-day HRV and resting-heart-rate charts derive coverage, minimum/maximum display bounds and plotted values only from the exact 30 local calendar dates represented by their bars. The HealthKit history query may include an additional boundary day to make its date predicate inclusive; that extra record cannot affect the visible chart scale or coverage. Each chart explicitly labels its displayed values and VoiceOver readings with the correct unit (HRV in ms, resting heart rate in bpm). Missing dates remain gaps rather than zero values. Daily history is expected to contain one source-balanced median per date from the HealthStore aggregation layer; the chart does not invent or combine duplicate daily values.


## Recovery history query calendar window

The HRV and resting-heart-rate history query now starts at local midnight 29 calendar days before today for a 30-day inclusive display window, and ends at the current instant. This matches the 30 dates represented by the trend/recovery charts and keeps coverage counts and provisional baseline summaries from including an unintended 31st local date when a rolling `now - 30 days` interval crosses calendar boundaries. The source-balanced daily aggregation and omission of missing days remain unchanged.
