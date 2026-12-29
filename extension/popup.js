// The NomNom button. It fills in the page it was clicked on and hands the link to
// the `nomnom` command on this computer, which saves and syncs it. Nothing is saved
// without a click on Save. Nothing here talks to the network. See docs/BROWSER.md.

const app = 'io.github.gregbell.nomnom';
const $ = (id) => document.getElementById(id);
const ask = (message) => chrome.runtime.sendNativeMessage(app, message);

/** What the app said about this page, and the tags chosen so far. */
let look;
let tags = [];

// The same colors and letters as in the app. See docs/DESIGN.md.
const colors = ['#FFBE3D', '#8FCBFF', '#B9A5FF', '#FF9088', '#7EDDB8', '#FFB3DC', '#C3E261'];
function colorOf(tag) {
  let sum = 0;
  for (let i = 0; i < tag.length; i++) sum += tag.charCodeAt(i);
  return colors[sum % colors.length];
}
const letterOf = (title) =>
  (title.replace(/^the\s+(?=\S)/i, '').match(/[\p{L}\p{N}]/u)?.[0] ?? '?').toUpperCase();

/** Runs in the page, so it can use nothing from this file. */
function readPage() {
  const meta = (name) => {
    for (const tag of document.querySelectorAll('meta')) {
      const key = tag.getAttribute('property') ?? tag.getAttribute('name');
      if (key?.toLowerCase() === name && tag.content.trim()) return tag.content;
    }
    return '';
  };
  // Some sites show another page without loading it, and leave the old one's words
  // in place. The tab's title is always the new one.
  const bare = (url) => url?.split('#')[0];
  const title = meta('og:title');
  const loaded = performance.getEntriesByType('navigation')[0]?.name;
  const fits =
    bare(loaded) === bare(location.href) || (title && document.title.includes(title.trim()));
  return {
    title: ((fits && title) || document.title).slice(0, 2000),
    description: fits ? (meta('og:description') || meta('description')).slice(0, 5000) : '',
  };
}

async function start() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  let page = { title: tab.title ?? '', description: '' };
  try {
    const [answer] = await chrome.scripting.executeScript({
      target: { tabId: tab.id },
      func: readPage,
    });
    page = answer.result ?? page;
  } catch {
    // The browser keeps this page to itself, a PDF for example. Its title will do.
  }
  try {
    look = await ask({ ask: 'look', url: tab.url ?? '', ...page });
  } catch (error) {
    return note(...unreachable(error));
  }
  if (look.problem) return note(...problems[look.problem]);

  tags = look.tags;
  $('heading').textContent = look.seen ? 'Edit link' : 'New link';
  $('save').textContent = look.seen ? 'Save changes' : 'Save link';
  $('host').textContent = look.host;
  $('title').value = look.title;
  $('title').placeholder = look.host;
  $('description').value = look.description;
  $('link').hidden = false;
  draw();
  $('tag').focus();
}

const problems = {
  address: ['This page cannot be saved', 'NomNom saves web pages. This is something else.'],
  disk: ['NomNom could not read your links', 'Is the disk full? Open the app to see more.'],
  old: ['Update NomNom', 'The app on this computer is older than this button.'],
};

function unreachable(error) {
  // Chrome has no codes for these, only words.
  if (/not found|forbidden/i.test(error.message)) {
    return ['Open NomNom once', 'This button hands your links to the NomNom app on this computer. Open the app, then click the button again.', true];
  }
  return ['NomNom did not answer', 'Close this and click the button again.'];
}

function note(title, text = '', get = false) {
  $('link').hidden = true;
  $('note').hidden = false;
  $('note-title').textContent = title;
  $('note-text').textContent = text;
  $('get').hidden = !get;
}

function draw() {
  const title = $('title').value.trim() || look.host;
  $('tile').textContent = letterOf(title);
  const first = [...tags].sort()[0];
  $('tile').style.background = first ? colorOf(first) : '';
  $('tile').style.color = first ? 'var(--ink)' : '';
  $('from').textContent = !$('description').value.trim()
    ? ''
    : { page: 'From the page', summary: 'A summary' }[from()] ?? '';

  document.querySelectorAll('.tag:not(.offer)').forEach((old) => old.remove());
  for (const tag of tags) {
    const cross = document.createElement('i');
    cross.textContent = '✕';
    const pill = button(`Remove ${tag}`, () => {
      tags = tags.filter((other) => other !== tag);
      $('tag').focus();
    });
    pill.style.background = colorOf(tag);
    pill.append(tag, cross);
    $('tag').before(pill);
  }
  $('suggestions').replaceChildren(
    ...suggest().map((tag) => {
      const dot = document.createElement('i');
      dot.style.background = colorOf(tag);
      const offer = button(`Add ${tag}`, () => add(tag));
      offer.classList.add('offer');
      offer.append(dot, tag);
      return offer;
    }),
  );
}

function button(label, act) {
  const made = document.createElement('button');
  made.type = 'button';
  made.className = 'tag';
  made.setAttribute('aria-label', label);
  made.addEventListener('click', () => {
    act();
    draw();
  });
  return made;
}

/** Tags in use that fit what is typed. The same order as `suggestTags` in the app. */
function suggest() {
  const typed = $('tag').value.trim().toLowerCase();
  const open = look.allTags.filter((tag) => !tags.includes(tag) && tag !== typed);
  return [
    ...open.filter((tag) => tag.startsWith(typed)),
    ...open.filter((tag) => !tag.startsWith(typed) && tag.includes(typed)),
  ].slice(0, 4);
}

function add(text) {
  const more = text.toLowerCase().split(/[\s,]+/).filter(Boolean);
  tags = [...new Set([...tags, ...more])];
  $('tag').value = '';
  $('tag').focus();
}

const from = () => ($('description').value === look.description ? look.from : 'user');

async function save() {
  if ($('save').disabled) return;
  add($('tag').value);
  draw();
  $('save').disabled = true;
  $('problem').textContent = '';
  let answer;
  try {
    answer = await ask({
      ask: 'save',
      url: look.url,
      title: $('title').value,
      description: $('description').value,
      from: from(),
      tags,
      seen: look.seen,
    });
  } catch {
    answer = {};
  }
  if (answer.saved) {
    note(answer.saved === 'new' ? 'Nom nom. Link saved' : 'Changes saved');
    setTimeout(() => window.close(), 1400);
    return;
  }
  // Keep the form, so nothing typed is lost.
  $('problem').textContent =
    answer.problem === 'disk'
      ? 'NomNom could not write to this computer. Is it full? Nothing was saved.'
      : 'NomNom did not answer. Try again.';
  $('save').disabled = false;
}

$('link').addEventListener('submit', (event) => {
  event.preventDefault();
  save();
});
$('title').addEventListener('input', draw);
$('description').addEventListener('input', draw);
$('tag').addEventListener('input', () => {
  if (/[\s,]/.test($('tag').value)) add($('tag').value);
  draw();
});
document.addEventListener('keydown', (event) => {
  if (event.isComposing) return;
  const here = event.target.id;
  if (event.key === 'Enter' && (event.ctrlKey || event.metaKey)) {
    event.preventDefault();
    if (look && !$('link').hidden) save();
  } else if (event.key === 'Enter' && here === 'title') {
    event.preventDefault();
    $('tag').focus();
  } else if (event.key === 'Enter' && here === 'tag' && $('tag').value.trim()) {
    event.preventDefault();
    add($('tag').value);
    draw();
  } else if (event.key === 'Backspace' && here === 'tag' && !$('tag').value) {
    tags = tags.slice(0, -1);
    draw();
  }
});

start();
