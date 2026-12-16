import { describe, expect, test } from 'vitest';
import type { ReadyEntry } from './api.ts';
import { canStamp, courseRows, groupReady, idsFromSummary, rowKeys, splitTicked, tickFromSummary, tickReport } from './export.ts';

describe('idsFromSummary', () => {
	test('reads the last line of a review-pull summary', () => {
		expect(idsFromSummary('Site suggestion ids: 12, 13, 40. Stamp ids: 3.')).toEqual({ suggestions: [12, 13, 40], stamps: [3], courses: [] });
	});
	test('none and a whole pasted summary', () => {
		const summary = '## Review pull\n\n### Changes\n\n- Changed 傘 (Sato)\n\nSite suggestion ids: 7. Stamp ids: none.\n';
		expect(idsFromSummary(summary)).toEqual({ suggestions: [7], stamps: [], courses: [] });
	});
	test('anything else gives nothing', () => {
		expect(idsFromSummary('12, 13')).toEqual({ suggestions: [], stamps: [], courses: [] });
	});
	test('reads course ids from the new last line, and none', () => {
		expect(idsFromSummary('Site suggestion ids: 12. Stamp ids: none. Course ids: ab3k9x, c0ffee.')).toEqual({ suggestions: [12], stamps: [], courses: ['ab3k9x', 'c0ffee'] });
		expect(idsFromSummary('Site suggestion ids: none. Stamp ids: none. Course ids: none.')).toEqual({ suggestions: [], stamps: [], courses: [] });
	});
	test('a whole pasted summary with course lines above the last line', () => {
		const summary = '### Courses\n\n- Food (ab3k9x): new, revision 1\n\nSite suggestion ids: none. Stamp ids: 4. Course ids: ab3k9x.\n';
		expect(idsFromSummary(summary)).toEqual({ suggestions: [], stamps: [4], courses: ['ab3k9x'] });
	});
});

const ready = (dataset: string, kind: string, item_id: string, entry_id: string, entry_title: string, title = item_id): ReadyEntry => ({
	dataset,
	kind,
	item_id,
	entry_id,
	entry_title,
	title
});

describe('groupReady', () => {
	test('groups a verb with its ready examples', () => {
		const verb = ready('verbs', 'entry', 'たべる', 'たべる', 'たべる (食べる)');
		const a = ready('verbs', 'example', 'e1aaaa', 'たべる', 'たべる (食べる)', '食べて');
		const b = ready('verbs', 'example', 'e2aaaa', 'たべる', 'たべる (食べる)', '食べた');
		expect(groupReady([verb, a, b])).toEqual([{ key: 'verbs/たべる', title: 'たべる (食べる)', entry: verb, examples: [a, b] }]);
	});
	test('examples without a ready verb form their own group titled by the verb', () => {
		const a = ready('verbs', 'example', 'e1aaaa', 'のむ', 'のむ (飲む)', '飲んで');
		expect(groupReady([a])).toEqual([{ key: 'verbs/のむ', title: 'のむ (飲む)', entry: null, examples: [a] }]);
	});
	test('counters and grammar stay one group each, in the order given', () => {
		const hon = ready('counters', 'entry', 'hon', 'hon', '本');
		const point = ready('grammar', 'entry', 'n-desu', 'n-desu', 'んです');
		expect(groupReady([hon, point]).map((g) => [g.key, g.entry, g.examples.length])).toEqual([
			['counters/hon', hon, 0],
			['grammar/n-desu', point, 0]
		]);
	});
});

describe('canStamp', () => {
	test('entries of four datasets and verb examples', () => {
		for (const d of ['counters', 'grammar', 'verbs', 'words']) expect(canStamp(d, 'entry')).toBe(true);
		expect(canStamp('verbs', 'example')).toBe(true);
		expect(canStamp('grammar', 'example')).toBe(false);
		expect(canStamp('verbs', 'collocation')).toBe(false);
		expect(canStamp('furigana', 'entry')).toBe(false);
	});
});

const batch = (over: Partial<Parameters<typeof rowKeys>[0]> = {}) =>
	({
		files: {},
		suggestions: [{ id: 12 }],
		stamps: [{ id: 3 }],
		courses: [
			{ course: { id: 'ab3k9x', title: 'Food' }, credit: { role: 'teacher' }, approved_at: '2026-12-05T09:00:00Z', exported_at: null },
			{ course: { id: 'again1', title: 'Weather' }, credit: { role: 'teacher' }, approved_at: '2026-12-05T09:00:00Z', exported_at: '2026-12-01T09:00:00Z' },
			{ course: { id: 'done01', title: 'Done' }, credit: { role: 'teacher' }, approved_at: '2026-11-05T09:00:00Z', exported_at: '2026-12-01T09:00:00Z' }
		],
		withdrawn_courses: ['c0ffee'],
		...over
	}) as unknown as Parameters<typeof rowKeys>[0];

describe('courses in the batch', () => {
	test('only new and re-approved courses wait; an exported, unchanged one does not', () => {
		const rows = courseRows(batch());
		expect(rows.map((r) => [r.id, r.what])).toEqual([['ab3k9x', 'new'], ['again1', 'updated']]);
	});
	test('row keys include the waiting courses, not withdrawn ones', () => {
		expect([...rowKeys(batch())].sort()).toEqual(['cab3k9x', 'cagain1', 's12', 't3']);
	});
	test('"Tick these" ticks course ids that wait, with or without them on the line', () => {
		const text = 'Site suggestion ids: 12. Stamp ids: none. Course ids: ab3k9x, done01, c0ffee.';
		expect([...tickFromSummary(text, rowKeys(batch()))].sort()).toEqual(['cab3k9x', 's12']);
		// The old last line still ticks suggestions and stamps, and no course.
		expect([...tickFromSummary('Site suggestion ids: 12. Stamp ids: 3.', rowKeys(batch()))].sort()).toEqual(['s12', 't3']);
		expect([...tickFromSummary('nothing', rowKeys(batch()))]).toEqual([]);
	});
	test('course ids that are not waiting are counted, not an error', () => {
		const r = tickReport('Site suggestion ids: none. Stamp ids: none. Course ids: ab3k9x, c0ffee.', rowKeys(batch()));
		expect([...r.ticked]).toEqual(['cab3k9x']);
		expect(r.otherCourses).toBe(1);
	});
	test('splitTicked hands marking its three lists', () => {
		expect(splitTicked(new Set(['s12', 't3', 'cab3k9x', 'cagain1']))).toEqual({ suggestions: [12], stamps: [3], courses: ['ab3k9x', 'again1'] });
	});
});
