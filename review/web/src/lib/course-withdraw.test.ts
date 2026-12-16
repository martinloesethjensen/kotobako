import { expect, test, vi } from 'vitest';
import { render } from 'svelte/server';
import CourseCard from './CourseCard.svelte';
import CourseChecks from './CourseChecks.svelte';
import WithdrawCourse from './WithdrawCourse.svelte';
import type { CourseChecks as Result, CourseSummary } from './api.ts';
import { createWithdrawal, exportedTag, mayWithdraw, withdrawConfirm, type WithdrawState } from './courses.ts';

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
	const exported = withdrawConfirm('2026-12-01T09:00:00Z');
	expect(exported).toContain('The app drops it with the next data release');
	expect(exported).toContain('learners who started it keep their lessons as their own');
	const never = withdrawConfirm(null);
	// Not marked exported yet is not "never in the app": it may already be there.
	expect(never).toContain("If it's already in the app, the next data release takes it out");
	expect(never).toContain('Learners keep its lessons as their own');
	expect(never).not.toContain('never went out');
	for (const line of [exported, never]) expect(line).not.toContain('Martin decides');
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
	const closed = render(WithdrawCourse, { props: { course: { id: 'abc123', exported_at: null }, call: async () => ({}), ondone: () => {} } }).body;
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
