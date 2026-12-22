// The red pen: what changed between two texts. Japanese compares character by character (code points, so
// a kanji outside the BMP is one character); English compares whole words, which reads far better. A
// longest-common-subsequence diff; fields are at most 2000 characters.
import type { Segment } from './ruby.ts';

export type Piece = { same?: string; removed?: string; added?: string };

type Kind = keyof Piece;

/** What a diff compares: characters (Japanese) or words with their trailing space (English). */
export type Unit = 'char' | 'word';

function tokens(text: string, unit: Unit): string[] {
	return unit === 'word' ? text.split(/(?<=\s)(?=\S)/).filter(Boolean) : Array.from(text);
}

function push(out: Piece[], kind: Kind, ch: string) {
	const last = out.at(-1);
	if (last && last[kind] !== undefined && Object.keys(last).length === 1) last[kind] += ch;
	else out.push({ [kind]: ch });
}

/** `before` → `after` as runs of unchanged, removed and added text; removals come before additions. */
export function diffText(before: string, after: string, unit: Unit = 'char'): Piece[] {
	const a = tokens(before, unit);
	const b = tokens(after, unit);
	const width = b.length + 1;
	// lcs[i * width + j]: the common subsequence length of a[i..] and b[j..].
	const lcs = new Uint16Array((a.length + 1) * width);
	for (let i = a.length - 1; i >= 0; i--) {
		for (let j = b.length - 1; j >= 0; j--) {
			lcs[i * width + j] =
				a[i] === b[j] ? lcs[(i + 1) * width + j + 1] + 1 : Math.max(lcs[(i + 1) * width + j], lcs[i * width + j + 1]);
		}
	}
	const out: Piece[] = [];
	let i = 0;
	let j = 0;
	while (i < a.length || j < b.length) {
		if (i < a.length && j < b.length && a[i] === b[j]) {
			push(out, 'same', a[i]);
			i++;
			j++;
		} else if (j >= b.length || (i < a.length && lcs[(i + 1) * width + j] >= lcs[i * width + j + 1])) {
			push(out, 'removed', a[i]);
			i++;
		} else {
			push(out, 'added', b[j]);
			j++;
		}
	}
	return out;
}

export type RubyPiece = { same?: Segment[]; removed?: Segment[]; added?: Segment[] };

/** What a diff may not cut: a ruby segment whole, or one plain character. */
type Group = { start: number; length: number; segment: Segment };

/** The group each character (code point) of `parts` belongs to. */
function groupsOf(parts: Segment[]): Group[] {
	const out: Group[] = [];
	for (const part of parts) {
		const chars = Array.from(part.text);
		if (part.reading !== undefined) {
			const group = { start: out.length, length: chars.length, segment: part };
			for (let k = 0; k < chars.length; k++) out.push(group);
		} else for (const ch of chars) out.push({ start: out.length, length: 1, segment: { text: ch } });
	}
	return out;
}

/** The segments of `groups` from character `from` up to `to`, adjacent plain characters joined. */
function segmentsIn(groups: Group[], from: number, to: number): Segment[] {
	const out: Segment[] = [];
	for (let i = from; i < to; i += groups[i].length) append(out, groups[i].segment);
	return out;
}

function append(out: Segment[], part: Segment) {
	const last = out.at(-1);
	if (part.reading === undefined && last && last.reading === undefined) last.text += part.text;
	else out.push({ ...part });
}

/**
 * `diffText` over two texts cut into ruby segments. A reading is never split: a ruby group stays unchanged
 * only when all of it is kept, the other side groups the same characters, and the two readings don't
 * differ (来 is read differently in 来る and 来た). Anything else moves the whole group, on both sides, into
 * the change. A reading only one side knows is shown on the unchanged text.
 */
export function diffRuby(before: Segment[], after: Segment[], unit: Unit = 'char'): RubyPiece[] {
	const join = (parts: Segment[]) => parts.map((p) => p.text).join('');
	const a = groupsOf(before);
	const b = groupsOf(after);
	// match[i]: the character of `after` that character i of `before` is kept as.
	const match: (number | undefined)[] = [];
	let i = 0;
	let j = 0;
	for (const piece of diffText(join(before), join(after), unit)) {
		const length = Array.from(piece.same ?? piece.removed ?? piece.added ?? '').length;
		if (piece.same !== undefined) for (let k = 0; k < length; k++) match[i++] = j++;
		else if (piece.removed !== undefined) i += length;
		else j += length;
	}
	const out: RubyPiece[] = [];
	let fromA = 0;
	let fromB = 0;
	const changed = (toA: number, toB: number) => {
		if (toA > fromA) out.push({ removed: segmentsIn(a, fromA, toA) });
		if (toB > fromB) out.push({ added: segmentsIn(b, fromB, toB) });
	};
	for (let at = 0; at < a.length; at += a[at].length) {
		const to = match[at];
		if (to === undefined) continue;
		const old = a[at];
		const now = b[to];
		const readingsAgree =
			old.segment.reading === undefined ||
			now.segment.reading === undefined ||
			old.segment.reading === now.segment.reading;
		let whole = now.start === to && now.length === old.length && readingsAgree;
		for (let k = 1; whole && k < old.length; k++) whole = match[at + k] === to + k;
		if (!whole) continue;
		changed(at, to);
		const kept = now.segment.reading !== undefined ? now.segment : old.segment;
		const last = out.at(-1);
		if (last?.same) append(last.same, kept);
		else out.push({ same: [{ ...kept }] });
		fromA = at + old.length;
		fromB = to + now.length;
	}
	changed(a.length, b.length);
	return out;
}

const text = (value: unknown): string => (value === undefined || value === null ? '' : String(value));

/** The fields among `names` whose text differs, in `names` order, each with its pieces. */
export function diffFields(
	before: Record<string, unknown>,
	after: Record<string, unknown>,
	names: string[],
	unitOf: (name: string) => Unit = () => 'char'
): { name: string; pieces: Piece[] }[] {
	return names
		.filter((name) => text(before[name]) !== text(after[name]))
		.map((name) => ({ name, pieces: diffText(text(before[name]), text(after[name]), unitOf(name)) }));
}
