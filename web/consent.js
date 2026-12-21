(() => {
  // Also checked by BrowserHistory before each read or write.
  const key = "com.unvindictive.target.historyConsent.v1";
  const status = document.getElementById("history-status");
  const panel = document.createElement("dialog");
  panel.className = "consent";
  panel.id = "cookie-consent";
  panel.setAttribute("aria-labelledby", "consent-title");
  panel.setAttribute("aria-describedby", "consent-copy");
  panel.innerHTML = `
    <button type="button" class="dismiss" aria-label="Close cookie settings">×</button>
    <div>
      <h2 id="consent-title">Cookies &amp; storage</h2>
      <p id="consent-copy">Save demo history in this browser between visits? Local storage remembers your choice. We use no tracking cookies. <a>Privacy policy</a></p>
      <p class="current" role="status"></p>
    </div>
    <div class="options">
      <button type="button" value="decline">Don’t save</button>
      <button type="button" value="allow">Allow saving</button>
    </div>`;
  const policy = panel.querySelector("a");
  policy.href = new URL("../privacy.html", document.currentScript.src);
  if (status) policy.hidden = true;
  if (document.getElementById("demo")) {
    policy.target = "_blank";
    policy.rel = "noopener";
  }
  document.body.append(panel);

  function refresh() {
    let choice;
    let blocked = false;
    try {
      choice = localStorage.getItem(key);
    } catch {
      blocked = true;
    }
    const decided = choice === "allow" || choice === "decline";
    let message = "Demo history is temporary.";
    if (choice === "allow") message = "Demo history is saved in this browser.";
    if (blocked) message = "Your browser blocks local storage. History is temporary.";
    panel.querySelector(".current").textContent = decided || blocked ? message : "";
    panel.querySelector(".options").hidden = blocked;
    if (status) {
      status.textContent = message;
      status.parentElement.hidden = false;
    }
    if (!panel.matches(":modal")) panel.open = !decided && !blocked && !status;
  }

  for (const button of document.querySelectorAll(".cookie-settings")) {
    button.hidden = false;
    button.setAttribute("aria-controls", panel.id);
    button.addEventListener("click", () => {
      if (panel.open) panel.close();
      panel.showModal();
    });
  }
  panel.querySelector(".dismiss").onclick = () => panel.close();
  document.addEventListener("keydown", event => {
    if (event.key === "Escape" && panel.open) panel.close();
  });
  for (const button of panel.querySelectorAll(".options button")) {
    button.onclick = () => {
      try {
        localStorage.setItem(key, button.value);
      } catch {
        panel.querySelector(".current").textContent =
          "Couldn’t save this choice. Check your browser’s site data settings.";
        return;
      }
      panel.close();
      refresh();
    };
  }
  window.addEventListener("storage", event => {
    if (event.key === key || event.key === null) refresh();
  });
  window.addEventListener("pageshow", event => {
    if (event.persisted) refresh();
  });
  refresh();
})();
