# Using Aresium

## Start with a file

With no data yet, Aresium opens on First run: **Import**, **How do I get my file?**, **Look around with sample data** and **Restore from an export**. Look around shows the app's tabs on made-up payments; nothing you do there reaches your data or settings, and **Done** brings you back. Settings → Help opens it again later.

Choose **Import** → **Choose file** and select an export from your bank. The bank guide under Help describes where to find the export command. Aresium reads supported CSV, CAMT XML, MT940 and spreadsheet layouts, including supported files inside ZIP archives. The files in one ZIP must have the same format; unzip others and import them one by one. You can also send a file from Files or drop it into the app.

If the columns are unfamiliar, check the date, amount and name against the preview before you confirm. Where dates or amounts can be read two ways, an iPhone set to the United Kingdom or the United States starts with the way used there. Aresium remembers the columns you confirm for the next files of that table. It asks again when it can't read one with them, and after you delete the last import that was read with them.

When a file doesn't fit the payments you already have, Aresium stops before it saves anything and says why: payments that are stored with another day or amount, or many payments you don't have on days you had already imported. There you can change the columns or the account. **Import anyway** is offered only where the file can still be right. If some of its bookings can't be read, the window says how many would be missing. If a known payment comes with another day or amount, the stored one stays as it is; where a window opens it says how many there are before you import, and the result says it in any case.

When the file is right and the earlier import was read wrongly, the window names the import to delete, how many payments go with it and its days. Import your files for all of these days again afterwards, the new file first: a whole year can hang on one import.

Sometimes another account has payments of the file already, for example when you import your bank's statement after its table. Aresium then shows some of them as the file names them, and under each the account's name for it where that is another one. It asks:

- **Is this file from the same account?** when the file would begin a new account. With **Yes** its new payments go to the account you have, and later files like this do too. With **No** it gets an account of its own.
- **Are they the same payments?** when the file's account is there already, which the window names. You can leave these payments out of this file or import them too. The result and the import's page keep how many were left out and which account has them. If you later delete an import with some of these payments, the removal preview says how many they are and names the files to import again.

A longer file with the same payments asks again.

One account can have files of two kinds, such as a statement and a table, and each can name a payment differently. A payment that only the other kind brought counts once: on the same day, with the same amount and currency, it is known, and keeps the name and the category it has.

If an import is interrupted and would do something else by the time you retry, the window comes back and shows what it does now. An account you picked stays picked; one that was only proposed is proposed afresh. What you said about another account's payments is asked again.

Review the import result for skipped and duplicate payments. When you pick several files, the result covers all of them, also after a window in between. In Settings, the imports list shows what each file contributed. Check the removal preview before deleting an import, especially if several files cover the same period.

### Bank payments to PayPal

If you sorted a bank payment to PayPal yourself, Aresium keeps your category when you import PayPal’s file. The bank payment can then count alongside the purchase. The import result flags newly found cases where a purchase or funding entry in PayPal’s file has the same amount and currency. It skips payments outside the totals and those linked to a receipt or a repayment. Payments that already counted twice before Aresium introduced this notice aren’t listed.

Tap the notice to see the bank payments. Check each one against your PayPal activity, especially on a shared account where two people can spend the same amount. If the purchase already counts, open the bank payment and change its category to **Own transfers** to take it out of the totals. This changes only that payment. The shop’s other and future payments stay as they are.

The notice carries over to later results. Even if you remove the PayPal import or link a receipt afterwards, a bank payment that still counts stays listed until you close or discard the result or quit the app.

An instalment, a Pay Later debit or the bank’s share of a purchase paid partly from your PayPal balance may have no corresponding entry for the same amount. The notice can miss these. If the full purchase already counts, the bank debit should stay out of spending.

A second notice names bank payments to PayPal that don’t count although PayPal’s file has no match for them. On the days a PayPal file covers, and three days on both sides, Aresium leaves every bank payment to PayPal that you haven’t sorted yourself out of the totals, because the purchases count from the file. A purchase can be missing there: another PayPal account paid for it, it is from before the file’s first day or after its last, or a month is missing inside a ZIP. The payment then counts nowhere. Tap the notice and check the payments in PayPal. If PayPal has a file with the missing days, import it. Otherwise open the payment and choose its category: it counts from then on and leaves the list. Should a later file bring the purchase after all, the first notice names the payment if the two match (below) and it has no receipt. Leave instalments, Pay Later debits and part payments as they are when the full purchase already counts, or it counts twice.

A match is a purchase or funding entry of the same amount and currency from 45 days before the bank payment to three days after it, and each entry matches one bank payment. If two people paid the same amount and the file has one purchase, one of the two payments is named; it can be either. On a shop’s page the payments under **Not counted** say which they are: **PayPal top-up: the purchase counts** or **No match in PayPal’s file: doesn’t count**. Payments you put into Own transfers or Savings & investing yourself aren’t named, and neither are those that were left out before Aresium had this notice.

## Currency

Aresium adds up in one currency. Totals, averages, balances and the widget count only the payments in it. Payments in other currencies are listed on the month's page under **Foreign currency** and count in no total. Nothing is converted.

The first file you import decides which currency that is. If you add cash or a receipt first, it is the currency of your iPhone's region. To change it, open Settings → **Currency** and pick another. Your payments, categories and names stay as they are; only what the totals count changes.

Some files don't say which currency their amounts are in. Aresium then shows a line such as **Amounts in EUR · Change** before it saves anything. If it is wrong, tap **Change** and pick the right one: a payment keeps the currency it was imported with.

In pounds and dollars, a bank file without an account number also shows a line such as **Account: Everyday · 12 new, 3 already there · Change**. Aresium proposes the account that took files of this kind before. For a new kind, or when several accounts took one, you choose. **Change** lists your accounts with the day of their last payment. In other currencies the line shows only when several accounts took files of this kind.

PayPal's file sometimes writes dates that can be read in two ways, such as 05/11/2026. Aresium shows both, with the days the file would cover. In pounds and dollars it takes a file only whole: when a booking can't be read or PayPal hasn't completed a payment, nothing is imported and the result says what to do. If PayPal payments from the same days are stored already from its short file, or in pounds and dollars with another day or amount, the result names the import to delete and the days to download again. Where every day of that import is the 12th or earlier, day and month may have been swapped, so it names both periods.

## Read your months

Aresium has four tabs: **Month**, **History**, **Accounts** and **Search**. Each tab keeps its place while you look at another. In the tab bar the chosen tab's icon is chrome in your accent, whatever **Chrome** is set to; the others are grey (on iOS 26 the bar keeps the system's icons).

**Month** shows the chosen month's result as the large number, with the month's name under it, and two cards for **Income** and **Expenses**. Notices, such as categories still to choose or payments to check, appear under the cards only when there is something to do. **Months** lists every month by year, each year with its result and the chosen month's year open: tap a year to show or hide its months, and a month to show it above. History has its own tab. The latest month can be incomplete and reads "so far". During the first days of a month, Month can open on the previous month.

Tap a card to open the month's page on that side. On Expenses a bar measures the month against its income: the largest categories, the rest, and what is left, with how much of the income was spent. In a month without income the bar shows the expenses alone. Each category follows with its amount and its share, then Not sorted, Cash and what was not counted. The payment count under the bar (**128 payments ›**) lists the month's payments day by day.

Tap a category to open its payments in that month: the month's total for the category, then the payments day by day. At the end, **<category> in every month** opens the category's overview: its total over all months (each month as its own page counts it), its average month, a graph over the months and every month with its amount. Hold the graph and slide to read each month; tap a month, in the list or the graph, to open its payments.

**History** shows one year on the side you choose: its total, its average month with the fixed costs, a graph of its months and its categories with their share of the year. Tap a month in the graph to open its page. A category opens its overview for the year shown. With more than one year, choose the year in the title. **Search** finds a name across all months. It lists up to 50 names and tells you how many matched if there are more. The total includes all matching names, even those below the cutoff. The usual exclusions still apply.

**Accounts** shows the latest balances and their total, with a graph of the total at each month’s end. **As of** gives the later of the closing balance date and the last booking included in that balance. A booking in another currency, a future booking or one found only in files you left out cannot advance that date. If all balances are current today, the total says **Today on your accounts**. If their dates differ, **Oldest balance** gives the earliest one. The total still uses each account’s latest balance. Open an account to see its balance at the end of each month, how it changed and where the balance comes from; choose a month in its list. Where a balance is missing, **Enter balance** adds one for that month's end. If the account is in debt, type a minus in front. **Edit** changes or removes a balance you typed. An account with payments only in another currency is not part of the total.

Settings → **Look** holds every display choice. **Colours:** the **Appearance** (like the iPhone, light, dark, or Wine once it is on), the **Accent** (silver, gold, rose gold, blue, green or red) and, for a colour, whether it colours everything or only the large numbers and the name, and whether **Category icons** are steel or in each category's colour. **Chrome:** everywhere, or only on the big number and the graph (the default). Then the app icon. The widgets follow the Appearance, and the home screen's light or dark when it is like the iPhone. Settings → **Lists** chooses whether to **Add up same names** in every list, your own names, and whether money paid back is taken off. A tap on the name at the end of the Month screen turns **Wine** on or off.

- Income less expenses gives the result. A refund appears on the incoming side. Savings and own transfers are separate from both totals.
- A missing balance means there is no reliable starting point. Enter a known balance or import a statement that includes one.
- The monthly average uses complete eligible months. Open fixed costs to review recurring payments and their next expected dates. Mark a payment **Not fixed** if the recurrence is coincidental.

## Correct names and categories

Open a category in a month to see its payments. Tap a name to rename it or open the name's history. Search also finds earlier bank spellings. Adding up repeated names changes the list presentation and leaves exports unchanged.

Choose the categories you want to use. In Settings or after an import, unticking a category you created asks you to delete it and what Aresium learned for it. If it holds payments, cash entries or unjoined receipts, choose where to move them. Joined receipts follow the same choice. Payments lose the category wherever it was an extra. If only joined receipts have the category, they lose it when you confirm. Dismiss the question to keep the category.

Quick sort groups unsorted payments by name and direction. **Skip** leaves a card for the next time. **Leave unsorted** keeps its payments out of Quick sort for good: they still count as Not sorted, stand under **Left unsorted** at the end of that list and can be sorted there at any time. The next payment of the same name comes up again, and sorting its card takes the earlier ones along. When changing a category, read the scope of the choice before saving. Applying it to a shop can affect future imports. A category usually reaches the shop's other spellings at the bank too. Savings & investing and Own transfers leave your totals, so they hold only for payments with exactly the same name. Choices from before this rule stay as they are: a purchase that was hidden stays hidden, and a name that learned one of these two categories keeps it for new payments until you give one of its payments another category. Some payments name only a payment service, such as Klarna or SumUp, and not the shop. A category or name you give one of them applies to that payment alone: Aresium asks nothing, remembers nothing, and Quick sort shows each one on its own. An older choice for such a payment service keeps sorting new payments until you give one of its payments another category; that ends it, and payments already sorted keep theirs. A name you gave a payment service earlier stays. To edit several payments together, select them in the list and review the selection before applying the change.

## Receipts and reimbursements

Scan or select a receipt and check its date, total and payment method. If the date Aresium reads is after today on your iPhone, the check shows today, marks the date as missing and drops the time. This applies only to new scans. You can choose Canadian or Australian dollars (CAD or AUD) beside the total. Aresium reads the image on the device and keeps the confirmed details and text. A matched card receipt and its bank payment count once. Link cash spending to a withdrawal to avoid counting the same cash twice. When adding or editing a cash entry, moving its date before the selected withdrawal or cash received resets **Paid from** to **Automatic**.

For a shared purchase, open the expense and link the incoming payments that paid you back. You choose each amount. Linking another share of the same repayment to the same purchase adds it to the first share. The pen changes the linked amount. If too little is left when you save, Aresium refuses the new share. With subtraction enabled, only your share counts as spending and the linked reimbursement drops out of income. Both payments must be in the currency Aresium adds up in.

## Protect your data

The lock is optional. It stays on this iPhone. When you move your payments to a new iPhone, Aresium can tell you once that a lock you previously set is off. You may also see this notice if a change to the lock was interrupted. Choose **Settings** to go straight to **Lock**, or **OK** to dismiss the notice. When enabled it applies at launch and after more than ten seconds in the background. Widgets hide amounts and local reminders omit financial details. Keep an export somewhere you control before relying on a separate code. **Forgot the code?** deletes local data. The same applies to the data deletion action in Settings. Copies you exported elsewhere remain there.

Bank files and the ledger are processed locally. Sharing a supported column layout is optional. The bank request and format forms send the bank name, app version and language, plus the confirmed layout when sharing a format. No payments are sent. Check the column names in the preview for personal information before sending. A pending submission can be retried later. Contact & support sends the message, name, reply address and details shown in the form. Opening a legal page or a licence link contacts that website. Reminders are scheduled locally.
