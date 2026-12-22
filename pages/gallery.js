const slides = [
  ["demo-series", "Series scoring", "Five hits marked on a ring target with a total score of 39"],
  ["target-settings", "Target layouts", "Four target layouts and a switch for line touches"],
  ["edit-hit", "Correct a hit", "Hit editor with a score of seven selected"],
  ["share-preview", "Share a series", "A marked target ready to share"],
  ["history", "Session history", "Saved demo sessions with dates, scores and hit counts"],
  ["new-series", "Start a series", "A ring target with camera and demo options"]
];
const screenImage = document.querySelector("#screen");
let current = 0;
function advance(direction) {
  current = (current + direction + slides.length) % slides.length;
  const [file, caption, alt] = slides[current];
  screenImage.src = "screenshots/" + file + ".png";
  screenImage.alt = alt;
  screenImage.parentElement.href = screenImage.src;
  document.querySelector("#caption").textContent = caption;
}
document.querySelector("#prev").onclick = () => advance(-1);
document.querySelector("#next").onclick = () => advance(1);

const viewer = document.querySelector(".stand-viewer");
if (viewer?.showModal) {
  const thumbnails = document.querySelectorAll(".stand-gallery a");
  const photo = viewer.querySelector("img");
  const counter = viewer.querySelector("[role=status]");
  let index = 0;

  function showImage(position) {
    index = (position + thumbnails.length) % thumbnails.length;
    const link = thumbnails[index];
    photo.src = link.href;
    photo.alt = link.querySelector("img").alt;
    counter.textContent = (index + 1) + " / " + thumbnails.length;
  }

  thumbnails.forEach((link, position) => {
    link.setAttribute("aria-haspopup", "dialog");
    link.onclick = (event) => {
      if (event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      showImage(position);
      viewer.showModal();
    };
  });
  viewer.querySelector(".previous").onclick = () => showImage(index - 1);
  viewer.querySelector(".next").onclick = () => showImage(index + 1);
  viewer.querySelector(".close").onclick = () => viewer.close();
  viewer.onclick = (event) => {
    if (event.target === viewer) viewer.close();
  };
  viewer.onkeydown = (event) => {
    if (event.key === "Escape") event.stopPropagation();
    if (event.key === "ArrowLeft") showImage(index - 1);
    if (event.key === "ArrowRight") showImage(index + 1);
  };
}
