import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { completeWorkout, createState, createWorkout, restRemaining, toggleSet } from '../site/assets/workout-state.mjs';

test('first visit uses the iOS starter templates, three people, and two minutes of rest', () => {
  const models = readFileSync(new URL('../StrengthLog/Models.swift', import.meta.url), 'utf8');
  const template = models.split('struct StarterRoutineTemplate: Identifiable {')[1].split('func makeRoutine()')[0];
  const units = { pounds: 'lb', repetitions: 'reps', seconds: 'sec' };
  const expected = Array.from(template.matchAll(/id: "([^"]+)",\s+name: "([^"]+)"([\s\S]*?)(?=StarterRoutineTemplate\(|$)/g),
    ([, id, name, body]) => ({
      id, name,
      exercises: Array.from(body.matchAll(/name: "([^"]+)", unit: \.(\w+), setCount: (\d+), target: (\d+)/g),
        ([, name, unit, sets, target]) => ({ name, unit: units[unit], setCount: Number(sets), target: Number(target) })),
    }));
  const state = createState();
  assert.equal(expected.length, 3);
  assert.deepEqual(state.routines.map(({ id, name, exercises }) => ({ id, name, exercises })), expected);
  assert.ok(state.routines.every(routine => routine.restSeconds === 120));
  assert.deepEqual(state.people.map(person => person.name), ['Dad', 'Mom', 'Child 1']);
  assert.deepEqual(state.selected, state.people.map(person => person.id));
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
