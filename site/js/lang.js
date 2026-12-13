// Root page only: French, unless the visitor chose English with the language switch.
(function () {
  var lang = null;
  try { lang = localStorage.getItem("lt-lang-choice"); } catch (e) {}
  location.replace((lang === "en" ? "en" : "fr") + "/");
})();
