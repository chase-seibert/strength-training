import {
  storageKey, defaultRestSeconds, createState, createWorkout, restRemaining, toggleSet, completeWorkout,
  visiblePeople, togglePerson, nextSetIndex, baseSet, setBaseValue, stepLoad, resizeSets, workoutSeconds,
  createExerciseTimer, finishTimedSets, defaultSetCount, upgradeStarterDefaults,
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
let selectedDay = null;
let finishedWorkout = null;
let scrollFrame = 0;
let scrollSave = 0;
let lastAnnouncedRest = null;
const starterImages = new Set([
  'Dumbbell_Bench_Press', 'Seated_Cable_Rows', 'Dumbbell_Shoulder_Press', 'Barbell_Squat',
  'Romanian_Deadlift', 'Leg_Press', 'Plank', 'Cable_Crunch', 'Hanging_Leg_Raise',
  'Incline_Push-Up', 'Dumbbell_Bicep_Curl', 'Dumbbell_Step_Ups', 'Standing_Dumbbell_Calf_Raise',
  'Dead_Bug', 'Side_Bridge',
]);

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
    state = upgradeStarterDefaults(saved);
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
  if (view === 'active' && state.active?.closed) view = 'workout';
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

function imageFor(exercise, className = 'exercise-thumbnail') {
  const key = exercise.name.replaceAll(' ', '_');
  return starterImages.has(key)
    ? `<img class="${className}" src="../assets/workout-exercises/${key}.webp" alt="">`
    : '';
}

function title(label, detail = '') {
  return `<div class="page-heading"><h1 tabindex="-1">${label}</h1>${detail ? `<p>${detail}</p>` : ''}</div>`;
}

function dateKey(value) {
  const day = new Date(value);
  return [day.getFullYear(), day.getMonth() + 1, day.getDate()].join('-');
}

function activity() {
  const days = new Map();
  for (const workout of state.history) {
    const key = dateKey(workout.finishedAt);
    if (!days.has(key)) days.set(key, []);
    days.get(key).push(workout);
  }
  const today = new Date();
  const first = new Date(today.getFullYear(), today.getMonth(), today.getDate() - today.getDay() - 21);
  const weekday = new Intl.DateTimeFormat(undefined, { weekday: 'short' });
  const fullDate = new Intl.DateTimeFormat(undefined, { dateStyle: 'long' });
  const dates = Array.from({ length: 28 }, (_, index) => {
    const day = new Date(first.getFullYear(), first.getMonth(), first.getDate() + index);
    return { day, key: dateKey(day) };
  });
  return `<section class="panel activity" aria-labelledby="activity-title">
    <div class="section-heading"><h2 id="activity-title">Activity</h2><span>4 weeks</span></div>
    <div class="activity-grid">
      ${dates.slice(0, 7).map(({ day }) => `<span aria-hidden="true">${weekday.format(day).slice(0, 1)}</span>`).join('')}
      ${dates.map(({ day, key }) => {
        const workouts = days.get(key);
        const content = `${day.getDate()}${workouts ? `<i class="tone-${color(workouts[0].color)}" aria-hidden="true"></i>` : ''}`;
        return workouts
          ? `<button data-action="history-day" data-day="${key}" aria-label="${fullDate.format(day)}, ${plural(workouts.length, 'workout')}">${content}</button>`
          : `<span ${key === dateKey(today) ? 'aria-current="date"' : ''}>${content}</span>`;
      }).join('')}
    </div>
  </section>`;
}

function routineRows(managing) {
  const routines = managing ? state.routines : state.routines.slice(0, 3);
  return routines.map((routine, index) => `<article class="routine panel tone-${color(routine.color)}">
    <button class="routine-start" data-action="start" data-index="${index}" aria-label="Start ${escape(routine.name)}">
      <span class="routine-icon" aria-hidden="true"><span class="dumbbell-icon"></span></span>
      <span><strong>${escape(routine.name)}</strong><small>${plural(routine.exercises.length, 'exercise')}${managing && routine.restSeconds ? ` · ${clock(routine.restSeconds)} rest` : ''}</small></span>
      <span class="play-icon" aria-hidden="true">▶</span>
    </button>
    ${managing ? `<button class="text-button" data-action="edit-routine" data-index="${index}" aria-label="Edit ${escape(routine.name)}">Edit</button>` : ''}
  </article>`).join('');
}

function home() {
  return `${title('Workout')}
    ${state.active ? `<button class="panel resume-card" data-action="resume">
      <span class="routine-icon tone-${color(state.active.color)}" aria-hidden="true"><span class="dumbbell-icon"></span></span>
      <span><strong>Active workout</strong><small>${escape(state.active.routineName)}</small><small id="resume-time"></small></span>
      <span class="resume-arrow" aria-hidden="true">›</span>
    </button>` : ''}
    <section class="routines" aria-labelledby="routines-title">
      <div class="section-heading"><h2 id="routines-title">Quick start</h2><button class="text-button" data-action="all-routines">All routines</button></div>
      ${routineRows(false)}
    </section>
    ${activity()}`;
}

function settings() {
  return `${title('Settings')}
    <section class="panel settings-panel" aria-labelledby="crew-title">
      <div class="section-heading"><h2 id="crew-title">People</h2><button class="text-button" data-action="edit-people">Edit names</button></div>
      ${state.people.map((person, index) => `<label class="crew-row tone-${color(person.color)}">
        ${avatar(person)} <span>${escape(person.name)}</span>
        <input type="checkbox" data-person="${index}" ${state.selected.includes(person.id) ? 'checked' : ''} ${state.selected.length === 1 && state.selected.includes(person.id) ? 'disabled' : ''}>
      </label>`).join('')}
      <p class="muted">Selected people join new workouts.</p>
    </section>
    <section class="panel settings-panel" aria-labelledby="appearance-title">
      <div class="section-heading"><h2 id="appearance-title">Appearance</h2>
        <select id="appearance" aria-label="Appearance">${['dark', 'light', 'system'].map(mode => `<option value="${mode}" ${(state.appearance ?? 'dark') === mode ? 'selected' : ''}>${mode[0].toUpperCase() + mode.slice(1)}</option>`).join('')}</select>
      </div>
    </section>`;
}

function stepper(person, sets, exercise, index, field) {
  const value = baseSet(sets)[field];
  const unit = field === 'load' ? exercise.unit : targetLabel(exercise.unit);
  const attr = `data-index="${index}" data-person-index="${person.index}" data-field="${field}"`;
  const disabled = nextSetIndex(sets) === -1 ? 'disabled' : '';
  const label = `${escape(person.name)}, ${field === 'load' ? 'load' : unit.toLowerCase()}`;
  return `<div class="stepper">
    <button class="round-button adjust" data-action="step" data-direction="-1" ${attr} ${disabled} aria-label="Decrease ${label}">−</button>
    <button class="step-value" data-action="edit-value" ${attr} ${disabled} aria-label="Edit ${label}, ${value}"><strong>${value}</strong><small>${unit}</small></button>
    <button class="round-button adjust" data-action="step" data-direction="1" ${attr} ${disabled} aria-label="Increase ${label}">+</button>
  </div>`;
}

function workoutMatrix(exercise, people, index) {
  return `<div class="people-logs" style="--people: ${people.length}">
    ${people.map(person => {
      const sets = exercise.logs[person.index];
      const next = nextSetIndex(sets);
      const lastDone = sets.findLastIndex(set => set.done);
      const skipped = sets.filter(set => set.skipped).length;
      const final = sets.findLast(set => !set.skipped);
      const attr = `data-index="${index}" data-person-index="${person.index}"`;
      return `<section class="person-log tone-${color(person.color)}" aria-label="${escape(person.name)}">
        ${weighted(exercise.unit) ? stepper(person, sets, exercise, index, 'load') : ''}
        ${stepper(person, sets, exercise, index, 'target')}
        <button class="round-button adjust more" data-action="set-options" ${attr} aria-label="Set options for ${escape(person.name)}">···</button>
        <div class="set-status">${skipped ? `${plural(skipped, 'set')} skipped` : final?.customTarget ? `Last set · ${final.target} ${targetLabel(exercise.unit).toLowerCase()}` : ''}</div>
        <div class="set-squares">
          ${sets.map((set, setIndex) => `<button class="set-square" data-action="toggle-set" ${attr} data-set-index="${setIndex}" aria-label="${set.skipped ? 'Skipped' : set.done ? 'Undo' : 'Log'} ${escape(person.name)}, set ${setIndex + 1}" aria-pressed="${set.done}" ${(set.done ? lastDone : next) === setIndex && !set.skipped ? '' : 'disabled'}>${set.skipped ? '–' : setIndex + 1}${set.done ? '<span aria-hidden="true">✓</span>' : ''}</button>`).join('')}
        </div>
      </section>`;
    }).join('')}
  </div>`;
}

function countSets(exercise) {
  return exercise.logs.flat().filter(set => set.done).length;
}

function activeWorkout(workout) {
  const order = state.people.map(person => person.id);
  const people = visiblePeople(workout).sort((left, right) => order.indexOf(left.id) - order.indexOf(right.id));
  return `<div class="workout-toolbar">
    <div class="workout-toolbar-row">
      <button class="round-button toolbar-button" data-action="close-workout" aria-label="Close workout">‹</button>
      <h1 id="current-exercise" tabindex="-1">${escape(workout.exercises[workout.exerciseIndex].name)}</h1>
      <div class="rest-header" id="rest-header" hidden><strong id="rest-clock" role="timer" aria-label="Rest remaining"></strong><button class="button quiet" data-action="skip-rest">Skip</button></div>
      <button class="round-button toolbar-button" data-action="exercise-menu" aria-label="Jump to exercise">≡</button>
    </div>
    <div class="participant-pills" aria-label="Workout participants">${state.people.map((person, index) => `
      <button data-action="toggle-person" data-index="${index}" class="participant-pill tone-${color(person.color)}" aria-pressed="${people.some(entry => entry.id === person.id)}">${avatar(person)}<span>${escape(person.name)}</span></button>`).join('')}
    </div>
    <div id="exercise-timer" class="exercise-timer" hidden><span id="exercise-timer-label"></span><strong id="exercise-clock" role="timer" aria-labelledby="exercise-timer-label"></strong><button class="button quiet" data-action="stop-exercise-timer">Stop</button></div>
  </div>
  <div class="exercise-cards">${workout.exercises.map((exercise, index) => {
    const sets = exercise.logs[0].length;
    const canLog = people.some(person => nextSetIndex(exercise.logs[person.index]) >= 0);
    const timed = exercise.unit === 'sec' || exercise.unit === 'min';
    const thumbnail = imageFor(exercise);
    return `<section class="panel exercise-card ${index === workout.exerciseIndex ? 'current' : ''}" data-card="${index}" aria-labelledby="exercise-title-${index}">
      <div class="exercise-heading">${thumbnail ? `<button class="form-thumbnail" data-action="form-image" data-index="${index}" aria-label="View ${escape(exercise.name)} form">${thumbnail}</button>` : ''}
        <div><h2 id="exercise-title-${index}" tabindex="-1">${escape(exercise.name)}</h2><p>${index + 1} of ${workout.exercises.length} · ${units[exercise.unit]}</p></div>
        ${timed ? `<button class="round-button toolbar-button timed-button" data-action="start-exercise-timer" data-index="${index}" ${canLog && !workout.exerciseTimer ? '' : 'disabled'} aria-label="Start timer for ${escape(exercise.name)}">◷</button>` : ''}
      </div>
      ${workoutMatrix(exercise, people, index)}
      <div class="exercise-actions">
        <div class="exercise-arrows">${index ? `<button class="round-button toolbar-button" data-action="exercise" data-index="${index - 1}" aria-label="Previous exercise">↑</button>` : ''}</div>
        <button class="round-button accent-button" data-action="resize-sets" data-index="${index}" data-direction="-1" aria-label="Remove set" ${sets === 1 || exercise.logs.some(log => log.at(-1).done) ? 'disabled' : ''}>−</button>
        <button class="button accent-button set-count" data-action="log-group" data-index="${index}" aria-label="Log next set for participants" ${canLog ? '' : 'disabled'}>✓ <span>1 set</span></button>
        <button class="round-button accent-button" data-action="resize-sets" data-index="${index}" data-direction="1" aria-label="Add set" ${sets >= 20 ? 'disabled' : ''}>+</button>
        <div class="exercise-arrows">${index < workout.exercises.length - 1 ? `<button class="round-button accent-button" data-action="exercise" data-index="${index + 1}" aria-label="Next exercise">↓</button>` : ''}</div>
      </div>
    </section>`;
  }).join('')}</div>
  <div class="complete-actions"><span id="workout-length"></span><button class="button primary" data-action="finish">Complete Workout</button></div>`;
}

function personWork(workout, personID) {
  const index = workout.people.findIndex(person => person.id === personID);
  if (index < 0) return { sets: 0, volume: 0 };
  const result = { sets: 0, volume: 0 };
  for (const exercise of workout.exercises) {
    for (const set of exercise.logs[index]) {
      if (!set.done) continue;
      result.sets += 1;
      if (weighted(exercise.unit)) result.volume += set.load * set.target * (exercise.unit === 'kg' ? 2.20462 : 1);
    }
  }
  return result;
}

function volumeLabel(value) {
  return Math.round(value).toLocaleString();
}

function progress() {
  const recent = state.history.filter(workout => workout.finishedAt >= Date.now() - 28 * 86400000);
  const records = selectedDay ? state.history.filter(workout => dateKey(workout.finishedAt) === selectedDay) : state.history;
  const totals = state.people.map(person => recent.reduce((sum, workout) => sum + personWork(workout, person.id).volume, 0));
  const max = Math.max(1, ...totals);
  return `${title('Progress', `${plural(state.history.length, 'workout')} all time`)}
    <section class="panel volume-panel"><div class="section-heading"><h2>Training volume</h2><span>4 weeks</span></div>
      ${state.people.map((person, index) => `<div class="volume-row tone-${color(person.color)}">
        <div>${avatar(person)} <strong>${escape(person.name)}</strong><span>${volumeLabel(totals[index])} lb × reps</span></div>
        <meter min="0" max="${max}" value="${totals[index]}" aria-label="${escape(person.name)}, four-week training volume"></meter>
      </div>`).join('')}
    </section>
    <section class="panel history-list" aria-labelledby="workout-history-title"><div class="section-heading"><h2 id="workout-history-title">${selectedDay ? 'Workouts that day' : 'Recent workouts'}</h2>${selectedDay ? '<button class="text-button" data-action="all-history">Show all</button>' : ''}</div>
    ${records.length ? records.map(workout => `
      <details class="history-entry tone-${color(workout.color)}">
        <summary><span class="history-icon dumbbell-icon" aria-hidden="true"></span><span><strong>${escape(workout.routineName)}</strong><small>${date.format(workout.finishedAt)}</small></span><span>${plural(workout.exercises.reduce((sum, exercise) => sum + countSets(exercise), 0), 'set')}</span></summary>
        ${workout.exercises.map(exercise => `<section class="history-exercise"><h3>${escape(exercise.name)}</h3>
          ${exercise.logs.map((sets, index) => sets.length ? `<div class="history-person">${avatar(workout.people[index])}
            <div><strong>${escape(workout.people[index].name)}</strong><p>${sets.map(set => {
              const target = `${set.target} ${weighted(exercise.unit) ? 'reps' : exercise.unit}`;
              return weighted(exercise.unit) ? `${set.load} ${exercise.unit} × ${target}` : target;
            }).join(' · ')}</p></div></div>` : '').join('')}
        </section>`).join('')}
      </details>`).join('') : '<p class="muted">Your completed workouts will appear here.</p>'}</section>`;
}

function completion(workout) {
  const seconds = workoutSeconds(workout);
  return `<section class="completion">
    <span class="completion-check" aria-hidden="true">✓</span>
    ${title('Workout complete', `${escape(workout.routineName)}${seconds === null ? '' : ` · ${clock(seconds)}`}`)}
    ${workout.people.map(person => {
      const stats = personWork(workout, person.id);
      if (!stats.sets) return '';
      return `<div class="panel completion-person">${avatar(person)}<strong>${escape(person.name)}</strong><span>${plural(stats.sets, 'set')} · ${volumeLabel(stats.volume)} lb × reps</span></div>`;
    }).join('')}
    <button class="button primary" data-action="completion-done">Done</button>
  </section>`;
}

function render(focus) {
  const active = view === 'active' && state.active && !state.active.closed;
  if (view === 'active' && !active) view = 'workout';
  document.body.classList.toggle('in-workout', Boolean(active));
  document.body.classList.toggle('in-summary', view === 'complete');
  document.body.dataset.appearance = state.appearance ?? 'dark';
  document.querySelectorAll('[data-view]').forEach(button => {
    if (button.dataset.view === view) button.setAttribute('aria-current', 'page');
    else button.removeAttribute('aria-current');
  });
  switch (view) {
    case 'active': screen.innerHTML = activeWorkout(state.active); break;
    case 'routines': screen.innerHTML = `${title('Routines')}<section class="routines"><div class="section-heading"><h2>All routines</h2><button class="text-button" data-action="new-routine">+ New routine</button></div>${routineRows(true)}</section>`; break;
    case 'settings': screen.innerHTML = settings(); break;
    case 'progress': screen.innerHTML = progress(); break;
    case 'complete': screen.innerHTML = completion(finishedWorkout); break;
    default: screen.innerHTML = home();
  }
  renderTimer();
  if (focus) screen.querySelector(focus)?.focus({ preventScroll: true });
}

function showView(next) {
  view = next;
  render('h1');
  window.scrollTo(0, 0);
}

function renderTimer(now = Date.now()) {
  const workout = state.active;
  if (!workout) return;
  const seconds = restRemaining(workout, now);
  const resume = screen.querySelector('#resume-time');
  const elapsed = workoutSeconds(workout, now);
  if (resume) {
    resume.textContent = seconds ? `Rest ${clock(seconds)}` : elapsed === null ? '' : `Length ${clock(elapsed)}`;
    return;
  }
  const rest = screen.querySelector('#rest-header');
  if (!rest) return;
  const title = screen.querySelector('#current-exercise');
  const restoreTitleFocus = !seconds && rest.contains(document.activeElement);
  rest.hidden = !seconds;
  if (seconds && document.activeElement === title) rest.querySelector('button').focus({ preventScroll: true });
  title.hidden = Boolean(seconds);
  if (restoreTitleFocus) title.focus({ preventScroll: true });
  rest.querySelector('strong').textContent = clock(seconds);
  if (!seconds && workout.restUntil && lastAnnouncedRest !== workout.restUntil) {
    lastAnnouncedRest = workout.restUntil;
    announcement.textContent = 'Rest complete';
  }
  screen.querySelector('#workout-length').textContent = seconds ? `Rest ${clock(seconds)}` : elapsed === null ? '' : `Workout length ${clock(elapsed)}`;
  const timer = workout.exerciseTimer;
  const panel = screen.querySelector('#exercise-timer');
  panel.hidden = !timer;
  if (timer) {
    const preparing = now < timer.readyAt;
    panel.querySelector('span').textContent = preparing ? 'Get ready' : workout.exercises[timer.exerciseIndex].name;
    panel.querySelector('strong').textContent = clock(Math.max(0, Math.ceil(((preparing ? timer.readyAt : timer.endsAt) - now) / 1000)));
  }
  const toolbar = screen.querySelector('.workout-toolbar');
  const offset = `${toolbar.offsetHeight + 8}px`;
  if (screen.style.getPropertyValue('--toolbar-height') !== offset) screen.style.setProperty('--toolbar-height', offset);
}

function showEditor(button, title, contents, action) {
  editorOpener = button;
  editor.innerHTML = `<form data-editor="${action}"><h2 id="editor-title">${title}</h2>${contents}</form>`;
  editor.showModal();
}

function editorActions(saveLabel = 'Save') {
  return `<div class="dialog-actions"><button type="button" class="button quiet" data-action="close-editor">Cancel</button><button class="button primary">${saveLabel}</button></div>`;
}

function exerciseFields(exercise = { name: '', unit: 'lb', setCount: defaultSetCount, target: 8 }) {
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
  } else if (kind === 'value' || kind === 'options') {
    const index = Number(fields.get('exercise-index'));
    const person = Number(fields.get('person-index'));
    if (!update(next => {
      const workout = next.active;
      const sets = workout.exercises[index].logs[person];
      if (workout.exerciseTimer?.exerciseIndex === index) workout.exerciseTimer = null;
      if (kind === 'value') {
        setBaseValue(sets, fields.get('field'), Number(fields.get('value')));
      } else {
        const count = Number(fields.get('skip'));
        sets.forEach((set, position) => { set.skipped = !set.done && position >= sets.length - count; });
        const final = sets.findLast(set => !set.done && !set.skipped);
        if (final) {
          const target = fields.get('last');
          const baseline = baseSet(sets).target;
          if (target) {
            final.target = Number(target);
            final.customTarget = true;
          } else if (final.customTarget) {
            final.target = baseline;
            delete final.customTarget;
          }
        }
      }
    })) return;
  } else if (kind === 'finish') {
    if (!update(next => {
      finishedWorkout = completeWorkout(next.active);
      if (finishedWorkout.exercises.length) next.history.unshift(finishedWorkout);
      next.active = null;
    })) return;
  } else {
    return;
  }
  editor.close();
  if (kind === 'finish') {
    showView(finishedWorkout.exercises.length ? 'complete' : 'workout');
    return;
  }
  const focus = kind === 'people' ? '[data-action="edit-people"]' : kind === 'routine' ? '[data-action="new-routine"]' : editorOpener?.dataset.action === 'edit-value'
    ? controlSelector(editorOpener) + `[data-field="${editorOpener.dataset.field}"]`
    : editorOpener ? controlSelector(editorOpener) : undefined;
  render(focus);
});

function controlSelector(button) {
  const fields = ['action', 'index', 'person-index', 'set-index', 'direction'];
  return fields.filter(field => button.hasAttribute(`data-${field}`))
    .map(field => `[data-${field}="${button.getAttribute(`data-${field}`)}"]`).join('');
}

function scrollToExercise(index) {
  screen.querySelector(`[data-card="${index}"]`)?.scrollIntoView({ block: 'start' });
}

function openWorkout(index) {
  if (!update(next => {
    if (!next.active) next.active = createWorkout(next, next.routines[index]);
    next.active.closed = false;
  })) return;
  showView('active');
  if (state.active.exerciseIndex) scrollToExercise(state.active.exerciseIndex);
}

function selectExercise(index) {
  if (!update(next => { next.active.exerciseIndex = index; })) return;
  render(`#exercise-title-${index}`);
  scrollToExercise(index);
}

window.addEventListener('scroll', () => {
  if (view !== 'active' || scrollFrame) return;
  scrollFrame = requestAnimationFrame(() => {
    scrollFrame = 0;
    if (view !== 'active' || !state.active) return;
    const toolbar = screen.querySelector('.workout-toolbar');
    const cards = [...screen.querySelectorAll('[data-card]')];
    const boundary = toolbar.getBoundingClientRect().bottom + 20;
    const current = cards.findLast(card => card.getBoundingClientRect().top <= boundary) ?? cards[0];
    const index = Number(current.dataset.card);
    if (index === state.active.exerciseIndex) return;
    cards.forEach(card => card.classList.toggle('current', card === current));
    screen.querySelector('#current-exercise').textContent = state.active.exercises[index].name;
    // Keep scrolling responsive and save the last settled exercise for a reload.
    state.active.exerciseIndex = index;
    clearTimeout(scrollSave);
    scrollSave = setTimeout(() => {
      if (view === 'active' && state.active) update(() => {});
    }, 180);
  });
}, { passive: true });

function changeExercise(button, change) {
  const index = Number(button.dataset.index);
  if (!update(next => {
    const workout = next.active;
    if (workout.exerciseTimer?.exerciseIndex === index) workout.exerciseTimer = null;
    change(workout, workout.exercises[index]);
  })) return;
  const field = button.dataset.field;
  const focus = controlSelector(button) + (field ? `[data-field="${field}"]` : '');
  render();
  const target = screen.querySelector(focus);
  if (target && !target.disabled) target.focus({ preventScroll: true });
  else screen.querySelector(`#exercise-title-${index}`)?.focus({ preventScroll: true });
}

function editValue(button, exercise, sets) {
  const field = button.dataset.field;
  const unit = field === 'load' ? exercise.unit : targetLabel(exercise.unit).toLowerCase();
  showEditor(button, field === 'load' ? 'Edit load' : `Edit ${unit}`,
    `<label>${unit}<input name="value" type="number" required min="${field === 'load' ? '0' : '1'}" step="${field === 'load' || exercise.unit === 'min' ? 'any' : '1'}" value="${baseSet(sets)[field]}" autofocus></label>
    <input type="hidden" name="exercise-index" value="${button.dataset.index}">
    <input type="hidden" name="person-index" value="${button.dataset.personIndex}">
    <input type="hidden" name="field" value="${field}">${editorActions()}`, 'value');
}

function editSetOptions(button, exercise, sets, person) {
  const skip = sets.filter(set => set.skipped).length;
  const maximum = Math.min(2, sets.length - Math.max(1, sets.findLastIndex(set => set.done) + 1));
  const final = sets.findLast(set => !set.skipped && !set.done);
  showEditor(button, `Set options for ${escape(person.name)}`,
    `<label>Last set · ${targetLabel(exercise.unit).toLowerCase()}<input name="last" type="number" min="1" step="${exercise.unit === 'min' ? 'any' : '1'}" value="${final?.customTarget ? final.target : ''}" placeholder="Use base target" ${final ? '' : 'disabled'}></label>
    <label>Skip last sets<select name="skip">${Array.from({ length: maximum + 1 }, (_, count) => `<option value="${count}" ${count === skip ? 'selected' : ''}>${count}</option>`).join('')}</select></label>
    <input type="hidden" name="exercise-index" value="${button.dataset.index}">
    <input type="hidden" name="person-index" value="${button.dataset.personIndex}">${editorActions()}`, 'options');
}

screen.addEventListener('change', event => {
  const input = event.target;
  if (input.id === 'appearance') {
    if (update(next => { next.appearance = input.value; })) render('#appearance');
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
    selectedDay = null;
    showView(button.dataset.view);
    return;
  }
  const index = Number(button.dataset.index);
  const personIndex = Number(button.dataset.personIndex);
  const exercise = state.active?.exercises[index];
  const sets = exercise?.logs[personIndex];
  switch (button.dataset.action) {
    case 'start':
    case 'resume':
      openWorkout(index);
      break;
    case 'all-routines':
      showView('routines');
      break;
    case 'history-day':
      selectedDay = button.dataset.day;
      showView('progress');
      break;
    case 'all-history':
      selectedDay = null;
      showView('progress');
      break;
    case 'close-workout':
      if (update(next => { next.active.closed = true; })) showView('workout');
      break;
    case 'completion-done':
      finishedWorkout = null;
      showView('workout');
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
    case 'exercise-menu':
      showEditor(button, 'Exercises', state.active.exercises.map((entry, position) => `
        <button type="button" class="button quiet jump-row" data-action="exercise" data-index="${position}">${escape(entry.name)}</button>`).join('') +
        '<button type="button" class="text-button" data-action="close-editor">Close</button>', 'jump');
      break;
    case 'form-image':
      showEditor(button, escape(exercise.name), imageFor(exercise, 'exercise-form-image') +
        '<button type="button" class="button quiet" data-action="close-editor">Close</button>', 'form-image');
      break;
    case 'exercise':
      editor.close();
      selectExercise(index);
      break;
    case 'toggle-person': {
      if (!update(next => {
        next.active.exerciseTimer = null;
        togglePerson(next, next.people[index].id);
      })) return;
      render(controlSelector(button));
      break;
    }
    case 'edit-value':
      editValue(button, exercise, sets);
      break;
    case 'set-options':
      editSetOptions(button, exercise, sets, state.active.people[personIndex]);
      break;
    case 'step': {
      const field = button.dataset.field;
      const value = baseSet(sets)[field];
      const direction = Number(button.dataset.direction);
      const adjusted = field === 'load' ? stepLoad(value, exercise.unit, direction) : Math.max(1, value + direction);
      changeExercise(button, () => setBaseValue(sets, field, adjusted));
      break;
    }
    case 'resize-sets':
      changeExercise(button, () => resizeSets(exercise, Number(button.dataset.direction)));
      break;
    case 'toggle-set': {
      const setIndex = Number(button.dataset.setIndex);
      changeExercise(button, workout => {
        if (toggleSet(workout, exercise, personIndex, setIndex)) {
          announcement.textContent = sets[setIndex].done ? 'Set logged' : 'Set reopened';
        }
      });
      break;
    }
    case 'log-group':
      changeExercise(button, workout => {
        const people = visiblePeople(workout);
        const counts = people.map(person => exercise.logs[person.index].filter(set => set.done).length);
        const max = Math.max(...counts);
        const target = counts.every(count => count === max) ? max + 1 : max;
        const now = Date.now();
        people.forEach((person, position) => {
          if (counts[position] < target) toggleSet(workout, exercise, person.index, nextSetIndex(exercise.logs[person.index]), now);
        });
        announcement.textContent = 'Set logged';
      });
      break;
    case 'skip-rest':
      if (update(next => { next.active.restUntil = null; })) renderTimer();
      break;
    case 'start-exercise-timer': {
      const timer = createExerciseTimer(state.active, index);
      if (!timer) {
        showEditor(button, 'Match set durations',
          '<p>Give the next set the same duration for each selected person, or select fewer people.</p><button type="button" class="button primary" data-action="close-editor">OK</button>', 'timer-help');
        return;
      }
      if (update(next => { next.active.exerciseTimer = timer; })) {
        render('[data-action="stop-exercise-timer"]');
        announcement.textContent = 'Get ready';
      }
      break;
    }
    case 'stop-exercise-timer': {
      const timerIndex = state.active.exerciseTimer.exerciseIndex;
      if (update(next => { next.active.exerciseTimer = null; })) render(`[data-action="start-exercise-timer"][data-index="${timerIndex}"]`);
      break;
    }
    case 'finish': {
      const hasSets = state.active.exercises.some(exercise => countSets(exercise));
      if (hasSets) {
        if (!update(next => {
          finishedWorkout = completeWorkout(next.active);
          next.history.unshift(finishedWorkout);
          next.active = null;
        })) return;
        showView('complete');
      } else {
        showEditor(button, 'End workout?',
          `<p>This workout has no logged sets to save.</p>${editorActions('End workout')}`, 'finish');
      }
      break;
    }
  }
});

function tick() {
  const now = Date.now();
  if (state.active?.exerciseTimer && now >= state.active.exerciseTimer.endsAt) {
    if (update(next => finishTimedSets(next.active, now))) {
      announcement.textContent = 'Timed set logged';
      render();
    }
  }
  renderTimer(now);
}

load();
if (state.active && !state.active.closed) {
  view = 'active';
  tick();
  render();
  if (state.active.exerciseIndex) requestAnimationFrame(() => scrollToExercise(state.active.exerciseIndex));
} else {
  render();
}
setInterval(tick, 250);
