"""Import the made-up UK and US bank and PayPal files into the app's own store, on an iPhone of that country. After each file
every month's income, expenses and number of payments are those of the files so far, added up from their raw rows (their
README has the last sums and says what isn't counted)."""
from decimal import ROUND_HALF_UP, Decimal
from pathlib import Path
import re

FILES = Path(__file__).resolve().parents[3] / 'Aresium/AresiumTests/Fixtures/uk-us'
UK = {'2026-09': ('3692.49', '3293.25', 25), '2026-10': ('3660.80', '2482.72', 32)}
UK_LATER = {**UK, '2026-11': ('0', '595.63', 6)}
US = {'2026-09': ('4445.00', '5112.75', 21), '2026-10': ('11431.80', '3943.36', 25)}
US_LATER = {**US, '2026-11': ('2450.00', '1803.73', 5)}
# By region its files in order: what the window's account line says (the account to choose, for a file that asks which; None
# without a window), the button that imports, the payments that are new and known, and the months then.
MARKETS = {
    'GB': [
        ('monzo.csv', 'Bank', 'Yes, import', 25, 0,
         {'2026-09': ('1250.49', '2113.63', 10), '2026-10': ('1259.70', '826.49', 13)}),
        ('paypal-gb.csv', None, None, 29, 0,
         {'2026-09': ('1342.49', '2182.26', 16), '2026-10': ('1295.80', '865.47', 20)}),
        ('lloyds.csv', 'Bank 2', 'Yes, import', 25, 0, UK),
        ('monzo.2.csv', 'Bank', 'Import', 6, 8, UK_LATER),
        ('monzo.csv', 'Bank', 'Import', 0, 25, UK_LATER),
    ],
    'US': [
        ('chase.csv', 'Bank', 'Yes, import', 25, 0,
         {'2026-09': ('2570.00', '2365.84', 11), '2026-10': ('7369.50', '2493.43', 14)}),
        ('paypal-us.csv', None, None, 18, 0,
         {'2026-09': ('2570.00', '3614.82', 15), '2026-10': ('7369.50', '2504.41', 16)}),
        ('bofa.csv', 'Bank 2', 'Yes, import', 18, 0, US),
        ('chase.2.csv', 'Bank', 'Import', 5, 6, US_LATER),
        ('chase.csv', 'Bank', 'Import', 0, 25, US_LATER),
    ],
}
MONTHS = {'2026-09': 'September 2026', '2026-10': 'October 2026', '2026-11': 'November 2026'}


def run(r):
    for region, files in MARKETS.items():
        r.reinstall()
        for number, (name, account, button, new, known, months) in enumerate(files, start=1):
            r.relaunch(r.import_files(FILES / name), sample=False, region=region)
            if account:
                confirm(r, account, button, new, known, f'{region}-{number}')
            r.wait_for(f'{name}: {new} new, {known} already there', literal=True)
            r.relaunch(sample=False, region=region)            # what is stored, without the result and its offers over it
            r.wait_for(id='monthList')
            if number == 1:
                r.tap('Not now', type='Button')                # the offer to be reminded of the next file; it comes once
                r.expect('Not now', type='Button', present=False)
            r.screenshot(f'{region}-{number}-months')
            shown = {e['AXUniqueId'].removeprefix('month-') for e in r.visible()
                     if (e.get('AXUniqueId') or '').startswith('month-')}
            r.require(shown == set(months), f'After {name} the months are {sorted(months)}: {sorted(shown)}')
            for month in sorted(months, reverse=True):
                check_month(r, name, month, *months[month])


def confirm(r, account, button, new, known, shot):
    """The window with the file's first payments. For another bank's file it asks for the account before it imports."""
    r.wait_for('Check the file', type='Heading')
    line = f'Account: {account} · {new} new, {known} already there'
    if r.matches(r.still(), r.selector('Which account is this file from?')):
        r.expect(button, type='Button', enabled=False)
        r.tap(id='changeAccount')
        r.wait_for(id='newAccount')
        r.expect('Name of the account', type='TextField', value=account)
        r.tap(id='newAccount')
        r.expect(id='newAccount', present=False)
    r.expect(line, literal=True)
    r.screenshot(f'{shot}-window')
    r.tap(button, type='Button', enabled=True)


def check_month(r, name, month, income, expenses, count):
    """The Month screen's two figures, in whole units where they show no cents, then to the cent the difference of the two over
    the month's payments, with their number."""
    title = MONTHS[month]
    if not r.matches(r.still(), r.selector(title, literal=True, contains=True)):
        r.tap(id=f'month-{month}')
        r.expect(title, literal=True, contains=True)
    income, expenses = Decimal(income), Decimal(expenses)
    for card, wanted in (('incomeCard', income), ('expensesCard', expenses)):
        shown = r.wait_for(id=card)[0]['AXValue']
        value = amount(shown)
        same = value == wanted if '.' in shown else value == wanted.quantize(Decimal(1), ROUND_HALF_UP)
        r.require(same, f'After {name} the {card} of {title} is {wanted}: {shown}')
    r.tap(id='expensesCard')
    payments = r.wait_for(id='allPayments')[0]['AXLabel']
    r.require(payments.endswith(f', {count}'), f'After {name} {title} has {count} payments: {payments}')
    r.tap(id='allPayments')
    total = r.wait_for(id='listTotal')[0]['AXLabel']
    r.require(amount(total) == income - expenses, f'After {name} the payments of {title} add up to {income - expenses}: {total}')
    r.tap(id='chevron.left', type='Button')
    r.expect(id='listTotal', present=False)
    r.tap(id='chevron.left', type='Button')
    r.expect(id='expensesCard')


def amount(text):
    """The one amount in a text such as "−£1,250.49"."""
    return Decimal(re.search(r'\d[\d,.]*', text)[0].replace(',', '')) * (-1 if '−' in text else 1)
