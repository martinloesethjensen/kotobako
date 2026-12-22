<script lang="ts">
	// "Withdraw this course" for its author or the owner, with a confirm that says what happens. Cancelling sends
	// nothing. The page decides who sees it (`mayWithdraw`) and adopts the withdrawn course in `ondone`.
	import ErrorLine from './ErrorLine.svelte';
	import { createWithdrawal, withdrawConfirm, type WithdrawState } from './courses.ts';

	let {
		course,
		call,
		ondone,
		disabled = false
	}: {
		course: { id: string; exported_at: string | null; approved: unknown };
		call: () => Promise<unknown>;
		ondone: (answer: any) => void;
		/** Another request is running: its answer would undo what this one does. */
		disabled?: boolean;
	} = $props();

	let state = $state<WithdrawState>({ kind: 'idle' });
	const flow = createWithdrawal({ call: () => call(), ondone: (answer) => ondone(answer), onState: (next) => (state = next) });
	const open = $derived(state.kind !== 'idle');
</script>

<div class="withdraw">
	{#if !open}
		<button type="button" class="quiet" {disabled} onclick={flow.ask}>Withdraw this course</button>
	{:else}
		<section class="confirm" aria-label="Withdraw this course">
			<p>{withdrawConfirm(course.exported_at, course.approved !== null)}</p>
			{#if state.kind === 'error'}<ErrorLine message={state.message} />{/if}
			<div class="buttons">
				<button type="button" class="primary" disabled={disabled || state.kind === 'working'} onclick={flow.confirm}>Withdraw course</button>
				<button type="button" disabled={state.kind === 'working'} onclick={flow.cancel}>Cancel</button>
			</div>
		</section>
	{/if}
</div>

<style>
	.withdraw {
		margin-bottom: 1rem;
	}

	.quiet {
		min-height: 44px;
	}

	.confirm {
		display: flex;
		flex-direction: column;
		gap: 0.75rem;
		padding: 1rem;
		border-radius: var(--radius);
		background: var(--well);
	}

	.confirm p {
		margin: 0;
	}

	.buttons {
		display: flex;
		flex-wrap: wrap;
		gap: 0.75rem;
	}

	.buttons button {
		min-height: 44px;
	}
</style>
