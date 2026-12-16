# Gmail bridge (phases 6 and 7)

`Code.gs` is a Google Apps Script web app that runs **in your own Google account**.
CardVault calls it with a secret; it searches your Gmail for card alert and statement
emails and returns only the parsed fields (amount, last 4, merchant, date) and statement
PDFs. It stores nothing and sends nothing anywhere else.

## Set it up (once)

1. Open https://script.google.com signed in to the Gmail that receives your card emails. **New project**.
2. Replace everything in `Code.gs` with this folder's `Code.gs`. Save.
3. Choose `setup` in the function menu, press **Run**, and allow the Gmail permission.
   Google says the app isn't verified because it's your own script: **Advanced → Go to project**.
4. Copy the secret from the **Execution log**.
5. **Deploy → New deployment → Web app**. Execute as: **Me**. Who has access: **Anyone**. Deploy and copy the Web app URL.
6. In CardVault: **Settings → Gmail statements and alerts**, paste the URL and secret, **Save and test**.

"Anyone" means the URL is reachable without a Google login; every request still needs the secret,
and without it the script returns `unauthorized`.

## Actions

| action         | returns |
|----------------|---------|
| `ping`         | the Gmail address it runs as |
| `transactions` | parsed card alerts newer than `since` (Unix seconds); first run: last 30 days |
| `statements`   | statement emails with PDF attachments (base64) newer than `since`; first run: last 100 days |

## Tests

```
node bridge/test.js
```
