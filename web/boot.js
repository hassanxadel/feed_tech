// Was inline in index.html: a file, so the Content-Security-Policy (firebase.json) can refuse every inline script.
window.addEventListener('flutter-first-frame', function () {
  var el = document.getElementById('loading');
  if (el) el.remove();
});
// iPhone Safari can leave the page scrolled after the keyboard closes; put it back.
window.addEventListener('focusout', function () { window.scrollTo(0, 0); });
