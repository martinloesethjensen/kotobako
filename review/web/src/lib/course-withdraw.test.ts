import { afterEach, beforeEach, expect, test, vi } from 'vitest';
import { render } from 'svelte/server';
import CourseCard from './CourseCard.svelte';
import CourseChecks from './CourseChecks.svelte';
import WithdrawCourse from './WithdrawCourse.svelte';
import type { CourseChecks as Result, CourseSummary } from './api.ts';
import { createBuilder, createWithdrawal, exportedTag, mayWithdraw, withdrawAfterSave, withdrawConfirm, type EditorLesson, type SaveState, type WithdrawState } from './courses.ts';
import type { CourseSave } from './api.ts';
import { rowKeys, tickReport } from './export.ts';

beforeEach(() => vi.useFakeTimers());
afterEach(() => vi.useRealTimers());

const summary = (over: Partial<CourseSummary> = {}): CourseSummary => ({
	id: 'abc123',
	title: 'Ordering food',
	summary: '',
	author_name: 'Keiko',
	mine: false,
	status: 'approved',
	follows_book: null,
	lessons: 2,
	items: 4,
	filled_lessons: 2,
	author_role: 'teacher',
	credit_name: null,
	levels: ['N5'],
	approved: true,
	exported_at: null,
	updated_at: '2026-11-20T09:00:00.000Z',
	...over
});

test('the confirm says what happens, one way for an exported course and one for a never exported one', () => {
	const exported = withdrawConfirm('2026-12-01T09:00:00Z', true);
	expect(exported).toContain('The app drops it with the next data release');
	expect(exported).toContain('learners who started it keep their lessons as their own');
	const never = withdrawConfirm(null, true);
	// Not marked exported yet is not "never in the app": it may already be there.
	expect(never).toContain("If it's already in the app, the next data release takes it out");
	expect(never).toContain('Learners keep its lessons as their own');
	expect(never).not.toContain('never went out');
	for (const line of [exported, never]) expect(line).not.toContain('Martin decides');
});

test('a course that was never approved can not be in the app, so its confirm says only that it is set aside', () => {
	const line = withdrawConfirm(null, false);
	expect(line).toContain('for good');
	expect(line).toContain("can't be edited or sent again");
	expect(line).not.toContain('data release');
	expect(line).not.toContain('already in the app');
});

test('a repeated course id on the summary line counts once', () => {
	const keys = new Set(['s1']);
	expect(tickReport('Site suggestion ids: none. Stamp ids: none. Course ids: aaaaaa, aaaaaa, bbbbbb.', keys).otherCourses).toBe(2);
	expect(rowKeys).toBeTypeOf('function');
});

test('only the author or the owner may withdraw, and only once', () => {
	expect(mayWithdraw({ mine: true, status: 'approved' }, 'teacher')).toBe(true);
	expect(mayWithdraw({ mine: false, status: 'approved' }, 'admin')).toBe(true);
	expect(mayWithdraw({ mine: false, status: 'approved' }, 'teacher')).toBe(false);
	expect(mayWithdraw({ mine: false, status: 'in_review' }, 'native')).toBe(false);
	expect(mayWithdraw({ mine: true, status: 'withdrawn' }, 'teacher')).toBe(false);
});

test('cancelling the confirm does nothing; confirming calls once and then reports the course', async () => {
	const call = vi.fn(async () => ({ id: 'abc123', status: 'withdrawn' }));
	const done = vi.fn();
	const states: WithdrawState['kind'][] = [];
	const flow = createWithdrawal({ call, ondone: done, onState: (s) => states.push(s.kind) });
	flow.ask();
	flow.cancel();
	await flow.confirm();
	expect(call).not.toHaveBeenCalled();
	expect(done).not.toHaveBeenCalled();
	expect(states).toEqual(['asking', 'idle']);
	flow.ask();
	await flow.confirm();
	expect(call).toHaveBeenCalledTimes(1);
	expect(done).toHaveBeenCalledWith({ id: 'abc123', status: 'withdrawn' });
	expect(states.at(-1)).toBe('idle');
});

test('a refused withdrawal keeps the confirm open with the reason', async () => {
	const flow_states: WithdrawState[] = [];
	const flow = createWithdrawal({
		call: async () => {
			throw new Error('this course is already withdrawn');
		},
		ondone: () => {},
		onState: (s) => flow_states.push(s)
	});
	flow.ask();
	await flow.confirm();
	expect(flow_states.at(-1)).toEqual({ kind: 'error', message: 'this course is already withdrawn' });
});

test('the Withdraw button opens on the page, with the wording for the course', () => {
	const closed = render(WithdrawCourse, { props: { course: { id: 'abc123', exported_at: null, approved: null }, call: async () => ({}), ondone: () => {} } }).body;
	expect(closed).toContain('Withdraw this course');
	expect(closed).not.toContain('already in the app');
});

test('an exported course shows Exported with its date in ink, never green', () => {
	const date = exportedTag({ status: 'approved', exported_at: '2026-12-01T09:00:00Z' }, () => '1 Dec');
	expect(date).toBe('Exported 1 Dec');
	expect(exportedTag({ status: 'approved', exported_at: null }, () => 'x')).toBeNull();
	expect(exportedTag({ status: 'withdrawn', exported_at: '2026-12-01T09:00:00Z' }, () => 'x')).toBeNull();
	expect(exportedTag({ status: 'approved' }, () => 'x')).toBeNull();
	const { body } = render(CourseCard, { props: { course: summary({ exported_at: '2026-12-01T09:00:00Z' }) } });
	expect(body).toContain('Exported ');
	expect(body).toMatch(/class="tag exported /);
	expect(body).not.toContain('In the app');
	expect(body).not.toMatch(/class="tag live /);
});

test('a withdrawn course shows the Withdrawn tag and no Exported one', () => {
	const { body } = render(CourseCard, { props: { course: summary({ status: 'withdrawn', exported_at: '2026-12-01T09:00:00Z' }) } });
	expect(body).toContain('>Withdrawn<');
	expect(body).not.toContain('Exported');
});

const failing = (): Result => ({
	ok: false,
	checks: [
		{ id: 'readings', ok: false, text: 'Every kanji in titles, summaries, goals and notes has a reading', lessons: [], blocks_send: true, detail: 'No reading yet for: 鬱, 贔屓' },
		{ id: 'has_lessons', ok: true, text: 'The course has at least one lesson', lessons: [], blocks_send: true, detail: 'ignored when it passes' }
	],
	info: []
});

test('a failing check shows its detail, which names the kanji; a passing one does not', () => {
	const { body } = render(CourseChecks, { props: { result: failing(), lessons: [] } });
	expect(body).toContain('No reading yet for: 鬱, 贔屓');
	expect(body).not.toContain('ignored when it passes');
});

// --- Withdrawing from the builder: save first, then withdraw ----------------------------------------------

const lesson = (): EditorLesson => ({ key: 'aaa111', id: 'aaa111', title: 'T', goal: '', note: '', items: [] });

function builderSetup(save: (body: CourseSave) => Promise<{ lessons: { id: string }[] }>) {
	const screen = { title: 'Course', summary: '', lessons: [lesson()] };
	const states: SaveState[] = [];
	const saver = vi.fn(save);
	const builder = createBuilder({ save: saver, read: () => ({ id: 'c1', ...screen }), apply: (l) => (screen.lessons = l), onState: (s) => states.push(s) });
	builder.reset();
	return { screen, states, saver, builder };
}
const ok = async (body: CourseSave) => ({ lessons: body.lessons.map((l) => ({ id: l.id ?? 'new000' })) });

test('an edit queued just before the withdraw is saved first', async () => {
	const order: string[] = [];
	const { screen, builder } = builderSetup(async (body) => (order.push('save'), ok(body)));
	screen.title = 'Edited';
	builder.changed();
	const result = await withdrawAfterSave({ flush: () => builder.flush(), withdraw: async () => (order.push('withdraw'), 'done') });
	expect(result).toBe('done');
	expect(order).toEqual(['save', 'withdraw']);
});

test('a save in flight when the withdraw starts finishes before it', async () => {
	const order: string[] = [];
	let release!: () => void;
	const { screen, builder } = builderSetup(
		(body) => new Promise((resolve) => (release = () => (order.push('saved'), resolve({ lessons: body.lessons.map((l) => ({ id: l.id! })) }))))
	);
	screen.title = 'Edited';
	builder.changed();
	await vi.advanceTimersByTimeAsync(900);
	const pending = withdrawAfterSave({ flush: () => builder.flush(), withdraw: async () => (order.push('withdraw'), 'done') });
	await Promise.resolve();
	expect(order).toEqual([]);
	release();
	await pending;
	expect(order).toEqual(['saved', 'withdraw']);
});

test('when the save fails nothing is withdrawn, and it says so', async () => {
	const withdraw = vi.fn(async () => 'done');
	const { screen, builder } = builderSetup(async () => {
		throw new Error('offline');
	});
	screen.title = 'Edited';
	builder.changed();
	await expect(withdrawAfterSave({ flush: () => builder.flush(), withdraw })).rejects.toThrow("couldn't be saved yet, so nothing was withdrawn");
	expect(withdraw).not.toHaveBeenCalled();
});

test('a draft that was never approved is deleted, not withdrawn', () => {
	const fns = { call: async () => ({}), ondone: () => {}, remove: async () => {}, onremoved: () => {} };
	const draft = { id: 'abc123', status: 'draft' as const, exported_at: null, approved: null };
	const body = render(WithdrawCourse, { props: { ...fns, course: draft } }).body;
	expect(body).toContain('Delete draft');
	expect(body).not.toContain('Withdraw this course');
	for (const course of [{ ...draft, status: 'in_review' as const }, { ...draft, approved: {} }, { ...draft, exported_at: '2026-12-01T09:00:00Z' }]) {
		expect(render(WithdrawCourse, { props: { ...fns, course } }).body).toContain('Withdraw this course');
	}
});
