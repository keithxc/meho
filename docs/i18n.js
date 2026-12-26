/* Meho Pages — 5-Language i18n Controller synced with keithxc.github.io (keithmo_lang) */
(function () {
  "use strict";

  var SUPPORTED = ["en", "zh-TW", "ja", "ko", "de"];
  var LANG_KEY = "keithmo_lang";

  function getTable(lang) {
    var locales = window.MEHO_LOCALES || {};
    return locales[lang] || locales.en || {};
  }

  function pickLocale(tag) {
    if (!tag) return "en";
    var low = tag.toLowerCase();
    if (low.indexOf("zh-tw") === 0 || low.indexOf("zh-hant") === 0 || low.indexOf("zh-hk") === 0) return "zh-TW";
    if (low.indexOf("ja") === 0) return "ja";
    if (low.indexOf("ko") === 0) return "ko";
    if (low.indexOf("de") === 0) return "de";
    return "en";
  }

  function applyLang(lang) {
    if (SUPPORTED.indexOf(lang) < 0) lang = "en";
    document.documentElement.lang = lang;
    var dict = getTable(lang);

    if (dict["meta.title"]) document.title = dict["meta.title"];

    document.querySelectorAll("[data-i18n]").forEach(function (el) {
      var val = dict[el.getAttribute("data-i18n")];
      if (val) el.textContent = val;
    });

    document.querySelectorAll("[data-i18n-aria]").forEach(function (el) {
      var val = dict[el.getAttribute("data-i18n-aria")];
      if (val) el.setAttribute("aria-label", val);
    });

    var picker = document.getElementById("langPicker");
    if (picker && picker.value !== lang) picker.value = lang;
  }

  var saved = null;
  try { saved = localStorage.getItem(LANG_KEY); } catch (e) {}
  applyLang(SUPPORTED.indexOf(saved) >= 0 ? saved : pickLocale(navigator.language));

  var picker = document.getElementById("langPicker");
  if (picker) {
    picker.addEventListener("change", function () {
      applyLang(picker.value);
      try { localStorage.setItem(LANG_KEY, picker.value); } catch (e) {}
    });
  }
})();
