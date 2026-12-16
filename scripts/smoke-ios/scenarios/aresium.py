"""Check the Month screen (its menu, the statement, a category change), Display, First run with Look around, and the lock,
using invented payments."""
from decimal import Decimal
import re

# The server sample cannot save. The isolated phone sample imports invented CSVs.
# Rename through the existing sample driver: engine category names are not catalog
# keys, whereas these invented user category names stay verbatim in both languages.
SOURCE = 'Smoke groceries'
TARGET = 'Smoke target'
# The mid-month statement includes NIMBO and opens on the newest month.
SAMPLE_DAY = '2025-10-15'
ARGS = ('-samplePhone', '-sampleOn', SAMPLE_DAY, '-openedOn', SAMPLE_DAY, '-sampleRenameCategory', 'groceries',
        '-categoryName', SOURCE, '-sampleOwn', TARGET)


def cents(text, language):
    value = re.findall(r'[−-]?\d[\d.,]*', text)[-1].replace('−', '-')
    value = value.replace('.', '').replace(',', '.') if language == 'de' else value.replace(',', '')
    return abs(int(Decimal(value) * 100))


def run(r):
    title = r.wait_for(id='monthMenu')[0]['AXLabel']
    r.expect(id='statementResult')
    r.screenshot('month')
    pick_month(r, title)
    expenses = r.wait_for(id='statementExpenses')[0]['AXLabel']
    before = source_row(r)
    amount = open_payment(r, before)
    change_category(r, before, amount, expenses)
    display(r)
    first_run_and_look_around(r)
    check_lock_and_forget(r)


def signed_result(label):
    """The whole euros a month's row and the number above end with, as spoken: "October, result plus €1,000" and
    "Oktober 2025, Summe, plus 1.000 €" are both 1000, with minus −1000; "€0" has no sign."""
    sign, amount = re.search(r'(plus|minus)?\s*€?([\d.,]+)\s*€?$', label).groups()
    return int(re.sub(r'[.,]', '', amount)) * (-1 if sign == 'minus' else 1)


def is_shown(row, above):
    """Whether the number above is this row's month: it is headed "October 2025", or as the row while the month runs."""
    name, year = row['AXLabel'].split(', ')[0], row['AXUniqueId'].removeprefix('month-')[:4]
    return above.split(', ')[0] in (name, f'{name} {year}')


def show_tab(r, name):
    """A tap on the tab bar's tab of that name (Month, History or Search); AXe lists the tabs as radio buttons, the one
    shown with the value 1."""
    r.tap(name, type='RadioButton')
    r.expect(name, type='RadioButton', value='1')


def month_items(r, title):
    """The month menu's months other than the one shown, as AXe lists the open menu: buttons named by a month and year."""
    return [e['AXLabel'] for e in r.visible() if e.get('type') == 'Button' and not e.get('AXUniqueId')
            and re.search(r'\b20\d\d\b', e.get('AXLabel') or '') and e['AXLabel'] != title]


def pick_month(r, title):
    """The title's menu: another month shows as the title, and the menu's Newest month brings the first one back. The
    open menu marks the month shown with a checkmark."""
    r.tap(id='monthMenu')
    r.wait_for(id='checkmark', type='Button')
    months = month_items(r, title)
    r.require(bool(months), f'The month menu lists other months: {[e.get("AXLabel") for e in r.visible()]}')
    picked = months[0]
    r.tap(picked, literal=True, type='Button')
    r.expect(title, literal=True, present=False)
    menu = r.wait_for(id='monthMenu')[0]['AXLabel']
    r.require(menu == picked, f'The month picked is the title: {menu!r}, picked {picked!r}')
    r.expect(id='statementResult')
    r.screenshot('month-picked')
    r.tap(id='monthMenu')
    r.wait_for('Newest month', type='Button')
    r.tap('Newest month', type='Button')
    r.expect(picked, literal=True, present=False)
    menu = r.wait_for(id='monthMenu')[0]['AXLabel']
    r.require(menu == title, f'Newest month brings back {title!r}; shown {menu!r}')


def source_row(r):
    """The Month screen's row of the category the payment moves from, and its amount."""
    r.scroll_to(SOURCE, literal=True, contains=True, type='Button')
    label = r.wait_for(SOURCE, literal=True, contains=True, type='Button')[0]['AXLabel']
    return label


def open_payment(r, row):
    r.tap(row, literal=True, type='Button')
    r.wait_for(id='selectPayments')
    payments = [e['AXLabel'] for e in r.visible() if e.get('type') == 'Button'
                and 'NIMBO Supermarkt GmbH' in (e.get('AXLabel') or '')]
    r.require(bool(payments), 'The month shows a fictional NIMBO payment')
    payment = payments[0]
    amount = cents(payment, r.language)
    r.tap(payment, literal=True, type='Button')
    r.wait_for(id='changeCategory')
    return amount


def change_category(r, before_label, amount, expenses):
    """The payment moves to the other category: the Month screen's row falls by it, the other's holds it, and the
    month's expenses stay as they were."""
    r.tap(id='changeCategory')
    r.wait_for(id='saveCategory')
    r.tap(TARGET, literal=True, type='Button')
    r.expect(TARGET, literal=True, type='Button', child_id='checkmark')
    r.tap(id='saveCategory')
    r.wait_for('Only this one', type='Button')
    r.tap('Only this one', type='Button')
    r.expect(id='saveCategory', present=False)
    chip = r.wait_for(id='categoryChip')[0]
    r.require(chip['AXLabel'] == TARGET, f'Payment category is {TARGET!r}; observed {chip["AXLabel"]!r}')
    r.screenshot('payment-moved')
    r.tap('Done', type='Button', table='Shared')
    r.expect(id='changeCategory', present=False)
    r.tap(id='chevron.left', type='Button')
    r.expect(id='selectPayments', present=False)
    r.expect(before_label, literal=True, type='Button', present=False)
    after_label = source_row(r)
    before, after = cents(before_label, r.language), cents(after_label, r.language)
    # The Month screen's rows round to euros; the two rounded endpoints can differ by €1.
    r.require(before > after and abs((before - after) - amount) <= 100,
              f'Source row falls by the payment: before={before}c, after={after}c, payment={amount}c (rounding ≤100c)')
    r.scroll_to(TARGET, literal=True, contains=True, type='Button')
    target = r.wait_for(TARGET, literal=True, contains=True, type='Button')[0]['AXLabel']
    r.require(cents(target, r.language) + 100 >= amount, f'The payment is in {TARGET!r}: {target!r}, payment {amount}c')
    r.scroll_to(id='statementExpenses')
    total = r.wait_for(id='statementExpenses')[0]['AXLabel']
    r.require(total == expenses, f'The month\'s expenses stay {expenses!r}; shown {total!r}')
    r.screenshot('month-after')


def display(r):
    """Settings → Display → the light on the silver card: Moves, then Still again, each shown in Display's row. The gear
    stays at the top of the Month screen however far it is scrolled."""
    r.tap('Settings', type='Button')
    r.wait_for('Done', type='Button', table='Shared')
    r.scroll_to(id='silverLight')
    for name in ('moves', 'still'):
        shown = r.catalog.label(name.capitalize())
        r.tap(id='silverLight')
        r.wait_for(id=f'silverLight-{name}')
        r.tap(id=f'silverLight-{name}')
        r.expect(id=f'silverLight-{name}', child_id='checkmark')        # the mark moves to the row chosen
        r.screenshot(f'light-{name}')
        r.tap(id='BackButton', type='Button')                          # back to Settings (its gear is behind the sheet)
        row = r.wait_for(id='silverLight')[0]
        r.require(shown in f'{row.get("AXLabel")} {row.get("AXValue") or ""}', f'Display says {shown!r}: {row}')
    r.screenshot('display')
    r.tap('Done', type='Button', table='Shared')
    r.expect('Done', type='Button', table='Shared', present=False)


def first_run_and_look_around(r):
    """An empty store: First run, and Look around with sample data in and out through each tab."""
    r.relaunch(('-samplePhoneEmpty',))
    r.wait_for(id='lookAround')
    r.expect(id='firstRunImport')
    r.screenshot('first-run')
    r.tap(id='lookAround')
    r.wait_for(id='monthMenu', timeout=90)                      # the made-up store's Month screen
    r.expect(id='endLookAround')
    r.screenshot('look-around')
    # Search last: its field takes the keyboard, which covers the tab bar (Done stays at the top).
    for name in ('History', 'Month', 'Search'):
        show_tab(r, name)
        r.wait_for(id='endLookAround')
    r.tap(id='endLookAround')
    r.wait_for(id='lookAround')
    r.expect(id='monthMenu', present=False)
    r.screenshot('look-around-ended')


def digit_count(r, count):
    key = '%lld of %lld digits'
    template = r.catalog.label(key)
    return template.replace('%1$lld', str(count)).replace('%2$lld', '6').replace('%lld', str(count), 1).replace('%lld', '6')


def lock(r):
    # The app locks after more than 10 s away; on a busy Mac a wait of 12 was as short as 10.8 for the app.
    r.background_and_return(20)
    r.wait_for('Enter your code')
    allowed = {'Aresium', digit_count(r, 0), *map(str, range(10))}
    allowed.update(r.catalog.label(label, table='Localizable')
                   for label in ('Enter your code', 'Delete', 'Forgot the code?'))
    tree = r.accessibility_elements()
    labels = {node['AXLabel'] for node in tree if node.get('AXLabel')}
    extra = labels - allowed
    r.require(not extra, f'Only lock labels are exposed, got {sorted(extra)}')
    r.require(not any(node.get('AXValue') for node in tree),
              'No accessibility values are exposed behind the lock')
    buttons = {node.get('AXLabel') for node in r.visible() if node.get('type') == 'Button'}
    r.require(set(map(str, range(10))) <= buttons, 'Every lock digit is reachable')


def unlock(r):
    for count, digit in enumerate('123456', start=1):
        r.tap(digit, literal=True, type='Button')
        if count < 6:
            r.expect(digit_count(r, count), literal=True)
        else:
            r.expect('Enter your code', present=False)


def forget(r, name):
    r.screenshot(f'locked-{name}')
    r.tap('Forgot the code?', type='Button')
    r.wait_for('Delete Aresium data', type='Button')
    r.tap('Delete Aresium data', type='Button')
    r.wait_for(id='lookAround')
    r.expect(id='firstRunImport')
    r.expect('Enter your code', present=False)
    r.expect('Add cash', present=False)
    r.expect('Skip', type='Button', present=False)
    r.expect(id='changeCategory', present=False)
    r.require(not any('€' in (node.get('AXLabel') or '') for node in r.accessibility_elements()),
              'First run exposes no payment amounts')
    r.screenshot(f'forgot-{name}')


def check_lock_and_forget(r):
    # Seed the sample's code. Backgrounding, entering the code and deleting run
    # through the real AppLock, keypad and ContentView on the simulator.
    args = ARGS + ('-sampleLock', 'code', '-sampleUnlocked')
    r.relaunch(args)
    open_payment(r, source_row(r))
    lock(r)
    unlock(r)
    r.wait_for(id='changeCategory')
    lock(r)
    forget(r, 'payment')

    r.relaunch(args)
    r.tap(id='importButton')
    r.wait_for('Add cash', type='Button')
    r.tap('Add cash', type='Button')
    r.wait_for('Add cash', type='Heading')
    lock(r)
    forget(r, 'cash')

    r.relaunch(args + ('-sampleQuickSort', '-sampleQuickSortOffer'))
    r.tap('Go through', type='Button')
    r.wait_for('Skip', type='Button')
    lock(r)
    forget(r, 'quick-sort')
