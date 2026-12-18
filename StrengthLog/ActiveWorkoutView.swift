import AudioToolbox
import Charts
import SwiftData
import SwiftUI
import UIKit

#if DEBUG
  import QuartzCore

  @MainActor
  private final class ActiveWorkoutFrameMonitor: ObservableObject {
    struct Sample {
      var framesPerSecond = 0
      var hitchCount = 0
      var worstFrameMilliseconds = 0.0
    }

    // Publish the one-second window atomically so the diagnostic itself causes only one
    // SwiftUI update instead of three back-to-back graph transactions.
    @Published private(set) var sample = Sample()

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var windowStart: CFTimeInterval?
    private var frameCount = 0
    private var windowHitchCount = 0
    private var windowWorstFrameMilliseconds = 0.0

    func start() {
      guard displayLink == nil else { return }
      let displayLink = CADisplayLink(target: self, selector: #selector(frameDidRender(_:)))
      if #available(iOS 15.0, *) {
        displayLink.preferredFrameRateRange = CAFrameRateRange(
          minimum: 60,
          maximum: 120,
          preferred: 120)
      }
      displayLink.add(to: .main, forMode: .common)
      self.displayLink = displayLink
    }

    func stop() {
      displayLink?.invalidate()
      displayLink = nil
      lastTimestamp = nil
      windowStart = nil
    }

    @objc private func frameDidRender(_ displayLink: CADisplayLink) {
      defer { lastTimestamp = displayLink.timestamp }
      guard let lastTimestamp else {
        windowStart = displayLink.timestamp
        return
      }

      let frameDuration = displayLink.timestamp - lastTimestamp
      let expectedDuration = max(displayLink.targetTimestamp - displayLink.timestamp, 1.0 / 120.0)
      let frameMilliseconds = frameDuration * 1_000
      frameCount += 1
      windowWorstFrameMilliseconds = max(windowWorstFrameMilliseconds, frameMilliseconds)
      if frameDuration > max(expectedDuration * 1.5, 1.0 / 45.0) {
        windowHitchCount += 1
      }

      guard let windowStart, displayLink.timestamp - windowStart >= 1 else { return }
      let elapsed = displayLink.timestamp - windowStart
      let sample = Sample(
        framesPerSecond: Int((Double(frameCount) / elapsed).rounded()),
        hitchCount: windowHitchCount,
        worstFrameMilliseconds: windowWorstFrameMilliseconds)
      self.sample = sample
      print(
        "ACTIVE_WORKOUT_FRAME_SAMPLE fps=\(sample.framesPerSecond) hitches=\(sample.hitchCount) worst_ms=\(String(format: "%.1f", sample.worstFrameMilliseconds))"
      )
      self.windowStart = displayLink.timestamp
      frameCount = 0
      windowHitchCount = 0
      windowWorstFrameMilliseconds = 0
    }
  }

  private struct ActiveWorkoutFrameOverlay: View {
    @StateObject private var monitor = ActiveWorkoutFrameMonitor()

    var body: some View {
      Text(
        "\(monitor.sample.framesPerSecond) fps · \(monitor.sample.hitchCount) hitch · \(monitor.sample.worstFrameMilliseconds, specifier: "%.0f") ms"
      )
      .font(.caption2.monospacedDigit().weight(.semibold))
      .foregroundStyle(.white)
      .padding(.horizontal, 7)
      .padding(.vertical, 4)
      .background(.black.opacity(0.72), in: Capsule())
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .onAppear { monitor.start() }
      .onDisappear { monitor.stop() }
    }
  }
#endif

private let activeWorkoutParticipantColumnWidth: CGFloat = 108

extension Int {
  fileprivate var timerDurationLabel: String {
    self % 60 == 0 ? "\(self / 60) min" : "\(self) sec"
  }
}

@MainActor
private final class ActiveWorkoutVisibilityState {
  var candidateExerciseID: UUID?
}

private struct ExerciseVisibilityTracker: ViewModifier {
  let exerciseID: UUID
  let isProgrammaticScrollPending: Bool
  let visibilityState: ActiveWorkoutVisibilityState

  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 18.0, *) {
      content.onScrollVisibilityChange(threshold: 0.75) { isVisible in
        guard isVisible, !isProgrammaticScrollPending else { return }
        visibilityState.candidateExerciseID = exerciseID
      }
    } else {
      content
    }
  }
}

private struct ActiveWorkoutScrollSelection: ViewModifier {
  let visibilityState: ActiveWorkoutVisibilityState
  let isProgrammaticScrollPending: Bool
  @Binding var currentExerciseID: UUID?

  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 18.0, *) {
      content.onScrollPhaseChange { _, phase in
        guard phase == .idle, !isProgrammaticScrollPending,
          let candidate = visibilityState.candidateExerciseID,
          currentExerciseID != candidate
        else { return }
        currentExerciseID = candidate
      }
    } else {
      content
    }
  }
}

private struct WorkoutSaveActionKey: EnvironmentKey {
  static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
  fileprivate var scheduleWorkoutSave: () -> Void {
    get { self[WorkoutSaveActionKey.self] }
    set { self[WorkoutSaveActionKey.self] = newValue }
  }
}

private struct ActiveWorkoutDurationLabel: View {
  let session: WorkoutSession

  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { timeline in
      let text = session.workoutDuration(at: timeline.date)?.workoutDurationText ?? "—"
      Text("Workout length \(text)")
        .monospacedDigit()
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Theme.coachSecondary)
    }
  }
}

private struct ActiveExerciseTimerDisplay: View {
  @ScaledMetric(relativeTo: .largeTitle) private var timerFontSize: CGFloat = 64

  let endDate: Date
  let exerciseName: String
  let onStop: () -> Void

  var body: some View {
    VStack(spacing: 6) {
      Text(exerciseName)
        .font(.headline)
        .foregroundStyle(Theme.coachSecondary)
      Text(timerInterval: Date.now...endDate, countsDown: true)
        .font(.system(size: timerFontSize, weight: .bold, design: .rounded))
        .monospacedDigit()
        .minimumScaleFactor(0.55)
        .lineLimit(1)
        .foregroundStyle(.blue)
        .accessibilityLabel("Exercise timer")
        .accessibilityValue(Text(timerInterval: Date.now...endDate, countsDown: true))
        .accessibilityIdentifier("exercise-countdown")
      Button("Stop exercise timer", systemImage: "stop.fill", action: onStop)
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(.blue)
        .accessibilityIdentifier("stop-exercise-timer")
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 14)
    .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("exercise-timer-panel")
  }
}

private struct ActiveExerciseTimerPreRollDisplay: View {
  let endDate: Date
  let onCancel: () -> Void

  var body: some View {
    VStack(spacing: 6) {
      Text("Get ready")
        .font(.headline)
        .foregroundStyle(Theme.coachSecondary)
      Text(timerInterval: Date.now...endDate, countsDown: true)
        .font(.system(size: 48, weight: .bold, design: .rounded))
        .monospacedDigit()
        .foregroundStyle(.blue)
        .accessibilityLabel("Exercise timer starts in")
        .accessibilityValue(Text(timerInterval: Date.now...endDate, countsDown: true))
        .accessibilityIdentifier("exercise-timer-preroll")
      Button("Cancel exercise timer countdown", systemImage: "stop.fill", action: onCancel)
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .tint(.blue)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 10)
    .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("exercise-timer-preroll-panel")
  }
}

private struct ActiveWorkoutToolbarTitle: View {
  let exerciseName: String
  let onOpenExercise: () -> Void
  let restTimerStartedAt: Date?
  let restTimerDurationSeconds: Int?
  let onSkipRest: () -> Void
  let onRestTimerExpired: () -> Void

  var body: some View {
    Group {
      if let restEndDate, restEndDate > .now {
        HStack(spacing: 8) {
          Text(timerInterval: Date.now...restEndDate, countsDown: true)
            .monospacedDigit()
          Button("Skip", action: onSkipRest)
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(Theme.primaryAction)
            // The timer text expands; reserve the button's full intrinsic width first.
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
        }
        .foregroundStyle(Theme.primaryAction)
        .font(.headline.weight(.semibold))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("live-workout-header")
        .task(id: restEndDate) {
          let delay = max(0, restEndDate.timeIntervalSinceNow)
          try? await Task.sleep(for: .seconds(delay))
          guard !Task.isCancelled else { return }
          onRestTimerExpired()
        }
      } else {
        Button(action: onOpenExercise) {
          Text(exerciseName)
            .foregroundStyle(Theme.coachPrimaryText)
            .lineLimit(1)
            .font(.headline)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(exerciseName)
        .accessibilityHint("Opens exercise details")
      }
    }
  }

  private var restEndDate: Date? {
    guard let restTimerStartedAt, let restTimerDurationSeconds else { return nil }
    return restTimerStartedAt.addingTimeInterval(TimeInterval(restTimerDurationSeconds))
  }
}

private struct DashTruncatedName: View {
  let name: String

  private var candidates: [String] {
    guard name.count > 1 else { return [name, "-"] }
    return [name]
      + stride(from: name.count - 1, through: 1, by: -1).map {
        "\(name.prefix($0))-"
      }
      + ["-"]
  }

  var body: some View {
    ViewThatFits(in: .horizontal) {
      ForEach(candidates, id: \.self) { candidate in
        Text(candidate)
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)
      }
    }
  }
}

struct ActiveWorkoutView: View {
  @Environment(\.modelContext) private var context
  @Environment(\.scenePhase) private var scenePhase
  @Query(filter: #Predicate<PersonProfile> { !$0.isArchived }, sort: \PersonProfile.sortOrder)
  private var people: [PersonProfile]
  @Query private var routines: [Routine]
  @Bindable var session: WorkoutSession
  let onDone: () -> Void
  let onDelete: () -> Void
  let onClose: () -> Void
  @State private var showingExercisePicker = false
  @State private var showingMasterExercise = false
  @State private var detailExercise: Exercise?
  @State private var showingReorder = false
  @State private var showingDeleteConfirmation = false
  @State private var didRestoreScrollPosition = false
  @State private var currentExerciseID: UUID?
  @State private var visibilityState = ActiveWorkoutVisibilityState()
  @State private var requestedExerciseID: UUID?
  @State private var valueBaselinesByExerciseID: [UUID: [String: ExerciseValueBaseline]] = [:]
  @State private var catalogByID: [UUID: Exercise] = [:]
  @State private var catalogByName: [String: Exercise] = [:]
  @State private var hasPendingSave = false
  @State private var didLoadSupportingData = false
  @State private var previousAutosaveEnabled: Bool?
  @State private var exerciseTimerPreRollEndDate: Date?
  @State private var exerciseTimerPreRollExerciseID: UUID?
  @State private var exerciseTimerPreRollDuration: Int?
  @State private var exerciseTimerParticipantNames: [String]?
  @AppStorage(WorkoutPreferences.restTimerNotificationsEnabledKey)
  private var restTimerNotificationsEnabled = false
  #if DEBUG
    @AppStorage(DeveloperPreferences.activeWorkoutFrameMonitorEnabledKey)
    private var activeWorkoutFrameMonitorEnabled = false
  #endif

  var body: some View {
    ScrollViewReader { proxy in
      List {
        ForEach(Array(orderedExercises.enumerated()), id: \.element.id) { index, exercise in
          exerciseCard(exercise, index: index)
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 12, trailing: 12))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }

        HStack(spacing: 10) {
          workoutAction("Reorder", systemImage: "arrow.up.arrow.down") {
            flushPendingSave()
            showingReorder = true
          }
          .disabled(orderedExercises.count < 2)
          .accessibilityIdentifier("reorder-workout-exercises")
          workoutAction("Add Exercise", systemImage: "plus") {
            showingExercisePicker = true
          }
        }
        .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 24, trailing: 16))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)

        VStack(spacing: 12) {
          ActiveWorkoutDurationLabel(session: session)
          Button {
            cancelExerciseTimer()
            onDone()
          } label: {
            Text("Complete Workout")
              .font(.headline)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 13)
          }
          .buttonStyle(.borderedProminent)
          .tint(Theme.primaryAction)
          .foregroundStyle(Theme.primaryActionForeground)

          Button("Delete Workout", role: .destructive) {
            showingDeleteConfirmation = true
          }
          .font(.body.weight(.semibold))
          .buttonStyle(.plain)
          .foregroundStyle(.red)
          .alert(
            "Delete workout?",
            isPresented: $showingDeleteConfirmation
          ) {
            Button("Delete Workout", role: .destructive) {
              cancelExerciseTimer()
              onDelete()
            }
            Button("Cancel", role: .cancel) {}
          } message: {
            Text(
              "This moves the \(routineName) workout from \(session.startedAt.formatted(date: .abbreviated, time: .shortened)) to Deleted Workouts, where it can be restored."
            )
          }
        }
        .frame(maxWidth: .infinity)
        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 32, trailing: 12))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
      }
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .scrollDismissesKeyboard(.interactively)
      .background(Theme.coachBackground)
      .background(DismissKeyboardOnTap())
      .modifier(
        ActiveWorkoutScrollSelection(
          visibilityState: visibilityState,
          isProgrammaticScrollPending: requestedExerciseID != nil,
          currentExerciseID: $currentExerciseID
        )
      )
      .safeAreaInset(edge: .top, spacing: 0) {
        VStack(spacing: 0) {
          participantPills
            .padding(.horizontal, participantPickerOuterPadding)
            .padding(.vertical, 8)
          if let endDate = exerciseTimerPreRollEndDate {
            ActiveExerciseTimerPreRollDisplay(
              endDate: endDate,
              onCancel: cancelExerciseTimer
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
          } else if isExerciseTimerRunning, let endDate = session.exerciseTimerEndDate {
            ActiveExerciseTimerDisplay(
              endDate: endDate,
              exerciseName: timerExerciseName,
              onStop: { clearExerciseTimer() }
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
          }
        }
        .background(Theme.coachCard)
        .overlay(alignment: .bottom) { Divider() }
      }
      .onAppear {
        guard !didRestoreScrollPosition else { return }
        didRestoreScrollPosition = true
        guard let target = resumeExerciseID else { return }
        currentExerciseID = target
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
          withAnimation(.easeOut(duration: 0.25)) {
            proxy.scrollTo(target, anchor: .top)
          }
        }
      }
      .onChange(of: requestedExerciseID) { _, target in
        guard let target else { return }
        currentExerciseID = target
        withAnimation(.snappy) {
          proxy.scrollTo(target, anchor: .top)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
          if requestedExerciseID == target {
            requestedExerciseID = nil
          }
        }
      }
    }
    .navigationTitle(currentExerciseName)
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(true)
    .toolbar {
      ToolbarItem(placement: .principal) {
        ActiveWorkoutToolbarTitle(
          exerciseName: currentExerciseName,
          onOpenExercise: {
            detailExercise = currentExerciseLog?.masterExercise
            showingMasterExercise = detailExercise != nil
          },
          restTimerStartedAt: session.restTimerStartedAt,
          restTimerDurationSeconds: session.restTimerDurationSeconds,
          onSkipRest: clearRestTimer,
          onRestTimerExpired: handleRestTimerExpiry
        )
      }
      ToolbarItem(placement: .topBarLeading) {
        Button(action: onClose) {
          Image(systemName: "chevron.left")
            .font(.headline.weight(.bold))
        }
        .accessibilityLabel("Close workout")
        .accessibilityIdentifier("close-active-workout")
      }
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          ForEach(Array(orderedExercises.enumerated()), id: \.element.id) { index, exercise in
            let isCurrentExercise = exercise.id == currentExerciseID
            Button {
              requestExercise(at: index)
            } label: {
              if isCurrentExercise {
                Label(exercise.exerciseName, systemImage: "checkmark")
              } else {
                Text(exercise.exerciseName)
                  .padding(.leading, 34)
              }
            }
            .accessibilityLabel(
              isCurrentExercise
                ? "\(exercise.exerciseName), Current exercise"
                : exercise.exerciseName
            )
            .accessibilityIdentifier("workout-exercise-menu-\(exercise.exerciseName)")
          }
        } label: {
          Image(systemName: "line.3.horizontal")
            .font(.headline.weight(.semibold))
            .foregroundStyle(Theme.primaryAction)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Choose exercise")
        .accessibilityIdentifier("workout-exercise-menu")
      }
    }
    .toolbar(.hidden, for: .tabBar)
    .task(id: session.exerciseTimerEndDate) {
      guard let endDate = session.exerciseTimerEndDate else { return }
      let delay = max(0, endDate.timeIntervalSinceNow)
      try? await Task.sleep(for: .seconds(delay))
      guard !Task.isCancelled else { return }
      handleExerciseTimerExpiry()
    }
    .task(id: exerciseTimerPreRollEndDate) {
      guard let endDate = exerciseTimerPreRollEndDate else { return }
      let delay = max(0, endDate.timeIntervalSinceNow)
      try? await Task.sleep(for: .seconds(delay))
      guard !Task.isCancelled else { return }
      finishExerciseTimerPreRoll()
    }
    .accessibilityIdentifier("active-workout-screen")
    #if DEBUG
      .overlay(alignment: .bottomTrailing) {
        if WorkoutPerformanceProbe.enabled {
          WorkoutPerformanceControls().padding(.bottom, 4)
        } else if activeWorkoutFrameMonitorEnabled {
          ActiveWorkoutFrameOverlay()
          .padding(.trailing, 8)
          .padding(.bottom, 8)
        }
      }
    #endif
    #if DEBUG
      .overlay(alignment: .bottomLeading) {
        if WorkoutPerformanceProbe.enabled {
          WorkoutOpticalClock().frame(width: 256, height: 30)
          .padding(.leading, 8).padding(.bottom, 30)
        }
      }
    #endif
    .sheet(isPresented: $showingExercisePicker) {
      AddExerciseToWorkoutSheet(session: session, routine: activeRoutine)
    }
    .navigationDestination(isPresented: $showingMasterExercise) {
      if let detailExercise { ExerciseDetailView(exercise: detailExercise) }
    }
    .navigationDestination(isPresented: $showingReorder) {
      WorkoutExerciseReorderView(session: session, routine: activeRoutine)
    }
    .environment(\.scheduleWorkoutSave, scheduleSave)
    .onAppear {
      #if DEBUG
        if WorkoutPerformanceProbe.enabled {
          WorkoutPerformanceProbe.shared.fixture = [
            "exercise_count": session.exercises.count,
            "participant_count": visiblePeople.count,
            "set_counts": orderedExercises.map { $0.participants.map { $0.sets.count } },
            "history_session_count": (try? context.fetchCount(FetchDescriptor<WorkoutSession>()))
              ?? 0,
            "catalog_count": (try? context.fetchCount(FetchDescriptor<Exercise>())) ?? 0,
          ]
        }
      #endif
      if previousAutosaveEnabled == nil {
        previousAutosaveEnabled = context.autosaveEnabled
        context.autosaveEnabled = false
      }
      if let endDate = session.exerciseTimerEndDate, endDate <= .now {
        handleExerciseTimerExpiry()
      }
      UIApplication.shared.isIdleTimerDisabled =
        isExerciseTimerRunning || exerciseTimerPreRollEndDate != nil
      loadSupportingDataIfNeeded()
      syncLiveActivity()
      publishKidsWatchSnapshot()
    }
    .onDisappear {
      #if DEBUG
        DebugLoadHarness.shared.stop()
        if WorkoutPerformanceProbe.enabled { WorkoutPerformanceProbe.shared.cancel() }
      #endif
      UIApplication.shared.isIdleTimerDisabled = false
      flushPendingSave()
      cancelExerciseTimerPreRoll()
      if session.exerciseTimerStartedAt == nil { exerciseTimerParticipantNames = nil }
      if !session.isActive { clearExerciseTimer() }
      if let previousAutosaveEnabled {
        context.autosaveEnabled = previousAutosaveEnabled
        self.previousAutosaveEnabled = nil
      }
    }
    .onChange(of: session.exercises.map(\.id)) { _, _ in
      loadRelevantCatalogExercises()
      loadExerciseValueBaselines()
    }
    .onChange(of: currentExerciseID) { _, _ in
      publishKidsWatchSnapshot()
    }
    .onChange(of: session.exerciseTimerEndDate) { _, _ in
      publishKidsWatchSnapshot()
    }
    .onReceive(NotificationCenter.default.publisher(for: .pairedWatchSetCompletionRequested)) {
      note in
      guard let message = note.object as? [String: Any],
        let sessionID = (message["sessionID"] as? String).flatMap(UUID.init(uuidString:)),
        let exerciseID = (message["exerciseID"] as? String).flatMap(UUID.init(uuidString:)),
        let setNumber = message["setNumber"] as? Int
      else { return }
      completeSetForEveryoneFromWatch(
        sessionID: sessionID,
        exerciseID: exerciseID,
        setNumber: setNumber)
    }
    .onChange(of: session.isActive) { _, isActive in
      if isActive { publishKidsWatchSnapshot() } else { clearKidsWatchSnapshot() }
    }
    .onChange(of: session.exercises.map { $0.unit.rawValue + $0.repCountingMode.rawValue }) {
      _, _ in
      syncLiveActivity()
    }
    .onChange(of: session.restTimerStartedAt) { _, _ in
      syncLiveActivity()
    }
    .onChange(of: isExerciseTimerRunning) { _, isRunning in
      UIApplication.shared.isIdleTimerDisabled = isRunning || exerciseTimerPreRollEndDate != nil
    }
    .onChange(of: exerciseTimerPreRollEndDate) { _, endDate in
      UIApplication.shared.isIdleTimerDisabled = isExerciseTimerRunning || endDate != nil
    }
    .onChange(of: scenePhase) { _, phase in
      if phase == .active {
        finishExerciseTimerPreRoll()
        handleExerciseTimerExpiry()
        syncLiveActivity()
      } else {
        #if DEBUG
          DebugLoadHarness.shared.stop()
          if WorkoutPerformanceProbe.enabled { WorkoutPerformanceProbe.shared.cancel() }
        #endif
        flushPendingSave()
      }
    }
    .onChange(of: restTimerNotificationsEnabled) { _, _ in
      syncLiveActivity()
    }
  }

  private var activeRoutine: Routine? {
    routines.first(where: { $0.id == session.routineID })
  }

  private func handleRestTimerExpiry() {
    guard
      let startedAt = session.restTimerStartedAt,
      let duration = session.restTimerDurationSeconds,
      startedAt.addingTimeInterval(TimeInterval(duration)) <= .now
    else { return }
    AudioServicesPlayAlertSound(1005)
    LiveActivityManager.shared.end()
  }

  private func startRestTimer() {
    guard let duration = activeRoutine?.restDurationSeconds, duration > 0 else { return }
    if restTimerNotificationsEnabled {
      LiveActivityManager.shared.requestRestTimerNotificationPermission()
    }
    session.restTimerStartedAt = .now
    session.restTimerDurationSeconds = duration
    saveNow()
    // restTimerStartedAt onChange synchronizes the Live Activity once.
  }

  private func handleSetCompleted(for exercise: ExerciseLog) {
    if exerciseTimerPreRollExerciseID == exercise.id {
      cancelExerciseTimerPreRoll()
      exerciseTimerParticipantNames = nil
    }
    if session.exerciseTimerExerciseID == exercise.id {
      clearExerciseTimer(saveImmediately: false)
      exerciseTimerParticipantNames = nil
    }
    if let duration = activeRoutine?.restDurationSeconds, duration > 0 {
      startRestTimer()
    } else {
      flushPendingSave()
    }
  }

  private var isExerciseTimerRunning: Bool {
    guard let endDate = session.exerciseTimerEndDate else { return false }
    return endDate > .now
  }

  private var timerExerciseName: String {
    orderedExercises.first(where: { $0.id == session.exerciseTimerExerciseID })?.exerciseName
      ?? currentExerciseName
  }

  private func startExerciseTimer(for exercise: ExerciseLog, duration: Int) {
    guard exercise.unit == .seconds || exercise.unit == .minutes, duration > 0 else { return }
    guard session.isActive, !isExerciseTimerRunning else { return }
    cancelExerciseTimerPreRoll()
    exerciseTimerPreRollExerciseID = exercise.id
    exerciseTimerPreRollDuration = duration
    exerciseTimerParticipantNames = visiblePeople
    exerciseTimerPreRollEndDate = .now.addingTimeInterval(5)
  }

  private func finishExerciseTimerPreRoll() {
    guard let endDate = exerciseTimerPreRollEndDate, endDate <= .now else { return }
    guard
      session.isActive,
      let exerciseID = exerciseTimerPreRollExerciseID,
      let duration = exerciseTimerPreRollDuration,
      let participantNames = exerciseTimerParticipantNames,
      let exercise = orderedExercises.first(where: { $0.id == exerciseID }),
      timerTargetSeconds(for: exercise, participants: participantNames) == duration
    else {
      cancelExerciseTimerPreRoll()
      exerciseTimerParticipantNames = nil
      return
    }
    cancelExerciseTimerPreRoll()
    session.exerciseTimerStartedAt = .now
    #if DEBUG
      session.exerciseTimerDurationSeconds =
        ProcessInfo.processInfo.arguments.contains(
          "-exerciseTimerShortExpiryFixture") ? 3 : duration
    #else
      session.exerciseTimerDurationSeconds = duration
    #endif
    session.exerciseTimerExerciseID = exerciseID
    saveNow()
  }

  private func cancelExerciseTimerPreRoll() {
    exerciseTimerPreRollEndDate = nil
    exerciseTimerPreRollExerciseID = nil
    exerciseTimerPreRollDuration = nil
  }

  private func cancelExerciseTimer() {
    cancelExerciseTimerPreRoll()
    exerciseTimerParticipantNames = nil
    clearExerciseTimer()
  }

  private func clearExerciseTimer(saveImmediately: Bool = true) {
    guard
      session.exerciseTimerStartedAt != nil || session.exerciseTimerDurationSeconds != nil
        || session.exerciseTimerExerciseID != nil
    else { return }
    session.exerciseTimerStartedAt = nil
    session.exerciseTimerDurationSeconds = nil
    session.exerciseTimerExerciseID = nil
    if saveImmediately { saveNow() } else { scheduleSave() }
  }

  private func handleExerciseTimerExpiry() {
    guard let endDate = session.exerciseTimerEndDate, endDate <= .now else { return }
    guard
      session.isActive,
      let exerciseID = session.exerciseTimerExerciseID,
      let exercise = orderedExercises.first(where: { $0.id == exerciseID })
    else {
      clearExerciseTimer()
      return
    }
    let participantNames = exerciseTimerParticipantNames ?? visiblePeople
    clearExerciseTimer(saveImmediately: false)
    exerciseTimerParticipantNames = nil
    guard completeOneSet(for: exercise, participants: participantNames) else {
      flushPendingSave()
      return
    }
    AudioServicesPlayAlertSound(1005)
  }

  private func timerTargetSeconds(for exercise: ExerciseLog, participants: [String]) -> Int? {
    guard exercise.unit == .seconds || exercise.unit == .minutes else { return nil }
    let targets: [Int] = participants.compactMap { name -> Int? in
      guard
        let participant = exercise.participants.first(where: {
          $0.participantName.caseInsensitiveCompare(name) == .orderedSame
        }),
        let set = participant.nextSetToComplete
      else { return nil }
      return set.target(for: exercise.unit)
    }
    guard let target = targets.first, target > 0, targets.allSatisfy({ $0 == target }) else {
      return nil
    }
    return target * (exercise.unit == .minutes ? 60 : 1)
  }

  @discardableResult
  private func completeOneSet(
    for exercise: ExerciseLog,
    participants participantNames: [String]? = nil
  ) -> Bool {
    #if DEBUG
      WorkoutPerformanceProbe.shared.begin("shared")
      let mutationStart = CACurrentMediaTime()
    #endif
    let participants = (participantNames ?? visiblePeople).compactMap { name in
      exercise.participants.first {
        $0.participantName.caseInsensitiveCompare(name) == .orderedSame
      }
    }
    guard !participants.isEmpty else { return false }
    let completedCounts = participants.map {
      $0.sets.filter { !$0.isSkipped && $0.isCompleted }.count
    }
    guard let maximumCompleted = completedCounts.max() else { return false }
    let everyoneIsAtMaximum = completedCounts.allSatisfy { $0 == maximumCompleted }
    let targetCompletedCount = maximumCompleted + (everyoneIsAtMaximum ? 1 : 0)
    var didComplete = false

    for (participant, completedCount) in zip(participants, completedCounts) {
      guard completedCount < targetCompletedCount else { continue }
      if let nextSet = participant.nextSetToComplete {
        participant.selectedSetID = nil
        #if DEBUG
          WorkoutPerformanceProbe.shared.expect(nextSet)
        #endif
        nextSet.isCompleted = true
        nextSet.isLeftCompleted = true
        nextSet.isRightCompleted = true
        nextSet.completedAt = .now
        didComplete = true
      } else {
        let activeSets = participant.orderedSets.filter { !$0.isSkipped }
        let baseReps =
          activeSets.dropLast().first?.target(for: exercise.unit)
          ?? activeSets.first?.target(for: exercise.unit)
          ?? participant.orderedSets.first?.target(for: exercise.unit)
          ?? exercise.defaultTarget
        let set = WorkoutSet(
          sortOrder: participant.sets.count,
          reps: baseReps,
          isCompleted: true,
          completedAt: .now)
        #if DEBUG
          WorkoutPerformanceProbe.shared.expect(set)
        #endif
        participant.sets.append(set)
        didComplete = true
      }
    }
    guard didComplete else { return false }
    #if DEBUG
      WorkoutPerformanceProbe.shared.recordPhase("mutation", since: mutationStart)
    #endif
    scheduleSave()
    handleSetCompleted(for: exercise)
    #if DEBUG
      WorkoutPerformanceProbe.shared.handlerFinished()
    #endif
    return true
  }

  private func syncLiveActivity() {
    #if DEBUG
      let phaseStart = CACurrentMediaTime()
      defer { WorkoutPerformanceProbe.shared.recordPhase("live_activity", since: phaseStart) }
    #endif
    guard
      let startedAt = session.restTimerStartedAt,
      let duration = session.restTimerDurationSeconds,
      duration > 0
    else {
      LiveActivityManager.shared.end()
      return
    }
    let restEndDate = startedAt.addingTimeInterval(TimeInterval(duration))
    guard restEndDate > .now else {
      LiveActivityManager.shared.end()
      return
    }
    if !restTimerNotificationsEnabled {
      LiveActivityManager.shared.cancelRestTimerNotification()
    }
    let details = liveActivityDetails
    LiveActivityManager.shared.startOrUpdate(
      sessionID: session.id.uuidString,
      routineName: activeRoutine?.name ?? "Workout",
      restEndDate: restEndDate,
      exerciseName: details.exerciseName,
      setProgress: details.setProgress,
      effort: details.effort)
    if restTimerNotificationsEnabled {
      LiveActivityManager.shared.scheduleRestTimerNotification(
        at: restEndDate, exerciseName: details.exerciseName)
    }
  }

  private var liveActivityDetails:
    (
      exerciseName: String, setProgress: String, effort: String
    )
  {
    guard let exercise = currentExerciseLog else {
      return (currentExerciseName, "", "")
    }
    let participants = visiblePeople.compactMap { name in
      exercise.participants.first {
        $0.participantName.caseInsensitiveCompare(name) == .orderedSame
      }
    }
    let participantsToUse = participants.isEmpty ? exercise.participants : participants
    let totalSets = max(
      participantsToUse.map { $0.sets.filter { !$0.isSkipped }.count }.max() ?? 0, 1)
    let latestCompletedSet =
      participantsToUse
      .flatMap { $0.sets.filter(\.isCompleted) }
      .max { lhs, rhs in
        let lhsDate = lhs.completedAt ?? .distantPast
        let rhsDate = rhs.completedAt ?? .distantPast
        if lhsDate != rhsDate { return lhsDate < rhsDate }
        return lhs.sortOrder < rhs.sortOrder
      }
    let setNumber = min(max((latestCompletedSet?.sortOrder ?? 0) + 1, 1), totalSets)
    let participant = participantsToUse.first
    let set =
      participant?.sets.first {
        !$0.isSkipped && $0.sortOrder + 1 == setNumber
      } ?? participant?.sets.filter { !$0.isSkipped }.min(by: { $0.sortOrder < $1.sortOrder })
    let reps = set?.target(for: exercise.unit) ?? exercise.defaultTarget
    let measurement = set?.measurement ?? participant?.measurement ?? 0
    let effort =
      exercise.unit.usesMeasurement && measurement > 0
      ? "\(exercise.unit.loadDescription(measurement, perDumbbell: exercise.usesPerDumbbellLoad)) × \(reps) \(exercise.targetLabel)"
      : "\(reps) \(exercise.targetLabel)"
    return (
      exerciseName: exercise.exerciseName,
      setProgress: "Set \(setNumber) of \(totalSets)",
      effort: effort
    )
  }

  private var currentExerciseLog: ExerciseLog? {
    guard let currentExerciseID else { return orderedExercises.first }
    return orderedExercises.first(where: { $0.id == currentExerciseID }) ?? orderedExercises.first
  }

  private func clearRestTimer() {
    session.restTimerStartedAt = nil
    session.restTimerDurationSeconds = nil
    saveNow()
    LiveActivityManager.shared.end()
  }

  private var orderedExercises: [ExerciseLog] {
    session.exercises.sorted(by: { $0.sortOrder < $1.sortOrder })
  }

  private var visiblePeople: [String] {
    PersonProfile.orderedNames(session.participantNames, using: people)
  }

  private var participantColors: [String: String] {
    Dictionary(uniqueKeysWithValues: people.map { ($0.name, $0.colorHex) })
  }

  private var resumeExerciseID: UUID? {
    guard let first = orderedExercises.first else { return nil }
    #if DEBUG
      if ProcessInfo.processInfo.arguments.contains("-activeWorkoutScrolledPeopleFixture") {
        return orderedExercises.dropFirst().first?.id ?? first.id
      }
    #endif
    guard
      let progressedIndex = orderedExercises.lastIndex(where: { exercise in
        exercise.participants
          .filter { session.isParticipantActive($0.participantName) }
          .flatMap(\.sets)
          .filter(\.isCompleted).count >= 2
      })
    else { return first.id }
    return orderedExercises[min(progressedIndex + 1, orderedExercises.count - 1)].id
  }

  private func jumpExercise(after exercise: ExerciseLog, by change: Int) {
    guard let index = orderedExercises.firstIndex(where: { $0.id == exercise.id }) else { return }
    requestExercise(at: index + change)
  }

  private var currentExerciseIndex: Int {
    guard let currentExerciseID else { return 0 }
    return orderedExercises.firstIndex(where: { $0.id == currentExerciseID }) ?? 0
  }

  private func requestExercise(at index: Int) {
    guard orderedExercises.indices.contains(index) else { return }
    currentExerciseID = orderedExercises[index].id
    requestedExerciseID = orderedExercises[index].id
  }

  private var routineName: String {
    routines.first(where: { $0.id == session.routineID })?.name ?? "Unknown Routine"
  }

  private var currentExerciseName: String {
    guard let currentExerciseID else {
      return orderedExercises.first?.exerciseName ?? routineName
    }
    return orderedExercises.first(where: { $0.id == currentExerciseID })?.exerciseName
      ?? routineName
  }

  private var usesAlignedParticipantPicker: Bool { currentExerciseIndex > 0 }

  private var usesTwoPersonAlignedParticipantPicker: Bool {
    usesAlignedParticipantPicker && visiblePeople.count == 2
  }

  private var participantPickerOuterPadding: CGFloat {
    if usesTwoPersonAlignedParticipantPicker { return 0 }
    return usesAlignedParticipantPicker ? 24 : 16
  }

  private var participantPickerPeople: [PersonProfile] {
    let orderedPeople = PersonProfile.ordered(people)
    return orderedPeople.filter { session.isParticipantActive($0.name) }
      + orderedPeople.filter { !session.isParticipantActive($0.name) }
  }

  private func exerciseCard(
    _ exercise: ExerciseLog,
    index: Int
  ) -> some View {
    ActiveExerciseCard(
      exercise: exercise,
      valueBaselines: valueBaselinesByExerciseID[exercise.id] ?? [:],
      catalogExercise: exercise.exerciseID.flatMap { catalogByID[$0] }
        ?? catalogByName[exercise.exerciseName],
      visiblePeople: visiblePeople,
      colors: participantColors,
      position: index + 1,
      total: orderedExercises.count,
      isCurrentExercise: currentExerciseLog?.id == exercise.id,
      usesSinglePersonHorizontalLayout: visiblePeople.count == 1,
      onAdvance: { jumpExercise(after: exercise, by: 1) },
      onOpenExercise: {
        detailExercise = exercise.masterExercise
        showingMasterExercise = detailExercise != nil
      },
      onStartExerciseTimer: { duration in startExerciseTimer(for: exercise, duration: duration) },
      onCompleteOneSet: { _ = completeOneSet(for: exercise) },
      isExerciseTimerStarting: exerciseTimerPreRollExerciseID == exercise.id,
      isExerciseTimerRunning: isExerciseTimerRunning,
      onSetCompleted: { handleSetCompleted(for: exercise) }
    )
    .frame(maxWidth: .infinity, alignment: .top)
    .id(exercise.id)
    .modifier(
      ExerciseVisibilityTracker(
        exerciseID: exercise.id,
        isProgrammaticScrollPending: requestedExerciseID != nil,
        visibilityState: visibilityState
      )
    )
  }

  @ViewBuilder
  private var participantPills: some View {
    if usesTwoPersonAlignedParticipantPicker {
      GeometryReader { geometry in
        let columnGap = max(
          6,
          (geometry.size.width - (2 * activeWorkoutParticipantColumnWidth) - 48) / 3)
        let centerDistance = activeWorkoutParticipantColumnWidth + columnGap
        let pillWidth = min(140, centerDistance - 8)
        let firstColumnCenter = 24 + columnGap + (activeWorkoutParticipantColumnWidth / 2)
        participantPillScrollView(
          spacing: centerDistance - pillWidth,
          leadingPadding: firstColumnCenter - (pillWidth / 2),
          pillWidth: pillWidth)
      }
      .frame(height: 46)
    } else {
      participantPillScrollView(
        spacing: usesAlignedParticipantPicker ? 6 : 8,
        leadingPadding: 0,
        pillWidth: usesAlignedParticipantPicker ? activeWorkoutParticipantColumnWidth : nil)
    }
  }

  private func participantPillScrollView(
    spacing: CGFloat, leadingPadding: CGFloat, pillWidth: CGFloat?
  ) -> some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: spacing) {
        ForEach(participantPickerPeople) { person in
          let isSelected = session.isParticipantActive(person.name)
          Button {
            toggleParticipant(person.name)
          } label: {
            participantPickerLabel(for: person, isSelected: isSelected, pillWidth: pillWidth)
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("participant-picker-\(person.name)")
          .accessibilityLabel("\(person.name), \(isSelected ? "included" : "excluded")")
          .accessibilityHint("Double tap to \(isSelected ? "hide" : "include") this person")
        }
      }
      .padding(.leading, leadingPadding)
      .padding(.trailing, 16)
      .padding(.vertical, 2)
      .animation(.snappy, value: session.participantNames)
    }
    .accessibilityIdentifier("sticky-participant-picker")
  }

  @ViewBuilder
  private func participantPickerLabel(
    for person: PersonProfile, isSelected: Bool, pillWidth: CGFloat?
  ) -> some View {
    let participantColor = Color(hex: person.colorHex)
    let horizontalPadding: CGFloat = usesAlignedParticipantPicker ? 8 : 10
    let spacing: CGFloat = usesAlignedParticipantPicker ? 5 : 6
    let nameMaxWidth = pillWidth.map {
      max(0, $0 - (2 * horizontalPadding) - 26 - spacing - (isSelected ? 0 : 20))
    }
    ZStack {
      HStack(spacing: spacing) {
        InitialBadge(name: person.name, colorHex: person.colorHex, size: 26)
        Group {
          if usesAlignedParticipantPicker {
            DashTruncatedName(name: person.name)
          } else {
            Text(person.name)
              .font(.subheadline.weight(.semibold))
              .lineLimit(1)
              .truncationMode(.tail)
          }
        }
        .foregroundStyle(isSelected ? .primary : .secondary)
        .frame(maxWidth: nameMaxWidth, alignment: .center)
        .accessibilityIdentifier("participant-picker-name-\(person.name)")
      }
      .frame(maxWidth: .infinity, alignment: .center)
      if !isSelected {
        Image(systemName: "plus")
          .font(.caption.bold())
          .foregroundStyle(Theme.coachSecondary)
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.trailing, 2)
      }
    }
    .padding(.horizontal, horizontalPadding)
    .frame(width: pillWidth, height: 42)
    .frame(minWidth: pillWidth == nil ? (isSelected ? 110 : 126) : nil)
    .background(
      isSelected ? participantColor.opacity(0.10) : Color.secondary.opacity(0.06),
      in: Capsule()
    )
    .overlay {
      Capsule()
        .stroke(
          isSelected ? participantColor.opacity(0.45) : Color.secondary.opacity(0.18),
          lineWidth: 1)
    }
  }

  private func toggleParticipant(_ name: String) {
    if session.isParticipantActive(name) {
      guard session.participantNames.count > 1 else { return }
      removeParticipant(name)
    } else {
      session.participantNames = PersonProfile.orderedNames(
        session.participantNames + [name], using: people)
      for exercise in session.exercises
      where !exercise.participants.contains(where: {
        $0.participantName.caseInsensitiveCompare(name) == .orderedSame
      }) {
        let setCount =
          exercise.participants.map(\.sets.count).max()
          ?? WorkoutPreferences.defaultSets
        let matchingProfiles = people.filter {
          $0.name.caseInsensitiveCompare(name) == .orderedSame
        }
        exercise.participants.append(
          ParticipantLog(
            participantName: name, measurement: 0,
            sets: (0..<setCount).map {
              WorkoutSet(sortOrder: $0, reps: exercise.defaultTarget)
            },
            personID: matchingProfiles.count == 1 ? matchingProfiles.first?.id : nil))
      }
      saveNow()
    }
  }

  private func removeParticipant(_ name: String) {
    session.participantNames.removeAll {
      $0.caseInsensitiveCompare(name) == .orderedSame
    }
    saveNow()
  }

  private func workoutAction(
    _ title: String, systemImage: String, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Image(systemName: systemImage)
          .font(.subheadline.weight(.semibold))
        Text(title)
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .foregroundStyle(Theme.primaryAction)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 10)
      .background(
        Theme.coachInset, in: RoundedRectangle(cornerRadius: 13, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
          .stroke(Theme.coachGrid, lineWidth: 1)
      }
    }
    .buttonStyle(.plain)
  }

  private func loadSupportingDataIfNeeded() {
    guard !didLoadSupportingData else { return }
    didLoadSupportingData = true
    loadRelevantCatalogExercises()
    loadExerciseValueBaselines()
  }

  private func loadExerciseValueBaselines() {
    let descriptor = FetchDescriptor<WorkoutSession>(
      sortBy: [SortDescriptor(\WorkoutSession.startedAt, order: .reverse)])
    guard let history = try? context.fetch(descriptor) else { return }
    valueBaselinesByExerciseID = Dictionary(
      uniqueKeysWithValues: session.exercises.map { exercise in
        (
          exercise.id,
          WorkoutExerciseHistory.valueBaselines(
            for: exercise, in: session, history: history)
        )
      })
  }

  private func loadRelevantCatalogExercises() {
    let relevantIDs = Set(session.exercises.compactMap(\.exerciseID))
    let relevantNames = Set(session.exercises.map(\.exerciseName))
    guard let exercises = try? context.fetch(FetchDescriptor<Exercise>()) else { return }
    let relevantExercises = exercises.filter {
      relevantIDs.contains($0.id) || relevantNames.contains($0.name)
    }
    catalogByID = Dictionary(uniqueKeysWithValues: relevantExercises.map { ($0.id, $0) })
    catalogByName = relevantExercises.reduce(into: [:]) { result, exercise in
      result[exercise.name] = result[exercise.name] ?? exercise
    }
  }

  private var kidsWatchExercise: ExerciseLog? {
    if let currentExerciseID,
      let selected = orderedExercises.first(where: { $0.id == currentExerciseID })
    {
      return selected
    }
    return orderedExercises.first
  }

  private func publishKidsWatchSnapshot() {
    guard session.isActive, let exercise = kidsWatchExercise else { return }
    if KidsWatchSnapshot.bindUnambiguousLegacyPeople(in: session, people: people) {
      do {
        try context.save()
        ProgressWidgetPublication.schedule()
      } catch {
        return
      }
    }
    let history = recentKidsWatchHistory()
    let snapshot = KidsWatchSnapshot.make(
      session: session,
      exercise: exercise,
      people: people,
      history: history,
      routines: routines)
    PairedWatchWorkoutSync.update(snapshot)
    Task {
      for person in people {
        guard let personalSnapshot = snapshot.forPerson(person.id) else {
          try? await KidsWatchCloudStore.clear(personID: person.id)
          continue
        }
        try? await KidsWatchCloudStore.publish(personalSnapshot, for: person.id)
      }
    }
  }

  private func completeSetForEveryoneFromWatch(
    sessionID: UUID,
    exerciseID: UUID,
    setNumber: Int
  ) {
    guard session.isActive,
      session.id == sessionID,
      setNumber > 0,
      let exercise = kidsWatchExercise,
      exercise.id == exerciseID
    else { return }

    var didChange = false
    for participantName in session.participantNames {
      guard
        let participant = exercise.participants.first(where: {
          $0.participantName.caseInsensitiveCompare(participantName) == .orderedSame
        }),
        let set = participant.orderedSets.first(where: { $0.sortOrder == setNumber - 1 }),
        !set.isSkipped,
        !set.isCompleted
      else { continue }
      set.isCompleted = true
      set.isLeftCompleted = true
      set.isRightCompleted = true
      set.completedAt = .now
      didChange = true
    }
    if didChange {
      scheduleSave()
      saveNow()
    }
  }

  private func clearKidsWatchSnapshot() {
    let progress = KidsWatchSnapshot.makeProgressSummary(
      history: recentKidsWatchHistory(), people: people, routines: routines)
    PairedWatchWorkoutSync.update(nil, progress: progress)
    Task {
      for person in people {
        try? await KidsWatchCloudStore.clear(
          personID: person.id, progress: progress.forPerson(person.id))
      }
    }
  }

  private func recentKidsWatchHistory() -> [WorkoutSession] {
    let cutoff = Calendar.current.date(byAdding: .weekOfYear, value: -12, to: .now) ?? .distantPast
    let descriptor = FetchDescriptor<WorkoutSession>(
      predicate: #Predicate { $0.deletedAt == nil && $0.startedAt >= cutoff },
      sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
    return (try? context.fetch(descriptor)) ?? []
  }

  private func scheduleSave() {
    if !hasPendingSave { hasPendingSave = true }
  }

  private func flushPendingSave() {
    guard hasPendingSave else { return }
    saveNow()
  }

  private func saveNow() {
    do {
      #if DEBUG
        WorkoutPerformanceProbe.shared.willSave(context)
        try WorkoutPerformanceProbe.shared.phase("save") { try context.save() }
      #else
        try context.save()
      #endif
      ProgressWidgetPublication.schedule()
      hasPendingSave = false
      publishKidsWatchSnapshot()
    } catch {
      hasPendingSave = true
    }
  }
}

private struct WorkoutExerciseReorderView: View {
  private struct Row: Identifiable {
    let id: UUID
    let name: String
  }

  @Environment(\.dismiss) private var dismiss
  @Environment(\.modelContext) private var context
  let session: WorkoutSession
  let routine: Routine?
  private let initialSessionOrder: [UUID]
  @State private var rows: [Row]
  @State private var saveError: String?

  init(session: WorkoutSession, routine: Routine?) {
    self.session = session
    self.routine = routine
    initialSessionOrder = session.exercises.sorted { $0.sortOrder < $1.sortOrder }.map(\.id)
    _rows = State(
      initialValue: session.exercises.sorted { $0.sortOrder < $1.sortOrder }.map {
        Row(id: $0.id, name: $0.exerciseName)
      })
  }

  var body: some View {
    List {
      Section {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
          HStack(spacing: 12) {
            Text("\(index + 1)")
              .font(.subheadline.monospacedDigit().weight(.semibold))
              .foregroundStyle(Theme.primaryAction)
              .frame(minWidth: 24)
            Text(row.name)
              .font(.body.weight(.medium))
              .lineLimit(2)
              .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
          }
          .padding(.vertical, 4)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(row.name)
          .accessibilityValue("Position \(index + 1) of \(rows.count)")
          .accessibilityIdentifier("reorder-exercise-\(row.name)")
        }
        .onMove { source, destination in
          rows.move(fromOffsets: source, toOffset: destination)
        }
      } header: {
        Text("\(rows.count) exercises · Drag handles to reorder")
          .textCase(nil)
      } footer: {
        Text("Saving makes this workout’s exercises and order the routine for future workouts.")
      }
    }
    .listStyle(.plain)
    .environment(\.editMode, .constant(.active))
    .navigationTitle("Reorder Exercises")
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(true)
    .toolbar(.hidden, for: .tabBar)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button("Cancel") { dismiss() }
          .accessibilityIdentifier("cancel-workout-reorder")
      }
      ToolbarItem(placement: .confirmationAction) {
        Button("Save", action: save)
          .fontWeight(.semibold)
          .accessibilityIdentifier("save-workout-reorder")
      }
    }
    .alert(
      "Couldn’t save exercise order",
      isPresented: Binding(
        get: { saveError != nil }, set: { if !$0 { saveError = nil } })
    ) {
      Button("OK") { saveError = nil }
    } message: {
      Text(saveError ?? "")
    }
  }

  private func save() {
    let order = rows.map(\.id)
    do {
      guard let routine else {
        throw NSError(
          domain: "WorkoutExerciseReorder", code: 1,
          userInfo: [
            NSLocalizedDescriptionKey:
              "This routine is no longer available. Reopen the workout before saving its order."
          ])
      }
      try session.saveExerciseOrder(
        order, to: routine, expectedSessionOrder: initialSessionOrder, in: context)
      dismiss()
    } catch {
      saveError = error.localizedDescription
    }
  }
}

struct AddExerciseToWorkoutSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.modelContext) private var context
  @Query(filter: #Predicate<Exercise> { $0.deletedAt == nil }, sort: \Exercise.name)
  private var exercises: [Exercise]
  @Bindable var session: WorkoutSession
  let routine: Routine?
  @State private var searchText = ""

  private var results: [Exercise] {
    guard !searchText.isEmpty else { return Array(exercises.prefix(80)) }
    return exercises.filter { $0.name.localizedStandardContains(searchText) }
      .prefix(100).map { $0 }
  }

  var body: some View {
    NavigationStack {
      List(results) { exercise in
        Button {
          if session.add(exercise) {
            _ = routine?.add(exercise)
            _ = saveAndRefreshProgressWidget(context)
            dismiss()
          }
        } label: {
          HStack(spacing: 12) {
            ExerciseArtwork(exercise: exercise)
              .frame(width: 48, height: 48)
              .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
              Text(exercise.name).foregroundStyle(Theme.coachPrimaryText)
              Text("\(exercise.primaryMuscle.capitalized) · \(exercise.unit.title)")
                .font(.caption).foregroundStyle(Theme.coachSecondary)
            }
            Spacer()
            if session.contains(exercise) {
              Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
            }
          }
        }
        .disabled(session.contains(exercise))
      }
      .searchable(text: $searchText, prompt: "Exercise name")
      .navigationTitle("Add Exercise")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
      }
    }
  }
}

struct ActiveExerciseCard: View {
  @Environment(\.modelContext) private var context
  @Environment(\.scheduleWorkoutSave) private var scheduleWorkoutSave
  @Bindable var exercise: ExerciseLog
  let valueBaselines: [String: ExerciseValueBaseline]
  let catalogExercise: Exercise?
  let visiblePeople: [String]
  let colors: [String: String]
  let position: Int
  let total: Int
  let isCurrentExercise: Bool
  let usesSinglePersonHorizontalLayout: Bool
  let onAdvance: () -> Void
  let onOpenExercise: () -> Void
  let onStartExerciseTimer: (Int) -> Void
  let onCompleteOneSet: () -> Void
  let isExerciseTimerStarting: Bool
  let isExerciseTimerRunning: Bool
  let onSetCompleted: () -> Void
  @State private var showingImages = false
  @State private var showingHistory = false
  @State private var lastSetEditorParticipant: ParticipantLog?
  @State private var isShowingDumbbellTotal = false

  private var isShowingSideTotalReps: Binding<Bool> {
    Binding(
      get: { catalogExercise?.sideTotalRepsReminderShowsTotal ?? true },
      set: { newValue in
        guard let catalogExercise else { return }
        catalogExercise.sideTotalRepsReminderShowsTotal = newValue
        try? context.save()
      })
  }

  private var visibleLogs: [ParticipantLog] {
    visiblePeople.compactMap { name in
      exercise.participants.first {
        $0.participantName.caseInsensitiveCompare(name) == .orderedSame
      }
    }
  }

  private var setCount: Int {
    visibleLogs.map(\.sets.count).max() ?? 0
  }

  private var nextTimedTargets: [Int] {
    visibleLogs.compactMap { participant in
      guard let set = participant.nextSetToComplete
      else { return nil }
      return set.target(for: exercise.unit)
    }
  }

  private var timerTargetSeconds: Int? {
    guard let target = nextTimedTargets.first, target > 0,
      nextTimedTargets.allSatisfy({ $0 == target })
    else { return nil }
    return target * (exercise.unit == .minutes ? 60 : 1)
  }

  private var hasDifferentTimedTargets: Bool {
    Set(nextTimedTargets).count > 1
  }

  private var participantSetStatuses: [String] {
    visibleLogs.compactMap { setStatus(for: $0) }
  }

  private var usesTwoPersonParticipantColumns: Bool {
    visibleLogs.count == 2
  }

  private var repGuidance: String? {
    guard exercise.unit.usesReps else { return nil }
    if exercise.hasSideTotalRepsReminder {
      return
        "Reps are entered as a total for both sides. Tap the reminder to see the per-side split."
    }
    guard exercise.repCountingMode == .perSide else { return nil }
    return exercise.repCountingMode.explanation
  }

  private var exerciseNote: String? {
    let masterNote = catalogExercise?.note?.trimmingCharacters(in: .whitespacesAndNewlines)
    if let masterNote, !masterNote.isEmpty { return masterNote }
    let workoutNote = exercise.notes?.trimmingCharacters(in: .whitespacesAndNewlines)
    return workoutNote?.isEmpty == false ? workoutNote : nil
  }

  var body: some View {
    VStack(spacing: 12) {
      HStack(alignment: .top, spacing: 10) {
        if let catalogExercise, !catalogExercise.imageURLs.isEmpty {
          Button {
            showingImages = true
          } label: {
            ExerciseArtwork(exercise: catalogExercise)
              .frame(width: 54, height: 46)
              .background(Color.secondary.opacity(0.08))
              .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier("exercise-images-\(exercise.exerciseName)")
        }
        VStack(alignment: .leading, spacing: 3) {
          Button(action: onOpenExercise) {
            Text(exercise.exerciseName)
              .font(.title3.bold())
              .lineLimit(2)
              .fixedSize(horizontal: false, vertical: true)
              .foregroundStyle(Theme.coachPrimaryText)
          }
          .buttonStyle(.plain)
          .disabled(catalogExercise == nil)
          .accessibilityIdentifier("exercise-details-\(exercise.exerciseName)")
          .accessibilityHint("Opens exercise details")
          Text("\(position) of \(total) · \(exercise.unit.title)")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.coachSecondary)
          if let exerciseNote {
            Text(exerciseNote)
              .font(.caption2)
              .foregroundStyle(Theme.coachSecondary)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityIdentifier("exercise-note-\(exercise.exerciseName)")
          }
          if let repGuidance {
            Text(repGuidance)
              .font(.caption2)
              .foregroundStyle(Theme.coachSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        Spacer(minLength: 4)
        Button {
          showingHistory = true
        } label: {
          Image(systemName: "chart.xyaxis.line")
            .font(.headline)
            .foregroundStyle(.blue)
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("exercise-history-\(exercise.exerciseName)")
        .accessibilityLabel("Show group history for \(exercise.exerciseName)")
      }

      if usesSinglePersonHorizontalLayout, let participant = visibleLogs.first {
        singlePersonMeasurementControls(for: participant)
        if exercise.hasDumbbellArmTotalReminder {
          armTotalLoadReminder(for: participant, columnWidth: nil)
            .frame(maxWidth: .infinity)
        }

        Divider()

        SinglePersonSetCompletionGrid(
          participant: participant,
          unit: exercise.unit,
          repCountingMode: exercise.repCountingMode,
          exerciseName: exercise.exerciseName,
          colorHex: colors[participant.participantName] ?? "FF5A45",
          setsPerRow: 8,
          onCustomizeLastSet: { lastSetEditorParticipant = participant },
          onResetLastSet: { resetLastSet(for: participant) },
          onSkipLastSets: { skipLastSets($0, for: participant) },
          onRestoreSkippedSets: { restoreSkippedSets(for: participant) },
          onSetCompleted: onSetCompleted
        )
        .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        if exercise.unit.usesMeasurement {
          participantLoadControls
          if exercise.hasDumbbellArmTotalReminder {
            participantArmTotalReminders
          }
          Divider()
        }

        HStack(alignment: .top, spacing: usesTwoPersonParticipantColumns ? 0 : 6) {
          if usesTwoPersonParticipantColumns {
            ForEach(visibleLogs) { participant in
              Spacer(minLength: 0)
              participantExerciseControl(for: participant)
            }
            Spacer(minLength: 0)
          } else {
            ForEach(visibleLogs) { participant in
              participantExerciseControl(for: participant)
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      Divider()

      if exercise.unit == .seconds || exercise.unit == .minutes {
        if isExerciseTimerRunning {
          Label("Exercise timer running", systemImage: "timer")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.blue)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if isExerciseTimerStarting {
          Label("Exercise timer starting", systemImage: "timer")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.blue)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if let duration = timerTargetSeconds {
          Button {
            onStartExerciseTimer(duration)
          } label: {
            Label("Start \(duration.timerDurationLabel) timer", systemImage: "timer")
              .font(.subheadline.weight(.semibold))
              .frame(maxWidth: .infinity, alignment: .center)
              .contentShape(Rectangle())
          }
          .buttonStyle(.bordered)
          .tint(.blue)
          .accessibilityIdentifier("start-exercise-timer-\(exercise.exerciseName)")
          .accessibilityHint("Starts a countdown for the next timed set")
        } else if hasDifferentTimedTargets {
          Text("Participants have different timed targets")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.coachSecondary)
            .accessibilityIdentifier("exercise-timer-target-conflict")
        }
      }

      setCountControls
    }
    .padding(12)
    .background(
      Theme.coachCard,
      in: RoundedRectangle(cornerRadius: 20, style: .continuous)
    )
    .overlay {
      if isCurrentExercise {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
          .strokeBorder(Theme.activeExerciseOutline, lineWidth: 1)
      }
    }
    .onAppear(perform: equalizeSetCounts)
    .onChange(of: visiblePeople) { _, _ in equalizeSetCounts() }
    .sheet(isPresented: $showingImages) {
      if let catalogExercise { ExerciseImageSheet(exercise: catalogExercise) }
    }
    .sheet(isPresented: $showingHistory) {
      ExerciseGroupHistoryView(
        exerciseID: exercise.exerciseID,
        exerciseName: exercise.exerciseName,
        people: visiblePeople,
        colors: colors,
        unit: exercise.unit,
        repCountingMode: exercise.repCountingMode)
    }
    .sheet(item: $lastSetEditorParticipant) { participant in
      if let lastSet = participant.orderedSets.last(where: { !$0.isSkipped }) {
        LastSetEditorSheet(
          exerciseName: exercise.exerciseName,
          unit: exercise.unit,
          repCountingMode: exercise.repCountingMode,
          baseReps: baseReps(for: participant),
          set: lastSet)
      }
    }
  }

  private var participantLoadControls: some View {
    HStack(alignment: .top, spacing: usesTwoPersonParticipantColumns ? 0 : 6) {
      if usesTwoPersonParticipantColumns {
        ForEach(visibleLogs) { participant in
          Spacer(minLength: 0)
          participantLoadControl(for: participant)
        }
        Spacer(minLength: 0)
      } else {
        ForEach(visibleLogs) { participant in
          participantLoadControl(for: participant)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var participantArmTotalReminders: some View {
    HStack(alignment: .top, spacing: usesTwoPersonParticipantColumns ? 0 : 6) {
      if usesTwoPersonParticipantColumns {
        ForEach(visibleLogs) { participant in
          Spacer(minLength: 0)
          armTotalLoadReminder(for: participant)
            .frame(width: activeWorkoutParticipantColumnWidth)
        }
        Spacer(minLength: 0)
      } else {
        ForEach(visibleLogs) { participant in
          armTotalLoadReminder(for: participant)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func armTotalLoadReminder(
    for participant: ParticipantLog,
    columnWidth: CGFloat? = activeWorkoutParticipantColumnWidth
  ) -> some View {
    let participantColor = colors[participant.participantName] ?? "FF5A45"
    let isShowingTotal = isShowingDumbbellTotal
    let entry = participant.measurement
    let shownLoad = isShowingTotal ? entry : entry / 2
    let shownLabel = isShowingTotal ? "TOTAL BOTH ARMS" : "PER ARM"
    let nextModeHint = isShowingTotal ? "Tap for per arm" : "Tap for both arms total"
    let load = "\(shownLoad.tidy) \(exercise.unit.label)"
    let valueDescription =
      isShowingTotal
      ? "\(entry.tidy) \(exercise.unit.label) total for both arms"
      : "\((entry / 2).tidy) \(exercise.unit.label) per arm"

    return ExerciseReminderCallout(
      value: load,
      title: shownLabel,
      nextModeHint: nextModeHint,
      accessibilityLabel: valueDescription,
      colorHex: participantColor,
      identifier: "arm-total-load-reminder-\(participant.participantName)",
      columnWidth: columnWidth,
      action: { isShowingDumbbellTotal.toggle() })
  }

  private func participantLoadControl(for participant: ParticipantLog) -> some View {
    let baseline = valueBaselines[participant.participantName.lowercased()]
    let isValueChanged =
      exercise.unit.isWeight
      && baseline?.unit == exercise.unit
      && baseline.map { abs($0.measurement - participant.measurement) > 0.000_001 } == true
    return MeasurementStepper(
      participant: participant,
      unit: exercise.unit,
      colorHex: colors[participant.participantName] ?? "FF5A45",
      isValueChanged: isValueChanged
    )
    .fixedSize(horizontal: false, vertical: true)
    .frame(width: activeWorkoutParticipantColumnWidth)
  }

  private func participantExerciseControl(
    for participant: ParticipantLog,
    showsSetCompletions: Bool = true,
    showsSetOptions: Bool = true
  ) -> some View {
    ParticipantExerciseCell(
      participant: participant,
      unit: exercise.unit,
      repCountingMode: exercise.repCountingMode,
      showsSideTotalRepsReminder: exercise.hasSideTotalRepsReminder,
      isShowingTotalReps: isShowingSideTotalReps,
      previousValues: valueBaselines[participant.participantName.lowercased()],
      exerciseName: exercise.exerciseName,
      colorHex: colors[participant.participantName] ?? "FF5A45",
      onCustomizeLastSet: { lastSetEditorParticipant = participant },
      onResetLastSet: { resetLastSet(for: participant) },
      onSkipLastSets: { skipLastSets($0, for: participant) },
      onRestoreSkippedSets: { restoreSkippedSets(for: participant) },
      reservedSetStatuses: participantSetStatuses,
      showsSetCompletions: showsSetCompletions,
      showsSetOptions: showsSetOptions,
      onSetCompleted: onSetCompleted
    )
    .frame(width: activeWorkoutParticipantColumnWidth)
  }

  private func singlePersonMeasurementControls(for participant: ParticipantLog) -> some View {
    HStack(alignment: .top, spacing: 12) {
      if exercise.unit.usesMeasurement { participantLoadControl(for: participant) }
      participantExerciseControl(
        for: participant,
        showsSetCompletions: false,
        showsSetOptions: false
      )
      .padding(.top, 4)
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private var setCountControls: some View {
    if usesSinglePersonHorizontalLayout {
      HStack(spacing: 10) {
        sharedSetButtons
        Spacer(minLength: 0)
        nextExerciseButton
      }
    } else {
      ZStack {
        sharedSetButtons

        HStack {
          Spacer(minLength: 0)
          nextExerciseButton
        }
      }
    }
  }

  private var sharedSetButtons: some View {
    HStack(spacing: 10) {
      Button(action: removeLastSetForEveryone) {
        Image(systemName: "minus")
          .font(.caption.weight(.bold))
          .foregroundStyle(Theme.workoutAdjustmentForeground)
          .frame(width: 30, height: 30)
          .background(Theme.workoutAdjustmentBackground, in: Circle())
          .opacity(setCount > 1 ? 1 : 0.45)
      }
      .buttonStyle(.plain)
      .disabled(setCount <= 1)
      .accessibilityIdentifier("remove-shared-set")
      .accessibilityLabel("Remove set")

      Button(action: onCompleteOneSet) {
        Label("1 set", systemImage: "checkmark")
          .font(.caption.weight(.bold))
          .foregroundStyle(Theme.primaryActionForeground)
          .padding(.horizontal, 10)
          .frame(height: 30)
          .background(Theme.primaryAction, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("complete-one-set")
      .accessibilityLabel("Complete one set for everyone")

      Button(action: addSetForEveryone) {
        Image(systemName: "plus")
          .font(.caption.weight(.bold))
          .foregroundStyle(Theme.workoutAdjustmentForeground)
          .frame(width: 30, height: 30)
          .background(Theme.workoutAdjustmentBackground, in: Circle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("add-shared-set")
      .accessibilityLabel("Add set")
    }
  }

  private var nextExerciseButton: some View {
    let canAdvance = position < total

    return Button(action: onAdvance) {
      Image(systemName: "arrow.down")
        .font(.title3.weight(.semibold))
        .foregroundStyle(
          canAdvance ? Theme.primaryActionForeground : Theme.coachSecondary.opacity(0.5)
        )
        .frame(width: 36, height: 36)
        .background(
          canAdvance ? Theme.primaryAction : Theme.coachInset,
          in: Circle()
        )
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .disabled(!canAdvance)
    .opacity(canAdvance ? 1 : 0.45)
    .accessibilityLabel("Next exercise")
    .accessibilityIdentifier("next-exercise-\(exercise.exerciseName)")
  }

  private func addSetForEveryone() {
    withAnimation(.snappy) {
      for participant in exercise.participants {
        let ordered = participant.orderedSets
        let base = baseReps(for: participant)
        let lastOverride = lastSetOverride(for: participant)
        if lastOverride != nil, let last = ordered.last {
          last.setTarget(base, unit: exercise.unit)
        }
        let set = WorkoutSet(
          sortOrder: participant.sets.count,
          reps: lastOverride ?? base)
        participant.sets.append(set)
      }
    }
    scheduleWorkoutSave()
  }

  private func removeLastSetForEveryone() {
    guard setCount > 1 else { return }
    withAnimation(.snappy) {
      for participant in exercise.participants {
        let ordered = participant.orderedSets
        guard let removed = ordered.last, ordered.count > 1 else { continue }
        participant.sets = Array(ordered.dropLast())
        context.delete(removed)
        for (newIndex, set) in participant.orderedSets.enumerated() {
          set.sortOrder = newIndex
        }
      }
      equalizeSetCounts()
    }
    scheduleWorkoutSave()
  }

  private func equalizeSetCounts() {
    let targetCount = exercise.participants.map(\.sets.count).max() ?? 0
    guard targetCount > 0 else { return }
    var changed = false
    for participant in exercise.participants where participant.sets.count < targetCount {
      let reps = baseReps(for: participant)
      while participant.sets.count < targetCount {
        participant.sets.append(
          WorkoutSet(sortOrder: participant.sets.count, reps: reps)
        )
        changed = true
      }
    }
    if changed { scheduleWorkoutSave() }
  }

  private func baseReps(for participant: ParticipantLog) -> Int {
    let activeSets = participant.orderedSets.filter { !$0.isSkipped }
    return activeSets.dropLast().first?.target(for: exercise.unit)
      ?? activeSets.first?.target(for: exercise.unit)
      ?? participant.orderedSets.first?.target(for: exercise.unit)
      ?? exercise.defaultTarget
  }

  private func lastSetOverride(for participant: ParticipantLog) -> Int? {
    let activeSets = participant.orderedSets.filter { !$0.isSkipped }
    guard activeSets.count > 1, let last = activeSets.last else {
      return nil
    }
    let base = baseReps(for: participant)
    return last.target(for: exercise.unit) == base ? nil : last.target(for: exercise.unit)
  }

  private func resetLastSet(for participant: ParticipantLog) {
    guard let last = participant.orderedSets.last(where: { !$0.isSkipped }) else { return }
    last.setTarget(baseReps(for: participant), unit: exercise.unit)
    scheduleWorkoutSave()
  }

  private func skipLastSets(_ count: Int, for participant: ParticipantLog) {
    let activeSets = participant.orderedSets.filter { !$0.isSkipped }
    guard activeSets.count > count else { return }
    for set in activeSets.suffix(count) {
      set.isSkipped = true
      set.isCompleted = false
      set.completedAt = nil
      set.isLeftCompleted = false
      set.isRightCompleted = false
    }
    scheduleWorkoutSave()
  }

  private func restoreSkippedSets(for participant: ParticipantLog) {
    for set in participant.orderedSets where set.isSkipped {
      set.isSkipped = false
    }
    scheduleWorkoutSave()
  }

  private func setStatus(for participant: ParticipantLog) -> String? {
    var status: [String] = []
    if let lastSetOverride = lastSetOverride(for: participant) {
      status.append("Last set: \(lastSetOverride) \(exercise.targetLabel)")
    }
    let skippedSetCount = participant.orderedSets.filter(\.isSkipped).count
    if skippedSetCount > 0 {
      status.append(
        skippedSetCount == 1
          ? "Last set skipped"
          : "Last \(skippedSetCount) sets skipped")
    }
    return status.isEmpty ? nil : status.joined(separator: " · ")
  }
}

private struct ExerciseReminderCallout: View {
  let value: String
  let title: String
  let nextModeHint: String
  let accessibilityLabel: String
  let colorHex: String
  let identifier: String
  var columnWidth: CGFloat? = nil
  let action: () -> Void

  var body: some View {
    let color = Color(hex: colorHex)
    Button(action: action) {
      VStack(spacing: 4) {
        Text(value)
          .font(.system(size: 13, weight: .bold, design: .rounded))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        Text(title)
          .font(.system(size: 8, weight: .heavy))
          .tracking(0.45)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        Text(nextModeHint.uppercased())
          .font(.system(size: 8, weight: .semibold))
          .tracking(0.25)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
      }
      .foregroundStyle(color)
      .frame(maxWidth: .infinity)
      .padding(.horizontal, 5)
      .padding(.vertical, 8)
      .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .strokeBorder(color.opacity(0.18), lineWidth: 1)
      }
    }
    .buttonStyle(.plain)
    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    .accessibilityElement(children: .combine)
    .accessibilityLabel(accessibilityLabel)
    .accessibilityHint("\(nextModeHint); this only changes the reminder")
    .accessibilityIdentifier(identifier)
    .frame(width: columnWidth)
  }
}

struct ParticipantExerciseCell: View {
  @Environment(\.modelContext) private var context
  @Bindable var participant: ParticipantLog
  var unit: TrackingUnit = .repetitions
  var repCountingMode: RepCountingMode = .standard
  var showsSideTotalRepsReminder = false
  @Binding var isShowingTotalReps: Bool
  var previousValues: ExerciseValueBaseline? = nil
  let exerciseName: String
  let colorHex: String
  let onCustomizeLastSet: () -> Void
  let onResetLastSet: () -> Void
  let onSkipLastSets: (Int) -> Void
  let onRestoreSkippedSets: () -> Void
  let reservedSetStatuses: [String]
  let showsSetCompletions: Bool
  let showsSetOptions: Bool
  let onSetCompleted: () -> Void

  private var orderedSets: [WorkoutSet] { participant.orderedSets }

  private var activeSets: [WorkoutSet] {
    orderedSets.filter { !$0.isSkipped }
  }

  private var skippedSetCount: Int {
    orderedSets.filter(\.isSkipped).count
  }

  private var baseReps: Int {
    activeSets.dropLast().first?.target(for: unit)
      ?? activeSets.first?.target(for: unit)
      ?? orderedSets.first?.target(for: unit)
      ?? WorkoutPreferences.defaultReps
  }

  private var lastSetOverride: Int? {
    guard activeSets.count > 1, let last = activeSets.last, last.target(for: unit) != baseReps
    else {
      return nil
    }
    return last.target(for: unit)
  }

  private var isBaseRepsChanged: Bool {
    guard unit.usesReps, let previousValues, previousValues.unit.usesReps,
      let previousBaseReps = previousValues.setTargets.first
    else { return false }
    return previousBaseReps != baseReps
  }

  var body: some View {
    VStack(spacing: 6) {
      VStack(spacing: 0) {
        CompactRepsControl(
          participant: participant,
          unit: unit,
          repCountingMode: repCountingMode,
          showsTotalRepsLabel: showsSideTotalRepsReminder,
          baseReps: baseReps,
          colorHex: colorHex,
          isValueChanged: isBaseRepsChanged
        )
        .frame(maxWidth: .infinity)

        if showsSideTotalRepsReminder {
          sideTotalRepsReminder
            .padding(.horizontal, 3)
        }

        if showsSetOptions {
          HStack(spacing: 0) {
            Spacer(minLength: 0)
            ParticipantSetOptionsMenu(
              participant: participant,
              unit: unit,
              repCountingMode: repCountingMode,
              baseReps: baseReps,
              colorHex: colorHex,
              onCustomizeLastSet: onCustomizeLastSet,
              onResetLastSet: onResetLastSet,
              onSkipLastSets: onSkipLastSets,
              onRestoreSkippedSets: onRestoreSkippedSets)
          }
          .frame(height: 36)
        }
      }

      if !reservedSetStatuses.isEmpty {
        ZStack(alignment: .top) {
          ForEach(Array(reservedSetStatuses.enumerated()), id: \.offset) { indexedStatus in
            setStatusText(indexedStatus.element)
              .hidden()
              .accessibilityHidden(true)
          }
          if let setStatus {
            setStatusText(setStatus)
          }
        }
        .frame(maxWidth: .infinity, alignment: .top)
      }

      if showsSetCompletions {
        ParticipantSetCompletionGrid(
          participant: participant,
          exerciseName: exerciseName,
          colorHex: colorHex,
          setsPerRow: 2,
          onSetCompleted: onSetCompleted)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private var setStatus: String? {
    var status: [String] = []
    if let lastSetOverride {
      status.append(
        "Last set: \(lastSetOverride) \(unit.targetLabel(repCountingMode: repCountingMode))")
    }
    if skippedSetCount > 0 {
      status.append(
        skippedSetCount == 1
          ? "Last set skipped"
          : "Last \(skippedSetCount) sets skipped")
    }
    return status.isEmpty ? nil : status.joined(separator: " · ")
  }

  private var sideTotalRepsReminder: some View {
    let count = baseReps
    let lowerSideCount = count / 2
    let upperSideCount = (count + 1) / 2
    let eachSideValue =
      lowerSideCount == upperSideCount
      ? "\(lowerSideCount) reps"
      : "\(lowerSideCount)–\(upperSideCount) reps"
    let totalValue = "\(count) total \(count == 1 ? "rep" : "reps")"
    let title = isShowingTotalReps ? "BOTH SIDES" : "EACH SIDE"
    let nextModeHint = isShowingTotalReps ? "Tap for per-side split" : "Tap for total reps"
    let description =
      isShowingTotalReps
      ? "\(totalValue), both sides"
      : "\(eachSideValue) each side, \(totalValue) total"

    return ExerciseReminderCallout(
      value: isShowingTotalReps ? totalValue : eachSideValue,
      title: title,
      nextModeHint: nextModeHint,
      accessibilityLabel: description,
      colorHex: colorHex,
      identifier: "side-total-reps-reminder-\(participant.participantName)",
      action: { isShowingTotalReps.toggle() })
  }

  private func setStatusText(_ status: String) -> some View {
    Text(status)
      .font(.caption2.weight(.semibold))
      .foregroundStyle(Color(hex: colorHex))
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity)
  }
}

struct ParticipantSetOptionsMenu: View {
  @Bindable var participant: ParticipantLog
  var unit: TrackingUnit = .repetitions
  var repCountingMode: RepCountingMode = .standard
  let baseReps: Int
  let colorHex: String
  let onCustomizeLastSet: () -> Void
  let onResetLastSet: () -> Void
  let onSkipLastSets: (Int) -> Void
  let onRestoreSkippedSets: () -> Void

  private var activeSets: [WorkoutSet] {
    participant.orderedSets.filter { !$0.isSkipped }
  }

  private var skippedSetCount: Int {
    participant.orderedSets.filter(\.isSkipped).count
  }

  private var lastSetOverride: Int? {
    guard activeSets.count > 1, let last = activeSets.last, last.target(for: unit) != baseReps
    else {
      return nil
    }
    return last.target(for: unit)
  }

  var body: some View {
    Menu {
      if activeSets.count >= 2 {
        Button("Customize Last Set…", systemImage: "slider.horizontal.3") {
          onCustomizeLastSet()
        }
        Button("Skip Last Set", systemImage: "forward.end") {
          onSkipLastSets(1)
        }
      }
      if activeSets.count >= 3 {
        Button("Skip Last Two Sets", systemImage: "forward.end.fill") {
          onSkipLastSets(2)
        }
      }
      if lastSetOverride != nil {
        Button("Reset Last Set to \(baseReps)", systemImage: "arrow.uturn.backward") {
          onResetLastSet()
        }
      }
      if skippedSetCount > 0 {
        Button("Restore Skipped Sets", systemImage: "arrow.uturn.backward.circle") {
          onRestoreSkippedSets()
        }
      }
    } label: {
      Image(systemName: "ellipsis")
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(Color(hex: colorHex))
        .frame(width: 30, height: 30)
        .overlay {
          Circle()
            .stroke(Color(hex: colorHex), lineWidth: 1.5)
        }
        .frame(width: 36, height: 36)
        .contentShape(Rectangle())
    }
    .menuStyle(.borderlessButton)
    .disabled(activeSets.count < 2 && skippedSetCount == 0)
    .accessibilityLabel(
      lastSetOverride == nil
        ? "Customize set options"
        : "Last set is \(lastSetOverride!) \(unit.targetLabel(repCountingMode: repCountingMode))"
    )
    .accessibilityIdentifier("last-set-menu-\(participant.participantName)")
  }
}

struct SinglePersonSetCompletionGrid: View {
  @Bindable var participant: ParticipantLog
  var unit: TrackingUnit = .repetitions
  var repCountingMode: RepCountingMode = .standard
  let exerciseName: String
  let colorHex: String
  let setsPerRow: Int
  let onCustomizeLastSet: () -> Void
  let onResetLastSet: () -> Void
  let onSkipLastSets: (Int) -> Void
  let onRestoreSkippedSets: () -> Void
  let onSetCompleted: () -> Void

  private var activeSets: [WorkoutSet] {
    participant.orderedSets.filter { !$0.isSkipped }
  }

  private var baseReps: Int {
    activeSets.dropLast().first?.target(for: unit)
      ?? activeSets.first?.target(for: unit)
      ?? participant.orderedSets.first?.target(for: unit)
      ?? WorkoutPreferences.defaultReps
  }

  private var itemRows: [[Int]] {
    let itemIndices = Array(0...activeSets.count)
    return stride(from: 0, to: itemIndices.count, by: setsPerRow).map { start in
      Array(itemIndices[start..<min(start + setsPerRow, itemIndices.count)])
    }
  }

  var body: some View {
    let sets = activeSets
    let rows = itemRows
    let enabled = participant.completionToggleAvailability
    let activeSetID = participant.activeSet?.id
    VStack(alignment: .leading, spacing: 4) {
      ForEach(rows.indices, id: \.self) { rowIndex in
        HStack(spacing: 4) {
          ForEach(rows[rowIndex], id: \.self) { itemIndex in
            if itemIndex < sets.count {
              SetCompletionButton(
                set: sets[itemIndex],
                participant: participant,
                exerciseName: exerciseName,
                setNumber: itemIndex + 1,
                colorHex: colorHex,
                size: 36,
                onSetCompleted: onSetCompleted,
                isActive: sets[itemIndex].id == activeSetID,
                completionIsEnabled: enabled[sets[itemIndex].id] ?? false)
            } else {
              ParticipantSetOptionsMenu(
                participant: participant,
                unit: unit,
                repCountingMode: repCountingMode,
                baseReps: baseReps,
                colorHex: colorHex,
                onCustomizeLastSet: onCustomizeLastSet,
                onResetLastSet: onResetLastSet,
                onSkipLastSets: onSkipLastSets,
                onRestoreSkippedSets: onRestoreSkippedSets)
            }
          }
        }
      }
    }
  }
}

struct ParticipantSetCompletionGrid: View {
  @Bindable var participant: ParticipantLog
  let exerciseName: String
  let colorHex: String
  let setsPerRow: Int
  let onSetCompleted: () -> Void

  private var activeSets: [WorkoutSet] {
    participant.orderedSets.filter { !$0.isSkipped }
  }

  private var completionRows: [[(offset: Int, element: WorkoutSet)]] {
    let indexedSets = Array(activeSets.enumerated())
    guard !indexedSets.isEmpty else { return [] }
    return stride(from: 0, to: indexedSets.count, by: setsPerRow).map { start in
      Array(indexedSets[start..<min(start + setsPerRow, indexedSets.count)])
    }
  }

  var body: some View {
    let rows = completionRows
    let enabled = participant.completionToggleAvailability
    let activeSetID = participant.activeSet?.id
    VStack(alignment: .leading, spacing: 4) {
      ForEach(rows.indices, id: \.self) { rowIndex in
        HStack(spacing: 4) {
          ForEach(rows[rowIndex], id: \.element.id) { indexedSet in
            SetCompletionButton(
              set: indexedSet.element,
              participant: participant,
              exerciseName: exerciseName,
              setNumber: indexedSet.offset + 1,
              colorHex: colorHex,
              size: 36,
              onSetCompleted: onSetCompleted,
              isActive: indexedSet.element.id == activeSetID,
              completionIsEnabled: enabled[indexedSet.element.id] ?? false)
          }
        }
      }
    }
  }
}

private struct SetBorderHitShape: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
    path.addRoundedRect(
      in: rect.insetBy(dx: 5, dy: 5), cornerSize: CGSize(width: 4, height: 4))
    return path
  }
}

struct SetCompletionButton: View {
  @Environment(\.modelContext) private var context
  @Environment(\.scheduleWorkoutSave) private var scheduleWorkoutSave
  @Bindable var set: WorkoutSet
  @Bindable var participant: ParticipantLog
  let exerciseName: String
  let setNumber: Int
  let colorHex: String
  let size: CGFloat
  let onSetCompleted: () -> Void
  let isActive: Bool
  var completionIsEnabled: Bool? = nil

  var body: some View {
    Button(action: toggleCompletion) {
      ZStack(alignment: .topTrailing) {
        let participantColor = Color(hex: colorHex)
        let canToggle = (completionIsEnabled ?? participant.canToggleCompletion(of: set))
        Text("\(setNumber)")
          .font(.system(size: 15, weight: .bold, design: .rounded))
          .foregroundStyle(
            set.isCompleted
              ? participantColor : participantColor.opacity(canToggle ? 0.85 : 0.35)
          )
          .frame(width: size - 4, height: size - 4)
          .background(
            participantColor.opacity(set.isCompleted ? 0.16 : (canToggle ? 0.07 : 0.03)),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
          )
          .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
              .stroke(
                participantColor.opacity(set.isCompleted ? 0.65 : (canToggle ? 0.4 : 0.14)),
                lineWidth: set.isCompleted ? 1.5 : 1)
          }

        if set.isCompleted {
          Image(systemName: "checkmark.circle.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(participantColor)
            .background(Theme.coachCard, in: Circle())
            .offset(x: 3, y: -3)
        }
      }
      .frame(width: size, height: size)
      .contentShape(Rectangle())
    }
    #if DEBUG
      .background {
        if WorkoutPerformanceProbe.enabled {
          CompletionRenderObserver(setID: set.id, completed: set.isCompleted)
        }
      }
    #endif
    .buttonStyle(.plain)
    // Completion is confirmation feedback: show the fill and badge immediately.
    // Parent layout changes can still animate without fading this confirmation.
    .transaction { $0.animation = nil }
    .disabled(!(completionIsEnabled ?? participant.canToggleCompletion(of: set)))
    .accessibilityIdentifier("participant-set-\(participant.participantName)-\(setNumber)")
    .accessibilityLabel(
      set.isCompleted
        ? "Remove completed \(exerciseName) set \(setNumber)"
        : "Complete \(exerciseName) set \(setNumber)"
    )
    .accessibilityValue(isActive ? "Active set" : "")
    .accessibilityAction(named: "Select set") {
      participant.selectSet(set)
      scheduleWorkoutSave()
    }
    .overlay {
      Button {
        participant.selectSet(set)
        scheduleWorkoutSave()
      } label: {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
          .strokeBorder(isActive ? Theme.activeExerciseOutline : .clear, lineWidth: 2)
          .contentShape(SetBorderHitShape(), eoFill: true)
      }
      .buttonStyle(.plain)
      .accessibilityHidden(true)
    }
  }

  private func toggleCompletion() {
    let wasCompleted = set.isCompleted
    #if DEBUG
      WorkoutPerformanceProbe.shared.begin("individual", completing: !wasCompleted)
      WorkoutPerformanceProbe.shared.expect(set)
      let mutationStart = CACurrentMediaTime()
    #endif
    participant.toggleCompletion(of: set).forEach(context.delete)
    #if DEBUG
      WorkoutPerformanceProbe.shared.recordPhase("mutation", since: mutationStart)
    #endif
    scheduleWorkoutSave()
    if !wasCompleted && set.isCompleted {
      onSetCompleted()
    }
    #if DEBUG
      WorkoutPerformanceProbe.shared.handlerFinished()
    #endif
  }
}

struct CompactRepsControl: View {
  @Environment(\.scheduleWorkoutSave) private var scheduleWorkoutSave
  @Bindable var participant: ParticipantLog
  var unit: TrackingUnit = .repetitions
  var repCountingMode: RepCountingMode = .standard
  var showsTotalRepsLabel = false
  let baseReps: Int
  let colorHex: String
  var isValueChanged = false
  @State private var text = ""
  @State private var isFocused = false

  var body: some View {
    VStack(spacing: 1) {
      HStack(spacing: 0) {
        stepButton("minus") { setBaseReps(baseReps - 1) }
        SelectAllTextField(
          text: $text,
          isFocused: $isFocused,
          keyboardType: .numberPad,
          textAlignment: .center,
          font: .monospacedDigitSystemFont(ofSize: 17, weight: .bold),
          accessibilityLabel:
            "Base \(showsTotalRepsLabel ? "total reps" : unit.targetLabel(repCountingMode: repCountingMode)) for \(participant.participantName)",
          adjustmentPolicy: .additive(step: 1),
          minimumValue: 1,
          textColor: isValueChanged ? UIColor(Theme.primaryAction) : nil,
          accessibilityHint: isValueChanged ? "Updated since last time" : nil,
          accessibilityIdentifier:
            "base-reps-value-\(participant.participantName)\(isValueChanged ? "-updated" : "")"
        )
        .frame(maxWidth: .infinity, minHeight: 36)
        .overlay(alignment: .bottom) {
          Rectangle()
            .fill(Color(hex: colorHex).opacity(0.38))
            .frame(height: 1)
            .padding(.horizontal, 4)
        }
        stepButton("plus") { setBaseReps(baseReps + 1) }
      }
      Text(
        unit.usesReps
          ? (showsTotalRepsLabel
            ? "Total reps"
            : (repCountingMode == .perSide ? "Reps/side" : (baseReps == 1 ? "Rep" : "Reps")))
          : unit.label
      )
      .font(.system(size: 8, weight: .bold))
      .foregroundStyle(Theme.coachSecondary)
    }
    .foregroundStyle(Color(hex: colorHex))
    .onAppear { text = "\(baseReps)" }
    .onChange(of: text) { _, newValue in
      guard let reps = Int(newValue), reps > 0 else { return }
      guard reps != baseReps else { return }
      applyBaseReps(reps, updateText: false)
    }
    .onChange(of: baseReps) { _, reps in
      if !isFocused { text = "\(reps)" }
    }
    .onChange(of: isFocused) { _, focused in
      if !focused, text.isEmpty { text = "\(baseReps)" }
    }
  }

  private func stepButton(_ systemName: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 11, weight: .bold))
        .frame(width: 30, height: 30)
        .background(Color(hex: colorHex).opacity(0.08), in: Circle())
        .overlay {
          Circle()
            .stroke(Color(hex: colorHex).opacity(0.75), lineWidth: 1.25)
        }
        .frame(width: 36, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(
      "base-reps-\(systemName)-\(participant.participantName)")
  }

  private func setBaseReps(_ value: Int) {
    applyBaseReps(value, updateText: true)
  }

  private func applyBaseReps(_ value: Int, updateText: Bool) {
    let reps = max(1, value)
    let sets = participant.orderedSets
    let activeSets = sets.filter { !$0.isSkipped }
    let lastActiveSetID = activeSets.count > 1 ? activeSets.last?.id : nil
    let preservesLastOverride =
      lastActiveSetID != nil && activeSets.last?.target(for: unit) != baseReps
    for (_, set) in sets.enumerated()
    where !preservesLastOverride || set.id != lastActiveSetID {
      set.setTarget(reps, unit: unit)
    }
    if updateText { text = "\(reps)" }
    scheduleWorkoutSave()
  }
}

struct LastSetEditorSheet: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scheduleWorkoutSave) private var scheduleWorkoutSave
  let exerciseName: String
  var unit: TrackingUnit = .repetitions
  var repCountingMode: RepCountingMode = .standard
  let baseReps: Int
  @Bindable var set: WorkoutSet
  @State private var text = ""
  @State private var isFocused = false

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 18) {
        VStack(alignment: .leading, spacing: 5) {
          Text("Last set \(unit.targetLabel(repCountingMode: repCountingMode))")
            .font(.headline)
          Text(
            "This overrides the base value of \(baseReps) \(unit.targetLabel(repCountingMode: repCountingMode)) for the final set only. It will be remembered next time."
          )
          .font(.subheadline)
          .foregroundStyle(Theme.coachSecondary)
        }

        HStack(spacing: 6) {
          Button {
            setReps(set.target(for: unit) - 1)
          } label: {
            Image(systemName: "minus")
              .frame(width: 44, height: 48)
          }
          .buttonStyle(.bordered)

          SelectAllTextField(
            text: $text,
            isFocused: $isFocused,
            keyboardType: .numberPad,
            textAlignment: .center,
            font: .monospacedDigitSystemFont(ofSize: 24, weight: .bold),
            accessibilityLabel:
              "Last set \(unit.targetLabel(repCountingMode: repCountingMode)) for \(exerciseName)",
            adjustmentPolicy: .additive(step: 1),
            minimumValue: 1
          )
          .frame(maxWidth: .infinity, minHeight: 52)
          .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.primaryAction).frame(height: 2)
          }

          Button {
            setReps(set.target(for: unit) + 1)
          } label: {
            Image(systemName: "plus")
              .frame(width: 44, height: 48)
          }
          .buttonStyle(.bordered)
        }

        Spacer()
      }
      .padding(20)
      .navigationTitle("Customize last set")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .onAppear { text = "\(set.target(for: unit))" }
      .onChange(of: text) { _, newValue in
        guard let reps = Int(newValue), reps > 0 else { return }
        setReps(reps, updateText: false)
      }
      .onChange(of: set.target(for: unit)) { _, reps in
        if !isFocused { text = "\(reps)" }
      }
      .onChange(of: isFocused) { _, focused in
        if !focused, text.isEmpty { text = "\(set.target(for: unit))" }
      }
    }
    .presentationDetents([.medium])
  }

  private func setReps(_ value: Int, updateText: Bool = true) {
    set.setTarget(max(1, value), unit: unit)
    if updateText { text = "\(set.target(for: unit))" }
    scheduleWorkoutSave()
  }
}

struct MeasurementStepper: View {
  @Environment(\.scheduleWorkoutSave) private var scheduleWorkoutSave
  @Bindable var participant: ParticipantLog
  let unit: TrackingUnit
  let colorHex: String
  var isValueChanged = false
  @State private var text = ""
  @State private var isFocused = false

  private var adjustmentPolicy: NumericAdjustmentPolicy {
    NumericAdjustmentPolicy.forWeight(unit: unit) ?? .additive(step: 1)
  }

  var body: some View {
    VStack(spacing: 1) {
      HStack(spacing: 0) {
        stepButton("minus") { adjust(direction: .decrease) }
        SelectAllTextField(
          text: $text,
          isFocused: $isFocused,
          keyboardType: .decimalPad,
          textAlignment: .center,
          font: .monospacedDigitSystemFont(ofSize: 16, weight: .bold),
          accessibilityLabel: "\(unit.title) for \(participant.participantName)",
          adjustmentPolicy: adjustmentPolicy,
          minimumValue: 0,
          textColor: isValueChanged ? UIColor(Theme.primaryAction) : nil,
          accessibilityHint: isValueChanged ? "Updated since last time" : nil,
          accessibilityIdentifier:
            "measurement-value-\(participant.participantName)\(isValueChanged ? "-updated" : "")",
          onCommit: commitMeasurement
        )
        .frame(maxWidth: .infinity, minHeight: 36)
        .overlay(alignment: .bottom) {
          Rectangle()
            .fill(Color(hex: colorHex).opacity(0.38))
            .frame(height: 1)
            .padding(.horizontal, 4)
        }
        stepButton("plus") { adjust(direction: .increase) }
      }
      .padding(.top, 4)
      Text(unit.label)
        .font(.system(size: 8, weight: .bold))
        .foregroundStyle(Theme.coachSecondary)
        .accessibilityIdentifier("measurement-unit-\(participant.participantName)")
    }
    .foregroundStyle(Color(hex: colorHex))
    .onAppear { text = participant.measurement.tidy }
    .onChange(of: isFocused) { _, focused in
      if !focused { commitMeasurement(text) }
    }
  }

  private func stepButton(_ systemName: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: systemName)
        .font(.system(size: 11, weight: .bold))
        .frame(width: 30, height: 30)
        .background(Color(hex: colorHex).opacity(0.08), in: Circle())
        .overlay {
          Circle()
            .stroke(Color(hex: colorHex).opacity(0.75), lineWidth: 1.25)
        }
        .frame(width: 36, height: 44)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(
      "measurement-\(systemName)-\(participant.participantName)")
  }

  private func adjust(direction: NumericAdjustmentDirection) {
    guard let value = Double(text.isEmpty ? participant.measurement.tidy : text),
      let adjusted = adjustmentPolicy.adjusted(value, direction: direction, minimum: 0)
    else { return }
    let adjustedText = numericText(adjusted)
    text = adjustedText
    commitMeasurement(adjustedText)
  }

  private func commitMeasurement(_ draft: String) {
    guard let value = Double(draft), value.isFinite, value >= 0 else {
      text = participant.measurement.tidy
      return
    }
    guard value != participant.measurement else { return }
    participant.measurement = value
    for set in participant.sets { set.measurement = nil }
    scheduleWorkoutSave()
  }
}

private struct ExerciseHistoryPoint: Identifiable {
  let id: String
  let exerciseKey: String
  let personName: String
  let date: Date
  let measurement: Double
  let volume: Double
  let reps: Int
  let value: Double
  let isPR: Bool
}

struct ExerciseGroupHistoryView: View {
  @Environment(\.dismiss) private var dismiss
  @Query(
    filter: #Predicate<WorkoutSession> { $0.deletedAt == nil },
    sort: \WorkoutSession.startedAt)
  private var sessions: [WorkoutSession]
  let exerciseID: UUID?
  let exerciseName: String
  let people: [String]
  let colors: [String: String]
  let unit: TrackingUnit
  var repCountingMode: RepCountingMode = .standard
  @State private var selectedPointID: String?

  private var usesWeightedPR: Bool {
    unit == .pounds || unit == .kilograms
  }

  private var points: [ExerciseHistoryPoint] {
    let achievements = PersonalRecords.achievements(in: sessions)
    return sessions.flatMap { session -> [ExerciseHistoryPoint] in
      guard
        let exercise = session.exercises.first(where: {
          if let exerciseID, let loggedExerciseID = $0.exerciseID {
            return exerciseID == loggedExerciseID
          }
          return $0.exerciseName.caseInsensitiveCompare(exerciseName) == .orderedSame
        })
      else { return [] }
      return people.compactMap { personName in
        guard
          let participant = exercise.participants.first(where: {
            $0.participantName.caseInsensitiveCompare(personName) == .orderedSame
          })
        else { return nil }
        let completed = participant.sets.filter { $0.isCompleted && !$0.isSkipped }
        guard !completed.isEmpty else { return nil }
        let selectedSet: WorkoutSet
        let volume =
          usesWeightedPR
          ? completed.reduce(0.0) {
            $0 + (PersonalRecords.value(for: $1, participant: participant, unit: unit) ?? 0)
          }
          : 0
        if usesWeightedPR {
          selectedSet =
            completed.max { lhs, rhs in
              (lhs.measurement ?? participant.measurement)
                < (rhs.measurement ?? participant.measurement)
            } ?? completed[0]
        } else {
          selectedSet =
            completed.max { $0.target(for: unit) < $1.target(for: unit) } ?? completed[0]
        }
        let measurement =
          usesWeightedPR
          ? (selectedSet.measurement ?? participant.measurement)
          : (completed.map { $0.measurement ?? participant.measurement }.max() ?? 0)
        let reps =
          usesWeightedPR
          ? selectedSet.target(for: unit)
          : (completed.map { $0.target(for: unit) }.max() ?? 0)
        let value =
          usesWeightedPR
          ? (PersonalRecords.value(for: selectedSet, participant: participant, unit: unit) ?? 0)
          : Double(reps)
        let exerciseKey = PersonalRecords.key(for: exercise)
        let isPR = achievements.contains {
          $0.sessionID == session.id
            && $0.exerciseKey == exerciseKey
            && $0.personName.caseInsensitiveCompare(personName) == .orderedSame
        }
        return ExerciseHistoryPoint(
          id: "\(session.id.uuidString)-\(personName.lowercased())",
          exerciseKey: exerciseKey,
          personName: personName,
          date: session.startedAt,
          measurement: measurement,
          volume: volume,
          reps: reps,
          value: value,
          isPR: isPR)
      }
    }
  }

  var body: some View {
    NavigationStack {
      Group {
        if points.isEmpty {
          EmptyStateView(
            symbol: "chart.xyaxis.line", title: "No completed sets yet",
            message: "Complete a set to start this exercise’s trend.")
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 24) {
              HStack(spacing: 12) {
                ForEach(people, id: \.self) { person in
                  Label {
                    Text(person).font(.caption.bold())
                  } icon: {
                    Circle()
                      .fill(Color(hex: colors[person] ?? "FF5A45"))
                      .frame(width: 9, height: 9)
                  }
                }
              }
              let personalRecordCount = points.filter(\.isPR).count
              if personalRecordCount > 0 {
                Label(
                  "\(personalRecordCount) personal record\(personalRecordCount == 1 ? "" : "s")",
                  systemImage: "trophy.fill"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.primaryAction)
              }
              if usesWeightedPR {
                historyChart(
                  title: "Weight (\(unit == .kilograms ? "kg" : "lb"))",
                  value: { $0.measurement },
                  identifier: "weight",
                  showsSelection: true)
                historyChart(
                  title: "Volume (\(unit == .kilograms ? "kg" : "lb") × reps)",
                  value: { $0.volume },
                  identifier: "volume",
                  showsPR: false)
              } else if unit.usesMeasurement {
                historyChart(
                  title: unit.title,
                  value: { $0.measurement })
                historyChart(
                  title: unit.usesReps
                    ? "Best \(unit.targetLabel(repCountingMode: repCountingMode))" : unit.title,
                  value: { Double($0.reps) })
              } else {
                historyChart(
                  title: unit.usesReps
                    ? "Best \(unit.targetLabel(repCountingMode: repCountingMode))" : unit.title,
                  value: { Double($0.reps) })
              }
            }
            .padding()
          }
        }
      }
      .navigationTitle(exerciseName)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func historyChart(
    title: String,
    value: @escaping (ExerciseHistoryPoint) -> Double,
    identifier: String? = nil,
    showsSelection: Bool = false,
    showsPR: Bool = true
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.headline)
      if showsSelection, let selectedPoint = points.first(where: { $0.id == selectedPointID }) {
        Text(
          "\(selectedPoint.date.formatted(.dateTime.month(.abbreviated).day().year())) · \(selectedPoint.measurement.tidy) \(unit == .kilograms ? "kg" : "lb") × \(selectedPoint.reps) reps · \(selectedPoint.personName)"
        )
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .accessibilityIdentifier("exercise-history-selected-point")
        .accessibilityLabel(
          "Selected point: \(selectedPoint.date.formatted(.dateTime.month(.abbreviated).day().year())), \(selectedPoint.measurement.tidy) \(unit == .kilograms ? "kilograms" : "pounds"), \(selectedPoint.reps) reps, \(selectedPoint.personName)"
        )
      }
      Chart {
        if showsSelection, let selectedPoint = points.first(where: { $0.id == selectedPointID }) {
          RuleMark(x: .value("Selected date", selectedPoint.date))
            .foregroundStyle(.secondary.opacity(0.55))
            .lineStyle(StrokeStyle(lineWidth: 1.25, dash: [3, 3]))
            .accessibilityLabel(
              "Selected date \(selectedPoint.date.formatted(.dateTime.month(.abbreviated).day().year()))"
            )
        }
        ForEach(points) { point in
          LineMark(
            x: .value("Date", point.date),
            y: .value(title, value(point)),
            series: .value("Person", point.personName)
          )
          .foregroundStyle(Color(hex: colors[point.personName] ?? "FF5A45"))
          .accessibilityLabel(
            "\(point.personName), \(point.measurement.tidy) \(unit == .kilograms ? "kilograms" : "pounds"), \(point.reps) reps"
          )
          .accessibilityValue("\(value(point).tidy) \(title)")
          PointMark(
            x: .value("Date", point.date),
            y: .value(title, value(point))
          )
          .foregroundStyle(Color(hex: colors[point.personName] ?? "FF5A45"))
          if point.isPR && showsPR {
            PointMark(
              x: .value("Date", point.date),
              y: .value(title, value(point))
            )
            .foregroundStyle(Theme.prYellow)
            .symbolSize(28)
            .annotation(position: .top, spacing: 2) {
              Image(systemName: "trophy.fill")
                .font(.caption2)
                .foregroundStyle(Theme.prYellow)
                .accessibilityLabel("Personal record")
            }
          }
        }
      }
      .frame(height: 150)
      .accessibilityIdentifier("exercise-history-chart-\(identifier ?? title)")
      .chartOverlay { proxy in
        if showsSelection {
          GeometryReader { geometry in
            Rectangle()
              .fill(.clear)
              .contentShape(Rectangle())
              .gesture(
                DragGesture(minimumDistance: 0).onChanged { drag in
                  guard let plotFrame = proxy.plotFrame else { return }
                  let plotRect = geometry[plotFrame]
                  let x = drag.location.x - plotRect.minX
                  let y = drag.location.y - plotRect.minY
                  guard proxy.value(atX: x, as: Date.self) != nil else { return }
                  let tappedY = proxy.value(atY: y, as: Double.self)
                  selectedPointID =
                    points.min(by: { lhs, rhs in
                      let leftDistance =
                        abs((proxy.position(forX: lhs.date) ?? 0) - x) * 1_000
                        + abs((proxy.position(forY: value(lhs)) ?? 0) - (tappedY ?? 0))
                      let rightDistance =
                        abs((proxy.position(forX: rhs.date) ?? 0) - x) * 1_000
                        + abs((proxy.position(forY: value(rhs)) ?? 0) - (tappedY ?? 0))
                      return leftDistance < rightDistance
                    })?.id
                })
          }
        }
      }
      .accessibilityLabel("\(title) history chart")
      .accessibilityHint(showsSelection ? "Tap near a plotted point to see its load and reps." : "")
    }
  }
}
