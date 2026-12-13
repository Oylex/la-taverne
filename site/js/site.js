// La Taverne – web guide. Small helpers, no library.
(function () {
  "use strict";

  // Remember the language chosen with the switch, top or bottom (used by /index.html). Only a click
  // counts: opening a link to an English page doesn't change the default.
  document.querySelectorAll("a.lang, a.lang-foot").forEach(function (a) {
    a.addEventListener("click", function () {
      try { localStorage.setItem("lt-lang-choice", a.getAttribute("hreflang")); } catch (e) {}
    });
  });

  // Keep the section when switching language (same anchors in both).
  document.querySelectorAll("a.lang").forEach(function (a) {
    a.addEventListener("click", function () {
      if (location.hash) a.href = a.href.split("#")[0] + location.hash;
    });
  });

  // Phone menu.
  var head = document.querySelector(".site-head");
  var btn = document.querySelector(".menu-btn");
  if (btn && head) {
    btn.addEventListener("click", function () {
      var open = head.classList.toggle("open");
      btn.setAttribute("aria-expanded", open ? "true" : "false");
    });
  }

  // Side menu folded on phones, open on wide screens.
  var sideDetails = document.querySelector(".side details");
  if (sideDetails && window.matchMedia("(max-width: 900px)").matches) sideDetails.open = false;

  // Screenshots: show a labelled frame while the picture isn't there yet.
  function markMissing(img) {
    var fig = img.closest(".shot");
    if (fig) fig.classList.add("missing");
  }
  // An English page without its English shot yet shows the French one.
  function onFail(img) {
    var src = img.getAttribute("src") || "";
    if (src.indexOf("/img/en/") !== -1 && !img.dataset.fallback) {
      img.dataset.fallback = "1";
      var fr = src.replace("/img/en/", "/img/fr/");
      img.src = fr;
      var a = img.closest("a.frame");
      if (a) a.setAttribute("href", fr);
      return;
    }
    markMissing(img);
  }
  document.querySelectorAll(".shot img").forEach(function (img) {
    img.addEventListener("error", function () { onFail(img); });
    if (img.complete && img.naturalWidth === 0) onFail(img);
  });

  // Lightbox.
  var box = document.createElement("div");
  box.className = "lightbox";
  box.setAttribute("role", "dialog");
  var big = document.createElement("img");
  big.alt = "";
  box.appendChild(big);
  document.body.appendChild(box);
  function close() { box.classList.remove("open"); big.removeAttribute("src"); }
  box.addEventListener("click", close);
  document.addEventListener("keydown", function (e) { if (e.key === "Escape") close(); });
  document.querySelectorAll(".shot a.frame").forEach(function (a) {
    a.addEventListener("click", function (e) {
      if (a.closest(".card")) return; // cards link to the guide
      e.preventDefault();
      if (a.closest(".shot").classList.contains("missing")) return;
      big.src = a.getAttribute("href");
      big.alt = (a.querySelector("img") || {}).alt || "";
      box.classList.add("open");
    });
  });

  // Side menu: highlight the section on screen.
  var links = Array.prototype.slice.call(document.querySelectorAll(".side a[href^='#']"));
  if (links.length && "IntersectionObserver" in window) {
    var byId = {};
    links.forEach(function (l) { byId[l.getAttribute("href").slice(1)] = l; });
    var targets = Object.keys(byId).map(function (id) { return document.getElementById(id); }).filter(Boolean);
    var current = null;
    var obs = new IntersectionObserver(function (entries) {
      entries.forEach(function (en) {
        if (en.isIntersecting) {
          if (current) current.classList.remove("active");
          current = byId[en.target.id];
          if (current) current.classList.add("active");
        }
      });
    }, { rootMargin: "-80px 0px -70% 0px" });
    targets.forEach(function (t) { obs.observe(t); });
  }
})();
