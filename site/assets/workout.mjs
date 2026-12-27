import {
  storageKey, defaultRestSeconds, createState, createWorkout, restRemaining, toggleSet, completeWorkout,
} from './workout-state.mjs';

const screen = document.querySelector('#screen');
const editor = document.querySelector('#editor');
const warning = document.querySelector('#storage-warning');
const announcement = document.querySelector('#announcement');
const units = { lb: 'Pounds', kg: 'Kilograms', reps: 'Reps', sec: 'Seconds', min: 'Minutes' };
const date = new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'short' });
const colors = ['coral', 'blue', 'mint'];
let state = createState();
let stored;
let view = 'workout';
let editorOpener;

function showWarning(message) {
  warning.textContent = message;
  warning.hidden = !message;
}

function load() {
  try {
    const serialized = localStorage.getItem(storageKey);
    const saved = serialized === null ? createState() : JSON.parse(serialized);
    if (![saved.people, saved.selected, saved.routines, saved.history].every(Array.isArray)) {
      throw new Error('Invalid workout data');
    }
    state = saved;
    stored = serialized;
    showWarning('');
  } catch {
    stored = undefined;
    showWarning('Saved workouts could not be opened. Changes will only last until you leave this page.');
  }
}

function update(change) {
  try {
    if (stored !== undefined && localStorage.getItem(storageKey) !== stored) {
      syncTabs();
      return false;
    }
  } catch {
    stored = undefined;
    showWarning('Browser storage is unavailable. Changes will only last until you leave this page.');
  }
  change(state);
  if (stored === undefined) return true;
  try {
    const serialized = JSON.stringify(state);
    localStorage.setItem(storageKey, serialized);
    stored = serialized;
    showWarning('');
  } catch {
    showWarning('Changes could not be saved. Leave this page open to keep them available.');
  }
  return true;
}

function syncTabs() {
  load();
  editor.close();
  render();
}

window.addEventListener('storage', event => {
  if (event.key === storageKey || event.key === null) syncTabs();
});

function escape(value) {
  const entities = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
  return String(value).replace(/[&<>"']/g, character => entities[character]);
}

function color(value) {
  return colors.includes(value) ? value : 'coral';
}

function avatar(person) {
  const initials = person.name.split(/\s+/).slice(0, 2).map(word => Array.from(word)[0]).join('');
  return `<span class="avatar tone-${color(person.color)}" aria-hidden="true">${escape(initials)}</span>`;
}

function clock(seconds) {
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, '0')}`;
}

function weighted(unit) {
  return unit === 'lb' || unit === 'kg';
}

function targetLabel(unit) {
  return weighted(unit) ? 'Reps' : units[unit];
}

function plural(count, noun) {
  return `${count} ${noun}${count === 1 ? '' : 's'}`;
}

function home() {
  const routines = state.routines.map((routine, index) => `
    <article class="routine tone-${color(routine.color)}">
      <div class="routine-heading">
        <div><h3>${escape(routine.name)}</h3><p>${plural(routine.exercises.length, 'exercise')} · ${routine.restSeconds ? `${clock(routine.restSeconds)} rest` : 'Rest timer off'}</p></div>
        <button class="button quiet" data-action="start" data-index="${index}" aria-label="Start ${escape(routine.name)}" ${state.selected.length ? '' : 'disabled'}>Start <span aria-hidden="true">→</span></button>
      </div>
      <p class="routine-exercises">${routine.exercises.map(exercise => escape(exercise.name)).join(' · ')}</p>
      <button class="text-button" data-action="edit-routine" data-index="${index}" aria-label="Edit ${escape(routine.name)}">Edit routine</button>
    </article>`).join('');
  return `
    <div class="page-heading"><h1 tabindex="-1">Workout</h1><p>Choose a routine and who’s training today.</p></div>
    <div class="dashboard">
      <section class="panel crew" aria-labelledby="crew-title">
        <div class="section-heading"><h2 id="crew-title">People</h2><button class="text-button" data-action="edit-people">Edit names</button></div>
        <div class="crew-options">${state.people.map((person, index) => `<label class="crew-row tone-${color(person.color)}">
          ${avatar(person)} <span>${escape(person.name)}</span>
          <input type="checkbox" data-person="${index}" ${state.selected.includes(person.id) ? 'checked' : ''}>
        </label>`).join('')}</div>
        <p class="crew-count" aria-live="polite">${state.selected.length ? `${plural(state.selected.length, 'participant')} selected` : 'Select at least one person to start.'}</p>
      </section>
      <section class="routines" aria-labelledby="routines-title">
        <div class="section-heading"><h2 id="routines-title">Quick start</h2><button class="text-button" data-action="new-routine">+ New routine</button></div>
        ${routines}
      </section>
    </div>`;
}

function setsTable(exercise, people) {
  return `<div class="people-logs" style="--people: ${people.length}">
    ${people.map((person, personIndex) => `<section class="person-log tone-${color(person.color)}">
      <h3>${avatar(person)} <span>${escape(person.name)}</span></h3>
      ${exercise.logs[personIndex].map((set, setIndex) => {
        const label = `${escape(person.name)}, set ${setIndex + 1}`;
        const attributes = `data-person-index="${personIndex}" data-set-index="${setIndex}"`;
        return `<div class="set-entry ${set.done ? 'set-done' : ''}">
          <span class="set-label">Set ${setIndex + 1}</span>
          <div class="set-values">
            ${weighted(exercise.unit) ? `<label>${exercise.unit}<input type="number" min="0" step="any" inputmode="decimal" value="${set.load}" data-value="load" ${attributes} aria-label="${label}, load in ${units[exercise.unit].toLowerCase()}" ${set.done ? 'disabled' : ''}></label>` : ''}
            <label>${targetLabel(exercise.unit)}<input type="number" min="1" step="${exercise.unit === 'min' ? 'any' : '1'}" inputmode="${exercise.unit === 'min' ? 'decimal' : 'numeric'}" value="${set.target}" data-value="target" ${attributes} aria-label="${label}, ${targetLabel(exercise.unit).toLowerCase()}" ${set.done ? 'disabled' : ''}></label>
          </div>
          <button class="button set-action ${set.done ? 'logged' : 'quiet'}" data-action="toggle-set" ${attributes} aria-label="${set.done ? 'Undo' : 'Log'} ${label}">${set.done ? '✓ Logged' : 'Log set'}</button>
        </div>`;
      }).join('')}
    </section>`).join('')}
  </div>`;
}

function countSets(exercise) {
  return exercise.logs.flat().filter(set => set.done).length;
}

function activeWorkout(workout) {
  const { exerciseIndex, exercises } = workout;
  const exercise = exercises[exerciseIndex];
  return `
    <div class="page-heading active-heading"><div><h1 tabindex="-1">${escape(workout.routineName)}</h1><p>${plural(exercises.reduce((sum, entry) => sum + countSets(entry), 0), 'set')} logged</p></div>
      <button class="button primary" data-action="finish">Finish workout</button>
    </div>
    ${workout.restSeconds ? `<section class="rest-bar" aria-label="Rest timer">
      <div><span id="rest-label">Rest timer</span><strong id="rest-clock" role="timer" aria-labelledby="rest-label"></strong></div>
      <button class="button" data-action="rest" id="rest-action">Start rest</button>
    </section>` : ''}
    <div class="active-layout">
      <section class="panel exercise-panel" aria-labelledby="exercise-title">
        <div class="section-heading exercise-heading"><div><p>Exercise ${exerciseIndex + 1} of ${exercises.length}</p><h2 id="exercise-title" tabindex="-1">${escape(exercise.name)}</h2></div></div>
        ${setsTable(exercise, workout.people)}
        <div class="exercise-nav">
          <button class="button quiet" data-action="exercise" data-index="${exerciseIndex - 1}" ${exerciseIndex === 0 ? 'disabled' : ''}>← Previous</button>
          <button class="button quiet" data-action="exercise" data-index="${exerciseIndex + 1}" ${exerciseIndex === exercises.length - 1 ? 'disabled' : ''}>Next →</button>
        </div>
      </section>
      <section class="panel exercise-list" aria-labelledby="exercise-list-title">
        <h2 id="exercise-list-title">Exercises</h2>
        ${exercises.map((entry, index) => `<button data-action="exercise" data-index="${index}" ${index === exerciseIndex ? 'aria-current="step"' : ''}>
          <span>${escape(entry.name)}</span><small>${countSets(entry)} / ${entry.logs.flat().length} sets</small>
        </button>`).join('')}
      </section>
    </div>`;
}

function history() {
  return `<div class="page-heading"><h1 tabindex="-1">History</h1><p>Completed workouts and each person’s logged sets.</p></div>
    <div class="history-list">${state.history.length ? state.history.map(workout => `
      <details class="panel history-entry tone-${color(workout.color)}">
        <summary><strong>${escape(workout.routineName)}</strong><span>${date.format(workout.finishedAt)} · ${plural(workout.exercises.reduce((sum, exercise) => sum + countSets(exercise), 0), 'set')}</span></summary>
        ${workout.exercises.map(exercise => `<section class="history-exercise"><h2>${escape(exercise.name)}</h2>
          ${exercise.logs.map((sets, index) => sets.length ? `<div class="history-person">${avatar(workout.people[index])}
            <div><strong>${escape(workout.people[index].name)}</strong><p>${sets.map(set => {
              const target = `${set.target} ${weighted(exercise.unit) ? 'reps' : exercise.unit}`;
              return weighted(exercise.unit) ? `${set.load} ${exercise.unit} × ${target}` : target;
            }).join(' · ')}</p></div></div>` : '').join('')}
        </section>`).join('')}
      </details>`).join('') : '<p class="panel empty-state">Your first workout will appear here after you finish it.</p>'}</div>`;
}

function render(focus) {
  document.querySelectorAll('[data-view]').forEach(button => {
    if (button.dataset.view === view) button.setAttribute('aria-current', 'page');
    else button.removeAttribute('aria-current');
  });
  screen.innerHTML = view === 'history' ? history() : state.active ? activeWorkout(state.active) : home();
  renderTimer();
  if (focus) screen.querySelector(focus)?.focus();
}

function renderTimer() {
  const display = screen.querySelector('#rest-clock');
  if (!display) return;
  const workout = state.active;
  const seconds = restRemaining(workout);
  const label = screen.querySelector('#rest-label');
  const action = screen.querySelector('#rest-action');
  const labelText = workout.restUntil && seconds === 0 ? 'Rest complete' : 'Rest timer';
  if (labelText !== label.textContent) {
    label.textContent = labelText;
    if (labelText === 'Rest complete') announcement.textContent = labelText;
  }
  const time = clock(workout.restUntil ? seconds : workout.restSeconds);
  if (display.textContent !== time) display.textContent = time;
  const actionText = seconds ? 'Skip rest' : 'Start rest';
  if (action.textContent !== actionText) action.textContent = actionText;
}

function showEditor(button, title, contents, action) {
  editorOpener = button;
  editor.innerHTML = `<form data-editor="${action}"><h2 id="editor-title">${title}</h2>${contents}</form>`;
  editor.showModal();
}

function editorActions(saveLabel = 'Save') {
  return `<div class="dialog-actions"><button type="button" class="button quiet" data-action="close-editor">Cancel</button><button class="button primary">${saveLabel}</button></div>`;
}

function exerciseFields(exercise = { name: '', unit: 'lb', setCount: 3, target: 8 }) {
  return `<fieldset class="exercise-fields"><legend>Exercise</legend>
    <label>Name<input name="exercise" required maxlength="80" value="${escape(exercise.name)}"></label>
    <div class="exercise-options">
      <label>Unit<select name="unit">${Object.entries(units).map(([unit, label]) => `<option value="${unit}" ${exercise.unit === unit ? 'selected' : ''}>${label}</option>`).join('')}</select></label>
      <label>Sets<input type="number" name="sets" required min="1" max="20" value="${exercise.setCount}"></label>
      <label>Target<input type="number" name="target" required min="1" step="1" value="${exercise.target}"></label>
    </div>
    <button type="button" class="text-button" data-action="remove-exercise" aria-label="Remove ${escape(exercise.name || 'exercise')}">Remove</button>
  </fieldset>`;
}

function syncRemoveButtons() {
  const buttons = editor.querySelectorAll('[data-action="remove-exercise"]');
  buttons.forEach(button => { button.disabled = buttons.length === 1; });
}

function editRoutine(button, index) {
  const routine = state.routines[index] ?? { name: '', restSeconds: defaultRestSeconds, exercises: [undefined] };
  showEditor(button, routine.name ? 'Edit routine' : 'New routine', `
    <label>Routine name<input name="name" required maxlength="60" value="${escape(routine.name)}" autofocus></label>
    <label>Rest in minutes <small>(0 turns it off)</small><input type="number" name="rest" required min="0" max="30" value="${routine.restSeconds / 60}"></label>
    <div id="exercise-fields">${routine.exercises.map(exerciseFields).join('')}</div>
    <button type="button" class="text-button" data-action="add-exercise">+ Add exercise</button>
    <input type="hidden" name="index" value="${Number.isFinite(index) ? index : ''}">
    ${editorActions()}`, 'routine');
  syncRemoveButtons();
}

editor.addEventListener('close', () => editorOpener?.focus());
editor.addEventListener('submit', event => {
  event.preventDefault();
  const form = event.target;
  const fields = new FormData(form);
  const kind = form.dataset.editor;
  for (const input of form.querySelectorAll('input[required]:not([type="number"])')) {
    if (!input.value.trim()) {
      input.value = '';
      input.reportValidity();
      return;
    }
  }
  if (kind === 'people') {
    const names = fields.getAll('person');
    if (!update(next => {
      next.people = next.people.map((person, index) => ({ ...person, name: names[index].trim() }));
    })) return;
  } else if (kind === 'routine') {
    const index = fields.get('index');
    const exerciseUnits = fields.getAll('unit');
    const setCounts = fields.getAll('sets');
    const targets = fields.getAll('target');
    const exercises = fields.getAll('exercise').map((name, position) => ({
      name: name.trim(), unit: exerciseUnits[position], setCount: Number(setCounts[position]),
      target: Number(targets[position]),
    }));
    const values = { name: fields.get('name').trim(), restSeconds: Number(fields.get('rest')) * 60, exercises };
    if (!update(next => {
      if (index === '') next.routines.push({ ...values, color: colors[next.routines.length % colors.length] });
      else Object.assign(next.routines[index], values);
    })) return;
  } else if (!update(next => {
    const finished = completeWorkout(next.active);
    if (finished.exercises.length) next.history.unshift(finished);
    next.active = null;
    view = finished.exercises.length ? 'history' : 'workout';
  })) return;
  editor.close();
  const focus = kind === 'people' ? '[data-action="edit-people"]' : kind === 'routine' ? '[data-action="new-routine"]' : 'h1';
  render(focus);
});

function lookupSet(input) {
  const exercise = state.active.exercises[state.active.exerciseIndex];
  return exercise.logs[input.dataset.personIndex][input.dataset.setIndex];
}

screen.addEventListener('input', event => {
  const input = event.target;
  if (input.matches('[data-value]') && input.value !== '' && input.validity.valid) {
    update(() => lookupSet(input)[input.dataset.value] = input.valueAsNumber);
  }
});

screen.addEventListener('change', event => {
  const input = event.target;
  if (input.matches('[data-value]')) {
    input.value = lookupSet(input)[input.dataset.value];
  }
  if (input.matches('[data-person]')) {
    const person = state.people[input.dataset.person];
    if (!update(next => {
      next.selected = input.checked ? [...next.selected, person.id] : next.selected.filter(id => id !== person.id);
    })) return;
    render(`[data-person="${input.dataset.person}"]`);
  }
});

document.addEventListener('click', event => {
  const button = event.target.closest('button');
  if (!button) return;
  if (button.dataset.view) {
    view = button.dataset.view;
    render('h1');
    return;
  }
  const index = Number(button.dataset.index);
  const workout = state.active;
  switch (button.dataset.action) {
    case 'start':
      if (update(next => { next.active ??= createWorkout(next, next.routines[index]); })) render('h1');
      break;
    case 'edit-people':
      showEditor(button, 'Edit names', state.people.map((person, position) => `
        <label>Person ${position + 1}<input name="person" required maxlength="40" value="${escape(person.name)}"></label>`).join('') + editorActions(), 'people');
      break;
    case 'edit-routine':
    case 'new-routine':
      editRoutine(button, index);
      break;
    case 'close-editor':
      editor.close();
      break;
    case 'add-exercise': {
      const fields = editor.querySelector('#exercise-fields');
      fields.insertAdjacentHTML('beforeend', exerciseFields());
      fields.lastElementChild.querySelector('input').focus();
      syncRemoveButtons();
      break;
    }
    case 'remove-exercise':
      button.closest('fieldset').remove();
      syncRemoveButtons();
      editor.querySelector('[data-action="add-exercise"]').focus();
      break;
    case 'exercise':
      if (update(() => workout.exerciseIndex = index)) render('#exercise-title');
      break;
    case 'toggle-set': {
      const { personIndex, setIndex } = button.dataset;
      const exercise = workout.exercises[workout.exerciseIndex];
      const set = exercise.logs[personIndex][setIndex];
      if (!update(() => toggleSet(workout, exercise, personIndex, setIndex))) return;
      announcement.textContent = set.done ? 'Set logged' : 'Set reopened';
      render(`[data-action="toggle-set"][data-person-index="${personIndex}"][data-set-index="${setIndex}"]`);
      break;
    }
    case 'rest':
      if (update(() => workout.restUntil = restRemaining(workout) ? null : Date.now() + workout.restSeconds * 1000)) renderTimer();
      break;
    case 'finish': {
      const hasSets = workout.exercises.some(exercise => countSets(exercise));
      showEditor(button, hasSets ? 'Finish workout?' : 'End workout?',
        `<p>${hasSets ? 'Logged sets will be saved to your history.' : 'This workout has no logged sets to save.'}</p>${editorActions(hasSets ? 'Finish workout' : 'End workout')}`, 'finish');
      break;
    }
  }
});

load();
render();
setInterval(renderTimer, 250);
