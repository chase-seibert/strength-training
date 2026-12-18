## User requirements

- As a user, I want to see the average length of my last X completed workouts for this routine while a workout is in progress, so that I can compare today's pace with my recent sessions.
- As a user, I want to see each routine's recent average workout time in both the full routines list and the home screen's quick-start shortlist, so that I can compare routines before starting.
- As a user, I want to see how many of the workout's sets I have completed, so that I can tell how far along I am.
- Assume the comparison uses prior completed sessions of the same routine and excludes the current session, deleted sessions, and sessions without a valid duration. The value of X and whether it is configurable remain product decisions; use a small recent window (for example, five sessions) unless the task owner chooses otherwise.
- Treat set progress as workout-wide counts across participants active in the current session. Exclude skipped sets; do not add per-participant progress unless requested.

## Architecture and data model

- No material persistence, schema, or migration change is required. `WorkoutSession` already stores `routineID`, start/end dates, active/deleted state, and child set completion data. Its validated duration rejects nonpositive intervals and durations over three hours. Existing completed sessions are the source for the average.
- Add a reusable derived-history calculation keyed by routine: select the most recent X eligible sessions, calculate their validated durations, and average those durations. Keep this derived and local; do not persist a duplicate aggregate. For the active workout, exclude the current session and sessions started later than it.
- Feed the same calculation to the active workout, `RoutinesView`, and Home's quick-start section. Home already queries nondeleted sessions; the routines list will need access to completed history. Aggregate once per view update or cache by routine rather than rescanning the same history independently for every row.
- Use the current session's completed and non-skipped set count over its total non-skipped set count for the progress fraction. Handle a zero-set denominator without division or a misleading full bar.

## Basic test cases

- With at least X prior completed sessions for the same routine, show the mean of the latest X valid durations and the current workout's completed/total set count.
- In both the full routines list and home quick-start shortlist, show the same recent average for each routine based on its own latest eligible sessions.
- With fewer than X eligible sessions, average only those available and label the sample count, or follow the product decision on whether to hide the comparison until enough sessions exist.
- Sessions from other routines, the current session, active sessions, deleted sessions, and sessions with invalid/missing duration do not affect the average; valid imported completed sessions may contribute. If a routine has no eligible history, its list row and quick-start card should omit the average or show a concise unavailable state.
- Completing and uncompleting a set updates the count and progress indicator. Skipped sets are excluded from both numerator and denominator; adding/removing sets or changing active participants updates the denominator appropriately.
- With no prior eligible sessions, omit or clearly mark the historical average as unavailable. With zero planned sets, avoid a divide-by-zero and show a neutral/empty progress state.
- Check the summary remains readable with long durations, large Dynamic Type, and VoiceOver; expose progress as a textual completed/total value as well as visually.

## High-level implementation details

1. Review `WorkoutSession.workoutDuration`, `completedSetCount`, and `totalSetCount` in `StrengthLog/Models.swift`, plus the existing recent-history fetch pattern in `StrengthLog/ActiveWorkoutView.swift`. Preserve the current duration validation and avoid observing/fetching the full workout history on every set edit.
2. Extract a shared routine-history average calculation that consumes already-loaded `WorkoutSession` history, filters for nondeleted, completed sessions of the matching `routineID` with valid durations, excludes the current/future session where applicable, and averages the latest X qualifying sessions. Decide whether X is a fixed recent count or a user preference before implementation; if configurable, add only a bounded preference and corresponding UI after agreeing on the control location.
3. Supply routine averages to `ActiveWorkoutView`, the full list in `RoutinesView`, and the three-item quick-start section in `HomeView`. Reuse each view's history query where possible, add a focused query for `RoutinesView`, and avoid one history scan per row. Present the active-workout average near its existing elapsed-length label, and add a compact progress indicator with completed and total set counts.
4. Keep list and quick-start labels compact and consistent, communicate sample size when fewer than X sessions are available, and omit or mark the average as unavailable when none qualify. Ensure active set progress updates when sets, skipped state, participant visibility, or planned set count changes.
5. Update `docs/design.md`, `docs/product-requirements.md`, and `docs/architecture.md` if the implemented behavior establishes product or data-flow decisions. No data-model documentation migration is needed unless implementation adds persisted configuration.
6. Add focused coverage for history selection/averaging and set-count boundaries using the repository's existing test conventions. Run the relevant verification, then `make phone-deploy`; visually inspect the active workout, routines list, and home quick-start cards on Chase's iPhone 17 Pro. If device deployment or inspection is blocked, report exactly what was verified and what remains.

Risks and unresolved decisions: define X and whether it is configurable; decide whether fewer than X sessions should show a smaller sample average or no average. The placements are the active workout, full routines list, and home quick-start shortlist. Use the app's existing valid duration semantics so imported and native session timing remain consistent.
