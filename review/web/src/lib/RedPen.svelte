<script lang="ts">
	// A change as a teacher's red-pen correction: removed text struck through, the replacement written
	// above it. Only the fields that changed are shown. Kanji carry furigana on both sides.
	import { diffFields, diffRuby, type RubyPiece, type Unit } from './diff.ts';
	import { fieldLabel, JAPANESE_FIELDS } from './labels.ts';
	import Ruby from './Ruby.svelte';
	import { segments } from './ruby.ts';

	let {
		before,
		after,
		names,
		readings = {},
		beforeExtra = {},
		afterExtra = {}
	}: {
		before: Record<string, unknown>;
		after: Record<string, unknown>;
		names: string[];
		/** The site's readings, and each side's own (an example's, or the ones a reviewer typed). */
		readings?: Record<string, string>;
		beforeExtra?: Record<string, string>;
		afterExtra?: Record<string, string>;
	} = $props();

	const unitOf = (name: string): Unit => (JAPANESE_FIELDS.has(name) ? 'char' : 'word');
	const changed = $derived(
		diffFields(before, after, names, unitOf).map(({ name }) => ({
			name,
			pieces: diffRuby(
				segments(String(before[name] ?? ''), readings, beforeExtra),
				segments(String(after[name] ?? ''), readings, afterExtra),
				unitOf(name)
			)
		}))
	);

	/** Pieces with each removal and the addition right after it paired up, so the fix sits above. */
	function runs(pieces: RubyPiece[]): RubyPiece[] {
		const out: RubyPiece[] = [];
		for (const piece of pieces) {
			const last = out.at(-1);
			if (piece.added !== undefined && last?.removed !== undefined && last.added === undefined) {
				last.added = piece.added;
			} else out.push({ ...piece });
		}
		return out;
	}
</script>

<dl class="red-pen">
	{#each changed as field (field.name)}
		<dt>{fieldLabel(field.name)}</dt>
		<dd lang={JAPANESE_FIELDS.has(field.name) ? 'ja' : undefined}>
			{#each runs(field.pieces) as run, i (i)}{#if run.same}<Ruby parts={run.same} />{:else}<span
						class="fix"
						>{#if run.added}<ins><Ruby parts={run.added} /></ins>{/if}{#if run.removed}<del
								><Ruby parts={run.removed} /></del
							>{/if}</span
					>{/if}{/each}
		</dd>
	{:else}
		<dd class="quiet">No text changed.</dd>
	{/each}
</dl>

<style>
	.red-pen {
		margin: 0;
	}

	dt {
		font-size: 11px;
		font-weight: 700;
		letter-spacing: 0.08em;
		text-transform: uppercase;
		color: var(--muted);
	}

	dd {
		margin: 0 0 0.5rem;
		line-height: 2.6;
		overflow-wrap: anywhere;
	}

	dd:lang(ja) {
		font-size: 1.15rem;
	}

	ins,
	del {
		white-space: pre-wrap;
	}

	dd :global(rt) {
		font-size: 0.5em;
		font-weight: 400;
		line-height: 1.2;
	}

	/* The correction is written above what it replaces. */
	.fix:has(del) {
		display: inline-flex;
		flex-direction: column;
		vertical-align: bottom;
		line-height: 1.3;
	}

	ins {
		color: var(--red);
		text-decoration: none;
		font-size: 0.9em;
	}

	del {
		text-decoration: line-through;
		text-decoration-color: var(--red);
		text-decoration-thickness: 2px;
	}

	/* Text only added (nothing struck) stays in the line, underlined in red. */
	.fix:not(:has(del)) ins {
		text-decoration: underline;
		text-decoration-color: var(--red);
		text-decoration-thickness: 2px;
		font-size: 1em;
	}

	.quiet {
		color: var(--muted);
	}
</style>
