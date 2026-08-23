function setInputValue(input, value) {
  const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value")?.set;
  setter?.call(input, value);
  input.dispatchEvent(new Event("input", {bubbles: true}));
  input.dispatchEvent(new Event("change", {bubbles: true}));
}

async function start() {
  const response = await fetch(chrome.runtime.getURL("profile.json"), {cache: "no-store"});
  if (!response.ok) return;
  const profile = await response.json();
  const rule = profile?.sites?.find((candidate) => candidate.origins?.includes(location.origin));
  if (!rule) return;

  const usernames = document.querySelectorAll(rule.usernameSelector);
  const passwords = document.querySelectorAll(rule.passwordSelector);
  const forms = document.querySelectorAll(rule.formSelector);
  if (usernames.length !== 1 || passwords.length !== 1 || forms.length !== 1) return;
  const username = usernames[0];
  const password = passwords[0];
  const form = forms[0];
  if (!(username instanceof HTMLInputElement)
      || !(password instanceof HTMLInputElement)
      || !(form instanceof HTMLFormElement)
      || username.form !== form
      || password.form !== form) return;

  const button = document.createElement("button");
  button.id = "keys2kingdom-open";
  button.type = "button";
  button.textContent = "Open with Keys2Kingdom";
  button.style.cssText = "position:fixed;right:16px;bottom:16px;z-index:2147483647;padding:10px 14px";

  button.addEventListener("click", async () => {
    button.disabled = true;
    button.textContent = "Opening…";
    const result = await chrome.runtime.sendMessage({action: "fill", site: rule.id});
    if (result?.ok !== true) {
      button.textContent = result?.reason === "missing" ? "Login not saved" : "Keys2Kingdom unavailable";
      return;
    }

    setInputValue(username, result.username);
    setInputValue(password, result.password);
    form.requestSubmit();
    button.textContent = "Opened";
  });

  document.documentElement.appendChild(button);
}

start().catch(() => {});
