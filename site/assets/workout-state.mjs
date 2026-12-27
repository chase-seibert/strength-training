export const storageKey = 'lift-chase.workout.v1';
export const defaultRestSeconds = 120;
export const defaultSetCount = 2;
const starterRevision = 2;
const defaultSelected = ['dad', 'child-1'];
const previousSelected = ['dad', 'mom', 'child-1'];

// The first three entries match the original web routines for the upgrade below.
const starters = [
  ['upper-body', 'Upper Body', 'coral', [
    ['Dumbbell Bench Press', 'lb', 10],
    ['Seated Cable Rows', 'lb', 10],
    ['Dumbbell Shoulder Press', 'lb', 10],
    ['Incline Push-Up', 'reps', 8],
    ['Dumbbell Bicep Curl', 'lb', 10],
  ]],
  ['lower-body', 'Lower Body', 'blue', [
    ['Barbell Squat', 'lb', 8],
    ['Romanian Deadlift', 'lb', 8],
    ['Leg Press', 'lb', 10],
    ['Dumbbell Step Ups', 'lb', 8],
    ['Standing Dumbbell Calf Raise', 'lb', 12],
  ]],
  ['core', 'Core', 'mint', [
    ['Plank', 'sec', 60],
    ['Cable Crunch', 'lb', 12],
    ['Hanging Leg Raise', 'reps', 10],
    ['Dead Bug', 'reps', 8],
    ['Side Bridge', 'reps', 8],
  ]],
];

// Editable starting entries in pounds. A child starts with no added load.
const starterLoads = new Map([
  ['Dumbbell Bench Press', { dad: 15, mom: 10 }],
  ['Seated Cable Rows', { dad: 25, mom: 15 }],
  ['Dumbbell Shoulder Press', { dad: 10, mom: 5 }],
  ['Dumbbell Bicep Curl', { dad: 10, mom: 5 }],
  ['Barbell Squat', { dad: 15, mom: 10 }],
  ['Romanian Deadlift', { dad: 20, mom: 10 }],
  ['Leg Press', { dad: 25, mom: 15 }],
  ['Dumbbell Step Ups', { dad: 10, mom: 5 }],
  ['Standing Dumbbell Calf Raise', { dad: 10, mom: 5 }],
  ['Cable Crunch', { dad: 15, mom: 10 }],
]);

function starterRoutine([id, name, color, exercises]) {
  return {
    id, name, color, restSeconds: defaultRestSeconds,
    exercises: exercises.map(([name, unit, target]) => ({ name, unit, target, setCount: defaultSetCount })),
  };
}

export function createState() {
  const people = [
    { id: 'dad', name: 'Dad', color: 'coral' },
    { id: 'mom', name: 'Mom', color: 'blue' },
    { id: 'child-1', name: 'Child 1', color: 'mint' },
  ];
  return {
    starterRevision,
    people,
    selected: [...defaultSelected],
    routines: starters.map(starterRoutine),
    active: null,
    history: [],
  };
}

export function upgradeStarterDefaults(state) {
  if (state.starterRevision >= starterRevision) return state;
  const routines = state.routines.map(routine => {
    const starter = starters.find(([id]) => id === routine.id);
    if (!starter) return routine;
    const [, name, color, exercises] = starter;
    if (routine.name !== name || routine.color !== color || routine.restSeconds !== defaultRestSeconds || routine.exercises.length !== 3) {
      return routine;
    }
    const unchanged = routine.exercises.every((exercise, index) => {
      const [name, unit, target] = exercises[index];
      return exercise.name === name && exercise.unit === unit && exercise.target === target && exercise.setCount === 3;
    });
    return unchanged ? starterRoutine(starter) : routine;
  });
  const hadDefaultCrew = state.selected.length === previousSelected.length && state.selected.every((id, index) => id === previousSelected[index]);
  return { ...state, routines, starterRevision, selected: hadDefaultCrew ? [...defaultSelected] : state.selected };
}

export function createWorkout(state, routine, now = Date.now()) {
  const selected = state.people.filter(person => state.selected.includes(person.id));
  const people = selected.length ? selected : state.people.slice(0, 1);
  return {
    routineName: routine.name,
    color: routine.color,
    people,
    visible: people.map(person => person.id),
    startedAt: now,
    restSeconds: routine.restSeconds,
    restUntil: null,
    exerciseIndex: 0,
    exercises: routine.exercises.map(exercise => ({
      name: exercise.name,
      unit: exercise.unit,
      target: exercise.target,
      logs: people.map(person => plannedSets(state.history, exercise, person, exercise.setCount)),
    })),
  };
}

function plannedSets(history, exercise, person, count) {
  const previous = lastSets(history, exercise, person);
  const load = exercise.unit === 'lb' ? starterLoads.get(exercise.name)?.[person.id] ?? 0 : 0;
  return Array.from({ length: count }, (_, index) => {
    const prior = previous.at(index) ?? previous.at(-1);
    return { target: prior?.target ?? exercise.target ?? 8, load: prior?.load ?? load, done: false };
  });
}

export function visiblePeople(workout) {
  return workout.people.map((person, index) => ({ ...person, index }))
    .filter(person => !workout.visible || workout.visible.includes(person.id));
}

export function togglePerson(state, id) {
  const workout = state.active;
  const visible = visiblePeople(workout).map(person => person.id);
  if (visible.includes(id)) {
    if (visible.length > 1) workout.visible = visible.filter(personID => personID !== id);
    return;
  }
  if (!workout.people.some(person => person.id === id)) {
    const person = state.people.find(entry => entry.id === id);
    workout.people.push(person);
    for (const exercise of workout.exercises) {
      const defaults = { ...exercise, target: exercise.target ?? exercise.logs[0][0].target };
      exercise.logs.push(plannedSets(state.history, defaults, person, exercise.logs[0].length));
    }
  }
  workout.visible = [...visible, id];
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

export function nextSetIndex(sets) {
  return sets.findIndex(set => !set.done && !set.skipped);
}

export function toggleSet(workout, exercise, personIndex, setIndex, now = Date.now()) {
  const sets = exercise.logs[personIndex];
  const set = sets[setIndex];
  if (!set || set.skipped) return false;
  const available = set.done ? sets.findLastIndex(entry => entry.done) : nextSetIndex(sets);
  if (available !== setIndex) return false;
  set.done = !set.done;
  if (set.done) {
    set.completedAt = now;
    if (workout.restSeconds > 0) workout.restUntil = now + workout.restSeconds * 1000;
  } else {
    delete set.completedAt;
  }
  return true;
}

export function baseSet(sets) {
  return sets.find(set => !set.done && !set.skipped && !set.customTarget)
    ?? sets[nextSetIndex(sets)] ?? sets.findLast(set => set.done) ?? sets[0];
}

export function setBaseValue(sets, field, value) {
  const reference = baseSet(sets);
  const base = reference[field];
  for (const set of sets) {
    if (set.done) continue;
    if (field === 'target' && set !== reference && (set.customTarget || set.target !== base)) continue;
    set[field] = value;
  }
}

export function stepLoad(value, unit, direction) {
  const increment = unit === 'kg' ? 2.5 : 5;
  const position = value / increment;
  return Math.max(0, (direction > 0 ? Math.floor(position) + 1 : Math.ceil(position) - 1) * increment);
}

export function resizeSets(exercise, direction) {
  const count = exercise.logs[0].length;
  if (direction > 0 && count < 20) {
    for (const sets of exercise.logs) {
      const base = baseSet(sets);
      const added = { target: base.target, load: base.load, done: false };
      const finalOptions = sets.findIndex(set => !set.done && (set.skipped || set.customTarget));
      sets.splice(finalOptions === -1 ? count : finalOptions, 0, added);
    }
  } else if (direction < 0 && count > 1 && exercise.logs.every(sets => !sets.at(-1).done)) {
    for (const sets of exercise.logs) sets.pop();
  }
}

export function workoutSeconds(workout, now = Date.now()) {
  const completed = workout.exercises.flatMap(exercise => exercise.logs.flat())
    .reduce((latest, set) => set.done && set.completedAt ? Math.max(latest, set.completedAt) : latest, 0);
  const end = workout.finishedAt ? completed || workout.finishedAt : now;
  const seconds = Math.floor((end - workout.startedAt) / 1000);
  return seconds >= 0 && seconds <= 10800 ? seconds : null;
}

export function createExerciseTimer(workout, exerciseIndex, now = Date.now()) {
  const exercise = workout.exercises[exerciseIndex];
  const unitMultiplier = exercise.unit === 'min' ? 60 : 1;
  const entries = visiblePeople(workout).flatMap(person => {
    const sets = exercise.logs[person.index];
    const index = nextSetIndex(sets);
    return index < 0 ? [] : [{ personIndex: person.index, index, seconds: sets[index].target * unitMultiplier }];
  });
  const duration = entries[0]?.seconds;
  if (!duration || !entries.every(entry => entry.seconds === duration)) return null;
  const readyAt = now + 5000;
  return { exerciseIndex, entries, readyAt, endsAt: readyAt + duration * 1000 };
}

export function finishTimedSets(workout, now = Date.now()) {
  const timer = workout.exerciseTimer;
  if (!timer || now < timer.endsAt) return;
  const exercise = workout.exercises[timer.exerciseIndex];
  for (const entry of timer.entries) {
    if (nextSetIndex(exercise.logs[entry.personIndex]) === entry.index) {
      toggleSet(workout, exercise, entry.personIndex, entry.index, timer.endsAt);
    }
  }
  workout.exerciseTimer = null;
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
