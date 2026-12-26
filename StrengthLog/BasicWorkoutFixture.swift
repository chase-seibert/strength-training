#if DEBUG
  import Foundation
  import SwiftData

  @MainActor
  enum BasicWorkoutFixture {
    static func install(in context: ModelContext) {
      if ProcessInfo.processInfo.arguments.contains("-prStickerPhoneFixture") {
        installPRStickerPhoneHistory(in: context)
        return
      }
      if ProcessInfo.processInfo.arguments.contains("-validatePersistenceFixture") {
        do { try HevyImportSmokeTest.run() } catch {
          fatalError("Persistence fixture failed: \(error)")
        }
      }
      let arguments = ProcessInfo.processInfo.arguments
      let usesAppStoreScreenshotNames = arguments.contains("-appStoreScreenshotFixture")
      let usesParentChildAppStoreScreenshotFixture = arguments.contains(
        "-parentChildAppStoreScreenshotFixture")
      let usesLongNames = arguments.contains(
        "-activeWorkoutLongNamesFixture")
      let alex = PersonProfile(
        name: usesAppStoreScreenshotNames ? "Dad" : (usesLongNames ? "Alexander" : "Alex"),
        colorHex: "FF5A45", sortOrder: 0)
      let jordan = PersonProfile(
        name: usesAppStoreScreenshotNames ? "Mom" : (usesLongNames ? "Danielle" : "Jordan"),
        colorHex: usesAppStoreScreenshotNames ? "59A8FA" : "53C8A6", sortOrder: 1)
      let owen = PersonProfile(
        name: usesAppStoreScreenshotNames ? "Mia" : (usesLongNames ? "Benjamin" : "Owen"),
        colorHex: usesAppStoreScreenshotNames ? "45D1A8" : "59A8FA", sortOrder: 2)
      let familyKettlebellPass = Exercise(
        sourceID: "Kettlebell_Pass_Between_The_Legs",
        name: "Kettlebell Pass Between The Legs",
        category: "strength",
        equipment: "kettlebells",
        primaryMuscle: "abdominals",
        unit: .pounds,
        instructions: "Pass a light kettlebell between the legs with a controlled handoff.",
        imagePath: "Kettlebell_Pass_Between_The_Legs/0.webp",
        additionalImagePaths: ["Kettlebell_Pass_Between_The_Legs/1.webp"])
      let familyPlank = Exercise(
        sourceID: "Plank",
        name: "Plank",
        category: "strength",
        equipment: "body only",
        primaryMuscle: "abdominals",
        unit: .seconds,
        instructions: "Hold a comfortable plank with a steady, neutral position.",
        imagePath: "Plank/0.webp",
        additionalImagePaths: ["Plank/1.webp"])
      let usesLargeCelebrationVolume = ProcessInfo.processInfo.arguments.contains(
        "-celebrationFormattingFixture")
      let timedFixtureUnit: TrackingUnit? =
        ProcessInfo.processInfo.arguments.contains("-activeWorkoutTimedSecondsFixture")
        ? .seconds
        : ProcessInfo.processInfo.arguments.contains("-activeWorkoutTimedMinutesFixture")
          ? .minutes : nil
      let usesDumbbellLoadFixture = ProcessInfo.processInfo.arguments.contains(
        "-dumbbellLoadFixture")
      let usesKilogramDumbbellLoadFixture = ProcessInfo.processInfo.arguments.contains(
        "-kilogramDumbbellLoadFixture")
      let benchPress = Exercise(
        sourceID: "fixture-bench-press",
        name: usesDumbbellLoadFixture || usesKilogramDumbbellLoadFixture
          ? "Dumbbell Bench Press" : "Bench Press",
        category: "strength",
        equipment: usesDumbbellLoadFixture || usesKilogramDumbbellLoadFixture
          ? "dumbbell" : "barbell",
        primaryMuscle: "chest",
        unit: timedFixtureUnit
          ?? (usesKilogramDumbbellLoadFixture ? .kilograms : .pounds),
        instructions: "Lower the bar with control, then press it up.",
        imagePath: "Barbell_Bench_Press_-_Medium_Grip/0.webp",
        additionalImagePaths: ["Barbell_Bench_Press_-_Medium_Grip/1.webp"])
      let customExercise = Exercise(
        name: "Fixture Custom Curl",
        category: "strength",
        equipment: "dumbbell",
        primaryMuscle: "biceps",
        unit: .pounds,
        instructions: "Keep the elbow still while curling.",
        isCustom: true)
      if ProcessInfo.processInfo.arguments.contains("-repCountingMigrationFixture") {
        benchPress.sourceID = "Cable_Russian_Twists"
        benchPress.name = "Cable Russian Twists"
      }
      let squat = Exercise(
        sourceID: "fixture-back-squat",
        name: "Barbell Back Squat",
        category: "strength",
        equipment: "barbell",
        primaryMuscle: "quadriceps",
        unit: .pounds,
        instructions: "Brace, sit between the hips, then stand tall.",
        imagePath: "Barbell_Full_Squat/0.webp",
        additionalImagePaths: ["Barbell_Full_Squat/1.webp"])
      let performanceImagePaths = [
        "Internal_Rotation_with_Band/0.webp",
        "Spinal_Stretch/0.webp",
        "Extended_Range_One-Arm_Kettlebell_Floor_Press/0.webp",
        "Band_Good_Morning_Pull_Through/0.webp",
        "Incline_Bench_Pull/0.webp",
        "Single-Arm_Linear_Jammer/0.webp",
        "Posterior_Tibialis_Stretch/0.webp",
        "Seated_Two-Arm_Palms-Up_Low-Pulley_Wrist_Curl/0.webp",
        "Split_Squat_with_Dumbbells/0.webp",
        "Oblique_Crunches/0.webp",
        "Barbell_Full_Squat/0.webp",
      ]
      let performanceExercises: [Exercise] =
        ProcessInfo.processInfo.arguments.contains("-activeWorkoutPerformanceFixture")
        ? (1...(ProcessInfo.processInfo.arguments.contains("-denseWorkoutPerformanceFixture")
          ? 11 : 9)).map { index in
            Exercise(
              sourceID: "fixture-performance-\(index)",
              name: "Performance Exercise \(index)",
              category: "strength",
              equipment: index.isMultiple(of: 2) ? "dumbbell" : "barbell",
              primaryMuscle: index.isMultiple(of: 2) ? "back" : "legs",
              unit: .pounds,
              instructions: "Performance fixture exercise \(index).",
              imagePath: performanceImagePaths[index - 1])
          } : []
      let performanceCatalogFillers: [Exercise] =
        ProcessInfo.processInfo.arguments.contains("-activeWorkoutPerformanceFixture")
        ? (1...600).map { index in
          Exercise(
            sourceID: "fixture-catalog-\(index)",
            name: "Catalog Exercise \(index)",
            category: "strength",
            equipment: "other",
            primaryMuscle: "other",
            unit: .pounds,
            instructions: "Catalog-size performance fixture.")
        } : []
      let activeWorkoutSetCount =
        ProcessInfo.processInfo.arguments.contains(
          "-activeWorkoutPerformanceFixture")
        ? (ProcessInfo.processInfo.arguments.contains("-denseWorkoutPerformanceFixture") ? 64 : 5)
        : 3
      let basicRoutineExercise = RoutineExercise(
        exerciseName: benchPress.name,
        unit: timedFixtureUnit ?? .pounds,
        sortOrder: 0,
        exerciseID: benchPress.id,
        prescriptions: [
          Prescription(
            participantName: alex.name,
            measurement: usesLargeCelebrationVolume ? 1_250 : 95,
            sets: (0..<activeWorkoutSetCount).map { SetTemplate(sortOrder: $0, reps: 8) }),
          Prescription(
            participantName: jordan.name,
            measurement: 65,
            sets: (0..<activeWorkoutSetCount).map { SetTemplate(sortOrder: $0, reps: 8) }),
          Prescription(
            participantName: owen.name,
            measurement: 45,
            sets: (0..<activeWorkoutSetCount).map { SetTemplate(sortOrder: $0, reps: 8) }),
        ])
      let basicRoutine = Routine(
        name: "Basic Workout",
        symbol: "dumbbell.fill",
        colorHex: "FF5A45",
        exercises: [basicRoutineExercise]
          + performanceExercises.enumerated().map { index, exercise in
            RoutineExercise(
              exerciseName: exercise.name,
              unit: exercise.unit,
              sortOrder: index + 1,
              exerciseID: exercise.id,
              prescriptions: [alex, jordan, owen].map { person in
                Prescription(
                  participantName: person.name,
                  measurement: Double(45 + index),
                  sets: (0..<5).map { SetTemplate(sortOrder: $0, reps: 8) })
              })
          })
      let familyScreenshotRoutine = Routine(
        name: "Family Workout",
        symbol: "figure.strengthtraining.functional",
        colorHex: "FF5A45",
        exercises: [
          RoutineExercise.make(exercise: familyKettlebellPass, sortOrder: 0),
          RoutineExercise.make(exercise: familyPlank, sortOrder: 1),
        ])
      let usesActiveWorkoutReorderFixture = ProcessInfo.processInfo.arguments.contains(
        "-activeWorkoutReorderFixture")
      if usesActiveWorkoutReorderFixture {
        basicRoutine.exercises.append(
          RoutineExercise.make(exercise: squat, sortOrder: basicRoutine.exercises.count))
        basicRoutine.exercises.append(
          RoutineExercise.make(exercise: customExercise, sortOrder: basicRoutine.exercises.count))
      }
      if ProcessInfo.processInfo.arguments.contains("-restTimerFixture") {
        basicRoutine.restDurationSeconds = 60
      }
      basicRoutine.participantNames = [alex.name, jordan.name, owen.name]

      let lowerRoutineExercise = RoutineExercise(
        exerciseName: squat.name,
        unit: .pounds,
        sortOrder: 0,
        exerciseID: squat.id,
        prescriptions: [
          Prescription(
            participantName: alex.name,
            measurement: 135,
            sets: (0..<3).map { SetTemplate(sortOrder: $0, reps: 5) }),
          Prescription(
            participantName: jordan.name,
            measurement: 95,
            sets: (0..<3).map { SetTemplate(sortOrder: $0, reps: 8) }),
        ])
      let lowerRoutine = Routine(
        name: "Lower Body",
        symbol: "figure.strengthtraining.functional",
        colorHex: "53C8A6",
        exercises: [lowerRoutineExercise])
      lowerRoutine.participantNames = [alex.name, jordan.name]

      // The offsets deliberately leave gaps and include two workouts three days ago so the
      // paged four-week calendar exercises sporadic history and its multi-workout counter.
      var workoutHistory = [
        makeWorkout(
          routine: lowerRoutine, daysAgo: 1, hour: 18,
          efforts: [(alex.name, squat.name, 145, [5, 5, 5])]),
        makeWorkout(
          routine: lowerRoutine, daysAgo: 3, hour: 7,
          efforts: [
            (alex.name, squat.name, 145, [5, 5, 5]),
            (jordan.name, squat.name, 95, [8, 8, 8]),
          ], leaveLastSetUncompleted: true),
        makeWorkout(
          routine: basicRoutine, daysAgo: 3, hour: 17,
          efforts: [
            (alex.name, benchPress.name, 100, [8, 8, 8]),
            (jordan.name, benchPress.name, 65, [10, 10, 9]),
            (owen.name, benchPress.name, 45, [8, 8, 8]),
          ], leaveLastSetUncompleted: true),
        makeWorkout(
          routine: basicRoutine, daysAgo: 7, hour: 18,
          efforts: [(jordan.name, benchPress.name, 60, [10, 10, 10])]),
        makeWorkout(
          routine: lowerRoutine, daysAgo: 12, hour: 7,
          efforts: [(alex.name, squat.name, 135, [5, 5, 5])]),
        makeWorkout(
          routine: basicRoutine, daysAgo: 18, hour: 18,
          efforts: [
            (alex.name, benchPress.name, 95, [8, 8, 8]),
            (jordan.name, benchPress.name, 55, [10, 10, 10]),
          ]),
        makeWorkout(
          routine: lowerRoutine, daysAgo: 24, hour: 8,
          efforts: [
            (alex.name, squat.name, 125, [6, 6, 6]),
            (jordan.name, squat.name, 85, [8, 8, 8]),
          ]),
        makeWorkout(
          routine: basicRoutine, daysAgo: 29, hour: 17,
          efforts: [(alex.name, benchPress.name, 90, [10, 10, 10])]),
      ]
      if ProcessInfo.processInfo.arguments.contains("-weightedHistoryCompetitionFixture") {
        for session in workoutHistory {
          guard
            let exercise = session.exercises.first(where: {
              $0.exerciseName == benchPress.name
            }),
            let participant = exercise.participants.first(where: { $0.participantName == alex.name }
            )
          else { continue }
          for set in participant.sets { set.measurement = 5 }
        }
        if let session = workoutHistory.first(where: {
          Calendar.current.dateComponents(
            [.day], from: $0.startedAt.startOfDay, to: Date.now.startOfDay
          ).day == 18
        }),
          let exercise = session.exercises.first(where: { $0.exerciseName == benchPress.name }),
          let participant = exercise.participants.first(where: { $0.participantName == alex.name }),
          participant.sets.count >= 3
        {
          participant.sets[0].measurement = 15
          participant.sets[0].reps = 12
          participant.sets[1].measurement = 20
          participant.sets[1].reps = 7
          participant.sets[2].measurement = 1_000
          participant.sets[2].reps = 100
          participant.sets[2].isSkipped = true
          participant.sets.append(
            WorkoutSet(sortOrder: 3, reps: 1_000, isCompleted: false, measurement: 10_000))
        }
      }
      if ProcessInfo.processInfo.arguments.contains("-recentCompletedWorkoutFixture") {
        workoutHistory.append(
          makeRecentCompletedWorkout(
            routine: basicRoutine, person: alex, exercise: benchPress))
      }
      if ProcessInfo.processInfo.arguments.contains("-activeWorkoutPerformanceFixture") {
        workoutHistory.append(
          contentsOf: (0..<(Int(
            ProcessInfo.processInfo.environment["WORKOUT_PROFILE_HISTORY"] ?? "48") ?? 48)).map {
              workoutIndex in
              makePerformanceWorkout(
                routine: basicRoutine,
                people: [alex, jordan, owen],
                exercises: [benchPress] + performanceExercises,
                workoutIndex: workoutIndex)
            })
      }
      if ProcessInfo.processInfo.arguments.contains("-crossRoutineHistoryFixture")
        || ProcessInfo.processInfo.arguments.contains("-crossRoutineLegacyHistoryFixture")
        || ProcessInfo.processInfo.arguments.contains("-crossRoutineUncompletedHistoryFixture")
      {
        lowerRoutine.exercises.append(
          RoutineExercise.make(exercise: benchPress, sortOrder: lowerRoutine.exercises.count))
        let usesLegacyHistory = ProcessInfo.processInfo.arguments.contains(
          "-crossRoutineLegacyHistoryFixture")
        let usesUncompletedHistory = ProcessInfo.processInfo.arguments.contains(
          "-crossRoutineUncompletedHistoryFixture")
        let now = Date.now
        func crossRoutineSession(
          exerciseID: UUID?, name: String, startedAt: Date,
          alexMeasurement: Double, alexReps: [Int], jordanMeasurement: Double,
          jordanReps: [Int], setsCompleted: Bool = true, includesJordan: Bool = true
        ) -> WorkoutSession {
          let efforts =
            [(alex.name, alexMeasurement, alexReps)]
            + (includesJordan ? [(jordan.name, jordanMeasurement, jordanReps)] : [])
          let participants = efforts.map { name, measurement, reps in
            ParticipantLog(
              participantName: name,
              measurement: measurement,
              sets: reps.enumerated().map { index, repCount in
                WorkoutSet(
                  sortOrder: index, reps: repCount, isCompleted: setsCompleted,
                  measurement: measurement,
                  completedAt: setsCompleted
                    ? startedAt.addingTimeInterval(60 + Double(index)) : nil)
              })
          }
          let exerciseLog = ExerciseLog(
            exerciseID: exerciseID, exerciseName: name, unit: .pounds, sortOrder: 0,
            participants: participants)
          return WorkoutSession(
            routineID: lowerRoutine.id,
            participantNames: efforts.map { $0.0 },
            exercises: [exerciseLog],
            startedAt: startedAt,
            endedAt: startedAt.addingTimeInterval(300),
            isActive: false)
        }
        if usesLegacyHistory {
          workoutHistory.append(
            crossRoutineSession(
              exerciseID: nil, name: "bench press", startedAt: now.addingTimeInterval(-10),
              alexMeasurement: 150, alexReps: [7, 6], jordanMeasurement: 90,
              jordanReps: [11]))
        } else if usesUncompletedHistory {
          workoutHistory.removeAll { $0.routineID == basicRoutine.id }
          workoutHistory.append(
            crossRoutineSession(
              exerciseID: benchPress.id, name: benchPress.name,
              startedAt: now.addingTimeInterval(-10), alexMeasurement: 160,
              alexReps: [15, 14], jordanMeasurement: 100, jordanReps: [13],
              setsCompleted: false))
        } else {
          workoutHistory.append(
            crossRoutineSession(
              exerciseID: benchPress.id, name: benchPress.name,
              startedAt: now.addingTimeInterval(-20), alexMeasurement: 130,
              alexReps: [5], jordanMeasurement: 80, jordanReps: [10]))
          workoutHistory.append(
            crossRoutineSession(
              exerciseID: benchPress.id, name: benchPress.name,
              startedAt: now.addingTimeInterval(-10), alexMeasurement: 140,
              alexReps: [6, 5], jordanMeasurement: 85, jordanReps: [12],
              includesJordan: false))
          workoutHistory.append(
            crossRoutineSession(
              exerciseID: benchPress.id, name: benchPress.name,
              startedAt: now.addingTimeInterval(-5), alexMeasurement: 160,
              alexReps: [15, 14], jordanMeasurement: 100, jordanReps: [13],
              setsCompleted: false))
          let workoutWithoutJordan = crossRoutineSession(
            exerciseID: benchPress.id, name: benchPress.name,
            startedAt: now.addingTimeInterval(-3), alexMeasurement: 140,
            alexReps: [], jordanMeasurement: 200, jordanReps: [20])
          workoutWithoutJordan.participantNames = [alex.name]
          workoutHistory.append(workoutWithoutJordan)
          // A different master exercise with the same display name must not win by recency.
          workoutHistory.append(
            crossRoutineSession(
              exerciseID: UUID(), name: benchPress.name, startedAt: now,
              alexMeasurement: 999, alexReps: [1], jordanMeasurement: 999, jordanReps: [1]))
          var deletedSession = crossRoutineSession(
            exerciseID: benchPress.id, name: benchPress.name,
            startedAt: now.addingTimeInterval(-1), alexMeasurement: 999,
            alexReps: [1], jordanMeasurement: 999, jordanReps: [1])
          deletedSession.deletedAt = now
          workoutHistory.append(deletedSession)
        }
      }

      context.insert(alex)
      if !usesParentChildAppStoreScreenshotFixture {
        context.insert(jordan)
      }
      context.insert(owen)
      context.insert(benchPress)
      context.insert(squat)
      context.insert(customExercise)
      if usesParentChildAppStoreScreenshotFixture {
        context.insert(familyKettlebellPass)
        context.insert(familyPlank)
        context.insert(familyScreenshotRoutine)
      }
      performanceExercises.forEach(context.insert)
      performanceCatalogFillers.forEach(context.insert)
      context.insert(basicRoutine)
      context.insert(lowerRoutine)
      if ProcessInfo.processInfo.arguments.contains("-emptyWorkoutHistoryFixture") {
        workoutHistory = []
      }
      workoutHistory.forEach(context.insert)
      try? context.save()

      if ProcessInfo.processInfo.arguments.contains("-repCountingWorkoutFixture") {
        let twists = Exercise(
          sourceID: "Cable_Russian_Twists", name: "Cable Russian Twists", category: "strength",
          equipment: "cable", primaryMuscle: "abdominals", unit: .pounds,
          repCountingMode: .perSide, sideTotalRepsReminderEnabled: false,
          instructions: "Repeat on the opposite side.")
        context.insert(twists)
        let routine = Routine(
          name: "Cable Workout", exercises: [RoutineExercise.make(exercise: twists, sortOrder: 0)])
        context.insert(routine)
        _ = WorkoutSessionStarter.start(
          routine: routine, people: [alex, jordan], sessions: [], catalog: [twists], in: context)
        return
      }

      if ProcessInfo.processInfo.arguments.contains("-sideTotalRepsWorkoutFixture") {
        let twists = Exercise(
          sourceID: "Cable_Russian_Twists", name: "Cable Russian Twists", category: "strength",
          equipment: "cable", primaryMuscle: "abdominals", unit: .pounds,
          sideTotalRepsReminderEnabled: true, instructions: "Repeat on the opposite side.")
        context.insert(twists)
        let routine = Routine(
          name: "Cable Workout", exercises: [RoutineExercise.make(exercise: twists, sortOrder: 0)])
        context.insert(routine)
        if let session = WorkoutSessionStarter.start(
          routine: routine, people: [alex, jordan], sessions: [], catalog: [twists], in: context),
          let log = session.exercises.first
        {
          for participant in log.participants {
            for set in participant.sets {
              set.setTarget(24, unit: .pounds)
            }
          }
          try? context.save()
        }
        return
      }

      if ProcessInfo.processInfo.arguments.contains("-plankWorkoutFixture") {
        let plank = Exercise(
          sourceID: "Plank", name: "Plank", category: "strength", equipment: "body only",
          primaryMuscle: "abdominals", unit: .seconds, instructions: "Hold the plank.")
        context.insert(plank)
        let routine = Routine(
          name: "Plank Workout", exercises: [RoutineExercise.make(exercise: plank, sortOrder: 0)])
        context.insert(routine)
        _ = WorkoutSessionStarter.start(
          routine: routine, people: [alex], sessions: [], catalog: [plank], in: context)
        return
      }

      if ProcessInfo.processInfo.arguments.contains("-activeWorkoutFixture") {
        let activePeople: [PersonProfile]
        if ProcessInfo.processInfo.arguments.contains("-activeWorkoutOnePersonFixture") {
          activePeople = [alex]
        } else if ProcessInfo.processInfo.arguments.contains("-activeWorkoutTwoPersonFixture") {
          activePeople = usesParentChildAppStoreScreenshotFixture ? [alex, owen] : [alex, jordan]
        } else {
          activePeople = [alex, jordan, owen]
        }
        let activeWorkout = WorkoutSessionStarter.start(
          routine: usesParentChildAppStoreScreenshotFixture
            ? familyScreenshotRoutine : basicRoutine,
          people: activePeople,
          sessions: usesLargeCelebrationVolume ? [] : workoutHistory,
          catalog: [benchPress, customExercise, squat, familyKettlebellPass, familyPlank]
            + performanceExercises,
          in: context)
        if usesAppStoreScreenshotNames,
          let exercise = activeWorkout?.exercises.min(by: { $0.sortOrder < $1.sortOrder })
        {
          for (index, participant) in exercise.participants.enumerated() {
            if usesParentChildAppStoreScreenshotFixture {
              participant.measurement = participant.participantName == alex.name ? 44 : 8
              for set in participant.sets { set.measurement = nil }
            }
            guard let firstSet = participant.orderedSets.first else { continue }
            firstSet.isCompleted = index == 0
            firstSet.completedAt = index == 0 ? .now : nil
          }
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains("-measurementOverrideFixture"),
          let participant = activeWorkout?.exercises.min(by: { $0.sortOrder < $1.sortOrder })?
            .participants.first(where: {
              $0.participantName == alex.name
            })
        {
          participant.measurement = 95.06  // Displays 95.1; preserve stored precision.
          // Historical prescriptions can contain one set; make both test targets explicit.
          while participant.sets.count < 2 {
            participant.sets.append(WorkoutSet(sortOrder: participant.sets.count, reps: 8))
          }
          participant.orderedSets.first?.measurement = 123.5
          participant.orderedSets[1].measurement = nil
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains("-denseWorkoutPerformanceFixture"),
          let activeWorkout,
          let exercise = activeWorkout.exercises.min(by: { $0.sortOrder < $1.sortOrder })
        {
          // SessionStarter carries forward history prescriptions, which have five sets.
          // Enforce the dense stress case on the active logs, not just routine templates.
          for participant in exercise.participants {
            while participant.sets.count < 64 {
              participant.sets.append(WorkoutSet(sortOrder: participant.sets.count, reps: 8))
            }
          }
          try? context.save()
        }
        if let timedFixtureUnit, let activeWorkout, let exercise = activeWorkout.exercises.first {
          let target = timedFixtureUnit == .minutes ? 2 : 45
          for participant in exercise.participants {
            for set in participant.orderedSets {
              set.setTarget(target, unit: timedFixtureUnit)
            }
          }
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains("-activeWorkoutCustomizedLastSetFixture"),
          let participant = activeWorkout?.exercises.first?.participants.first(where: {
            $0.participantName == alex.name
          }),
          let lastSet = participant.orderedSets.last
        {
          lastSet.reps = 18
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains("-activeWorkoutSkippedLastSetFixture"),
          let participant = activeWorkout?.exercises.first?.participants.first(where: {
            $0.participantName == jordan.name
          }),
          let lastSet = participant.orderedSets.last
        {
          lastSet.isSkipped = true
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains(
          "-activeWorkoutThreeSetSkippedLastSetFixture"),
          let exercise = activeWorkout?.exercises.first
        {
          for participant in exercise.participants {
            let reps = participant.orderedSets.first?.reps ?? WorkoutPreferences.defaultReps
            while participant.sets.count < 3 {
              participant.sets.append(
                WorkoutSet(sortOrder: participant.sets.count, reps: reps))
            }
          }
          exercise.participants.first(where: { $0.participantName == jordan.name })?
            .orderedSets.last?.isSkipped = true
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains("-activeWorkoutWrappingFixture"),
          let activeWorkout
        {
          let targetSetCount = activePeople.count == 1 ? 10 : 5
          for exercise in activeWorkout.exercises {
            for participant in exercise.participants {
              let reps = participant.orderedSets.first?.reps ?? WorkoutPreferences.defaultReps
              while participant.sets.count < targetSetCount {
                participant.sets.append(
                  WorkoutSet(sortOrder: participant.sets.count, reps: reps))
              }
            }
          }
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains("-activeWorkoutNavigationFixture") {
          activeWorkout?.add(squat)
          activeWorkout?.add(customExercise)
          try? context.save()
        }
        if ProcessInfo.processInfo.arguments.contains(
          "-activeWorkoutScrolledPeopleFixture"),
          let firstParticipant = activeWorkout?.exercises.sorted(by: {
            $0.sortOrder < $1.sortOrder
          }).first?.participants.first
        {
          for set in firstParticipant.orderedSets.prefix(2) {
            set.isCompleted = true
          }
          try? context.save()
        }
      }
    }

    private struct PRStickerPhoneHistory: Decodable {
      let workouts: [FixtureWorkout]
    }

    private struct FixtureWorkout: Decodable {
      let secondsAgo: TimeInterval
      let routine: Int
      let participants: [Int]
      let prCount: Int
      let exercises: [FixtureExercise]
    }

    private struct FixtureExercise: Decodable {
      let exercise: Int
      let participants: [FixtureParticipant]
    }

    private struct FixtureParticipant: Decodable {
      let person: Int
      let sets: [FixtureSet]
    }

    private struct FixtureSet: Decodable {
      let reps: Int
      let completed: Bool
      let skipped: Bool
      let load: Double
    }

    private static func installPRStickerPhoneHistory(in context: ModelContext) {
      guard
        let url = Bundle.main.url(
          forResource: "pr-sticker-phone-history-fixture", withExtension: "json"),
        let data = try? Data(contentsOf: url),
        let fixture = try? JSONDecoder().decode(PRStickerPhoneHistory.self, from: data)
      else {
        print("Unable to load the sanitized phone-history fixture.")
        return
      }

      let personCount =
        fixture.workouts.flatMap(\.exercises).flatMap(\.participants).map(\.person).max() ?? -1
      let routineCount = fixture.workouts.map(\.routine).max() ?? -1
      let people = (0...personCount).map { index in
        PersonProfile(
          name: "Lifter \(index + 1)",
          colorHex: ["FF5A45", "53C8A6", "59A8FA", "A78BFA"][index % 4],
          sortOrder: index)
      }
      let routines = (0...routineCount).map { index in
        Routine(
          name: "Routine \(index + 1)",
          symbol: ["dumbbell.fill", "figure.strengthtraining.functional", "figure.run"][index % 3],
          colorHex: ["FF5A45", "53C8A6", "59A8FA"][index % 3])
      }

      people.forEach(context.insert)
      routines.forEach(context.insert)

      let now = Date.now
      var bestValuesByKey: [String: Double] = [:]
      let workouts = fixture.workouts.enumerated().map { workoutIndex, workout in
        let participants = workout.participants.map { people[$0].name }
        var candidateKeys: [String] = []
        for exercise in workout.exercises {
          for participant in exercise.participants
          where workout.participants.contains(participant.person)
            && participant.sets.contains(where: { $0.completed && !$0.skipped && $0.reps > 0 })
          {
            let key = "\(exercise.exercise)|\(participant.person)"
            if !candidateKeys.contains(key) { candidateKeys.append(key) }
          }
        }
        if workout.prCount > candidateKeys.count {
          print(
            "Phone-history fixture row \(workoutIndex) requests \(workout.prCount) PRs but has only \(candidateKeys.count) eligible exercises."
          )
        }
        let recordKeys = Set(candidateKeys.prefix(min(workout.prCount, candidateKeys.count)))
        let startDate: Date
        if workoutIndex == fixture.workouts.count - 2 {
          // The source phone history has no same-day pair. Co-locate its second-latest
          // session with today's workout to exercise the calendar's combined cues.
          startDate = now.addingTimeInterval(-3_600)
        } else {
          startDate = now.addingTimeInterval(-workout.secondsAgo)
        }
        let exercises = workout.exercises.enumerated().map { exerciseIndex, exercise in
          let participantLogs = exercise.participants.map { participant in
            let key = "\(exercise.exercise)|\(participant.person)"
            let isRecordWorkout = recordKeys.contains(key)
            let previousBest = bestValuesByKey[key, default: 0]
            let firstRecordReps =
              participant.sets.first(where: { $0.completed && !$0.skipped && $0.reps > 0 })?.reps
              ?? 1
            let recordValue =
              isRecordWorkout
              ? previousBest + Double(firstRecordReps)
              : previousBest
            var assignedRecord = false
            let sets = participant.sets.enumerated().map { setIndex, set in
              let measurement: Double
              if set.completed && !set.skipped && set.reps > 0 {
                if isRecordWorkout && !assignedRecord {
                  measurement = recordValue / Double(set.reps)
                  assignedRecord = true
                } else if recordValue > 0 {
                  measurement = recordValue / Double(set.reps)
                } else {
                  measurement = 0
                }
              } else {
                measurement = set.load
              }
              return WorkoutSet(
                sortOrder: setIndex,
                reps: set.reps,
                isCompleted: set.completed,
                isSkipped: set.skipped,
                measurement: measurement,
                completedAt: set.completed
                  ? startDate.addingTimeInterval(600 + Double(setIndex)) : nil)
            }
            if isRecordWorkout { bestValuesByKey[key] = recordValue }
            return ParticipantLog(
              participantName: people[participant.person].name,
              measurement: 0,
              sets: sets)
          }
          return ExerciseLog(
            exerciseName: "Exercise \(exercise.exercise + 1)",
            unit: .pounds,
            sortOrder: exerciseIndex,
            participants: participantLogs)
        }
        let session = WorkoutSession(
          routineID: routines[workout.routine].id,
          participantNames: participants,
          exercises: exercises,
          startedAt: startDate,
          endedAt: startDate.addingTimeInterval(3_000),
          isActive: false)
        context.insert(session)
        return (session, workout.prCount)
      }

      do {
        try context.save()
      } catch {
        print("Unable to save the sanitized phone-history fixture: \(error)")
        return
      }

      let sessions = workouts.map(\.0)
      let actualCounts = Dictionary(
        grouping: PersonalRecords.achievements(in: sessions), by: \.sessionID
      ).mapValues(\.count)
      for (index, workout) in workouts.enumerated()
      where actualCounts[workout.0.id, default: 0] != workout.1 {
        print(
          "Phone-history fixture PR count mismatch at row \(index): expected \(workout.1), got \(actualCounts[workout.0.id, default: 0])."
        )
      }
    }

    /// Run once with the pre-change binary and again after installing the new binary.
    /// The snapshot intentionally excludes newly added fields, but includes saved identities,
    /// relationships, ordering, targets, weights, and completion state.
    static func verifyMigrationSnapshot(in context: ModelContext, storeURL: URL) throws {
      try context.save()
      var rows: [String] = []
      for x in try context.fetch(FetchDescriptor<Exercise>()) {
        rows.append("exercise|\(x.id)|\(x.sourceID ?? "")|\(x.name)|\(x.unitRaw)")
      }
      for x in try context.fetch(FetchDescriptor<PersonProfile>()) {
        rows.append("person|\(x.id)|\(x.name)|\(x.sortOrder)")
      }
      for x in try context.fetch(FetchDescriptor<Routine>()) {
        rows.append(
          "routine|\(x.id)|\(x.name)|\(x.exercises.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))"
        )
      }
      for x in try context.fetch(FetchDescriptor<RoutineExercise>()) {
        rows.append(
          "reference|\(x.id)|\(String(describing: x.exerciseID))|\(x.sortOrder)|\(x.prescriptions.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))"
        )
      }
      for x in try context.fetch(FetchDescriptor<Prescription>()) {
        rows.append(
          "prescription|\(x.id)|\(x.participantName)|\(x.measurement)|\(x.sets.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))"
        )
      }
      for x in try context.fetch(FetchDescriptor<SetTemplate>()) {
        rows.append("template|\(x.id)|\(x.sortOrder)|\(x.reps)")
      }
      for x in try context.fetch(FetchDescriptor<WorkoutSession>()) {
        rows.append(
          "session|\(x.id)|\(x.routineID)|\(x.isActive)|\(x.participantNames)|\(x.exercises.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))"
        )
      }
      for x in try context.fetch(FetchDescriptor<ExerciseLog>()) {
        rows.append(
          "log|\(x.id)|\(String(describing: x.exerciseID))|\(x.sortOrder)|\(x.participants.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))"
        )
      }
      for x in try context.fetch(FetchDescriptor<ParticipantLog>()) {
        rows.append(
          "participant|\(x.id)|\(x.participantName)|\(x.measurement)|\(x.sets.map(\.id).sorted(by: { $0.uuidString < $1.uuidString }))"
        )
      }
      for x in try context.fetch(FetchDescriptor<WorkoutSet>()) {
        rows.append(
          "set|\(x.id)|\(x.sortOrder)|\(x.reps)|\(x.isCompleted)|\(x.isSkipped)|\(String(describing: x.measurement))|\(String(describing: x.durationSeconds))"
        )
      }
      let snapshot = rows.sorted().joined(separator: "\n")
      let url = storeURL.appendingPathExtension("snapshot.txt")
      if FileManager.default.fileExists(atPath: url.path) {
        guard try String(contentsOf: url, encoding: .utf8) == snapshot else {
          throw CocoaError(.validationMissingMandatoryProperty)
        }
      } else {
        try snapshot.write(to: url, atomically: true, encoding: .utf8)
      }
    }

    private static func makePerformanceWorkout(
      routine: Routine,
      people: [PersonProfile],
      exercises: [Exercise],
      workoutIndex: Int
    ) -> WorkoutSession {
      let startedAt = Date.now.addingTimeInterval(TimeInterval(-(workoutIndex + 2) * 86_400))
      let logs = exercises.enumerated().map { exerciseIndex, exercise in
        ExerciseLog(
          exerciseID: exercise.id,
          exerciseName: exercise.name,
          unit: exercise.unit,
          sortOrder: exerciseIndex,
          participants: people.map { person in
            ParticipantLog(
              participantName: person.name,
              measurement: Double(45 + exerciseIndex + (workoutIndex % 20)),
              sets: (0..<5).map { setIndex in
                WorkoutSet(
                  sortOrder: setIndex,
                  reps: 8 + (setIndex % 2),
                  isCompleted: true,
                  measurement: Double(45 + exerciseIndex + (workoutIndex % 20)),
                  completedAt: startedAt.addingTimeInterval(TimeInterval(setIndex * 60)))
              })
          })
      }
      return WorkoutSession(
        routineID: routine.id,
        participantNames: people.map(\.name),
        exercises: logs,
        startedAt: startedAt,
        endedAt: startedAt.addingTimeInterval(50 * 60),
        isActive: false)
    }

    private static func makeWorkout(
      routine: Routine,
      daysAgo: Int,
      hour: Int,
      efforts: [(person: String, exercise: String, weight: Double, reps: [Int])],
      leaveLastSetUncompleted: Bool = false
    ) -> WorkoutSession {
      let calendar = Calendar.current
      let day = calendar.date(byAdding: .day, value: -daysAgo, to: Date.now.startOfDay) ?? .now
      let startedAt = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
      let endedAt = calendar.date(byAdding: .minute, value: 50, to: startedAt) ?? startedAt
      let participantNames = efforts.reduce(into: [String]()) { names, effort in
        if !names.contains(effort.person) { names.append(effort.person) }
      }
      let exerciseNames = efforts.reduce(into: [String]()) { names, effort in
        if !names.contains(effort.exercise) { names.append(effort.exercise) }
      }
      let logs = exerciseNames.enumerated().map { exerciseIndex, exerciseName in
        ExerciseLog(
          exerciseName: exerciseName,
          unit: .pounds,
          sortOrder: exerciseIndex,
          participants: efforts.filter { $0.exercise == exerciseName }.map { effort in
            ParticipantLog(
              participantName: effort.person,
              measurement: effort.weight,
              sets: effort.reps.enumerated().map { setIndex, reps in
                WorkoutSet(
                  sortOrder: setIndex,
                  reps: reps,
                  isCompleted: !leaveLastSetUncompleted || setIndex < effort.reps.count - 1,
                  measurement: effort.weight)
              })
          })
      }
      return WorkoutSession(
        routineID: routine.id,
        participantNames: participantNames,
        exercises: logs,
        startedAt: startedAt,
        endedAt: endedAt,
        isActive: false)
    }

    private static func makeRecentCompletedWorkout(
      routine: Routine, person: PersonProfile, exercise: Exercise
    ) -> WorkoutSession {
      let startedAt = Date.now.addingTimeInterval(-30 * 60)
      let endedAt = Date.now.addingTimeInterval(-5 * 60)
      let participant = ParticipantLog(
        participantName: person.name,
        measurement: 95,
        sets: [
          WorkoutSet(sortOrder: 0, reps: 8, isCompleted: true, measurement: 95),
          WorkoutSet(sortOrder: 1, reps: 8, measurement: 95),
          WorkoutSet(sortOrder: 2, reps: 8, measurement: 95),
        ])
      let log = ExerciseLog(
        exerciseID: exercise.id,
        exerciseName: exercise.name,
        unit: exercise.unit,
        sortOrder: 0,
        participants: [participant])
      return WorkoutSession(
        routineID: routine.id,
        participantNames: [person.name],
        exercises: [log],
        startedAt: startedAt,
        endedAt: endedAt,
        isActive: false)
    }
  }
#endif
