// Startup diagnostics only. All finance logic and form behavior remain in Lua.
(() => {
  const warning = document.getElementById('runtime-warning');
  const status = document.getElementById('status');
  const fail = () => {
    if (warning.hidden) return;
    warning.textContent = 'The calculator could not start. Reload this page to try again.';
    status.textContent = 'Calculator unavailable';
  };
  window.addEventListener('error', event => {
    if (event.target instanceof HTMLScriptElement || /fengari|calculator\.lua/.test(event.filename || '')) fail();
  }, true);
  window.setTimeout(() => {if (!warning.hidden) fail();}, 15000);
})();
// Browser file delivery only. Contents are calculated and serialized by Lua.
window.downloadDeal = function(content, filename, mime) {
  const blob = new Blob([content], {type: mime + ';charset=utf-8'});
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url; a.download = filename;
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
};
window.addEventListener('beforeprint', () => {
  window.__autoUsePrintDetails = [...document.querySelectorAll('details')].map(el => [el, el.open]);
  window.__autoUsePrintDetails.forEach(([el]) => el.open = true);
});
window.addEventListener('afterprint', () => {
  (window.__autoUsePrintDetails || []).forEach(([el, open]) => el.open = open);
});
