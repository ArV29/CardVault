// Run with: node bridge/test.js
const assert = require('assert');
const { parseAlert, parseDate, findLast4 } = require('./Code.gs');

const ist = (y, m, d) => Math.floor(Date.UTC(y, m - 1, d) / 1000) - 19800;
let passed = 0;
function check(name, body, subject, from, expected) {
  const got = parseAlert(body, subject, from);
  try {
    if (expected === null) assert.strictEqual(got, null);
    else for (const k of Object.keys(expected)) assert.deepStrictEqual(got && got[k], expected[k], k);
    passed++;
  } catch (e) {
    console.error('FAIL', name, '\n  got', got, '\n ', e.message);
    process.exitCode = 1;
  }
}

check('HDFC style', 'Dear Customer, Rs.1,234.50 has been spent on your HDFC Bank Credit Card ending 4321 at SWIGGY on 05-12-2026. Avl bal...', 'Alert : Update on your HDFC Bank Credit Card', 'alerts@hdfcbank.net',
  { bank: 'HDFC', last4: '4321', amount: 1234.5, merchant: 'SWIGGY', date: ist(2026, 12, 5), credit: false });

check('ICICI style', 'Dear Customer, Your ICICI Bank Credit Card XX9876 has been used for a transaction of INR 2,499.00 on Dec 05, 2026 at 10:15:22. Info: AMAZON PAY. The Available Credit Limit on your card is INR 1,00,000.00', 'Transaction alert for your ICICI Bank Credit Card', 'credit_cards@icicibank.com',
  { bank: 'ICICI', last4: '9876', amount: 2499, merchant: 'AMAZON PAY', credit: false });

check('SBI Card style', 'Rs.560.00 spent on your SBI Credit Card ending with 1111 at BPCL FUEL STATION on 04/12/26. Trxn. not done by you? Report at https://sbicard.com', 'Transaction Alert from SBI Card', 'onlinesbicard@sbicard.com',
  { bank: 'SBI', last4: '1111', amount: 560, merchant: 'BPCL FUEL STATION', date: ist(2026, 12, 4) });

check('Axis style', 'Transaction Amount: INR 899\nMerchant Name: ZOMATO\nAxis Bank Credit Card No. XX2222\nDate & Time: 03-12-2026, 21:10:05 IST', 'Transaction alert on Axis Bank Credit Card no. XX2222', 'alerts@axisbank.com',
  { bank: 'Axis', last4: '2222', amount: 899, merchant: 'ZOMATO', date: ist(2026, 12, 3) });

check('HSBC style', 'Your Credit card no ending with 3333, has been used for INR 1500.00 for payment to UBER INDIA on 02 Dec 2026 at 09:12.', 'You have used your HSBC Credit Card', 'hsbc@mail.hsbc.co.in',
  { bank: 'HSBC', last4: '3333', amount: 1500, merchant: 'UBER INDIA', date: ist(2026, 12, 2) });

check('Amex style', 'Your American Express Card ending 41005 was charged INR 3,200.00 at MAKEMYTRIP INDIA on 01 Dec 2026.', 'Large purchase approved', 'AmericanExpress@welcome.aexp.com',
  { bank: 'American Express', last4: '1005', amount: 3200, merchant: 'MAKEMYTRIP INDIA' });

check('Payment credit', 'We have received payment of Rs. 25,000.00 towards your Credit Card ending 4444 on 06-12-2026. Thank you for your payment.', 'Payment received', 'alerts@idfcfirstbank.com',
  { last4: '4444', amount: 25000, credit: true });

check('OTP is skipped', 'Your OTP for transaction of INR 1,000 at AMAZON on your card XX1234 is 123456', 'OTP', 'alerts@hdfcbank.net', null);
check('Offer is skipped', 'Get 10% cashback on your credit card this festive season! Shop now.', 'Exclusive offer', 'offers@bank.com', null);
check('Statement is skipped', 'Your statement for card ending 1234 is ready. Total amount due Rs. 4,500.', 'Your credit card statement', 'statements@bank.com', null);

assert.strictEqual(parseDate('on 2026-12-09'), ist(2026, 12, 9));
assert.strictEqual(parseDate('09 Dec 26'), ist(2026, 12, 9));
assert.strictEqual(findLast4('Card XXXX XXXX XXXX 5678'), '5678');
passed += 3;

console.log(passed + ' bridge checks passed');
