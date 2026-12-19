{{flutter_js}}
{{flutter_build_config}}

window.addEventListener("flutter-first-frame", () => {
  document.getElementById("loading")?.remove();
}, {once: true});

_flutter.loader.load({
  config: {hostElement: document.getElementById("demo")},
}).catch(() => {
  const message = document.getElementById("loading");
  if (message) message.textContent = "Couldn’t start the demo. Reload the page to try again.";
});
