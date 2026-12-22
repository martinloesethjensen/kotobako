import { describe, expect, test } from 'vitest';
import { diffFields, diffRuby, diffText, type Unit } from './diff.ts';
import { segments } from './ruby.ts';

describe('diffText', () => {
	test('a changed particle', () =>
		expect(diffText('毎日学校に行きます', '毎日学校へ行きます')).toEqual([
			{ same: '毎日学校' },
			{ removed: 'に' },
			{ added: 'へ' },
			{ same: '行きます' }
		]));
	test('identical text is one piece', () => expect(diffText('同じ', '同じ')).toEqual([{ same: '同じ' }]));
	test('all new', () => expect(diffText('', 'あ')).toEqual([{ added: 'あ' }]));
	test('all gone', () => expect(diffText('あい', '')).toEqual([{ removed: 'あい' }]));
	test('code points, not UTF-16 units', () =>
		expect(diffText('𠮷野', '𠮷田')).toEqual([{ same: '𠮷' }, { removed: '野' }, { added: '田' }]));
});

describe('diffFields', () => {
	test('only changed fields are listed', () =>
		expect(diffFields({ jp: 'a', en: 'b' }, { jp: 'a', en: 'c' }, ['jp', 'en'])).toEqual([
			{ name: 'en', pieces: [{ removed: 'b' }, { added: 'c' }] }
		]));
	test('a removed optional field and an added one', () =>
		expect(diffFields({ wrong: 'x' }, { kanji: '猫' }, ['wrong', 'kanji'])).toEqual([
			{ name: 'wrong', pieces: [{ removed: 'x' }] },
			{ name: 'kanji', pieces: [{ added: '猫' }] }
		]));
});

describe('word diffs for English', () => {
	test('whole words change', () =>
		expect(diffText('I drink coffee every morning.', 'I drink a lot of water.', 'word')).toEqual([
			{ same: 'I drink ' },
			{ removed: 'coffee every morning.' },
			{ added: 'a lot of water.' }
		]));
	test('diffFields picks the unit per field', () =>
		expect(
			diffFields({ en: 'big dog' }, { en: 'big cat' }, ['en'], (name) => (name === 'en' ? 'word' : 'char'))
		).toEqual([{ name: 'en', pieces: [{ same: 'big ' }, { removed: 'dog' }, { added: 'cat' }] }]));
});

describe('diffRuby: a reading is never split', () => {
	const R = {
		毎日: 'まいにち', 学校: 'がっこう', 行: 'い', 日本: 'にほん', 日本語: 'にほんご', 日本人: 'にほんじん',
		来: 'く', 来た: 'き', 食: 'た'
	};
	const pen = (before: string, after: string, unit: Unit = 'char', extra: Record<string, string> = {}) =>
		diffRuby(segments(before, R), segments(after, R, extra), unit);
	const ruby = (text: string, reading: string) => ({ text, reading });
	const plain = (text: string) => ({ text });

	test('kept and changed text both carry readings', () =>
		expect(pen('毎日学校に行く', '毎日学校へ行く')).toEqual([
			{ same: [ruby('毎日', 'まいにち'), ruby('学校', 'がっこう')] },
			{ removed: [plain('に')] },
			{ added: [plain('へ')] },
			{ same: [ruby('行', 'い'), plain('く')] }
		]));
	test('a compound changed in part is replaced whole', () =>
		expect(pen('日本語です', '日本人です')).toEqual([
			{ removed: [ruby('日本語', 'にほんご')] },
			{ added: [ruby('日本人', 'にほんじん')] },
			{ same: [plain('です')] }
		]));
	test('a kept compound that grows is replaced whole', () =>
		expect(pen('日本の', '日本語の')).toEqual([
			{ removed: [ruby('日本', 'にほん')] },
			{ added: [ruby('日本語', 'にほんご')] },
			{ same: [plain('の')] }
		]));
	test('a kept kanji whose reading changes is part of the change', () =>
		expect(pen('来る', '来た')).toEqual([
			{ removed: [ruby('来', 'く'), plain('る')] },
			{ added: [ruby('来', 'き'), plain('た')] }
		]));
	test('a change in the okurigana leaves the kanji alone', () =>
		expect(pen('食べる', '食べた')).toEqual([
			{ same: [ruby('食', 'た'), plain('べ')] },
			{ removed: [plain('る')] },
			{ added: [plain('た')] }
		]));
	test('a reading only one side knows is shown, not marked as a change', () =>
		expect(pen('猫だ', '猫よ', 'char', { 猫: 'ねこ' })).toEqual([
			{ same: [ruby('猫', 'ねこ')] },
			{ removed: [plain('だ')] },
			{ added: [plain('よ')] }
		]));
	test('an unknown kanji stays plain', () =>
		expect(pen('猫だ', '猫よ')).toEqual([{ same: [plain('猫')] }, { removed: [plain('だ')] }, { added: [plain('よ')] }]));
	test('English words with Japanese in them', () =>
		expect(pen('Use 食べる here.', 'Use 食べる there.', 'word')).toEqual([
			{ same: [plain('Use '), ruby('食', 'た'), plain('べる ')] },
			{ removed: [plain('here.')] },
			{ added: [plain('there.')] }
		]));
});
