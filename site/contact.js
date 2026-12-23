// The one place the contact address lives. Every "Contact us" button uses it.
var EMAIL = 'camvak@icloud.com';
var SUBJECT = 'Swim Deck for our team';

(function () {
  if (!EMAIL) return;
  var href = 'mailto:' + EMAIL + '?subject=' + encodeURIComponent(SUBJECT);
  document.querySelectorAll('[data-email]').forEach(function (a) { a.href = href; });
  document.querySelectorAll('[data-email-text]').forEach(function (el) {
    el.innerHTML = 'Or write to <a href="' + href + '">' + EMAIL + '</a>';
  });
})();
