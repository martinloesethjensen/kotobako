import type { ExportBatch, ReadyEntry } from './api.ts';

// The ids a review-pull wrote, read from the last line of its PR summary
// ("Site suggestion ids: 12, 13. Stamp ids: none. Course ids: ab3k9x."), so the owner marks exactly those as
// exported. An older summary has no course part.

const list = (text: string | undefined) =>
	!text || text.trim() === 'none'
		? []
		: text
				.split(',')
				.map((n) => Number(n.trim()))
				.filter((n) => Number.isInteger(n) && n > 0);

const words = (text: string | undefined) =>
	!text || text.trim() === 'none'
		? []
		: text
				.split(',')
				.map((n) => n.trim())
				.filter((n) => /^[a-z0-9]+$/.test(n));

export function idsFromSummary(text: string): { suggestions: number[]; stamps: number[]; courses: string[] } {
	const match = /Site suggestion ids: ([^.]*)\. Stamp ids: ([^.]*)\.(?: Course ids: ([^.]*)\.)?/.exec(text);
	return { suggestions: list(match?.[1]), stamps: list(match?.[2]), courses: words(match?.[3]) };
}

/** A course the next pull carries: `new` (never marked exported) or `updated` (approved again since). An exported,
 * unchanged course isn't waiting. */
export type CourseRow = { id: string; title: string; what: 'new' | 'updated'; approved_at: string; credit: string };

export function courseRows(batch: Pick<ExportBatch, 'courses'>): CourseRow[] {
	return batch.courses.flatMap((c) => {
		const what = c.exported_at === null ? 'new' : c.exported_at < c.approved_at ? 'updated' : null;
		return what ? [{ id: c.course.id, title: c.course.title, what, approved_at: c.approved_at, credit: c.credit.name ?? c.credit.role }] : [];
	});
}

/** Tick keys of everything waiting: `s<id>` suggestions, `t<id>` stamps, `c<id>` courses. */
export const rowKeys = (b: ExportBatch) =>
	new Set([...b.suggestions.map((s) => `s${s.id}`), ...b.stamps.map((t) => `t${t.id}`), ...courseRows(b).map((c) => `c${c.id}`)]);

/** The waiting rows a pasted PR summary names. */
export function tickFromSummary(text: string, keys: Set<string>): Set<string> {
	const ids = idsFromSummary(text);
	return new Set(
		[...ids.suggestions.map((id) => `s${id}`), ...ids.stamps.map((id) => `t${id}`), ...ids.courses.map((id) => `c${id}`)].filter((k) => keys.has(k))
	);
}

/** The three lists "Mark exported" sends. */
export function splitTicked(ticked: Set<string>): { suggestions: number[]; stamps: number[]; courses: string[] } {
	const of = (prefix: string) => [...ticked].filter((k) => k.startsWith(prefix)).map((k) => k.slice(1));
	return { suggestions: of('s').map(Number), stamps: of('t').map(Number), courses: of('c') };
}

/** What the data pipeline stamps: entries of four datasets, and verb examples (the Worker's `stampable`). */
export function canStamp(dataset: string, kind: string): boolean {
	if (kind === 'entry') return ['counters', 'grammar', 'verbs', 'words'].includes(dataset);
	return kind === 'example' && dataset === 'verbs';
}

export type ReadyGroup = { key: string; title: string; entry: ReadyEntry | null; examples: ReadyEntry[] };

/** The ready list as rows: an entry with its ready examples under it, in the server's order. Examples whose
 * verb isn't ready themselves get a group titled by the verb. */
export function groupReady(entries: ReadyEntry[]): ReadyGroup[] {
	const groups = new Map<string, ReadyGroup>();
	for (const e of entries) {
		const key = `${e.dataset}/${e.entry_id}`;
		let group = groups.get(key);
		if (!group) {
			group = { key, title: e.entry_title, entry: null, examples: [] };
			groups.set(key, group);
		}
		if (e.kind === 'entry') group.entry = e;
		else group.examples.push(e);
	}
	return [...groups.values()];
}

/** What "Tick these" did: the rows ticked, and the course ids on the line that aren't waiting (newly withdrawn
 * courses, or ones already marked), which are fine and tick nothing. */
export function tickReport(text: string, keys: Set<string>): { ticked: Set<string>; otherCourses: number } {
	const ticked = tickFromSummary(text, keys);
	return { ticked, otherCourses: new Set(idsFromSummary(text).courses.filter((id) => !keys.has(`c${id}`))).size };
}
