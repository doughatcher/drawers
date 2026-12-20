const demo = document.querySelector('#demo');
const button = demo.querySelector('#toggle');
const extra = demo.querySelector('#extras');
const terminal = demo.querySelector('#termTab');
const app = demo.querySelector('#appTab');

function switchTab(showTerminal) {
  demo.querySelector('#shell').hidden = !showTerminal;
  demo.querySelector('#chat').hidden = showTerminal;
  terminal.setAttribute('aria-pressed', showTerminal);
  app.setAttribute('aria-pressed', !showTerminal);
}
function toggleDrawer() {
  const closed = demo.classList.toggle('closed');
  demo.querySelector('.drawer').inert = closed;
  button.setAttribute('aria-expanded', !closed);
  button.querySelector('span').textContent = closed ? 'Show drawer' : 'Hide drawer';
}
extra.onclick = () => {
  const expanded = demo.classList.toggle('expanded');
  extra.setAttribute('aria-expanded', expanded);
  extra.setAttribute('aria-label', expanded ? 'Hide extra menu bar icons' : 'Show extra menu bar icons');
};
button.onclick = toggleDrawer;
terminal.onclick = () => switchTab(true);
app.onclick = () => switchTab(false);
demo.addEventListener('keydown', event => {
  if (event.code !== 'Space' || !event.ctrlKey || event.altKey || event.metaKey || event.repeat) return;
  event.preventDefault();
  if (event.shiftKey) {
    if (demo.classList.contains('closed')) toggleDrawer();
    switchTab(terminal.getAttribute('aria-pressed') !== 'true');
  } else {
    button.focus({preventScroll:true});
    toggleDrawer();
  }
});
