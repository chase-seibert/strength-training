import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import {
  completeWorkout, createState, createWorkout, restRemaining, toggleSet, visiblePeople,
  togglePerson, nextSetIndex, resizeSets, setBaseValue, stepLoad, createExerciseTimer,
  finishTimedSets, workoutSeconds, upgradeStarterDefaults,
} from '../site/assets/workout-state.mjs';

test('new routines have five catalog exercises, two sets, and two minutes of rest', () => {
  const catalog = JSON.parse(readFileSync(new URL('../StrengthLog/Resources/exercise-catalog.json', import.meta.url), 'utf8'));
  const units = { pounds: 'lb', repetitions: 'reps', seconds: 'sec' };
  const catalogUnits = new Map(catalog.map(exercise => [exercise.name, units[exercise.unit]]));
  const state = createState();
  assert.deepEqual(state.routines.map(routine => routine.name), ['Upper Body', 'Lower Body', 'Core']);
  for (const routine of state.routines) {
    assert.equal(routine.restSeconds, 120);
    assert.equal(new Set(routine.exercises.map(exercise => exercise.name)).size, 5);
    for (const exercise of routine.exercises) {
      assert.equal(exercise.unit, catalogUnits.get(exercise.name), exercise.name);
      assert.equal(exercise.setCount, 2);
    }
  }
  assert.deepEqual(state.people.map(person => person.name), ['Dad', 'Mom', 'Child 1']);
  assert.deepEqual(state.selected, ['dad', 'child-1']);
});

test('weights seed separately for each person and Mom joins only when selected', () => {
  const state = createState();
  for (const routine of state.routines) {
    state.active = createWorkout(state, routine);
    assert.deepEqual(visiblePeople(state.active).map(person => person.id), ['dad', 'child-1']);
    togglePerson(state, 'mom');
    assert.deepEqual(state.selected, ['dad', 'child-1']);
    for (const exercise of state.active.exercises) {
      const [dad, child, mom] = exercise.logs;
      assert.ok(exercise.logs.every(sets => sets.length === 2));
      assert.ok(child.every(set => set.load === 0));
      if (exercise.unit === 'lb') {
        assert.ok(dad[0].load > mom[0].load && mom[0].load > 0, exercise.name);
        assert.equal(dad[0].load, dad[1].load);
        assert.equal(mom[0].load, mom[1].load);
      }
    }
  }
});

test('the upgrade replaces untouched defaults and preserves edits and workout records', () => {
  const previous = createState();
  delete previous.starterRevision;
  previous.selected = ['dad', 'mom', 'child-1'];
  for (const routine of previous.routines) {
    routine.exercises = routine.exercises.slice(0, 3).map(exercise => ({ ...exercise, setCount: 3 }));
  }
  previous.routines[1].restSeconds = 180;
  previous.routines.push({ name: 'Custom', exercises: [{ name: 'Custom exercise', setCount: 4 }] });
  previous.active = createWorkout(previous, previous.routines[0]);
  toggleSet(previous.active, previous.active.exercises[0], 0, 0);
  previous.history.push(completeWorkout(previous.active));
  const upgraded = upgradeStarterDefaults(previous);
  assert.deepEqual(upgraded.routines.map(routine => routine.exercises.length), [5, 3, 5, 1]);
  assert.deepEqual(upgraded.selected, ['dad', 'child-1']);
  assert.deepEqual(upgraded.routines[1], previous.routines[1]);
  assert.deepEqual(upgraded.routines[3], previous.routines[3]);
  assert.deepEqual(upgraded.active, previous.active);
  assert.deepEqual(upgraded.history, previous.history);
  assert.equal(upgradeStarterDefaults(upgraded), upgraded);
  previous.selected = ['mom'];
  assert.deepEqual(upgradeStarterDefaults(previous).selected, ['mom']);
});

test('logging a set restarts the countdown and the deadline survives serialization', () => {
  const state = createState();
  const workout = createWorkout(state, state.routines[0], 1000);
  const [exercise] = workout.exercises;
  toggleSet(workout, exercise, 0, 0, 2000);
  assert.equal(restRemaining(workout, 2000), 120);
  assert.equal(restRemaining(JSON.parse(JSON.stringify(workout)), 63000), 59);
  toggleSet(workout, exercise, 1, 0, 64000);
  toggleSet(workout, exercise, 0, 0, 65000);
  assert.equal(exercise.logs[0][0].done, false);
  assert.equal(exercise.logs[1][0].done, true);
  assert.equal(restRemaining(workout, 65000), 119);
  assert.equal(restRemaining(workout, 184000), 0);
});

test('history keeps completed sets per person and seeds the next workout independently', () => {
  const state = createState();
  state.selected = ['mom', 'child-1'];
  const routine = state.routines[2];
  const workout = createWorkout(state, routine);
  assert.deepEqual(workout.people.map(person => person.id), state.selected);
  const [plank, crunch] = workout.exercises;
  plank.logs[0][0].target = 75;
  crunch.logs[1][0].load = 12.5;
  toggleSet(workout, plank, 0, 0);
  toggleSet(workout, crunch, 1, 0);
  const completed = JSON.parse(JSON.stringify(completeWorkout(workout)));
  assert.deepEqual(completed.exercises.map(entry => entry.logs.map(sets => sets.length)), [[1, 0], [0, 1]]);
  state.history.unshift(completed);
  state.selected = ['child-1', 'dad', 'mom'];
  state.people[1] = { ...state.people[1], name: 'Renamed' };
  const next = createWorkout(state, routine);
  assert.equal(next.exercises[0].logs[1][0].target, 75);
  assert.equal(next.exercises[1].logs[2][0].load, 12.5);
  assert.equal(next.exercises[0].logs[0][0].target, 60);
  assert.equal(next.exercises[1].logs[2][0].done, false);
  assert.equal(completed.people[0].name, 'Mom');
});

test('routines can disable the rest countdown', () => {
  const state = createState();
  const workout = createWorkout(state, { ...state.routines[0], restSeconds: 0 });
  toggleSet(workout, workout.exercises[0], 0, 0);
  assert.equal(workout.restUntil, null);
});

test('the shared set grid logs in order and preserves completed measurements during edits', () => {
  const state = createState();
  const workout = createWorkout(state, state.routines[0]);
  const exercise = workout.exercises[0];
  const sets = exercise.logs[0];
  assert.equal(toggleSet(workout, exercise, 0, 2), false);
  setBaseValue(sets, 'load', 32.5);
  assert.equal(toggleSet(workout, exercise, 0, 0), true);
  resizeSets(exercise, 1);
  sets[2].target = 6;
  sets[2].customTarget = true;
  setBaseValue(sets, 'target', 12);
  setBaseValue(sets, 'load', stepLoad(32.5, 'lb', 1));
  assert.deepEqual(sets.map(set => [set.target, set.load]), [[10, 32.5], [12, 35], [6, 35]]);
  resizeSets(exercise, 1);
  assert.ok(exercise.logs.every(log => log.length === 4));
  assert.equal(sets.at(-1).target, 6);
  assert.equal(nextSetIndex(sets), 1);
  assert.equal(toggleSet(workout, exercise, 0, 1), true);
  assert.equal(toggleSet(workout, exercise, 0, 0), false);
});

test('switching the active crew preserves individual logs and the shared set count', () => {
  const state = createState();
  state.selected = ['dad'];
  state.active = createWorkout(state, state.routines[0]);
  const workout = state.active;
  const exercise = workout.exercises[0];
  delete workout.visible; // The first web release stored only the selected people.
  resizeSets(exercise, 1);
  toggleSet(workout, exercise, 0, 0);
  togglePerson(state, 'mom');
  assert.deepEqual(exercise.logs.map(sets => sets.length), [3, 3]);
  togglePerson(state, 'dad');
  assert.deepEqual(visiblePeople(workout).map(person => person.id), ['mom']);
  assert.equal(completeWorkout(workout).exercises[0].logs[0].length, 1);
  togglePerson(state, 'dad');
  assert.equal(exercise.logs[0][0].done, true);
});

test('an expired timed set completes once and starts rest at the recorded deadline', () => {
  const state = createState();
  const workout = createWorkout(state, state.routines[2], 1000);
  const [plank] = workout.exercises;
  plank.logs[1][0].target = 40;
  assert.equal(createExerciseTimer(workout, 0, 2000), null);
  plank.logs[1][0].target = 60;
  workout.exerciseTimer = createExerciseTimer(workout, 0, 2000);
  assert.equal(workout.exerciseTimer.readyAt, 7000);
  assert.equal(workout.exerciseTimer.endsAt, 67000);
  finishTimedSets(workout, 66000);
  assert.equal(plank.logs[0][0].done, false);
  finishTimedSets(workout, 69000);
  finishTimedSets(workout, 70000);
  assert.ok(plank.logs.every(sets => nextSetIndex(sets) === 1));
  assert.equal(restRemaining(workout, 70000), 117);
  assert.equal(workoutSeconds(completeWorkout(workout, 70000)), 66);
});
