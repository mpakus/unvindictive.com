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
