// Remembers in the browser when this viewer last saw the world, for the recap.

/** `storage` is the browser's localStorage, or null without one. `url` is the world's
 * address, so that two worlds on one machine don't mix. */
export function lastSeen(storage, url) {
  const key = `last-seen-tick ${url}`;
  return {
    /** A tick, or null for someone new. */
    read() {
      try {
        const text = storage?.getItem(key) ?? "";
        return /^\d{1,15}$/.test(text) ? Number(text) : null;
      } catch {
        return null; // a browser can refuse to store anything
      }
    },
    write(tick) {
      try {
        storage?.setItem(key, String(tick));
      } catch {
        // Then there's no recap next time.
      }
    },
  };
}

/** The browser's storage, or null if it doesn't let this page have any. */
export function browserStorage(browser) {
  try {
    return browser.localStorage;
  } catch {
    return null;
  }
}
