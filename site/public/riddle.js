// The riddles, the book and the covers. The words live in index.html; this file only plays them.

const PROGRESS = ['No kana found yet', 'One kana found, three to go', 'Two kana found, two to go', 'Three kana found, one to go', 'All four kana found'];

const byId = (id) => document.getElementById(id);
const solved = new Set();

// The book

const book = document.querySelector('.book');
const leaves = [...book.querySelectorAll('.leaf')];
const lastPage = leaves.length - 1;
let page = 0; // 0 is the closed book

function showBook() {
	leaves.forEach((leaf, i) => {
		leaf.classList.toggle('turned', i < page);
		leaf.style.zIndex = i < page ? i + 1 : leaves.length - i;
		if (i > 0) leaf.setAttribute('aria-hidden', String(i !== page));
	});
	book.classList.toggle('open', page > 0);

	const complete = solved.size === 4;
	byId('book-title').textContent =
		page > 1 ? 'Here’s what’s inside'
		: page === 1 ? 'So that’s what it’s called'
		: complete ? 'It has its name back'
		: 'It won’t open without its name';
	byId('page-next').textContent =
		page === lastPage ? 'Close the book'
		: page > 0 ? 'Turn the page'
		: complete ? 'Open the book'
		: 'Peek anyway';
	byId('page-note').textContent = page > 0 ? `Page ${page} of ${lastPage}` : PROGRESS[solved.size];

	const back = byId('page-back');
	// Hiding the focused button would drop a keyboard user back to the top of the page.
	if (page < 2 && document.activeElement === back) byId('page-next').focus();
	back.hidden = page < 2;
}

byId('page-next').addEventListener('click', () => {
	page = page === lastPage ? 0 : page + 1;
	showBook();
});
byId('page-back').addEventListener('click', () => {
	page -= 1;
	showBook();
});

// The half-finished kanji

const strokes = [...document.querySelectorAll('#strokes g path')];
let drawn = strokes.filter((stroke) => stroke.classList.contains('drawn')).length;

function drawStrokes(count) {
	drawn = count;
	strokes.forEach((stroke, i) => stroke.classList.toggle('drawn', i < drawn));
	const done = drawn === strokes.length;
	byId('strokes').setAttribute('aria-label', done ? 'The kanji 箱, complete' : `A kanji with ${drawn} of its ${strokes.length} strokes drawn`);
	byId('stroke-count').textContent = `${drawn} of ${strokes.length}`;
	byId('add-stroke').textContent = done ? 'Start again' : 'Add a stroke';
}

byId('add-stroke').addEventListener('click', () => drawStrokes(drawn === strokes.length ? 0 : drawn + 1));

// The riddles

function solve(riddle) {
	solved.add(riddle);
	for (const slot of document.querySelectorAll(`[data-slot="${riddle}"]`)) slot.classList.add('found');
	byId('rail').setAttribute('aria-label', PROGRESS[solved.size]);
	if (riddle === '3') drawStrokes(strokes.length);
	showBook();
}

for (const section of document.querySelectorAll('[data-riddle]')) {
	const { riddle, answer } = section.dataset;
	for (const tile of section.querySelectorAll('.tile')) {
		tile.addEventListener('click', () => {
			const right = tile.textContent.trim() === answer;
			tile.setAttribute('aria-pressed', 'true');
			tile.classList.toggle('wrong', !right);
			section.querySelector('.reply').textContent = tile.dataset.reply;
			if (right) solve(riddle);
		});
	}
}

// The covers

const covers = document.querySelectorAll('.cover-choice');
for (const cover of covers) {
	cover.addEventListener('click', () => {
		document.body.dataset.theme = cover.dataset.theme;
		for (const other of covers) other.setAttribute('aria-pressed', String(other === cover));
	});
}

// On wide windows the cover stays pinned while the pages slide over it, so a link in it can take
// focus while it is out of sight. Scroll back up to show it.
document.querySelector('.cover').addEventListener('focusin', () => {
	if (document.querySelector('.pages').getBoundingClientRect().top < innerHeight / 2) scrollTo({ top: 0 });
});

showBook();
