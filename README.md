# LUMA

**Sleep. Recover. Recharge.**

LUMA is an iPhone-first recovery and sleep companion built around Apple Health and Apple Watch data.

## Product direction

LUMA combines three connected views:

- **Sleep** — duration, stages, consistency and trends.
- **Recovery** — HRV, resting heart rate and other available signals, interpreted against the user's personal baseline.
- **Body Battery** — a transparent 0–100 estimate of available energy, replenishment and daily drain.

The app is informational, not diagnostic. Scores are estimates and must never be presented as medical measurements.

## Visual direction — LOCKED

The approved visual reference is the cinematic, premium dark concept established for LUMA. This is the source of truth; do not reinterpret or simplify it.

- Deep near-black / midnight surfaces.
- Warm amber and orange light as the primary energy accent.
- Luminous circular energy and recovery visualizations.
- Organic waveforms and flowing sleep/recovery graphics.
- Atmospheric imagery and subtle depth.
- Refined typography and restrained glass-like metric panels.
- High visual polish, generous spacing and deliberate motion.

**No green redesign, generic dashboard cards, default fitness-app styling, or alternate visual themes.** New screens must look like they belong to the approved reference.

## First release

1. iPhone app.
2. HealthKit read integration with explicit permissions.
3. Sleep overview and sleep-stage presentation where data is available.
4. Recovery overview using available HRV and resting-heart-rate samples.
5. First version of the LUMA Body Battery model.
6. Morning, afternoon and evening notifications, configurable by the user.
7. Clear empty, denied-permission, stale-data and unavailable-data states.

Apple Watch companion support is a later milestone, not a blocker for the first iPhone build.

## Data and privacy principles

- HealthKit is the primary source; do not invent or fabricate readings.
- Request only the HealthKit data types needed for enabled features.
- Explain why each permission is requested.
- Never treat missing data as zero.
- Show the timestamp and freshness of the latest data.
- Keep health data local by default; no account or cloud backend is required for the first release.
- The Body Battery algorithm must be documented, versioned and explainable.

## Suggested implementation sequence

1. Establish the iOS project and app shell.
2. Implement the locked design system and navigation.
3. Add HealthKit authorization and read services.
4. Build sleep and recovery calculations.
5. Implement and validate Body Battery.
6. Add notification scheduling and settings.
7. Run device QA with real Apple Health data and sideloaded builds.

## Project status

The repository was initially an almost-empty starter repository. Implementation should proceed in small, testable milestones, with each milestone committed separately.
