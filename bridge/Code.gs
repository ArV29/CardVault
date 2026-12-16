/**
 * CardVault Gmail bridge.
 *
 * Runs in YOUR Google account as a web app. The CardVault app calls it with a secret,
 * and it reads card alert and statement emails from your Gmail and returns only the
 * parsed fields (and statement PDFs). It stores nothing and sends nothing anywhere else.
 *
 * Setup: run `setup` once from the editor (it creates and logs your secret), then
 * Deploy → New deployment → Web app → Execute as: Me, Who has access: Anyone.
 */

const PAGE = 100;
const MAX_THREADS = 500;

// Senders and subjects that card alerts and statements come from.
const ALERT_QUERY =
  '(from:(alerts OR creditcards OR cards OR sbicard OR americanexpress OR hsbc OR idfcfirstbank OR aubank OR yesbank OR onecard OR icicibank OR axisbank) ' +
  'OR subject:(transaction OR spent OR debited OR "alert" OR "used"))';
const STATEMENT_QUERY = 'has:attachment filename:pdf subject:(statement)';

function setup() {
  const props = PropertiesService.getScriptProperties();
  let secret = props.getProperty('SECRET');
  if (!secret) {
    const bytes = Utilities.getUuid() + Utilities.getUuid() + Utilities.getUuid();
    secret = Utilities.base64EncodeWebSafe(Utilities.computeDigest(Utilities.DigestAlgorithm.SHA_256, bytes)).replace(/=+$/, '');
    props.setProperty('SECRET', secret);
  }
  // Touch Gmail once so Google asks for permission now, not on the first call.
  GmailApp.search('newer_than:1d', 0, 1);
  Logger.log('Your CardVault bridge secret (paste it into the app): ' + secret);
}

function doPost(e) {
  try {
    const body = JSON.parse((e && e.postData && e.postData.contents) || '{}');
    const secret = PropertiesService.getScriptProperties().getProperty('SECRET');
    if (!secret || body.secret !== secret) return json_({ ok: false, error: 'unauthorized' });

    const since = Math.max(0, Math.floor(Number(body.since || 0)));
    switch (body.action) {
      case 'ping':
        return json_({ ok: true, version: 1, email: Session.getActiveUser().getEmail() });
      case 'transactions':
        return json_({ ok: true, ...pullTransactions_(since) });
      case 'statements':
        return json_({ ok: true, ...pullStatements_(since) });
      default:
        return json_({ ok: false, error: 'unknown action' });
    }
  } catch (err) {
    return json_({ ok: false, error: String(err) });
  }
}

function doGet() {
  return ContentService.createTextOutput('CardVault bridge is running. The app talks to it with POST.');
}

function pullTransactions_(since) {
  const query = ALERT_QUERY + (since ? ' after:' + since : ' newer_than:30d');
  // Gmail lists newest first, so page through everything newer than the cursor in one go.
  let threads = [];
  for (let start = 0; start < MAX_THREADS; start += PAGE) {
    const page = GmailApp.search(query, start, PAGE);
    threads = threads.concat(page);
    if (page.length < PAGE) break;
  }
  const items = [];
  let latest = since;
  threads.forEach(function (thread) {
    thread.getMessages().forEach(function (msg) {
      const ts = Math.floor(msg.getDate().getTime() / 1000);
      if (ts <= since) return;
      latest = Math.max(latest, ts);
      const parsed = parseAlert(msg.getPlainBody() || '', msg.getSubject() || '', msg.getFrom() || '');
      if (parsed) {
        parsed.id = 'gmail:' + msg.getId();
        parsed.receivedAt = ts;
        if (!parsed.date) parsed.date = ts;
        items.push(parsed);
      }
    });
  });
  return { transactions: items, cursor: latest, scanned: threads.length };
}

function pullStatements_(since) {
  const query = STATEMENT_QUERY + (since ? ' after:' + since : ' newer_than:100d');
  const threads = GmailApp.search(query, 0, 30);
  const items = [];
  let latest = since;
  threads.forEach(function (thread) {
    thread.getMessages().forEach(function (msg) {
      const ts = Math.floor(msg.getDate().getTime() / 1000);
      if (ts <= since) return;
      latest = Math.max(latest, ts);
      const pdfs = msg.getAttachments().filter(function (a) {
        return /pdf/i.test(a.getContentType()) || /\.pdf$/i.test(a.getName());
      });
      if (!pdfs.length) return;
      const text = (msg.getSubject() || '') + '\n' + (msg.getPlainBody() || '');
      items.push({
        id: 'gmail:' + msg.getId(),
        receivedAt: ts,
        bank: detectBank(text, msg.getFrom() || ''),
        last4: findLast4(text),
        subject: msg.getSubject(),
        pdfs: pdfs.slice(0, 2).map(function (a) {
          return { name: a.getName(), base64: Utilities.base64Encode(a.getBytes()) };
        }),
      });
    });
  });
  return { statements: items, cursor: latest };
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON);
}

// ---------------------------------------------------------------------------
// Parsing (pure functions; tested with node in bridge/test.js)
// ---------------------------------------------------------------------------

const BANKS = [
  ['HSBC', /hsbc/i],
  ['American Express', /american\s*express|amex/i],
  ['SBI', /sbi\s*card|sbicard|state bank/i],
  ['ICICI', /icici/i],
  ['YES', /yes\s*bank|kiwi/i],
  ['Axis', /axis/i],
  ['BOB', /onecard|bobcard|bank of baroda|bob\s*financial/i],
  ['AU', /\bau\s*(small finance)?\s*bank|aubank/i],
  ['IDFC FIRST', /idfc/i],
  ['HDFC', /hdfc/i],
  ['Kotak', /kotak/i],
];

function detectBank(text, from) {
  const hay = (from || '') + '\n' + (text || '');
  for (let i = 0; i < BANKS.length; i++) if (BANKS[i][1].test(hay)) return BANKS[i][0];
  return null;
}

function findLast4(text) {
  const patterns = [
    /(?:ending|ending with|ending in|end(?:ing)?\s*no\.?)\s*(?:[x*•]+\s*)?(\d{4,5})\b/i,
    /card\s*(?:no\.?|number)?\s*[:\-]?\s*(?:[x*•]{2,}\s*){1,3}(\d{4,5})\b/i,
    /\b[x*•]{2,}\s?(\d{4,5})\b/i,
  ];
  for (let i = 0; i < patterns.length; i++) {
    const m = text.match(patterns[i]);
    if (m) return m[1].slice(-4);
  }
  return null;
}

function parseAmount_(s) {
  const n = Number(String(s).replace(/,/g, ''));
  return isFinite(n) ? n : null;
}

const MONTHS = { jan: 0, feb: 1, mar: 2, apr: 3, may: 4, jun: 5, jul: 6, aug: 7, sep: 8, oct: 9, nov: 10, dec: 11 };

/** Returns seconds since epoch (IST midnight) or null. */
function parseDate(text) {
  let m;
  const ist = function (y, mo, d) {
    if (y < 100) y += 2000;
    if (mo < 0 || mo > 11 || d < 1 || d > 31) return null;
    return Math.floor(Date.UTC(y, mo, d, 0, 0, 0) / 1000) - 19800;
  };
  if ((m = text.match(/\b(\d{4})-(\d{2})-(\d{2})\b/))) return ist(+m[1], +m[2] - 1, +m[3]);
  if ((m = text.match(/\b(\d{1,2})[\s\-\/]([A-Za-z]{3})[A-Za-z]*[\s\-\/,]+(\d{2,4})\b/))) {
    const mo = MONTHS[m[2].toLowerCase()];
    if (mo !== undefined) return ist(+m[3], mo, +m[1]);
  }
  if ((m = text.match(/\b(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})\b/))) return ist(+m[3], +m[2] - 1, +m[1]);
  return null;
}

/**
 * Reads one alert email. Returns {bank, last4, amount, merchant, date, credit} or null
 * when the email isn't a card transaction (OTPs, offers, statements are skipped).
 */
function parseAlert(body, subject, from) {
  const text = (subject + '\n' + body).replace(/ /g, ' ').replace(/[ \t]+/g, ' ');
  if (/\bOTP\b|one time password|verification code/i.test(text)) return null;
  if (!/credit\s*card|\bcard\b/i.test(text)) return null;

  const amountMatch =
    text.match(/(?:INR|Rs\.?|₹)\s?([\d,]+(?:\.\d{1,2})?)/i) ||
    text.match(/amount\s*[:\-]?\s*([\d,]+(?:\.\d{1,2})?)/i);
  if (!amountMatch) return null;
  const amount = parseAmount_(amountMatch[1]);
  if (!amount) return null;

  const isTxn = /spent|debited|used|purchase|transaction|charged|paid at|payment of/i.test(text);
  const credit = /credited|refund|reversal|payment received|received a payment|thank you for (?:your )?payment/i.test(text);
  if (!isTxn && !credit) return null;
  if (/statement|minimum amount due|total amount due/i.test(subject)) return null;

  return {
    bank: detectBank(text, from),
    last4: findLast4(text),
    amount: amount,
    merchant: findMerchant(text) || (credit ? 'Payment / refund' : 'Card transaction'),
    date: parseDate(text.slice(amountMatch.index)) || parseDate(text),
    credit: credit,
  };
}

function findMerchant(text) {
  const stop = '(?=\\s+on\\b|\\s+at\\b|\\s+dated\\b|\\s+via\\b|\\s+using\\b|\\.\\s|\\.$|,|\\n|\\s+avl|\\s+available|\\s+for\\b|\\s+ref|\\s+txn|\\s*$)';
  const patterns = [
    new RegExp('merchant\\s*(?:name)?\\s*[:\\-]\\s*([^\\n]{2,60}?)' + stop, 'i'),
    new RegExp('\\bat\\s+([A-Za-z0-9][A-Za-z0-9 &\'*._\\-/]{1,60}?)' + stop, 'i'),
    new RegExp('\\b(?:payment to|paid to|towards|info[:\\s])\\s*([A-Za-z0-9][A-Za-z0-9 &\'*._\\-/]{1,60}?)' + stop, 'i'),
    new RegExp('\\bon\\s+([A-Z][A-Z0-9 &\'*._\\-/]{2,60}?)' + stop),
  ];
  for (let i = 0; i < patterns.length; i++) {
    const m = text.match(patterns[i]);
    if (m) {
      const name = m[1].trim().replace(/\s{2,}/g, ' ');
      if (!/^\d/.test(name) && !/^(your|the|a|an)\b/i.test(name) && name.length >= 2) return name;
    }
  }
  return null;
}

// Exported for node tests; ignored by Apps Script.
if (typeof module !== 'undefined') {
  module.exports = { parseAlert: parseAlert, parseDate: parseDate, findLast4: findLast4, detectBank: detectBank, findMerchant: findMerchant };
}
