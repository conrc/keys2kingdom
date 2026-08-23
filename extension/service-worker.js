const nativeHost = "com.keys2kingdom.host";

const profilePromise = fetch(chrome.runtime.getURL("profile.json"), {cache: "no-store"})
  .then((response) => response.ok ? response.json() : Promise.reject())
  .catch(() => null);

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  profilePromise.then((profile) => {
    let senderOrigin;
    try {
      senderOrigin = new URL(sender.tab?.url).origin;
    } catch {
      senderOrigin = null;
    }

    const site = profile?.sites?.find((candidate) => candidate.id === message?.site);
    if (message?.action !== "fill" || !site?.origins?.includes(senderOrigin)) {
      sendResponse({ok: false, reason: "not_allowed"});
      return;
    }

    chrome.runtime.sendNativeMessage(
      nativeHost,
      {action: "fill", site: site.id, origin: senderOrigin},
      (response) => {
        if (chrome.runtime.lastError || response?.ok !== true) {
          sendResponse({ok: false, reason: response?.reason ?? "unavailable"});
          return;
        }
        sendResponse(response);
      }
    );
  });
  return true;
});
