# Caller profile

A profile tells Keys2Kingdom where a calling app is allowed to request a login. It contains page details only—never usernames or passwords.

```json
{
  "version": 1,
  "sites": [
    {
      "id": "example",
      "origins": ["https://login.example.com"],
      "usernameSelector": "#username",
      "passwordSelector": "#password",
      "formSelector": "#login"
    }
  ]
}
```

Rules:

- `id` is a short local name used by the calling app and Keychain.
- `origins` contains exact page origins: scheme, host, and optional port. It cannot contain a path or wildcard.
- HTTPS is required for real sites. HTTP is accepted only for `localhost` and `127.0.0.1` proofs.
- Each selector must identify exactly one expected field or form on the approved page.
- A profile contains no username, password, cookie, account number, or owner data.

K2K rejects an invalid profile instead of weakening Chrome access.
