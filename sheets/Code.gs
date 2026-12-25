/**
 * Keeps a "Habits" tab in step with the Tasks app.
 *
 * Habits go from the sheet to the app: every column except Date and Notes is a
 * habit. Ticks go from the app to the sheet: a value typed here is replaced at
 * the next run. Setup guide: docs/google-sheet.md
 */

const TAB = 'Habits';
const HEADER_NOTE =
  'Each column is a habit in the Tasks app. Tick habits in the app: a value typed ' +
  'here is replaced at the next sync. Renaming a column makes a new habit.';

// ---------- Rules without Google services, tested by Code.test.js ----------

/** Same rule as Slugify in internal/vault/habits_md.go. */
function slugify(header) {
  return header.trim().toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
}

/** Reads the header row. Throws when nothing may be sent. */
function parseHeader(header) {
  const names = header.map((h) => String(h).trim());
  const dateCol = names.findIndex((n) => n.toLowerCase() === 'date');
  if (dateCol < 0) throw new Error('The first row needs a "Date" column. Nothing was changed.');
  const columns = [];
  names.forEach((name, index) => {
    if (!name || ['date', 'notes'].includes(name.toLowerCase())) return;
    const id = slugify(name);
    if (!id || id.length > 64 || [...name].length > 100) {
      throw new Error(`Column "${name}" needs a name with English letters or digits, at most 64 characters.`);
    }
    const same = columns.find((c) => c.id === id);
    if (same) throw new Error(`Columns "${same.name}" and "${name}" are the same habit. Rename or delete one.`);
    columns.push({ index, name, id, kind: name.toLowerCase().includes('weight') ? 'number' : 'check' });
  });
  if (!columns.length) {
    throw new Error('Add a column for each habit between "Date" and "Notes". Nothing was changed.');
  }
  return { dateCol, columns };
}

/** Habits to send: new or changed columns, and habits whose column is gone. */
function habitChanges(columns, serverHabits, nowMs) {
  const changes = [];
  columns.forEach((c, position) => {
    const old = serverHabits.find((h) => h.id === c.id);
    if (old && old.active && old.name === c.name && old.kind === c.kind && old.position === position) return;
    changes.push({
      id: c.id, name: c.name, kind: c.kind, position, active: true,
      skip_weekdays: old ? old.skip_weekdays : [], updated_at: nowMs,
    });
  });
  serverHabits.forEach((h) => {
    if (h.active && !columns.some((c) => c.id === h.id)) {
      changes.push(Object.assign({}, h, { active: false, updated_at: nowMs }));
    }
  });
  return changes;
}

/**
 * Compares the app's entries with the rows below the header.
 * dates[i] is the YYYY-MM-DD date of values[i], or '' when it has none.
 * Returns cells to write (0-based row and column) and dates that need a new row.
 */
function sheetChanges(parsed, dates, values, entries) {
  const rowOf = new Map();
  dates.forEach((d, i) => { if (d && !rowOf.has(d)) rowOf.set(d, i); });
  const colOf = new Map(parsed.columns.map((c) => [c.id, c.index]));
  const known = entries.filter((e) => colOf.has(e.habit_id));

  const newDates = [...new Set(known.filter((e) => e.value !== '').map((e) => e.date))]
    .filter((d) => !rowOf.has(d)).sort();
  newDates.forEach((d, i) => rowOf.set(d, values.length + i));

  const wanted = new Map();
  known.forEach((e) => {
    if (rowOf.has(e.date)) wanted.set(`${rowOf.get(e.date)},${colOf.get(e.habit_id)}`, e.value);
  });
  // A value the app does not know was typed here. Only rows with a date count.
  dates.forEach((d, row) => {
    if (d && rowOf.get(d) === row) {
      colOf.forEach((col) => { if (!wanted.has(`${row},${col}`)) wanted.set(`${row},${col}`, ''); });
    }
  });

  const cells = [];
  wanted.forEach((value, key) => {
    const [row, col] = key.split(',').map(Number);
    const current = row < values.length ? values[row][col] : '';
    if (!sameValue(current, value)) cells.push({ row, col, value });
  });
  return { newDates, cells };
}

/** Google turns "71.40" into the number 71.4, which is not a difference. */
function sameValue(cell, value) {
  const text = String(cell).trim();
  if (text === value) return true;
  return text !== '' && value !== '' && Number(text) === Number(value);
}

/** The date of a cell as YYYY-MM-DD, or ''. format turns a Date into that text. */
function dateText(cell, format) {
  if (Object.prototype.toString.call(cell) === '[object Date]') return format(cell);
  const text = String(cell).trim();
  return /^\d{4}-\d{2}-\d{2}$/.test(text) ? text : '';
}

// ---------- Google Sheets ----------

function onOpen() {
  SpreadsheetApp.getUi().createMenu('Tasks')
    .addItem('Sync now', 'syncNow')
    .addItem('Set up', 'setUp')
    .addToUi();
}

/** Menu: creates the tab, asks for server and token, and starts the timer. */
function setUp() {
  const ui = SpreadsheetApp.getUi();
  const props = PropertiesService.getScriptProperties();
  const book = SpreadsheetApp.getActive();
  const tab = book.getSheetByName(TAB) || book.insertSheet(TAB);
  if (tab.getLastRow() === 0) {
    tab.getRange(1, 1, 1, 2).setValues([['Date', 'Notes']]).setFontWeight('bold');
    tab.setFrozenRows(1);
  }
  tab.getRange(1, 1).setNote(HEADER_NOTE);

  const server = ui.prompt('Tasks', 'Server address, starting with https://', ui.ButtonSet.OK_CANCEL);
  if (server.getSelectedButton() !== ui.Button.OK) return;
  const url = server.getResponseText().trim().replace(/\/+$/, '');
  if (!/^https:\/\/[^\s/]+$/.test(url)) {
    ui.alert('The address must look like https://tasks.example.com');
    return;
  }
  const token = ui.prompt('Tasks', 'Sheet token', ui.ButtonSet.OK_CANCEL);
  if (token.getSelectedButton() !== ui.Button.OK || !token.getResponseText().trim()) return;
  props.setProperties({ SERVER_URL: url, TOKEN: token.getResponseText().trim() });

  ScriptApp.getProjectTriggers()
    .filter((t) => t.getHandlerFunction() === 'syncHabits')
    .forEach((t) => ScriptApp.deleteTrigger(t));
  ScriptApp.newTrigger('syncHabits').timeBased().everyMinutes(15).create();
  ui.alert('Set up. Add a column for each habit between "Date" and "Notes", then choose Tasks > Sync now.');
}

/** Menu: runs a sync and says how it went. */
function syncNow() {
  const ui = SpreadsheetApp.getUi();
  try {
    ui.alert(syncHabits() ? 'Synced with the Tasks app.' : 'Another sync is still running. Try again in a minute.');
  } catch (err) {
    ui.alert(`Not synced: ${err.message}`);
  }
}

/** The timer runs this too. Returns false when another run is active. */
function syncHabits() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(5000)) return false;
  try {
    const book = SpreadsheetApp.getActive();
    const tab = book.getSheetByName(TAB);
    if (!tab || tab.getLastRow() === 0) throw new Error('No "Habits" tab. Choose Tasks > Set up.');
    const all = tab.getDataRange().getValues();
    const parsed = parseHeader(all[0]);

    // Everything is read first: a failed request must not change a cell.
    let server = callServer([]);
    const habits = habitChanges(parsed.columns, server.habits, Date.now());
    if (habits.length) server = callServer(habits);

    const zone = book.getSpreadsheetTimeZone();
    const values = all.slice(1);
    const dates = values.map((row) =>
      dateText(row[parsed.dateCol], (d) => Utilities.formatDate(d, zone, 'yyyy-MM-dd')));
    const changes = sheetChanges(parsed, dates, values, server.habit_entries);
    if (changes.newDates.length) {
      const first = values.length + 2;
      const missing = first + changes.newDates.length - 1 - tab.getMaxRows();
      if (missing > 0) tab.insertRowsAfter(tab.getMaxRows(), missing);
      tab.getRange(first, parsed.dateCol + 1, changes.newDates.length, 1)
        .setNumberFormat('@').setValues(changes.newDates.map((d) => [d]));
    }
    changes.cells.forEach((c) => tab.getRange(c.row + 2, c.col + 1).setValue(c.value));
    return true;
  } finally {
    // Release only after the writes reached the sheet.
    SpreadsheetApp.flush();
    lock.releaseLock();
  }
}

/** Sends habits and returns all habits and ticks. Never logs the token. */
function callServer(habits) {
  const props = PropertiesService.getScriptProperties();
  const url = props.getProperty('SERVER_URL');
  const token = props.getProperty('TOKEN');
  if (!url || !token) throw new Error('Choose Tasks > Set up first.');
  const response = UrlFetchApp.fetch(`${url}/api/v1/sync`, {
    method: 'post',
    contentType: 'application/json',
    headers: { Authorization: `Bearer ${token}` },
    payload: JSON.stringify({ since: 0, device: 'sheet', habits }),
    muteHttpExceptions: true,
    followRedirects: false,
  });
  const code = response.getResponseCode();
  if (code === 401) throw new Error('the server does not know this token. Choose Tasks > Set up.');
  if (code !== 200) throw new Error(`the server answered ${code}. It is tried again in 15 minutes.`);
  const body = JSON.parse(response.getContentText());
  if (!Array.isArray(body.habits) || !Array.isArray(body.habit_entries)) {
    throw new Error('the server sent an unexpected answer.');
  }
  return body;
}

if (typeof module !== 'undefined') {
  module.exports = { slugify, parseHeader, habitChanges, sheetChanges, dateText };
}
