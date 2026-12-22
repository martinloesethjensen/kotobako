<script lang="ts">
	// Text already cut into plain and ruby segments (ruby.ts).
	import type { Segment } from './ruby.ts';

	let { parts }: { parts: Segment[] } = $props();
</script>

{#each parts as part, i (i)}{#if part.reading}<ruby lang="ja">{part.text}<rt>{part.reading}</rt></ruby
		>{:else}{part.text}{/if}{/each}
