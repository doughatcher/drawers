const all = (q) => Array.from(document.querySelectorAll(q));
for (const tab of all("[data-platform]")) {
  tab.onclick = () => {
    for (const button of all("[data-platform]")) button.setAttribute("aria-pressed", button === tab);
    for (const panel of all(".show")) panel.hidden = panel.id !== tab.getAttribute("aria-controls");
  };
}
for (const tab of all("[data-pane]")) {
  tab.onclick = () => {
    for (const button of all("[data-pane]")) button.setAttribute("aria-pressed", button === tab);
    for (const pane of tab.closest(".drawer").querySelectorAll(".pane"))
      pane.hidden = !pane.classList.contains(tab.dataset.pane);
  };
}
const modal = document.querySelector("dialog");
const player = document.getElementById("player");
if (modal.showModal) {
  document.getElementById("play").onclick = (event) => {
    if (event.metaKey || event.ctrlKey || event.shiftKey) return;
    event.preventDefault();
    player.innerHTML =
      '<video aria-label="A tour of Drawers" controls playsinline poster="assets/poster.webp" src="assets/Drawers-tour.mp4"><track src="assets/tour.vtt" kind="captions" srclang="en" label="English"></video>';
    modal.showModal();
    player.firstChild.play().catch(() => {});
  };
  document.getElementById("close").onclick = () => modal.close();
  modal.onclick = (event) => {
    if (event.target === modal) modal.close();
  };
  modal.onclose = () => player.replaceChildren();
}
