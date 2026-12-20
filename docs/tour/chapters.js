const video = document.querySelector("video");
for (const link of document.querySelectorAll("[data-seconds]")) {
  link.onclick = () => {
    video.currentTime = Number(link.dataset.seconds);
    video.focus({ preventScroll: true });
    video.play().catch(() => {});
  };
}
