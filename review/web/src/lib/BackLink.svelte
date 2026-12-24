<script lang="ts">
	// The one way back up: a chevron and the name of the page it goes to.
	let { href, label }: { href: string; label: string } = $props();
</script>

<p class="back">
	<a {href}><svg viewBox="0 0 16 16" aria-hidden="true"><path d="M10 3L5 8l5 5" /></svg>{label}</a>
</p>

<style>
	.back {
		margin: 0 0 0.75rem;
	}

	a {
		display: inline-flex;
		align-items: center;
		gap: 0.25rem;
		min-height: 44px;
		color: var(--muted);
		text-decoration: none;
	}

	a:hover {
		color: var(--ink);
	}

	svg {
		width: 16px;
		height: 16px;
		fill: none;
		stroke: currentColor;
		stroke-width: 1.8;
		stroke-linecap: round;
		stroke-linejoin: round;
	}
</style>
