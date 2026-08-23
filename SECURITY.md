# Security

Keys2Kingdom handles login values, so small and strict is better.

## What it protects

- Saved values live in the local macOS Keychain.
- The command line never has a command for showing them.
- The Chrome helper accepts requests only from the Keys2Kingdom extension.
- Both halves keep an exact list of allowed sites.
- A missing or changed login form stops the fill instead of guessing.

## What it does not protect

- A website receives its own login values when the form is submitted.
- Software that can fully control the user's Mac or read that user's unlocked Keychain is outside this protection.
- The first version is a proof and has not had an outside security review.

## Report a problem

Please do not open a public issue for a security problem. Use GitHub's private security-reporting feature for this repository.

Never include a real password, username, cookie, account number, or browser file in a report.
