import Foundation
import SwiftData
import SwiftUI
import UIKit

enum WorkoutPreferences {
  static let defaultSetsKey = "defaultWorkoutSets"
  static let defaultRepsKey = "defaultWorkoutReps"
  static let restTimerNotificationsEnabledKey = "restTimerNotificationsEnabled"
  static let fallbackSets = 3
  static let fallbackReps = 8

  static var defaultSets: Int {
    let stored = UserDefaults.standard.integer(forKey: defaultSetsKey)
    return stored > 0 ? stored : fallbackSets
  }

  static var defaultReps: Int {
    let stored = UserDefaults.standard.integer(forKey: defaultRepsKey)
    return stored > 0 ? stored : fallbackReps
  }
}

enum FeaturePreferences {
  static let weeklyReportEnabledKey = "weeklyReportEnabled"
}

enum AppAppearance: String, CaseIterable, Identifiable {
  case system
  case light
  case dark

  static let storageKey = "appAppearance"
  static let defaultValue = AppAppearance.dark

  var id: String { rawValue }

  var title: String {
    switch self {
    case .system: "System"
    case .light: "Light"
    case .dark: "Dark"
    }
  }

  var colorScheme: ColorScheme? {
    switch self {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }
}

#if DEBUG
  enum DeveloperPreferences {
    static let activeWorkoutFrameMonitorEnabledKey = "activeWorkoutFrameMonitorEnabled"
    static let hideProgressCoachingSectionKey = "hideProgressCoachingSection"
  }
#endif

/// Personal-record calculations shared by the workout, history, and progress views.
///
/// A record is the highest completed set value for a person and exercise. Weighted
/// exercises use the set's recorded load multiplied by its reps; rep-, time-, and
/// distance-based exercises use their corresponding completed value. Exercise IDs are
/// preferred over names so renaming an exercise never breaks its history.
enum PersonalRecords {
  struct Achievement: Hashable, Identifiable {
    let id: String
    let sessionID: UUID
    let exerciseKey: String
    let setID: UUID
    let exerciseName: String
    let personName: String
    let personID: UUID?
    let value: Double
  }

  static func achievements(in sessions: [WorkoutSession]) -> [Achievement] {
    var bestByKey: [String: Double] = [:]
    var latestBySessionAndKey: [String: Achievement] = [:]
    let orderedSessions =
      sessions
      .filter { $0.deletedAt == nil }
      .sorted { lhs, rhs in
        if lhs.startedAt != rhs.startedAt { return lhs.startedAt < rhs.startedAt }
        return lhs.id.uuidString < rhs.id.uuidString
      }

    for session in orderedSessions {
      for exercise in session.exercises {
        let exerciseKey = key(for: exercise)
        for participant in exercise.participants
        where session.isParticipantActive(participant.participantName) {
          let personKey =
            participant.personID?.uuidString ?? participant.participantName.lowercased()
          let recordKey = "\(exerciseKey)|\(personKey)"
          for set in participant.sets where set.isCompleted && !set.isSkipped {
            guard let value = value(for: set, participant: participant, unit: exercise.unit),
              value > 0
            else {
              continue
            }
            guard value > (bestByKey[recordKey] ?? 0) else { continue }
            bestByKey[recordKey] = value
            let achievement = Achievement(
              id: "\(session.id.uuidString)-\(recordKey)",
              sessionID: session.id,
              exerciseKey: exerciseKey,
              setID: set.id,
              exerciseName: exercise.exerciseName,
              personName: participant.participantName,
              personID: participant.personID,
              value: value)
            // Keep one icon per person/exercise in a workout even if several sets
            // progressively improve the record.
            latestBySessionAndKey["\(session.id.uuidString)|\(recordKey)"] = achievement
          }
        }
      }
    }
    return latestBySessionAndKey.values.sorted { lhs, rhs in
      if lhs.sessionID != rhs.sessionID {
        return lhs.sessionID.uuidString < rhs.sessionID.uuidString
      }
      return lhs.id < rhs.id
    }
  }

  static func count(for session: WorkoutSession, in sessions: [WorkoutSession]) -> Int {
    achievements(in: sessions).filter { $0.sessionID == session.id }.count
  }

  static func counts(
    for person: PersonProfile, people: [PersonProfile], in sessions: [WorkoutSession]
  )
    -> [UUID: Int]
  {
    let mayUseLegacyName =
      people.filter {
        $0.name.caseInsensitiveCompare(person.name) == .orderedSame
      }.count == 1
    return Dictionary(
      grouping: achievements(in: sessions).filter { achievement in
        achievement.personID == person.id
          || (achievement.personID == nil && mayUseLegacyName
            && achievement.personName.caseInsensitiveCompare(person.name) == .orderedSame)
      },
      by: \.sessionID
    ).mapValues(\.count)
  }

  static func isRecord(
    for exercise: ExerciseLog, in session: WorkoutSession, history: [WorkoutSession]
  ) -> Bool {
    let records = achievements(in: history)
    let currentKeys = Set(
      records.filter { $0.sessionID == session.id && $0.exerciseKey == key(for: exercise) }
        .map { $0.personName.lowercased() })
    return !currentKeys.isEmpty
  }

  static func key(for exercise: ExerciseLog) -> String {
    if let exerciseID = exercise.exerciseID { return "id:\(exerciseID.uuidString)" }
    return
      "name:\(exercise.exerciseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
  }

  static func value(for set: WorkoutSet, participant: ParticipantLog, unit: TrackingUnit) -> Double?
  {
    switch unit {
    case .pounds, .kilograms:
      return (set.measurement ?? participant.measurement) * Double(set.reps)
    case .repetitions, .steps:
      return Double(set.reps)
    case .seconds:
      return set.durationSeconds ?? Double(set.reps)
    case .minutes:
      return (set.durationSeconds.map { $0 / 60 }) ?? Double(set.reps)
    case .miles, .kilometers, .meters:
      return set.distanceMiles ?? Double(set.reps)
    }
  }
}

enum TrackingUnit: String, CaseIterable, Codable, Identifiable {
  case pounds
  case kilograms
  case repetitions
  case seconds
  case minutes
  case miles
  case kilometers
  case meters
  case steps

  var id: String { rawValue }

  var label: String {
    switch self {
    case .pounds: "lb"
    case .kilograms: "kg"
    case .repetitions: "reps"
    case .seconds: "sec"
    case .minutes: "min"
    case .miles: "mi"
    case .kilometers: "km"
    case .meters: "m"
    case .steps: "steps"
    }
  }

  var title: String { rawValue.capitalized }
  var isWeight: Bool { self == .pounds || self == .kilograms }
  var usesMeasurement: Bool { isWeight || [.miles, .kilometers, .meters].contains(self) }
  var usesReps: Bool { self == .pounds || self == .kilograms || self == .repetitions }
  var targetLabel: String { usesReps || usesMeasurement ? "reps" : label }
}

@Model
final class PersonProfile {
  var id: UUID
  var name: String
  var colorHex: String
  var isArchived: Bool
  var sortOrder: Int = 0

  init(name: String, colorHex: String, isArchived: Bool = false, sortOrder: Int = 0) {
    id = UUID()
    self.name = name
    self.colorHex = colorHex
    self.isArchived = isArchived
    self.sortOrder = sortOrder
  }
}

/// A saved, regenerable weekly coaching report. Workout history remains authoritative.
@Model
final class WeeklyCoachingReport {
  var id: UUID
  var personID: UUID
  var weekStart: Date
  var weekEnd: Date
  var createdAt: Date
  var workoutCount: Int
  var completedSetCount: Int
  var poundsVolume: Double
  var narrative: String?
  var factsJSON: String?
  var structuredCoachingJSON: String?
  var provider: String
  var modelName: String
  var inputFingerprint: String
  var schemaVersion: Int

  init(
    personID: UUID, weekStart: Date, weekEnd: Date, workoutCount: Int,
    completedSetCount: Int, poundsVolume: Double, narrative: String? = nil,
    factsJSON: String? = nil, structuredCoachingJSON: String? = nil,
    provider: String = "deterministic", modelName: String = "",
    inputFingerprint: String = "", schemaVersion: Int = 1
  ) {
    id = UUID()
    self.personID = personID
    self.weekStart = weekStart
    self.weekEnd = weekEnd
    createdAt = .now
    self.workoutCount = workoutCount
    self.completedSetCount = completedSetCount
    self.poundsVolume = poundsVolume
    self.narrative = narrative
    self.factsJSON = factsJSON
    self.structuredCoachingJSON = structuredCoachingJSON
    self.provider = provider
    self.modelName = modelName
    self.inputFingerprint = inputFingerprint
    self.schemaVersion = schemaVersion
  }
}

extension PersonProfile {
  static func ordered(_ people: [PersonProfile]) -> [PersonProfile] {
    people.sorted { lhs, rhs in
      if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
      let nameComparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
      if nameComparison != .orderedSame { return nameComparison == .orderedAscending }
      return lhs.id.uuidString < rhs.id.uuidString
    }
  }

  /// Orders snapshot participant names by their current profile order while retaining
  /// the original spelling and position of names that no longer have a profile.
  static func orderedNames(_ names: [String], using people: [PersonProfile]) -> [String] {
    var firstNameByKey: [String: String] = [:]
    for name in names {
      firstNameByKey[name.lowercased()] = firstNameByKey[name.lowercased()] ?? name
    }

    var orderedNames: [String] = []
    var usedKeys = Set<String>()
    for person in ordered(people) {
      let key = person.name.lowercased()
      if let name = firstNameByKey[key], usedKeys.insert(key).inserted {
        orderedNames.append(name)
      }
    }
    for name in names {
      if usedKeys.insert(name.lowercased()).inserted { orderedNames.append(name) }
    }
    return orderedNames
  }
}

enum RepCountingMode: String, Codable, CaseIterable, Identifiable {
  case standard
  case perSide

  var id: String { rawValue }
  var title: String { self == .perSide ? "Per side" : "Standard" }
  var explanation: String {
    self == .perSide
      ? "8 means 8 on each side. Complete the set after both sides."
      : "8 means 8 reps total, including alternating movements."
  }
}

extension TrackingUnit {
  func loadDescription(_ value: Double, perDumbbell: Bool) -> String {
    "\(value.tidy) \(label)\(perDumbbell ? " per dumbbell" : "")"
  }

  func targetLabel(repCountingMode: RepCountingMode) -> String {
    usesReps && repCountingMode == .perSide ? "reps/side" : targetLabel
  }
}

@Model
final class Exercise {
  var id: UUID
  var sourceID: String?
  // Declaration defaults keep existing SwiftData stores eligible for lightweight migration.
  // Empty legacy values are interpreted as the exercise's current name and ID.
  var originalName: String = ""
  var rootExerciseID: UUID?
  var name: String
  var category: String
  var equipment: String
  var primaryMuscle: String
  var unitRaw: String
  // Nil identifies pre-feature records for a one-time catalog backfill. Optional so existing
  // SwiftData stores can migrate without rewriting or dropping workout history.
  var repCountingModeRaw: String?
  // Nil follows equipment metadata; an explicit value lets a user override the default per
  // exercise. Optional for lightweight migration of existing catalog and custom exercises.
  var dumbbellLoadReminderEnabled: Bool?
  // Nil follows the reviewed per-side catalog defaults. When enabled, the logged rep target
  // remains the total across both sides and the active-workout reminder only changes wording.
  var sideTotalRepsReminderEnabled: Bool?
  // Nil preserves the original total-reps-first display for existing exercises.
  var sideTotalRepsReminderShowsTotal: Bool?
  // Optional so existing SwiftData stores can migrate without rewriting exercise history.
  var note: String?
  var instructions: String
  var imagePath: String?
  var additionalImagePathsRaw: String?
  var isCustom: Bool
  var deletedAt: Date?

  init(
    sourceID: String? = nil,
    originalName: String? = nil,
    rootExerciseID: UUID? = nil,
    name: String,
    category: String,
    equipment: String,
    primaryMuscle: String,
    unit: TrackingUnit,
    repCountingMode: RepCountingMode = .standard,
    dumbbellLoadReminderEnabled: Bool? = nil,
    sideTotalRepsReminderEnabled: Bool? = nil,
    sideTotalRepsReminderShowsTotal: Bool? = nil,
    note: String? = nil,
    instructions: String,
    imagePath: String? = nil,
    additionalImagePaths: [String] = [],
    isCustom: Bool = false,
    deletedAt: Date? = nil
  ) {
    let id = UUID()
    self.id = id
    self.sourceID = sourceID
    self.originalName = originalName ?? name
    self.rootExerciseID = rootExerciseID ?? id
    self.name = name
    self.category = category
    self.equipment = equipment
    self.primaryMuscle = primaryMuscle
    unitRaw = unit.rawValue
    repCountingModeRaw = repCountingMode.rawValue
    self.dumbbellLoadReminderEnabled = dumbbellLoadReminderEnabled
    self.sideTotalRepsReminderEnabled = sideTotalRepsReminderEnabled
    self.sideTotalRepsReminderShowsTotal = sideTotalRepsReminderShowsTotal
    self.note = note
    self.instructions = instructions
    self.imagePath = imagePath
    additionalImagePathsRaw =
      additionalImagePaths.isEmpty ? nil : additionalImagePaths.joined(separator: "\n")
    self.isCustom = isCustom
    self.deletedAt = deletedAt
  }

  var unit: TrackingUnit {
    get { TrackingUnit(rawValue: unitRaw) ?? .pounds }
    set { unitRaw = newValue.rawValue }
  }

  var repCountingMode: RepCountingMode {
    get { repCountingModeRaw.flatMap(RepCountingMode.init(rawValue:)) ?? .standard }
    set { repCountingModeRaw = newValue.rawValue }
  }

  var hasDumbbellArmTotalReminder: Bool {
    dumbbellLoadReminderEnabled
      ?? (equipment.trimmingCharacters(in: .whitespacesAndNewlines)
        .caseInsensitiveCompare("dumbbell") == .orderedSame)
  }

  var hasSideTotalRepsReminder: Bool {
    sideTotalRepsReminderEnabled
      ?? SeedData.defaultSideTotalRepsReminderEnabled(sourceID: sourceID)
  }

  var targetLabel: String { unit.targetLabel(repCountingMode: repCountingMode) }

  var defaultTarget: Int {
    if unit == .seconds {
      return SeedData.defaultDurationSeconds(
        sourceID: sourceID, originalName: canonicalOriginalName)
    }
    return WorkoutPreferences.defaultReps
  }

  /// The immutable identity shared by an original exercise and every duplicate made from it.
  var canonicalID: UUID { rootExerciseID ?? id }

  /// The name the canonical exercise had before any user rename.
  var canonicalOriginalName: String { originalName.isEmpty ? name : originalName }

  var imageURL: URL? {
    imageURLs.first
  }

  var imagePaths: [String] {
    var paths: [String] = []
    if let imagePath { paths.append(imagePath) }
    if let additionalImagePathsRaw {
      paths.append(contentsOf: additionalImagePathsRaw.split(separator: "\n").map(String.init))
    }
    return paths
  }

  var imageURLs: [URL] {
    imagePaths.compactMap { sourcePath in
      let source = sourcePath as NSString
      let directory = source.deletingLastPathComponent
      let filename = (source.lastPathComponent as NSString).deletingPathExtension
      let subdirectory =
        directory.isEmpty ? "ExerciseImages" : "ExerciseImages/\(directory)"
      return Bundle.main.url(
        forResource: filename,
        withExtension: "webp",
        subdirectory: subdirectory)
    }
  }
}

@Model
final class Routine {
  var id: UUID
  var externalID: String?
  var notes: String?
  var name: String
  var symbol: String
  var colorHex: String
  var sortOrder: Int = 0
  /// A shared pause after each completed set. Nil or zero disables the rest timer.
  // Optional keeps the new field lightweight-migration safe for existing stores.
  var restDurationSeconds: Int?
  var createdAt: Date
  var deletedAt: Date?
  // Legacy field retained so existing stores can be opened; new workouts own participants.
  var participantNames: [String] = []
  @Relationship(deleteRule: .cascade) var exercises: [RoutineExercise]

  var visibleExercises: [RoutineExercise] {
    exercises.filter { !$0.isHiddenFromRoutine }
  }

  init(
    name: String, symbol: String = "dumbbell.fill", colorHex: String = "FF5A45",
    exercises: [RoutineExercise] = [],
    externalID: String? = nil, notes: String? = nil,
    deletedAt: Date? = nil, restDurationSeconds: Int = 0, sortOrder: Int = 0
  ) {
    id = UUID()
    self.externalID = externalID
    self.notes = notes
    self.name = name
    self.symbol = symbol
    self.colorHex = colorHex
    self.sortOrder = sortOrder
    self.restDurationSeconds = max(0, restDurationSeconds)
    createdAt = .now
    self.deletedAt = deletedAt
    self.exercises = exercises
  }

  /// Returns the routine's configured people, inferring them for routines created before
  /// participantNames was added to the model.
  var configuredParticipantNames: [String] {
    let source =
      participantNames.isEmpty
      ? exercises.sorted(by: { $0.sortOrder < $1.sortOrder }).flatMap(\.prescriptions).map(
        \.participantName)
      : participantNames
    var names: [String] = []
    var seen = Set<String>()
    for name in source {
      let key = name.lowercased()
      if seen.insert(key).inserted { names.append(name) }
    }
    return names
  }

  func contains(_ exercise: Exercise) -> Bool {
    exercises.contains {
      $0.exerciseID == exercise.id
        || ($0.exerciseID == nil
          && $0.exerciseName.caseInsensitiveCompare(exercise.name) == .orderedSame)
    }
  }

  @discardableResult
  func add(_ exercise: Exercise) -> Bool {
    guard !contains(exercise) else { return false }
    exercises.append(
      RoutineExercise.make(exercise: exercise, sortOrder: exercises.count))
    return true
  }
}

enum RoutineOrder {
  static func normalizeLegacyRoutines(in context: ModelContext) throws {
    let routines = try context.fetch(FetchDescriptor<Routine>())
    guard Set(routines.map(\.sortOrder)).count != routines.count else { return }
    for (index, routine) in routines.sorted(by: {
      if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
      return $0.id.uuidString < $1.id.uuidString
    }).enumerated() {
      routine.sortOrder = index
    }
    try context.save()
  }

  static func append(_ routine: Routine, in context: ModelContext) throws {
    let routines = try context.fetch(FetchDescriptor<Routine>())
    routine.sortOrder = (routines.map(\.sortOrder).max() ?? -1) + 1
  }

  /// Replaces active slots while leaving deleted routines at their existing relative slot.
  static func saveActiveOrder(_ activeOrder: [Routine], in context: ModelContext) throws {
    let all = try context.fetch(FetchDescriptor<Routine>())
    let previous = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.sortOrder) })
    let activeIDs = Set(activeOrder.map(\.id))
    var ordered = all.sorted {
      if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
      if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
      return $0.id.uuidString < $1.id.uuidString
    }
    var activeIterator = activeOrder.makeIterator()
    ordered = ordered.map { routine in
      routine.deletedAt == nil && activeIDs.contains(routine.id) ? activeIterator.next()! : routine
    }
    for (index, routine) in ordered.enumerated() { routine.sortOrder = index }
    do {
      try context.save()
    } catch {
      for routine in all {
        if let oldOrder = previous[routine.id] { routine.sortOrder = oldOrder }
      }
      throw error
    }
  }
}

@Model
final class RoutineExercise {
  var id: UUID
  var exerciseID: UUID?
  var exerciseName: String
  var notes: String?
  var supersetID: String?
  // Optional so existing SwiftData stores treat entries without this field as visible.
  var isHidden: Bool?
  // Legacy cached unit retained for older stores; UI and new sessions resolve Exercise.unit.
  var unitRaw: String
  var sortOrder: Int
  // Legacy routine defaults retained for migration from the earlier schema. New routines leave it empty.
  @Relationship(deleteRule: .cascade) var prescriptions: [Prescription]

  init(
    exerciseName: String, unit: TrackingUnit, sortOrder: Int,
    exerciseID: UUID? = nil,
    prescriptions: [Prescription] = [], notes: String? = nil, supersetID: String? = nil,
    isHidden: Bool = false
  ) {
    id = UUID()
    self.exerciseID = exerciseID
    self.exerciseName = exerciseName
    self.notes = notes
    self.supersetID = supersetID
    self.isHidden = isHidden
    unitRaw = unit.rawValue
    self.sortOrder = sortOrder
    self.prescriptions = prescriptions
  }

  var legacyUnit: TrackingUnit { TrackingUnit(rawValue: unitRaw) ?? .pounds }
  var isHiddenFromRoutine: Bool { isHidden ?? false }

  static func make(exercise: Exercise, sortOrder: Int) -> RoutineExercise {
    return RoutineExercise(
      exerciseName: exercise.name,
      unit: exercise.unit,
      sortOrder: sortOrder,
      exerciseID: exercise.id)
  }
}

@Model
final class Prescription {
  var id: UUID
  var participantName: String
  var measurement: Double
  @Relationship(deleteRule: .cascade) var sets: [SetTemplate]

  init(participantName: String, measurement: Double, sets: [SetTemplate]) {
    id = UUID()
    self.participantName = participantName
    self.measurement = measurement
    self.sets = sets
  }
}

@Model
final class SetTemplate {
  var id: UUID
  var sortOrder: Int
  var reps: Int

  init(sortOrder: Int, reps: Int) {
    id = UUID()
    self.sortOrder = sortOrder
    self.reps = reps
  }
}

@Model
final class WorkoutSession {
  static let resumeWindow: TimeInterval = 2 * 60 * 60
  static let maximumWorkoutDuration: TimeInterval = 3 * 60 * 60

  var id: UUID
  var externalID: String?
  var notes: String?
  var routineID: UUID
  // Legacy schema field retained for compatibility; new sessions leave it blank and resolve
  // the current routine name from routineID.
  var routineName: String
  var startedAt: Date
  var endedAt: Date?
  var isActive: Bool
  var restTimerStartedAt: Date?
  var restTimerDurationSeconds: Int?
  var exerciseTimerStartedAt: Date? = nil
  var exerciseTimerDurationSeconds: Int? = nil
  var exerciseTimerExerciseID: UUID? = nil
  var deletedAt: Date?
  var participantNames: [String]
  @Relationship(deleteRule: .cascade) var exercises: [ExerciseLog]

  init(
    routineID: UUID, participantNames: [String], exercises: [ExerciseLog],
    startedAt: Date = .now, endedAt: Date? = nil, isActive: Bool = true,
    externalID: String? = nil, notes: String? = nil, deletedAt: Date? = nil,
    restTimerStartedAt: Date? = nil, restTimerDurationSeconds: Int? = nil
  ) {
    id = UUID()
    self.externalID = externalID
    self.notes = notes
    self.routineID = routineID
    self.routineName = ""
    self.startedAt = startedAt
    self.endedAt = endedAt
    self.isActive = isActive
    self.restTimerStartedAt = restTimerStartedAt
    self.restTimerDurationSeconds = restTimerDurationSeconds
    self.deletedAt = deletedAt
    self.participantNames = participantNames
    self.exercises = exercises
  }

  var completedSetCount: Int {
    exercises.flatMap(\.participants).filter { isParticipantActive($0.participantName) }
      .flatMap(\.sets).filter(\.isCompleted).count
  }
  var totalSetCount: Int {
    exercises.flatMap(\.participants).filter { isParticipantActive($0.participantName) }
      .flatMap(\.sets).filter { !$0.isSkipped }.count
  }

  var lastSetCompletedAt: Date? {
    exercises.flatMap(\.participants).filter { isParticipantActive($0.participantName) }
      .flatMap(\.sets).compactMap(\.completedAt).max()
  }

  /// Reordering never replaces exercise logs or their sets, and a failed save restores the order.
  func saveExerciseOrder(_ exerciseIDs: [UUID], in context: ModelContext) throws {
    let byID = Dictionary(uniqueKeysWithValues: exercises.map { ($0.id, $0) })
    guard exerciseIDs.count == byID.count, Set(exerciseIDs) == Set(byID.keys) else {
      throw ExerciseOrderError.exercisesChanged
    }
    let previousOrder = exercises.map { ($0, $0.sortOrder) }
    for (index, id) in exerciseIDs.enumerated() { byID[id]?.sortOrder = index }
    do {
      try context.save()
    } catch {
      for (exercise, sortOrder) in previousOrder { exercise.sortOrder = sortOrder }
      throw error
    }
  }

  /// Saves an active session's order and makes its visible exercise list authoritative for the
  /// owning routine. Routine-only entries are hidden so their prescriptions remain recoverable.
  func saveExerciseOrder(
    _ exerciseIDs: [UUID],
    to routine: Routine,
    expectedSessionOrder: [UUID],
    in context: ModelContext,
    saveOperation: (() throws -> Void)? = nil
  ) throws {
    let sessionByID = Dictionary(
      exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    guard exerciseIDs.count == sessionByID.count,
      Set(exerciseIDs).count == exerciseIDs.count,
      Set(exerciseIDs) == Set(sessionByID.keys)
    else { throw ExerciseOrderError.exercisesChanged }

    guard routine.modelContext === context,
      routine.deletedAt == nil,
      routine.id == self.routineID
    else { throw ExerciseOrderError.routineUnavailable }

    let currentSessionOrder = exercises.sorted { $0.sortOrder < $1.sortOrder }.map(\.id)
    let routineEntries = routine.visibleExercises.sorted { $0.sortOrder < $1.sortOrder }
    guard currentSessionOrder == expectedSessionOrder,
      Set(expectedSessionOrder).count == expectedSessionOrder.count
    else { throw ExerciseOrderError.exercisesChanged }

    let originalRoutineEntries = routine.exercises
    let originalRoutineState = routine.exercises.map { ($0, $0.sortOrder, $0.isHidden) }
    let originalRoutineMembership = Set(routine.exercises.map(\.id))
    var routineByLogID: [UUID: RoutineExercise] = [:]
    var matchedEntries = Set<UUID>()
    for log in exercises {
      let candidates = routineEntries.filter { entry in
        if let logID = log.exerciseID, let entryID = entry.exerciseID {
          return logID == entryID
        }
        return log.exerciseName.caseInsensitiveCompare(entry.exerciseName) == .orderedSame
      }
      guard candidates.count <= 1 else {
        throw ExerciseOrderError.routineMembershipChanged
      }
      if let entry = candidates.first {
        guard matchedEntries.insert(entry.id).inserted else {
          throw ExerciseOrderError.routineMembershipChanged
        }
        routineByLogID[log.id] = entry
      } else {
        let entry = RoutineExercise(
          exerciseName: log.exerciseName, unit: log.unit, sortOrder: 0,
          exerciseID: log.exerciseID)
        routine.exercises.append(entry)
        routineByLogID[log.id] = entry
      }
    }

    let originalSessionOrder = exercises.map { ($0, $0.sortOrder) }
    let addedEntries = routine.exercises.filter { !originalRoutineMembership.contains($0.id) }
    for (index, id) in exerciseIDs.enumerated() {
      sessionByID[id]?.sortOrder = index
      routineByLogID[id]?.sortOrder = index
    }
    let matchedIDs = Set(routineByLogID.values.map(\.id))
    for entry in routineEntries where !matchedIDs.contains(entry.id) {
      entry.isHidden = true
    }
    for (offset, entry) in routine.exercises.filter(\.isHiddenFromRoutine)
      .sorted(by: { $0.sortOrder < $1.sortOrder }).enumerated()
    {
      entry.sortOrder = exerciseIDs.count + offset
    }
    do {
      if let saveOperation {
        try saveOperation()
      } else {
        try context.save()
      }
    } catch {
      for (log, sortOrder) in originalSessionOrder { log.sortOrder = sortOrder }
      routine.exercises = originalRoutineEntries
      for (entry, sortOrder, isHidden) in originalRoutineState {
        entry.sortOrder = sortOrder
        entry.isHidden = isHidden
      }
      for entry in addedEntries { context.delete(entry) }
      throw error
    }
  }

  private enum ExerciseOrderError: LocalizedError {
    case exercisesChanged
    case routineUnavailable
    case routineMembershipChanged

    var errorDescription: String? {
      switch self {
      case .exercisesChanged:
        "The exercises changed while Reorder was open. Cancel and reopen it to try again."
      case .routineUnavailable:
        "This routine is no longer available. Reopen the workout before saving its order."
      case .routineMembershipChanged:
        "The routine has ambiguous exercise matches. Review duplicate exercises, then try again."
      }
    }
  }

  var workoutDuration: TimeInterval? {
    guard !isActive, let endedAt else { return nil }
    return Self.validatedWorkoutDuration(start: startedAt, end: endedAt)
  }

  /// Active sessions use start-to-now; completed sessions require their explicit end time.
  func workoutDuration(at now: Date) -> TimeInterval? {
    if isActive {
      return Self.validatedWorkoutDuration(start: startedAt, end: now)
    }
    return workoutDuration
  }

  static func validatedWorkoutDuration(start: Date, end: Date) -> TimeInterval? {
    guard start.timeIntervalSince1970.isFinite, end.timeIntervalSince1970.isFinite else {
      return nil
    }
    let duration = end.timeIntervalSince(start)
    guard duration.isFinite, duration > 0, duration <= maximumWorkoutDuration else { return nil }
    return duration
  }

  var restTimerEndDate: Date? {
    guard let startedAt = restTimerStartedAt, let duration = restTimerDurationSeconds, duration > 0
    else { return nil }
    return startedAt.addingTimeInterval(TimeInterval(duration))
  }

  func restTimerRemaining(at now: Date) -> TimeInterval? {
    guard let endDate = restTimerEndDate else { return nil }
    let remaining = endDate.timeIntervalSince(now)
    return remaining > 0 ? remaining : nil
  }

  var exerciseTimerEndDate: Date? {
    guard let startedAt = exerciseTimerStartedAt, let duration = exerciseTimerDurationSeconds,
      duration > 0
    else { return nil }
    return startedAt.addingTimeInterval(TimeInterval(duration))
  }

  func isParticipantActive(_ name: String) -> Bool {
    participantNames.contains { $0.caseInsensitiveCompare(name) == .orderedSame }
  }

  func contains(_ exercise: Exercise) -> Bool {
    exercises.contains {
      $0.exerciseID == exercise.id
        || ($0.exerciseID == nil
          && $0.exerciseName.caseInsensitiveCompare(exercise.name) == .orderedSame)
    }
  }

  @discardableResult
  func add(_ exercise: Exercise) -> Bool {
    guard !contains(exercise) else { return false }
    let participantLogs = participantNames.map { name in
      ParticipantLog(
        participantName: name,
        measurement: 0,
        sets: (0..<WorkoutPreferences.defaultSets).map {
          WorkoutSet(sortOrder: $0, reps: exercise.defaultTarget)
        })
    }
    exercises.append(
      ExerciseLog(
        exerciseID: exercise.id,
        exerciseName: exercise.name,
        unit: exercise.unit,
        sortOrder: exercises.count,
        participants: participantLogs))
    return true
  }
}

enum DeletedWorkoutRetention {
  static let retentionInterval: TimeInterval = 5 * 24 * 60 * 60

  @discardableResult
  static func purgeExpired(in context: ModelContext, now: Date = .now) throws -> Int {
    let cutoff = now.addingTimeInterval(-retentionInterval)
    let descriptor = FetchDescriptor<WorkoutSession>(
      predicate: #Predicate<WorkoutSession> { $0.deletedAt != nil })
    let expiredSessions = try context.fetch(descriptor).filter { session in
      guard !session.isActive, let deletedAt = session.deletedAt else { return false }
      return deletedAt <= cutoff
    }
    guard !expiredSessions.isEmpty else { return 0 }
    for session in expiredSessions { context.delete(session) }
    try context.save()
    return expiredSessions.count
  }
}

@Model
final class ExerciseLog {
  var id: UUID
  // Optional for lightweight migration of workout history created before stable exercise links.
  var exerciseID: UUID?
  var exerciseName: String
  var notes: String?
  var supersetID: String?
  var unitRaw: String
  var sortOrder: Int
  var isBilateral: Bool = false
  // Retained for lightweight migration from earlier builds; the tappable callout no longer reads
  // or writes an arm count, and its display mode is transient view state.
  var dumbbellArmCount: Int?
  @Transient private var cachedMasterExercise: Exercise? = nil
  @Relationship(deleteRule: .cascade) var participants: [ParticipantLog]

  init(
    exerciseID: UUID? = nil, exerciseName: String, unit: TrackingUnit, sortOrder: Int,
    participants: [ParticipantLog], notes: String? = nil, supersetID: String? = nil,
    isBilateral: Bool = false
  ) {
    id = UUID()
    self.exerciseID = exerciseID
    self.exerciseName = exerciseName
    self.notes = notes
    self.supersetID = supersetID
    unitRaw = unit.rawValue
    self.sortOrder = sortOrder
    self.isBilateral = isBilateral
    self.participants = participants
  }

  /// Cache the model, never its unit, so edits to the master are observed immediately.
  /// No persistent schema change: unitRaw remains only as an orphan/legacy fallback.
  var masterExercise: Exercise? {
    if let cachedMasterExercise, cachedMasterExercise.id == exerciseID {
      return cachedMasterExercise
    }
    guard let modelContext else { return nil }
    var descriptor: FetchDescriptor<Exercise>
    if let exerciseID {
      descriptor = FetchDescriptor(predicate: #Predicate { $0.id == exerciseID })
    } else {
      let name = exerciseName
      descriptor = FetchDescriptor(predicate: #Predicate { $0.name == name })
    }
    descriptor.fetchLimit = 2
    guard let matches = try? modelContext.fetch(descriptor), matches.count == 1 else {
      return nil
    }
    cachedMasterExercise = matches[0]
    return matches[0]
  }

  var unit: TrackingUnit {
    masterExercise?.unit ?? TrackingUnit(rawValue: unitRaw) ?? .pounds
  }

  var usesPerDumbbellLoad: Bool {
    masterExercise?.equipment.trimmingCharacters(in: .whitespacesAndNewlines)
      .caseInsensitiveCompare("dumbbell") == .orderedSame
  }

  var hasDumbbellArmTotalReminder: Bool {
    guard unit == .pounds || unit == .kilograms else { return false }
    return masterExercise?.hasDumbbellArmTotalReminder ?? false
  }

  var defaultTarget: Int { masterExercise?.defaultTarget ?? WorkoutPreferences.defaultReps }

  // Master-owned, just like the unit: no routine or workout override/snapshot.
  var hasSideTotalRepsReminder: Bool {
    unit.usesReps && (masterExercise?.hasSideTotalRepsReminder ?? false)
  }

  // Exercises with the side-total reminder always log total reps. The reminder is a
  // presentation aid and must not double or halve the saved target or completed volume.
  var repCountingMode: RepCountingMode {
    hasSideTotalRepsReminder ? .standard : (masterExercise?.repCountingMode ?? .standard)
  }
  var targetLabel: String { unit.targetLabel(repCountingMode: repCountingMode) }

  func completedPoundsVolume(for participantName: String? = nil) -> Double {
    guard unit == .pounds else { return 0 }
    let multiplier = repCountingMode == .perSide ? 2.0 : 1.0
    return participants.reduce(0) { total, participant in
      if let participantName,
        participant.participantName.caseInsensitiveCompare(participantName) != .orderedSame
      {
        return total
      }
      return total
        + participant.sets.filter { $0.isCompleted && !$0.isSkipped }.reduce(0) {
          $0 + Double($1.reps) * multiplier * ($1.measurement ?? participant.measurement)
        }
    }
  }
}

@Model
final class ParticipantLog {
  var id: UUID
  var participantName: String
  // Stable link to PersonProfile when the participant was created from a unique profile.
  // Optional so existing workout stores remain lightweight-migration safe.
  var personID: UUID?
  var measurement: Double
  @Relationship(deleteRule: .cascade) var sets: [WorkoutSet]

  init(participantName: String, measurement: Double, sets: [WorkoutSet], personID: UUID? = nil) {
    id = UUID()
    self.participantName = participantName
    self.personID = personID
    self.measurement = measurement
    self.sets = sets
  }

  var orderedSets: [WorkoutSet] {
    sets.sorted { $0.sortOrder < $1.sortOrder }
  }

  var canCompleteNextSet: Bool {
    orderedSets.allSatisfy(\.isCompleted)
  }

  var nextSetNumber: Int {
    orderedSets.count + 1
  }

  var nextSetReps: Int {
    orderedSets.last?.reps ?? WorkoutPreferences.defaultReps
  }

  // Eligibility for the whole grid: one sort and two linear passes rather than a
  // sort plus prefix/suffix scan for every button.
  var completionToggleAvailability: [UUID: Bool] {
    let ordered = orderedSets
    var result: [UUID: Bool] = [:]
    var hasLaterCompleted = false
    for set in ordered.reversed() {
      if set.isCompleted { result[set.id] = !hasLaterCompleted }
      hasLaterCompleted = hasLaterCompleted || set.isCompleted
    }
    var allEarlierCompleted = true
    for set in ordered {
      if !set.isCompleted { result[set.id] = allEarlierCompleted }
      allEarlierCompleted = allEarlierCompleted && set.isCompleted
    }
    return result
  }

  func canToggleCompletion(of set: WorkoutSet) -> Bool {
    let ordered = orderedSets
    guard let index = ordered.firstIndex(where: { $0.id == set.id }) else { return false }
    if set.isCompleted {
      return !ordered.dropFirst(index + 1).contains(where: \.isCompleted)
    }
    return ordered.prefix(index).allSatisfy(\.isCompleted)
  }

  @discardableResult
  func toggleCompletion(of set: WorkoutSet) -> [WorkoutSet] {
    guard canToggleCompletion(of: set) else { return [] }
    if !set.isCompleted {
      set.isCompleted = true
      set.isLeftCompleted = true
      set.isRightCompleted = true
      set.completedAt = .now
      return []
    }
    set.isCompleted = false
    set.isLeftCompleted = false
    set.isRightCompleted = false
    set.completedAt = nil
    return []
  }

  @discardableResult
  func completeNextSet() -> WorkoutSet? {
    guard canCompleteNextSet else { return nil }
    normalizeSetOrder()
    let set = WorkoutSet(
      sortOrder: sets.count,
      reps: sets.sorted(by: { $0.sortOrder < $1.sortOrder }).last?.reps
        ?? WorkoutPreferences.defaultReps,
      isCompleted: true,
      completedAt: .now)
    set.isLeftCompleted = true
    set.isRightCompleted = true
    sets.append(set)
    return set
  }

  private func normalizeSetOrder() {
    for (index, set) in orderedSets.enumerated() {
      set.sortOrder = index
    }
  }
}

@Model
final class WorkoutSet {
  var id: UUID
  var sortOrder: Int
  var reps: Int
  var isCompleted: Bool
  var completedAt: Date?
  // A declaration-level default lets SwiftData add this field to existing stores
  // through its lightweight migration path without requiring the user to reset data.
  var isSkipped: Bool = false
  var measurement: Double?
  var distanceMiles: Double?
  var durationSeconds: Double?
  var rpe: Double?
  var setTypeRaw: String?
  var leftReps: Int?
  var rightReps: Int?
  var isLeftCompleted: Bool = false
  var isRightCompleted: Bool = false

  init(
    sortOrder: Int, reps: Int, isCompleted: Bool = false, isSkipped: Bool = false,
    measurement: Double? = nil,
    distanceMiles: Double? = nil, durationSeconds: Double? = nil, rpe: Double? = nil,
    setType: String? = nil, leftReps: Int? = nil, rightReps: Int? = nil,
    isLeftCompleted: Bool? = nil, isRightCompleted: Bool? = nil,
    completedAt: Date? = nil
  ) {
    id = UUID()
    self.sortOrder = sortOrder
    self.reps = reps
    self.isCompleted = isCompleted
    self.completedAt = completedAt
    self.isSkipped = isSkipped
    self.measurement = measurement
    self.distanceMiles = distanceMiles
    self.durationSeconds = durationSeconds
    self.rpe = rpe
    setTypeRaw = setType
    self.leftReps = leftReps
    self.rightReps = rightReps
    self.isLeftCompleted = isLeftCompleted ?? isCompleted
    self.isRightCompleted = isRightCompleted ?? isCompleted
  }

  func reps(for side: WorkoutSide) -> Int {
    switch side {
    case .left: leftReps ?? reps
    case .right: rightReps ?? reps
    }
  }

  /// Imported durations retain their canonical seconds; native targets use the legacy reps field.
  func target(for unit: TrackingUnit) -> Int {
    if let durationSeconds, unit == .seconds || unit == .minutes {
      return Int((durationSeconds / (unit == .minutes ? 60 : 1)).rounded())
    }
    return reps
  }

  func setTarget(_ value: Int, unit: TrackingUnit) {
    reps = value
    if unit == .seconds || unit == .minutes {
      durationSeconds = Double(value) * (unit == .minutes ? 60 : 1)
    }
  }

  func summary(
    participant: ParticipantLog, unit: TrackingUnit, repCountingMode: RepCountingMode = .standard,
    usesPerDumbbellLoad: Bool = false
  ) -> String {
    var parts: [String] = []
    if unit.isWeight {
      let load = measurement ?? participant.measurement
      if load > 0 {
        parts.append(unit.loadDescription(load, perDumbbell: usesPerDumbbellLoad))
      }
      parts.append("\(reps) \(unit.targetLabel(repCountingMode: repCountingMode))")
    } else if unit == .seconds || unit == .minutes {
      let value = durationSeconds.map { $0 / (unit == .minutes ? 60 : 1) } ?? Double(reps)
      parts.append("\(value.tidy) \(unit.label)")
    } else if let distanceMiles, [.miles, .kilometers, .meters].contains(unit) {
      let factor = unit == .kilometers ? 1.609344 : (unit == .meters ? 1609.344 : 1)
      parts.append("\((distanceMiles * factor).tidy) \(unit.label)")
    } else if unit.usesMeasurement {
      let value = measurement ?? participant.measurement
      parts.append("\(value.tidy) \(unit.label)")
    } else {
      let label = unit.usesReps ? unit.targetLabel(repCountingMode: repCountingMode) : unit.label
      parts.append("\(reps) \(label)")
    }
    if let distanceMiles, ![.miles, .kilometers, .meters].contains(unit) {
      parts.append("\(distanceMiles.tidy) mi")
    }
    if let durationSeconds, unit != .seconds && unit != .minutes {
      parts.append("\(durationSeconds.tidy) sec")
    }
    if let rpe { parts.append("RPE \(rpe.tidy)") }
    return parts.joined(separator: " × ")
  }

  func setReps(_ value: Int, for side: WorkoutSide) {
    switch side {
    case .left: leftReps = value
    case .right: rightReps = value
    }
  }

  func isCompleted(on side: WorkoutSide) -> Bool {
    switch side {
    case .left: isLeftCompleted
    case .right: isRightCompleted
    }
  }

  func toggleCompletion(on side: WorkoutSide) {
    switch side {
    case .left: isLeftCompleted.toggle()
    case .right: isRightCompleted.toggle()
    }
    isCompleted = isLeftCompleted && isRightCompleted
    completedAt = isCompleted ? .now : nil
  }
}

struct ExerciseValueBaseline {
  let unit: TrackingUnit
  let measurement: Double
  let setTargets: [Int]
}

enum WorkoutExerciseHistory {
  struct Entry {
    let session: WorkoutSession
    let exercise: ExerciseLog
  }

  private struct ParticipantEntry {
    let exercise: ExerciseLog
    let participant: ParticipantLog
    let completedSets: [WorkoutSet]
  }

  static func orderedSessions(_ history: [WorkoutSession]) -> [WorkoutSession] {
    history.filter { !$0.isActive && $0.deletedAt == nil }.sorted { lhs, rhs in
      if lhs.startedAt != rhs.startedAt { return lhs.startedAt > rhs.startedAt }
      return lhs.id.uuidString > rhs.id.uuidString
    }
  }

  static func entries(
    exerciseID: UUID?, exerciseName: String, in orderedSessions: [WorkoutSession]
  ) -> [Entry] {
    orderedSessions.flatMap { session in
      session.exercises.compactMap { log in
        let matches: Bool
        if let exerciseID, let logID = log.exerciseID {
          matches = exerciseID == logID
        } else {
          matches = log.exerciseName.caseInsensitiveCompare(exerciseName) == .orderedSame
        }
        return matches ? Entry(session: session, exercise: log) : nil
      }
    }
  }

  private static func latestParticipant(
    name: String, personID: UUID?, entries: [Entry]
  ) -> ParticipantEntry? {
    var latestWithoutCompletedSets: ParticipantEntry?
    for entry in entries {
      guard
        let participant = entry.exercise.participants.first(where: {
          guard entry.session.isParticipantActive($0.participantName) else { return false }
          if let personID, let previousID = $0.personID { return personID == previousID }
          return $0.participantName.caseInsensitiveCompare(name) == .orderedSame
        })
      else { continue }

      let completedSets = participant.orderedSets.filter { $0.isCompleted && !$0.isSkipped }
      let match = ParticipantEntry(
        exercise: entry.exercise, participant: participant, completedSets: completedSets)
      if !completedSets.isEmpty { return match }
      if latestWithoutCompletedSets == nil { latestWithoutCompletedSets = match }
    }
    return latestWithoutCompletedSets
  }

  static func seedParticipant(
    name: String, personID: UUID?, defaultTarget: Int, entries: [Entry],
    legacy: Prescription?
  ) -> ParticipantLog {
    let previous = latestParticipant(name: name, personID: personID, entries: entries)
    let sets: [WorkoutSet]
    if let previous, !previous.completedSets.isEmpty {
      sets = previous.completedSets.enumerated().map { index, set in
        WorkoutSet(
          sortOrder: index, reps: set.reps, measurement: set.measurement,
          distanceMiles: set.distanceMiles, durationSeconds: set.durationSeconds, rpe: set.rpe,
          setType: set.setTypeRaw, leftReps: set.leftReps, rightReps: set.rightReps)
      }
    } else if previous == nil, let legacy {
      sets = legacy.sets.sorted { $0.sortOrder < $1.sortOrder }.map {
        WorkoutSet(sortOrder: $0.sortOrder, reps: $0.reps)
      }
    } else {
      sets = (0..<WorkoutPreferences.defaultSets).map {
        WorkoutSet(sortOrder: $0, reps: defaultTarget)
      }
    }
    return ParticipantLog(
      participantName: name,
      measurement: previous?.participant.measurement ?? legacy?.measurement ?? 0,
      sets: sets, personID: personID ?? previous?.participant.personID)
  }

  static func valueBaselines(
    for exercise: ExerciseLog, in currentSession: WorkoutSession,
    history: [WorkoutSession]
  ) -> [String: ExerciseValueBaseline] {
    let priorHistory = history.filter {
      $0.id != currentSession.id && $0.startedAt <= currentSession.startedAt
    }
    let entries = entries(
      exerciseID: exercise.exerciseID, exerciseName: exercise.exerciseName,
      in: orderedSessions(priorHistory))

    var result: [String: ExerciseValueBaseline] = [:]
    for participant in exercise.participants {
      let key = participant.participantName.lowercased()
      guard result[key] == nil,
        let previous = latestParticipant(
          name: participant.participantName, personID: participant.personID, entries: entries),
        !previous.completedSets.isEmpty
      else { continue }
      let unit = previous.exercise.unit
      result[key] = ExerciseValueBaseline(
        unit: unit, measurement: previous.participant.measurement,
        setTargets: previous.completedSets.map { $0.target(for: unit) })
    }
    return result
  }
}

enum WorkoutSide: String, CaseIterable, Identifiable {
  case left = "L"
  case right = "R"

  var id: String { rawValue }
}

@Model
final class ExternalExerciseMapping {
  var id: UUID
  var source: String
  var externalName: String
  var normalizedExternalName: String
  var exerciseID: UUID

  init(source: String, externalName: String, normalizedExternalName: String, exerciseID: UUID) {
    id = UUID()
    self.source = source
    self.externalName = externalName
    self.normalizedExternalName = normalizedExternalName
    self.exerciseID = exerciseID
  }
}

struct StarterRoutineTemplate: Identifiable {
  struct ExercisePlan {
    let name: String
    let unit: TrackingUnit
    let setCount: Int
    let target: Int
  }

  let id: String
  let name: String
  let symbol: String
  let colorHex: String
  let summary: String
  let exercises: [ExercisePlan]

  static let all = [
    StarterRoutineTemplate(
      id: "upper-body",
      name: "Upper Body",
      symbol: "figure.strengthtraining.traditional",
      colorHex: "FF5A45",
      summary: "Press, pull, and shoulders",
      exercises: [
        ExercisePlan(
          name: "Dumbbell Bench Press", unit: .pounds, setCount: 3, target: 10),
        ExercisePlan(name: "Seated Cable Rows", unit: .pounds, setCount: 3, target: 10),
        ExercisePlan(
          name: "Dumbbell Shoulder Press", unit: .pounds, setCount: 3, target: 10),
      ]),
    StarterRoutineTemplate(
      id: "lower-body",
      name: "Lower Body",
      symbol: "figure.run",
      colorHex: "59A8FA",
      summary: "Squat, hinge, and legs",
      exercises: [
        ExercisePlan(name: "Barbell Squat", unit: .pounds, setCount: 3, target: 8),
        ExercisePlan(name: "Romanian Deadlift", unit: .pounds, setCount: 3, target: 8),
        ExercisePlan(name: "Leg Press", unit: .pounds, setCount: 3, target: 10),
      ]),
    StarterRoutineTemplate(
      id: "core",
      name: "Core",
      symbol: "figure.core.training",
      colorHex: "45D1A8",
      summary: "Brace, crunch, and raise",
      exercises: [
        ExercisePlan(name: "Plank", unit: .seconds, setCount: 3, target: 60),
        ExercisePlan(name: "Cable Crunch", unit: .pounds, setCount: 3, target: 12),
        ExercisePlan(name: "Hanging Leg Raise", unit: .repetitions, setCount: 3, target: 10),
      ]),
  ]

  func makeRoutine() -> Routine {
    let routineExercises = exercises.enumerated().map { index, plan in
      RoutineExercise(
        exerciseName: plan.name,
        unit: plan.unit,
        sortOrder: index)
    }
    return Routine(
      name: name,
      symbol: symbol,
      colorHex: colorHex,
      exercises: routineExercises)
  }
}

enum Theme {
  static let navy = Color(hex: "010A31")
  static let teal = Color(hex: "00A7B0")
  static let coral = Color(hex: "FD4E10")
  static let canvas = adaptive(light: "AFC9C6", dark: "010A31")
  static let primaryAction = adaptive(light: "010A31", dark: "FD4E10")
  static let primaryActionForeground = adaptive(light: "F5F7FA", dark: "010A31")
  static let coachBackground = canvas
  static let coachPrimaryText = adaptive(light: "010A31", dark: "F5F7FA")
  static let coachCard = adaptive(light: "E1EBE9", dark: "111A2E")
  static let coachInset = adaptive(light: "C5D8D5", dark: "1B2840")
  static let coachSecondary = adaptive(light: "385056", dark: "B6C0D0")
  static let coachGrid = adaptive(light: "91AAA6", dark: "34445E").opacity(0.65)
  static let activeExerciseOutline = adaptive(light: "08767C", dark: "FD4E10")
  static let workoutAdjustmentBackground = adaptive(light: "C5D8D5", dark: "FD4E10")
  static let workoutAdjustmentForeground = navy
  static let prYellow = adaptive(light: "9C5E00", dark: "F2B84B")
  static let prBadgeBackground = adaptive(light: "F2B84B", dark: "F2B84B")
  static let prBadgeForeground = adaptive(light: "010A31", dark: "000000")
  static let mint = adaptive(light: "1D7A57", dark: "00A7B0")
  static let sky = adaptive(light: "285FAD", dark: "6CB8FF")

  private static func adaptive(light: String, dark: String) -> Color {
    Color(
      uiColor: UIColor { traits in
        let hex = traits.userInterfaceStyle == .dark ? dark : light
        let value = Int(hex, radix: 16) ?? 0
        return UIColor(
          red: CGFloat((value >> 16) & 0xFF) / 255,
          green: CGFloat((value >> 8) & 0xFF) / 255,
          blue: CGFloat(value & 0xFF) / 255,
          alpha: 1)
      })
  }
}

extension Color {
  init(hex: String) {
    let value = Int(hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted), radix: 16) ?? 0
    self.init(
      red: Double((value >> 16) & 0xFF) / 255,
      green: Double((value >> 8) & 0xFF) / 255,
      blue: Double(value & 0xFF) / 255
    )
  }
}

extension Double {
  var tidy: String {
    rounded() == self ? String(Int(self)) : formatted(.number.precision(.fractionLength(1)))
  }
}

extension TimeInterval {
  var workoutDurationText: String {
    let totalSeconds = max(0, Int(rounded()))
    let hours = totalSeconds / 3_600
    let minutes = (totalSeconds % 3_600) / 60
    let seconds = totalSeconds % 60
    if hours > 0 { return "\(hours)h \(minutes)m" }
    if minutes > 0 { return "\(minutes)m \(seconds)s" }
    return "\(seconds)s"
  }
}
