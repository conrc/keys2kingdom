const nativeHost = "com.keys2kingdom.host";
const allowedPages = new Map([
  ["proof", "http://127.0.0.1:18765"]
]);

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  const site = message?.site;
  const allowedOrigin = allowedPages.get(site);
  let senderOrigin;
  try {
    senderOrigin = new URL(sender.tab?.url).origin;
  } catch {
    senderOrigin = null;
  }

  if (message?.action !== "fill" || senderOrigin !== allowedOrigin) {
    sendResponse({ok: false, reason: "not_allowed"});
    return false;
  }

  chrome.runtime.sendNativeMessage(
    nativeHost,
    {action: "fill", site, origin: senderOrigin},
    (response) => {
      if (chrome.runtime.lastError || response?.ok !== true) {
        sendResponse({ok: false, reason: response?.reason ?? "unavailable"});
        return;
      }
      sendResponse(response);
    }
  );
  return true;
});
