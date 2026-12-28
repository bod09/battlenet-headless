// Two fixes for playing a game through the Selkies page.
//
// 1. Captures the mouse by itself while a game is steering with it.
//
// The Selkies page normally sends where the cursor is, so a camera drag stops
// when the cursor reaches the edge of the browser view. Its gaming mode sends
// raw movement instead, but has to be switched on and off by hand.
//
// A game that steers with the mouse hides its cursor for as long as a button is
// held. This script watches for exactly that: a mouse button down and the
// session's cursor hidden. It then asks the browser to capture the mouse on the
// stream, which makes the page send raw movement, and lets go again when the
// last button is released. Menus, launchers and ordinary clicks never hide the
// cursor, so they are left alone. Gaming mode still works and is not touched.
//
// 2. Sends every scroll as mouse wheel steps.
//
// The page guesses from each scroll's size whether it came from a wheel or
// from a touchpad swipe, and sends a swipe as smooth scrolling. A wheel taken
// for a swipe reaches the game as a fraction of a step, which it ignores, so
// the wheel worked only some of the time. With the guess off, a touchpad
// still scrolls, in whole steps. Only where there is a mouse, so phones and
// tablets keep their own scrolling.
(() => {
  let input = null;
  let hidden = false;   // the session's cursor is hidden
  let buttons = 0;      // mouse buttons held, as the browser reports them
  let ours = false;     // the capture in force was started here

  function locked() {
    return document.pointerLockElement !== null;
  }

  // One request at a time. A second request while the first is still being
  // answered is refused by the browser, and that refusal must not be taken
  // for the fate of the first: the capture would then stay on after the
  // button is let go.
  let asking = false;

  function failed() {
    asking = false;
    if (!locked()) ours = false;
  }

  function capture() {
    if (!input || !hidden || !buttons || asking || locked() || input.gamingMode) return;
    if (!document.hasFocus() || !input.element || !input.element.requestPointerLock) return;
    ours = true;
    asking = true;
    let asked;
    try {
      asked = input.element.requestPointerLock();
    } catch {
      failed();
      return;
    }
    if (asked && typeof asked.catch === 'function') asked.catch(failed);
  }

  function release() {
    if (!ours) return;
    ours = false;
    // The game shows its cursor again on release and the session reports that.
    hidden = false;
    if (locked()) document.exitPointerLock();
  }

  // The page sends the button's release on "mouseup", which comes after
  // "pointerup". Letting go of the capture before that makes the release go
  // out with a cursor position attached, and the game sees the cursor leap
  // with the button still down: the camera jumps. So wait until the release
  // has gone and the game has had a moment to act on it.
  const RELEASE_MS = 80;
  let releasing = null;

  function onButtons(e) {
    buttons = e.buttons;
    if (buttons) {
      clearTimeout(releasing);
      releasing = null;
      capture();
    } else if (ours && releasing === null) {
      releasing = setTimeout(() => {
        releasing = null;
        if (!buttons) release();
      }, RELEASE_MS);
    }
  }

  function desktop() {
    return window.matchMedia('(hover: hover) and (pointer: fine)').matches;
  }

  function attach() {
    input = window.webrtcInput;
    if (!input || typeof input.updateServerCursor !== 'function') {
      setTimeout(attach, 500);
      return;
    }
    const update = input.updateServerCursor.bind(input);
    input.updateServerCursor = (cursor) => {
      hidden = !cursor || !cursor.curdata || parseInt(String(cursor.handle), 10) === 0;
      if (hidden) capture();
      return update(cursor);
    };
    if (desktop()) {
      Object.defineProperty(input, 'fingerScroll', { get: () => false, set: () => {}, configurable: true });
    }
    for (const type of ['pointerdown', 'pointerup', 'mousedown', 'mouseup']) {
      window.addEventListener(type, onButtons, true);
    }
    // Capture lost some other way (Escape, switching window): forget it.
    // Also: a capture that only arrives after the button is already up again
    // (a quick click) is given straight back.
    document.addEventListener('pointerlockerror', failed);
    document.addEventListener('pointerlockchange', () => {
      asking = false;
      if (!locked()) ours = false;
      else if (ours && !buttons && releasing === null) release();
    });
    window.addEventListener('blur', () => { buttons = 0; clearTimeout(releasing); releasing = null; release(); });
  }

  attach();
})();
