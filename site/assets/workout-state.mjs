export const storageKey = 'lift-chase.workout.v1';
export const defaultRestSeconds = 120;

// Exercise order, units, sets, and targets follow StarterRoutineTemplate in Models.swift.
const starters = [
  ['upper-body', 'Upper Body', 'coral', [
    ['Dumbbell Bench Press', 'lb', 3, 10],
    ['Seated Cable Rows', 'lb', 3, 10],
    ['Dumbbell Shoulder Press', 'lb', 3, 10],
  ]],
  ['lower-body', 'Lower Body', 'blue', [
    ['Barbell Squat', 'lb', 3, 8],
    ['Romanian Deadlift', 'lb', 3, 8],
    ['Leg Press', 'lb', 3, 10],
  ]],
  ['core', 'Core', 'mint', [
    ['Plank', 'sec', 3, 60],
    ['Cable Crunch', 'lb', 3, 12],
    ['Hanging Leg Raise', 'reps', 3, 10],
  ]],
];

export function createState() {
  const people = [
    { id: 'dad', name: 'Dad', color: 'coral' },
    { id: 'mom', name: 'Mom', color: 'blue' },
    { id: 'child-1', name: 'Child 1', color: 'mint' },
  ];
  return {
    people,
    selected: people.map(person => person.id),
    routines: starters.map(([id, name, color, exercises]) => ({
      id, name, color, restSeconds: defaultRestSeconds,
      exercises: exercises.map(([name, unit, setCount, target]) => ({ name, unit, setCount, target })),
    })),
    active: null,
    history: [],
  };
}

export function createWorkout(state, routine, now = Date.now()) {
  const people = state.people.filter(person => state.selected.includes(person.id));
  return {
    routineName: routine.name,
    color: routine.color,
    people,
    startedAt: now,
    restSeconds: routine.restSeconds,
    restUntil: null,
    exerciseIndex: 0,
    exercises: routine.exercises.map(exercise => ({
      name: exercise.name,
      unit: exercise.unit,
      logs: people.map(person => {
        const previous = lastSets(state.history, exercise, person);
        return Array.from({ length: exercise.setCount }, (_, index) => {
          const prior = previous.at(index) ?? previous.at(-1);
          return { target: prior?.target ?? exercise.target, load: prior?.load ?? 0, done: false };
        });
      }),
    })),
  };
}

function lastSets(history, exercise, person) {
  for (const workout of history) {
    const personIndex = workout.people.findIndex(entry => entry.id === person.id);
    if (personIndex < 0) continue;
    for (const entry of workout.exercises) {
      if (entry.name.toLowerCase() !== exercise.name.toLowerCase() || entry.unit !== exercise.unit) continue;
      const sets = entry.logs[personIndex];
      if (sets.length) return sets;
    }
  }
  return [];
}

export function restRemaining(workout, now = Date.now()) {
  return Math.max(0, Math.ceil((workout.restUntil - now) / 1000));
}

export function toggleSet(workout, exercise, personIndex, setIndex, now = Date.now()) {
  const set = exercise.logs[personIndex][setIndex];
  set.done = !set.done;
  if (set.done && workout.restSeconds > 0) workout.restUntil = now + workout.restSeconds * 1000;
}

export function completeWorkout(workout, now = Date.now()) {
  return {
    routineName: workout.routineName,
    color: workout.color,
    people: workout.people,
    startedAt: workout.startedAt,
    finishedAt: now,
    exercises: workout.exercises.map(exercise => ({
      name: exercise.name, unit: exercise.unit, logs: exercise.logs.map(sets => sets.filter(set => set.done)),
    })).filter(exercise => exercise.logs.some(sets => sets.length)),
  };
}
