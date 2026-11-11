(function () {
  var root = document.documentElement;
  var key = "lani-lang";

  function apply(lang) {
    if (lang !== "en" && lang !== "ckb") lang = "ckb";
    root.lang = lang;
    root.dir = lang === "en" ? "ltr" : "rtl";
    var title = document.querySelector("title");
    if (title) {
      var next = title.getAttribute(lang === "en" ? "data-en" : "data-ckb");
      if (next) title.textContent = next;
    }
    document.querySelectorAll("[data-lang]").forEach(function (el) {
      if (el.getAttribute("data-lang") === lang) el.setAttribute("aria-current", "true");
      else el.removeAttribute("aria-current");
    });
    try { localStorage.setItem(key, lang); } catch (err) { /* private mode */ }
  }

  var saved = null;
  try { saved = localStorage.getItem(key); } catch (err) { saved = null; }
  apply(saved || root.lang || "ckb");

  document.querySelectorAll("[data-lang]").forEach(function (el) {
    el.addEventListener("click", function (event) {
      event.preventDefault();
      apply(el.getAttribute("data-lang") || "ckb");
      var wash = document.querySelector(".wash");
      if (!wash) return;
      wash.style.left = event.clientX + "px";
      wash.style.top = event.clientY + "px";
      wash.classList.remove("on");
      void wash.offsetWidth;
      wash.classList.add("on");
    });
  });

  var clock = document.querySelector(".clock");
  function tick() {
    if (!clock) return;
    var now = new Date();
    var h = String(now.getHours()).padStart(2, "0");
    var m = String(now.getMinutes()).padStart(2, "0");
    clock.textContent = h + ":" + m;
  }
  tick();
  setInterval(tick, 10000);

  var sheet = document.querySelector(".sheet");
  if (!sheet) return;
  var drag = null;
  sheet.addEventListener("pointerdown", function (event) {
    if (event.target.closest("a, button")) return;
    drag = { y: event.clientY, dusk: parseFloat(getComputedStyle(root).getPropertyValue("--dusk")) || 0.28 };
    sheet.setPointerCapture(event.pointerId);
  });
  sheet.addEventListener("pointermove", function (event) {
    if (!drag) return;
    var next = drag.dusk + (event.clientY - drag.y) / 320;
    next = Math.min(1, Math.max(0, next));
    root.style.setProperty("--dusk", next.toFixed(3));
  });
  function end() { drag = null; }
  sheet.addEventListener("pointerup", end);
  sheet.addEventListener("pointercancel", end);

  var stage = document.querySelector(".stage");
  if (stage) stage.classList.add("is-loading");
  function reveal() {
    window.setTimeout(function () {
      if (stage) stage.classList.remove("is-loading");
    }, 280);
  }
  if (document.readyState === "complete") reveal();
  else window.addEventListener("load", reveal);
})();
