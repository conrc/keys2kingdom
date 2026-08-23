# Keys2Kingdom

Keys2Kingdom lets a local browser agent sign in without putting the username or password in the agent conversation.

It is open source under the MIT license.

It has two small parts:

1. A Chrome extension adds an **Open with Keys2Kingdom** button only to approved login pages.
2. A local helper reads that site's values from the macOS Keychain, fills the form, and submits it.

The agent sees the button and the page after login. It does not receive a command for showing saved values.

## Current state

Version 0.1 contains one harmless local proof site. Real sites are added one at a time only after their exact addresses and login forms are checked.

The first live proof established that this works while the owning macOS user is in the background. It does not use screen control.

## Install the local proof

Run:

```sh
./scripts/install.sh
```

Then open `chrome://extensions`, turn on Developer mode, choose **Load unpacked**, and select:

```text
~/Library/Application Support/Keys2Kingdom/extension
```

Save harmless proof values:

```sh
~/Library/Application\ Support/Keys2Kingdom/bin/k2k save proof
```

Start the local proof page:

```sh
./scripts/run-proof.sh
```

Open `http://127.0.0.1:18765`, then click **Open with Keys2Kingdom**.

## Commands

```text
k2k save <site>    Ask for a username and a hidden password, then save them locally.
k2k remove <site>  Remove that site's two saved values.
k2k status <site>  Report only whether both values exist.
```

There is deliberately no command for showing saved values.

## Safety rules

- Values stay in the local macOS Keychain and do not sync to iCloud.
- They become available only after the owning user has logged into the Mac once after a restart.
- Chrome may request values only for a site and address allowed in the helper.
- The extension is allowed to run only on the same small list of sites.
- The helper writes no password or username to its output or logs.
- The extension fills and submits login forms only. It does not perform account actions.

## Adding a real site

Adding a site requires three matching changes:

1. Add its exact address to `allowedSites` in the local helper.
2. Add the same address to `extension/manifest.json`.
3. Add a small page rule in `extension/content.js` for its login fields and sign-in button.

Keep the rule specific. If the page changes, fail with **Form not recognized** instead of guessing.
