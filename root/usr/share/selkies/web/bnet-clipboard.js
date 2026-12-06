// Keeps the session's clipboard in step with the local one.
//
// The Selkies page sends the local clipboard only when the browser window
// regains focus. Text copied in another tab of the same window, or with the
// stream already focused, never reaches the session, which then keeps pasting
// the old text.
//
// This script watches the local clipboard while the stream's tab is in front
// and sends any new text through the page's own "clipboardUpdateFromUI"
// message, the same path the side menu's clipboard box uses. It only runs
// where the browser has already granted clipboard reading (Chromium based
// browsers), so it never causes a paste prompt.
(() => {
  if (!window.isSecureContext || !navigator.clipboard || !navigator.clipboard.readText) return;

  const POLL_MS = 700;
  let last = null;      // the text the session is known to have
  let busy = false;
  let allowed = false;

  // Text that arrives from the session is written to the local clipboard by the
  // page. Remember it so it is not sent straight back.
  window.addEventListener('message', (e) => {
    if (e.origin !== window.location.origin || !e.data) return;
    if (e.data.type === 'clipboardContentUpdate' && typeof e.data.text === 'string') last = e.data.text;
    if (e.data.type === 'clipboardUpdateFromUI' && typeof e.data.text === 'string') last = e.data.text;
  });

  async function check() {
    if (busy || !allowed || document.hidden || !document.hasFocus()) return;
    if (window.clipboard_enabled === false) return;
    busy = true;
    try {
      const text = await navigator.clipboard.readText();
      if (text && text !== last) {
        last = text;
        window.postMessage({ type: 'clipboardUpdateFromUI', text }, window.location.origin);
      }
    } catch {
      // Not focused, or nothing readable on the clipboard: try again later.
    } finally {
      busy = false;
    }
  }

  async function start() {
    let perm;
    try {
      perm = await navigator.permissions.query({ name: 'clipboard-read' });
    } catch {
      return;
    }
    const update = () => {
      allowed = perm.state === 'granted';
      console.info(`[bnet-clipboard] clipboard permission for this site: ${perm.state}`);
    };
    update();
    perm.onchange = update;
    // Each site address has its own permission. While it is still undecided,
    // the first click in the stream asks for it, so the browser shows its
    // clipboard prompt once and the sync starts after "Allow".
    window.addEventListener('pointerdown', () => {
      if (perm.state === 'prompt') navigator.clipboard.readText().catch(() => {});
    }, true);
    setInterval(check, POLL_MS);
    // Check at once when the tab comes back, and when a modifier key goes down,
    // so the text is already there by the time V follows Ctrl.
    document.addEventListener('visibilitychange', () => setTimeout(check, 50));
    window.addEventListener('focus', () => setTimeout(check, 50));
    window.addEventListener('pointerdown', check, true);
    window.addEventListener('keydown', (e) => {
      if (e.key === 'Control' || e.key === 'Meta') check();
    }, true);
  }

  start();
})();
