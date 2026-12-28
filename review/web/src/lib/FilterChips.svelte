<script lang="ts">
	// A row of filter chips: one chosen at a time. The row scrolls sideways; `wrap` breaks it onto lines instead,
	// for narrow columns where a chip would be cut off.
	let {
		label,
		options,
		value = $bindable(),
		wrap = false
	}: {
		label: string;
		options: { value: string; label: string; count?: number }[];
		value: string;
		wrap?: boolean;
	} = $props();
</script>

<div class={['filter-chips', { wrap }]} role="group" aria-label={label}>
	{#each options as option (option.value)}
		<button type="button" class="chip" aria-pressed={value === option.value} onclick={() => (value = option.value)}
			>{option.count === undefined ? option.label : `${option.label} ${option.count}`}</button
		>
	{/each}
</div>

<style>
	.filter-chips {
		display: flex;
		gap: 0.4rem;
		overflow-x: auto;
		scrollbar-width: none;
	}

	.filter-chips.wrap {
		flex-wrap: wrap;
	}

	.filter-chips .chip {
		flex: none;
	}
</style>
