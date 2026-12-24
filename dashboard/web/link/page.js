import { config } from './config.js';
import { follow } from './link.js';

const message = document.getElementById('message');
const retry = document.getElementById('retry');

// Throws where the browser blocks it.
function storageOrNull() {
  try { return window.localStorage; } catch { return null; }
}

async function open() {
  message.textContent = '…';
  retry.hidden = true;
  try {
    const url = await follow({
      config,
      pathname: location.pathname,
      search: location.search,
      userAgent: navigator.userAgent,
      touchPoints: navigator.maxTouchPoints,
      storage: storageOrNull(),
    });
    if (url) {
      location.replace(url);
    } else {
      message.textContent = 'الرابط ده مش شغال · This link does not work';
    }
  } catch {
    message.textContent = 'مفيش اتصال · No connection';
    retry.hidden = false;
  }
}

retry.addEventListener('click', open);
open();
