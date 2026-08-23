const pageRules = [
  {
    site: "proof",
    origin: "http://127.0.0.1:18765",
    username: "#username",
    password: "#password",
    form: "#login"
  }
];

const rule = pageRules.find((candidate) => candidate.origin === location.origin);

function setInputValue(input, value) {
  const setter = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value")?.set;
  setter?.call(input, value);
  input.dispatchEvent(new Event("input", {bubbles: true}));
  input.dispatchEvent(new Event("change", {bubbles: true}));
}

if (rule) {
  const button = document.createElement("button");
  button.id = "keys2kingdom-open";
  button.type = "button";
  button.textContent = "Open with Keys2Kingdom";
  button.style.cssText = "position:fixed;right:16px;bottom:16px;z-index:2147483647;padding:10px 14px";

  button.addEventListener("click", async () => {
    button.disabled = true;
    button.textContent = "Opening…";
    const response = await chrome.runtime.sendMessage({action: "fill", site: rule.site});
    if (response?.ok !== true) {
      button.textContent = response?.reason === "missing" ? "Login not saved" : "Keys2Kingdom unavailable";
      return;
    }

    const username = document.querySelector(rule.username);
    const password = document.querySelector(rule.password);
    const form = document.querySelector(rule.form);
    if (!(username instanceof HTMLInputElement)
        || !(password instanceof HTMLInputElement)
        || !(form instanceof HTMLFormElement)) {
      button.textContent = "Form not recognized";
      return;
    }

    setInputValue(username, response.username);
    setInputValue(password, response.password);
    form.requestSubmit();
    button.textContent = "Opened";
  });

  document.documentElement.appendChild(button);
}
