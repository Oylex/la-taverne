// Root page only: go to the language remembered, else French unless the browser asks for English first.
(function () {
  var lang = null;
  try { lang = localStorage.getItem("lt-lang"); } catch (e) {}
  if (lang !== "fr" && lang !== "en") {
    var first = ((navigator.languages && navigator.languages[0]) || navigator.language || "fr").toLowerCase();
    lang = first.indexOf("en") === 0 ? "en" : "fr";
  }
  location.replace(lang + "/");
})();
