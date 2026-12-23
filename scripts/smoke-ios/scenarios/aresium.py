"""Check the Month screen (its month list, All months, its month's page and a category's page with a category change),
History, Accounts with an account's page, the Cash page with an entry added, Display, First run with Look around, and
the lock, using invented payments."""
from decimal import Decimal
import re

# The server sample cannot save. The isolated phone sample imports invented CSVs.
# Rename through the existing sample driver: engine category names are not catalog
# keys, whereas these invented user category names stay verbatim in both languages.
SOURCE = 'Smoke groceries'
TARGET = 'Smoke target'
# The statement opens on the newest month and gives History a previous year.
SAMPLE_DAY = '2026-02-15'
ARGS = ('-samplePhone', '-sampleOn', SAMPLE_DAY, '-openedOn', SAMPLE_DAY, '-sampleRenameCategory', 'groceries',
        '-categoryName', SOURCE, '-sampleOwn', TARGET)


def cents(text, language):
    value = re.findall(r'[−-]?\d[\d.,]*', text)[-1].replace('−', '-')
    value = value.replace('.', '').replace(',', '.') if language == 'de' else value.replace(',', '')
    return abs(int(Decimal(value) * 100))


def run(r):
    r.wait_for(id='monthList')
    r.expect(id='heroResult')
    r.screenshot('month')
    pick_month(r)
    older_year(r)
    expenses = r.wait_for(id='expensesCard')[0]['AXValue']   # the label is the card's name
    open_expenses(r)
    before = source_row(r)
    amount = open_payment(r, before)
    change_category(r, before, amount, expenses)
    history(r)
    accounts(r)
    show_tab(r, 'Month')
    r.expect(id='heroResult')
    cash(r)
    display(r)
    first_run_and_look_around(r)
    check_lock_and_forget(r)


def is_shown(row, above):
    """Whether the number above is this row's month: the line under it reads "February 2026", or as the row while the
    month runs ("December so far")."""
    name, year = row['AXLabel'].split(', ')[0], row['AXUniqueId'].removeprefix('month-')[:4]
    return above.split(', ')[0] in (name, f'{name} {year}')


def show_tab(r, name):
    """A tap on the system tab bar's tab of that name (Month, History, Accounts or Search). AXe lists each tab as a radio
    button named by its word, the one shown with the value 1; the type keeps it apart from a page's heading of the same
    word. Search's own field takes the keyboard at once, so Search is known by its field."""
    r.tap(name, type='RadioButton')
    if name == 'Search':
        r.expect(id='searchField')
    else:
        r.expect(name, type='RadioButton', value='1')


def month_rows(r):
    """The Month screen's month rows in view, newest first: buttons with the ids "month-2026-02" …, each read as
    "February 2026, result plus €1,000"."""
    return [e for e in r.visible() if (e.get('AXUniqueId') or '').startswith('month-')]


def month_title(row):
    """A past month's row as the line under the number names it: "January 2026"."""
    return f'{row["AXLabel"].split(", ")[0]} {row["AXUniqueId"].removeprefix("month-")[:4]}'


def shown_month(r):
    """The month the Month screen shows: in the result's label ("Result, January 2026") while the list below has no row
    for it, otherwise on the line under the number (heroMonth)."""
    label = r.wait_for(id='heroResult')[0]['AXLabel']
    if ', ' in label:
        return label.split(', ', 1)[1]
    return r.wait_for(id='heroMonth')[0]['AXLabel']


def pick_month(r):
    """A tap on another month in the list: the line under the number shows that month ("January 2026", which only
    that line shows: the list names it without its year); the newest month chosen again brings the first back."""
    first = shown_month(r)
    rows = month_rows(r)
    r.require(len(rows) >= 2, f'The Month screen lists more than one month: {[e.get("AXLabel") for e in rows]}')
    newest, other = rows[0], rows[1]
    r.require(is_shown(newest, first), f'The newest month is shown first: {first!r}, list {newest["AXLabel"]!r}')
    title = month_title(other)
    r.scroll_to(id=other['AXUniqueId'], bottom=760)
    r.tap(id=other['AXUniqueId'])
    r.expect(title, literal=True, contains=True)       # the result's label or the line under it names the month
    shown = shown_month(r)
    r.require(is_shown(other, shown), f'The month chosen is shown: {shown!r}, chosen {other["AXLabel"]!r}')
    r.expect(id='heroResult')
    r.screenshot('month-picked')
    r.tap(id=newest['AXUniqueId'])
    r.expect(title, literal=True, contains=True, present=False)
    shown = shown_month(r)
    r.require(shown == first, f'The newest month is shown again: {shown!r}, first {first!r}')


def number_in_view(r):
    """Brings the Month screen's number back into view when the list has scrolled it off the top: scroll_to only
    scrolls down to find what is not yet shown."""
    if not r.matches(r.still(), r.selector(id='heroResult')):
        r.swipe(start=(200, 300), end=(200, 800))
        r.expect(id='heroResult')


def older_year(r):
    """The months are listed by year, the chosen month's year open; a tap on the year before shows its months in place
    (the open year closes), and its newest month chosen there shows on the Month screen; the newest year and month
    again bring the first back. The number stays in view while a month is chosen, as it names the month."""
    newest = min(month_rows(r), key=lambda e: e['frame']['y'])
    year = int(newest['AXUniqueId'][len('month-'):][:4])
    r.scroll_to(id=f'year-{year - 1}', bottom=760)
    r.tap(id=f'year-{year - 1}')
    r.expect(id=f'month-{year - 1}-', contains=True)
    r.still()
    shown_ids = [e['AXUniqueId'] for e in month_rows(r)]
    r.require(bool(shown_ids) and all(i.startswith(f'month-{year - 1}-') for i in shown_ids),
              f'Only {year - 1} is open: {shown_ids}')
    r.screenshot('older-year')
    number_in_view(r)
    label = min((e for e in month_rows(r) if e['AXUniqueId'].startswith(f'month-{year - 1}-')),
                key=lambda e: e['frame']['y'])
    r.scroll_to(id=label['AXUniqueId'], bottom=760)
    title = f'{label["AXLabel"].split(", ")[0]} {year - 1}'
    r.tap(id=label['AXUniqueId'])
    r.expect(title, literal=True, contains=True)
    shown = shown_month(r)
    r.require(is_shown(label, shown), f'The month chosen in {year - 1} is shown: {shown!r}, chosen {label["AXLabel"]!r}')
    r.scroll_to(id=f'year-{year}', bottom=760)
    r.tap(id=f'year-{year}')
    r.expect(id=f'month-{year}-', contains=True)
    number_in_view(r)
    r.scroll_to(id=newest['AXUniqueId'], bottom=760)
    r.tap(id=newest['AXUniqueId'])
    r.expect(title, literal=True, contains=True, present=False)


def open_expenses(r):
    """The Expenses card opens the month's page on its Expenses side, with the bar against the month's income."""
    r.tap(id='expensesCard')
    r.wait_for(id='side-expenses')
    r.expect(id='incomeBar')


def source_row(r):
    """The month page's row of the category the payment moves from, read as "name, amount"."""
    r.scroll_to(SOURCE, literal=True, contains=True, type='Button')
    label = r.wait_for(SOURCE, literal=True, contains=True, type='Button')[0]['AXLabel']
    return label


def open_payment(r, row):
    """The row opens the month's payments of the category."""
    r.tap(row, literal=True, type='Button')
    r.wait_for(id='listActions')
    payments = [e['AXLabel'] for e in r.visible() if e.get('type') == 'Button'
                and 'NIMBO Supermarkt' in (e.get('AXLabel') or '')]
    r.require(bool(payments), 'The month shows a fictional NIMBO payment')
    payment = payments[0]
    amount = cents(payment, r.language)
    r.tap(payment, literal=True, type='Button')
    r.wait_for(id='changeCategory')
    return amount


def change_category(r, before_label, amount, expenses):
    """The payment moves to the other category: the expenses page's row falls by it, the other's holds it, and the
    Month screen's expenses stay as they were."""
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
    r.expect(id='listActions', present=False)
    r.expect(before_label, literal=True, type='Button', present=False)
    after_label = source_row(r)
    before, after = cents(before_label, r.language), cents(after_label, r.language)
    # The page's rows round to euros; the two rounded endpoints can differ by €1.
    r.require(before > after and abs((before - after) - amount) <= 100,
              f'Source row falls by the payment: before={before}c, after={after}c, payment={amount}c (rounding ≤100c)')
    r.scroll_to(TARGET, literal=True, contains=True, type='Button')
    target = r.wait_for(TARGET, literal=True, contains=True, type='Button')[0]['AXLabel']
    r.require(cents(target, r.language) + 100 >= amount, f'The payment is in {TARGET!r}: {target!r}, payment {amount}c')
    r.tap(id='chevron.left', type='Button')
    total = r.wait_for(id='expensesCard')[0]['AXValue']
    r.require(total == expenses, f'The month\'s expenses stay {expenses!r}; shown {total!r}')
    r.screenshot('month-after')


def history(r):
    """History: the year's total on Expenses, then on Income; a category's row opens its page, and the back chevron
    returns."""
    show_tab(r, 'History')
    r.wait_for(id='historyTotal', value=r.catalog.label('spent'))
    r.screenshot('history')
    r.tap(id='historySide-income')
    r.expect(id='historyTotal', value=r.catalog.label('received'))
    r.tap(id='historySide-expenses')
    r.expect(id='historyTotal', value=r.catalog.label('spent'))
    rows = [e for e in r.visible() if (e.get('AXUniqueId') or '').startswith('history-row-')]
    r.require(bool(rows), 'History lists the year\'s categories')
    r.tap(id=rows[0]['AXUniqueId'])
    r.wait_for(id='categoryAmount')
    r.tap(id='chevron.left', type='Button')
    r.expect(id='categoryAmount', present=False)
    r.expect(id='historyTotal')


def accounts(r):
    """Accounts: today's total (or that there is none) and the accounts; an account's page with its months, kept while
    History shows; the back chevron returns."""
    show_tab(r, 'Accounts')
    r.wait_for(id='accountsTotal')
    r.screenshot('accounts')
    rows = [e for e in r.visible() if (e.get('AXUniqueId') or '').startswith('account-')]
    r.require(bool(rows), 'Accounts lists the accounts')
    r.tap(id=rows[0]['AXUniqueId'])
    r.wait_for(id='accountBalance')
    r.expect(id='accountMonths')
    r.screenshot('account')
    show_tab(r, 'History')
    r.expect(id='accountBalance', present=False)
    show_tab(r, 'Accounts')
    r.expect(id='accountBalance')                                 # each tab keeps its place
    r.tap(id='chevron.left', type='Button')
    r.expect(id='accountBalance', present=False)
    r.expect(id='accountsTotal')


def cash(r):
    """A month's Cash page: Add received cash keeps the amount and the words typed, offers the categories, and Save puts
    the entry on the page; the back chevrons return. In the month before the newest: a new entry starts on the month's
    last day up to the real today, which in the newest month lies after the sample's today and isn't listed yet."""
    newest, past = month_rows(r)[:2]
    r.scroll_to(id=past['AXUniqueId'], bottom=760)
    r.tap(id=past['AXUniqueId'])
    r.expect(month_title(past), literal=True, contains=True)
    r.scroll_to(id='expensesCard')
    open_expenses(r)
    r.scroll_to(id='cashRow')
    r.tap(id='cashRow')
    r.wait_for('Add received cash', type='Button')
    r.expect('Kiosk', literal=True, contains=True, present=False)
    r.tap('Add received cash', type='Button')
    r.wait_for('Add cash', type='Heading')
    r.expect('Not sorted', type='StaticText')                     # the category menu's choice, once the categories are read
    r.tap('Amount', type='TextField')
    r.expect('Done', type='Button')                               # over the number pad
    r.type('37')
    r.expect('Amount', type='TextField', value='37')
    r.tap('Done', type='Button')
    r.expect('Done', type='Button', present=False)
    r.tap('What', type='TextField')
    r.type('Kiosk')
    r.expect('What', type='TextField', value='Kiosk')
    r.expect('Amount', type='TextField', value='37')
    r.screenshot('cash-form')
    r.tap('Save', type='Button')
    r.expect('Add cash', type='Heading', present=False)
    r.scroll_to('Kiosk', literal=True, contains=True, type='Button')
    entry = r.wait_for('Kiosk', literal=True, contains=True, type='Button')[0]['AXLabel']
    r.require(cents(entry, r.language) == 3700, f'The Cash page lists the entry with its amount: {entry!r}')
    r.screenshot('cash')
    r.tap(id='chevron.left', type='Button')
    r.wait_for(id='cashRow')                                      # the month's page, where it was left
    r.tap(id='chevron.left', type='Button')
    r.expect(id='expensesCard')
    r.scroll_to(id=newest['AXUniqueId'], bottom=760)
    r.tap(id=newest['AXUniqueId'])
    r.expect(month_title(past), literal=True, contains=True, present=False)


def display(r):
    """Settings → Look: the gold swatch makes Gold the accent, and the Chrome choice other than the default shows in
    Look's row; then back to Silver and the default. The gear stays at the top of the Month screen however far it is scrolled."""
    r.tap('Settings', type='Button')
    r.wait_for(id='settingsLook')
    r.tap(id='settingsLook')
    r.wait_for(id='accentPicker')
    r.scroll_to(id='accentPicker')
    for finish in ('gold', 'silver'):
        name = r.catalog.label('Gold' if finish == 'gold' else 'Silver')
        r.tap(id=f'accent-{finish}')
        r.expect(id='accentChosen', value=name)
        if finish == 'gold':
            r.screenshot('accent-gold')
    names = {'strong': 'Everywhere', 'numberAndGraph': 'Number and graph only'}
    for level in ('strong', 'numberAndGraph'):                         # the other choice, then the default
        shown = r.catalog.label(names[level])
        r.tap(id='chromeLevel')
        r.wait_for(id=f'chromeLevel-{level}')
        r.tap(id=f'chromeLevel-{level}')
        r.expect(id=f'chromeLevel-{level}', child_id='checkmark')        # the mark moves to the row chosen
        r.tap(id='BackButton', type='Button')                          # back to Look
        row = r.wait_for(id='chromeLevel')[0]
        r.require(shown in f'{row.get("AXLabel")} {row.get("AXValue") or ""}', f'Display says {shown!r}: {row}')
    r.screenshot('display')
    r.tap(id='BackButton', type='Button')
    r.wait_for(id='settingsLook')
    r.tap('Done', type='Button', table='Shared')
    r.expect('Done', type='Button', table='Shared', present=False)


def labelled_outside(tree, identifier):
    """The labelled nodes of an accessibility tree, leaving out the element with this identifier and everything in it."""
    if isinstance(tree, list):
        for child in tree:
            yield from labelled_outside(child, identifier)
    elif isinstance(tree, dict):
        if tree.get('AXUniqueId') == identifier:
            return
        if 'AXLabel' in tree or 'AXUniqueId' in tree:
            yield tree
        for value in tree.values():
            if isinstance(value, (list, dict)):
                yield from labelled_outside(value, identifier)


def first_run_and_look_around(r):
    """An empty store: First run, and Look around with sample data in and out through each tab."""
    r.relaunch(('-samplePhoneEmpty',))
    r.wait_for(id='lookAround')
    r.expect(id='firstRunImport')
    r.expect(id='firstRunExample')
    r.screenshot('first-run')
    r.tap(id='lookAround')
    r.wait_for(id='monthList', timeout=90)                      # the made-up store's Month screen
    r.expect(id='endLookAround')
    r.screenshot('look-around')
    # Search last: its field takes the keyboard, and the tab bar steps aside while it is up (Done stays at the top).
    for name in ('History', 'Accounts', 'Month', 'Search'):
        show_tab(r, name)
        r.wait_for(id='endLookAround')
    r.tap(id='endLookAround')
    r.wait_for(id='lookAround')
    r.expect(id='monthList', present=False)
    r.screenshot('look-around-ended')


def digit_count(r, count):
    key = '%lld of %lld digits'
    template = r.catalog.label(key)
    return template.replace('%1$lld', str(count)).replace('%2$lld', '6').replace('%lld', str(count), 1).replace('%lld', '6')


def lock(r):
    # The app locks after more than 10 s away; on a busy Mac a wait of 12 was as short as 10.8 for the app.
    r.background_and_return(20)
    r.wait_for('Enter your code')
    # The name over the code is drawn a letter at a time; the tree lists its letters under the one "Aresium" element.
    allowed = {'Aresium', *'ARESIUM', digit_count(r, 0), *map(str, range(10))}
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
    r.expect(id='firstRunExample')
    # The made-up example month shows amounts; nothing else on First run may.
    r.require(not any('€' in (node.get('AXLabel') or '') for node in labelled_outside(r.tree, 'firstRunExample')),
              'First run exposes no payment amounts outside its example')
    r.screenshot(f'forgot-{name}')


def check_lock_and_forget(r):
    # Seed the sample's code. Backgrounding, entering the code and deleting run
    # through the real AppLock, keypad and ContentView on the simulator.
    args = ARGS + ('-sampleLock', 'code', '-sampleUnlocked')
    r.relaunch(args)
    open_expenses(r)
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
