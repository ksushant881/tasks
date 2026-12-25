// Run with: node --test sheets/
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

// Apps Script files have no module system; give the script an empty one.
// `globals` are the services Google provides, faked where a test needs them.
function load(globals = {}) {
  const context = vm.createContext({ module: { exports: {} }, ...globals });
  const code = fs.readFileSync(path.join(__dirname, 'Code.gs'), 'utf8');
  vm.runInContext(code, context);
  return context;
}
const plain = (v) => JSON.parse(JSON.stringify(v));
const { slugify, parseHeader, habitChanges, sheetChanges, dateText } = load().module.exports;

test('ids and kinds match the vault tool', () => {
  const file = path.join(__dirname, '../internal/vault/testdata/habit_columns.json');
  for (const c of JSON.parse(fs.readFileSync(file, 'utf8'))) {
    assert.equal(slugify(c.name), c.id);
    assert.equal(parseHeader(['Date', c.name]).columns[0].kind, c.kind);
  }
});

test('a header that is not safe to send stops the run', () => {
  assert.throws(() => parseHeader(['Swim', 'Notes']), /"Date"/);
  assert.throws(() => parseHeader(['Date', 'Notes', '']), /Add a column/);
  assert.throws(() => parseHeader(['Date', 'Wake up', 'Wake-Up']), /"Wake up" and "Wake-Up"/);
  assert.throws(() => parseHeader(['Date', '!!!']), /"!!!"/);
});

const habit = (id, name, position, extra) =>
  ({ id, name, kind: 'check', position, active: true, skip_weekdays: [], updated_at: 1, rev: 1, ...extra });

test('only changed habits are sent, a removed column goes inactive', () => {
  const { columns } = parseHeader(['Date', 'Swim', 'No sugar', 'Read', 'Notes']);
  const server = [
    habit('swim', 'Swim', 0),
    habit('no-sugar', 'No sugar', 5, { skip_weekdays: ['SUN'] }),
    habit('old', 'Old', 2),
    habit('older', 'Older', 3, { active: false }),
  ];
  const sent = plain(habitChanges(columns, server, 99));
  assert.deepEqual(sent.map((h) => [h.id, h.active, h.position]), [
    ['no-sugar', true, 1], ['read', true, 2], ['old', false, 2],
  ]);
  assert.deepEqual(sent[0].skip_weekdays, ['SUN']);
  assert.ok(sent.every((h) => h.updated_at === 99));
  assert.deepEqual(plain(habitChanges(columns.slice(0, 1), [habit('swim', 'Swim', 0)], 99)), []);
});

test('entries become the fewest cell changes', () => {
  const parsed = parseHeader(['Date', 'Swim', 'Notes', 'Weight (kg)']);
  const values = [
    ['2026-12-18', 'x', 'my note', 71.4],
    ['2026-12-19', 'x', '', ''],
    ['no date', 'x', 'kept', ''],
  ];
  const e = (date, habit_id, value) => ({ date, habit_id, value });
  const got = plain(sheetChanges(parsed, ['2026-12-18', '2026-12-19', ''], values, [
    e('2026-12-18', 'swim', 'x'),
    e('2026-12-18', 'weight-kg', '71.40'),
    e('2026-12-19', 'swim', ''),
    e('2026-12-22', 'swim', 'x'),
    e('2026-12-21', 'weight-kg', '71'),
    e('2026-12-20', 'swim', ''),
    e('2026-12-23', 'gone', 'x'),
  ]));
  assert.deepEqual(got.newDates, ['2026-12-21', '2026-12-22']);
  assert.deepEqual(got.cells, [
    { row: 1, col: 1, value: '' },
    { row: 4, col: 1, value: 'x' },
    { row: 3, col: 3, value: '71' },
  ]);
});

test('a tick typed in the sheet is replaced', () => {
  const parsed = parseHeader(['Date', 'Swim']);
  const got = plain(sheetChanges(parsed, ['2026-12-18'], [['2026-12-18', 'x']], []));
  assert.deepEqual(got.cells, [{ row: 0, col: 1, value: '' }]);
});

test('dates as text or as a Google date', () => {
  const format = () => '2026-12-18';
  assert.equal(dateText(new Date(0), format), '2026-12-18');
  assert.equal(dateText(' 2026-12-19 ', format), '2026-12-19');
  assert.equal(dateText('19.12.2026', format), '');
});

// A small stand-in for a spreadsheet: enough to run syncHabits as Google would.
function fakeGoogle(grid, replies) {
  const requests = [];
  const range = (row, col) => ({
    setNumberFormat() { return this; },
    setValue(v) { while (grid.length < row) grid.push(grid[0].map(() => '')); grid[row - 1][col - 1] = v; return this; },
    setValues(v) { v.forEach((r, i) => range(row + i, col).setValue(r[0])); return this; },
  });
  const tab = {
    getLastRow: () => grid.length,
    getMaxRows: () => 1000,
    getDataRange: () => ({ getValues: () => grid.map((r) => [...r]) }),
    getRange: range,
  };
  const context = load({
    SpreadsheetApp: { getActive: () => ({ getSheetByName: () => tab, getSpreadsheetTimeZone: () => 'UTC' }), flush() {} },
    LockService: { getScriptLock: () => ({ tryLock: () => true, releaseLock() {} }) },
    PropertiesService: { getScriptProperties: () => ({ getProperty: (k) => ({ SERVER_URL: 'https://example.test', TOKEN: 't' })[k] }) },
    UrlFetchApp: {
      fetch(url, options) {
        requests.push(JSON.parse(options.payload));
        const [code, body] = replies.shift();
        return { getResponseCode: () => code, getContentText: () => JSON.stringify(body) };
      },
    },
  });
  return { requests, sync: () => context.syncHabits() };
}

test('a full run sends the new habit and fills the rows', () => {
  const grid = [['Date', 'Swim', 'Notes'], ['2026-12-18', '', 'my note']];
  const entries = [
    { date: '2026-12-18', habit_id: 'swim', value: 'x' },
    { date: '2026-12-19', habit_id: 'swim', value: 'x' },
  ];
  const g = fakeGoogle(grid, [
    [200, { habits: [], habit_entries: [] }],
    [200, { habits: [habit('swim', 'Swim', 0)], habit_entries: entries }],
  ]);
  g.sync();
  assert.deepEqual(g.requests.map((r) => r.habits.map((h) => h.id)), [[], ['swim']]);
  assert.deepEqual(grid, [['Date', 'Swim', 'Notes'], ['2026-12-18', 'x', 'my note'], ['2026-12-19', 'x', '']]);
});

test('nothing changes when the header is empty or the server fails', () => {
  const emptied = fakeGoogle([['Date', 'Notes']], []);
  assert.throws(emptied.sync, /Add a column/);
  assert.equal(emptied.requests.length, 0);

  const grid = [['Date', 'Swim'], ['2026-12-18', 'x']];
  assert.throws(fakeGoogle(grid, [[500, {}]]).sync, /500/);
  for (const part of [{ error: 'x' }, { habits: [] }, { habit_entries: [] }]) {
    assert.throws(fakeGoogle(grid, [[200, part]]).sync, /unexpected/);
  }
  assert.deepEqual(grid, [['Date', 'Swim'], ['2026-12-18', 'x']]);
});
