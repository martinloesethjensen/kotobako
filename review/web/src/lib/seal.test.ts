import { afterEach, describe, expect, test, vi } from 'vitest';
import { render } from 'svelte/server';
import Seal from './Seal.svelte';
import RedPen from './RedPen.svelte';
import { prefersReducedMotion, shouldPress } from './seal.ts';

afterEach(() => vi.unstubAllGlobals());

describe('Seal', () => {
	test('renders 確認 and the name', () => {
		const { body } = render(Seal, { props: { name: 'Aiko' } });
		expect(body).toContain('確認');
		expect(body).toContain('Aiko');
		expect(body).not.toContain('press');
	});
	test('presses only when pressed flips to true', () => {
		expect(shouldPress(false, true, false)).toBe(true);
		expect(shouldPress(true, true, false)).toBe(false);
		expect(shouldPress(false, false, false)).toBe(false);
	});
	test('never presses with reduced motion', () => {
		expect(shouldPress(false, true, true)).toBe(false);
		vi.stubGlobal('matchMedia', (q: string) => ({ matches: q === '(prefers-reduced-motion: reduce)' }));
		expect(prefersReducedMotion()).toBe(true);
	});
});

describe('RedPen', () => {
	test('a changed particle is struck through and corrected', () => {
		const { body } = render(RedPen, {
			props: { before: { jp: '毎日学校に行きます' }, after: { jp: '毎日学校へ行きます' }, names: ['jp'] }
		});
		// Without Svelte's SSR markers.
		const html = body.replace(/<!--.*?-->/g, '');
		expect(html.match(/<del[^>]*>に<\/del>/g)).toHaveLength(1);
		expect(html.match(/<ins[^>]*>へ<\/ins>/g)).toHaveLength(1);
		expect(body).toContain('Japanese');
	});
});

describe('RedPen furigana', () => {
	const pen = (props: Record<string, unknown>) =>
		render(RedPen, { props: props as never }).body.replace(/<!--.*?-->/g, '');

	test('removed, inserted and kept Japanese all carry their readings', () => {
		const body = pen({
			before: { jp: '毎日学校に行く' },
			after: { jp: '毎日会社に行く' },
			names: ['jp'],
			readings: { 毎日: 'まいにち', 学校: 'がっこう', 行: 'い' },
			afterExtra: { 会社: 'かいしゃ' }
		});
		expect(body).toMatch(/<del[^>]*><ruby lang="ja">学校<rt>がっこう<\/rt><\/ruby><\/del>/);
		expect(body).toMatch(/<ins[^>]*><ruby lang="ja">会社<rt>かいしゃ<\/rt><\/ruby><\/ins>/);
		expect(body).toContain('<ruby lang="ja">毎日<rt>まいにち</rt></ruby>');
	});
	test("each side reads with its own item's readings", () => {
		const body = pen({
			before: { jp: '何だ' },
			after: { jp: '何よ' },
			names: ['jp'],
			readings: { 何: 'なに' },
			beforeExtra: { 何: 'なん' },
			afterExtra: { 何: 'なん' }
		});
		expect(body).toContain('<rt>なん</rt>');
		expect(body).not.toContain('<rt>なに</rt>');
	});
	test('English prose gets ruby on its kanji', () => {
		const body = pen({
			before: { explanation: 'Use 行く here.' },
			after: { explanation: 'Use 行く there.' },
			names: ['explanation'],
			readings: { 行: 'い' }
		});
		expect(body).toContain('<ruby lang="ja">行<rt>い</rt></ruby>');
	});
});
