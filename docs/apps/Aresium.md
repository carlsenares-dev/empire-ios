# Using Aresium

## Start with a file

With no data yet, Aresium opens on First run: **Import**, **How do I get my file?**, **Look around with sample data** and **Restore from an export**. Look around shows the app's tabs on made-up payments; nothing you do there reaches your data or settings, and **Done** brings you back. Settings → Help opens it again later.

Choose **Import** → **Choose file** and select an export from your bank. The bank guide under Help describes where to find the export command. Aresium reads supported CSV, CAMT XML, MT940 and spreadsheet layouts, including supported files inside ZIP archives. You can also send a file from Files or drop it into the app.

If the columns are unfamiliar, check the date, amount and name against the preview before you confirm. Aresium remembers that layout. Review the import result for skipped and duplicate payments. In Settings, the imports list shows what each file contributed. Check the removal preview before deleting an import, especially if several files cover the same period.

## Currency

Aresium adds up in one currency. Totals, averages, balances and the widget count only the payments in it. Payments in other currencies are listed on the month's page under **Foreign currency** and count in no total. Nothing is converted.

The first file you import decides which currency that is. If you add cash or a receipt first, it is the currency of your iPhone's region. To change it, open Settings → **Currency** and pick another. Your payments, categories and names stay as they are; only what the totals count changes.

Some files don't say which currency their amounts are in. Aresium then shows a line such as **Amounts in EUR · Change** before it saves anything. If it is wrong, tap **Change** and pick the right one: a payment keeps the currency it was imported with.

## Read your months

Aresium has four tabs: **Month**, **History**, **Accounts** and **Search**. Each tab keeps its place while you look at another. In the tab bar the chosen tab's icon is chrome in your accent, whatever **Chrome** is set to; the others are grey (on iOS 26 the bar keeps the system's icons).

**Month** shows the chosen month's result as the large number, with the month's name under it, and two cards for **Income** and **Expenses**. Notices, such as categories still to choose or payments to check, appear under the cards only when there is something to do. **Months** lists every month by year, each year with its result and the chosen month's year open: tap a year to show or hide its months, and a month to show it above. History has its own tab. The latest month can be incomplete and reads "so far". During the first days of a month, Month can open on the previous month.

Tap a card to open the month's page on that side. On Expenses a bar measures the month against its income: the largest categories, the rest, and what is left, with how much of the income was spent. In a month without income the bar shows the expenses alone. Each category follows with its amount and its share, then Not sorted, Cash and what was not counted. The payment count under the bar (**128 payments ›**) lists the month's payments day by day.

Tap a category to open its payments in that month: the month's total for the category, then the payments day by day. At the end, **<category> in every month** opens the category's overview: its total over all months (each month as its own page counts it), its average month, a graph over the months and every month with its amount. Hold the graph and slide to read each month; tap a month, in the list or the graph, to open its payments.

**History** shows one year on the side you choose: its total, its average month with the fixed costs, a graph of its months and its categories with their share of the year. Tap a month in the graph to open its page. A category opens its overview for the year shown. With more than one year, choose the year in the title. **Search** finds a name across all months.

**Accounts** shows today's total over your accounts, a graph of the total at each month's end and every account with today's balance. Open an account to see its balance at the end of each month, how it changed and where the balance comes from; choose a month in its list. Where a balance is missing, **Enter balance** adds one for that month's end. **Edit** changes or removes a balance you typed. An account with payments only in another currency is not part of the total.

Settings → **Look** holds every display choice. **Colours:** the **Appearance** (like the iPhone, light, dark, or Wine once it is on), the **Accent** (silver, gold, rose gold, blue, green or red) and, for a colour, whether it colours everything or only the large numbers and the name, and whether **Category icons** are steel or in each category's colour. **Chrome:** everywhere, or only on the big number and the graph (the default). Then the app icon. Settings → **Lists** chooses whether to **Add up same names** in every list, your own names, and whether money paid back is taken off. A tap on the name at the end of the Month screen turns **Wine** on or off.

- Income less expenses gives the result. A refund appears on the incoming side. Savings and own transfers are separate from both totals.
- A missing balance means there is no reliable starting point. Enter a known balance or import a statement that includes one.
- The monthly average uses complete eligible months. Open fixed costs to review recurring payments and their next expected dates. Mark a payment **Not fixed** if the recurrence is coincidental.

## Correct names and categories

Open a category in a month to see its payments. Tap a name to rename it or open the name's history. Search also finds earlier bank spellings. Adding up repeated names changes the list presentation and leaves exports unchanged.

Choose the categories you want to use. Quick sort groups unsorted payments by name and direction. When changing a category, read the scope of the choice before saving. Applying it to a shop can affect future imports. A category usually reaches the shop's other spellings at the bank too. Savings & investing and Own transfers leave your totals, so they hold only for payments with exactly the same name. Choices from before this rule stay as they are: a purchase that was hidden stays hidden, and a name that learned one of these two categories keeps it for new payments until you give one of its payments another category. Some payments name only a payment service, such as Klarna or SumUp, and not the shop. A category or name you give one of them applies to that payment alone: Aresium asks nothing, remembers nothing, and Quick sort shows each one on its own. An older choice for such a payment service keeps sorting new payments until you give one of its payments another category; that ends it, and payments already sorted keep theirs. A name you gave a payment service earlier stays. To edit several payments together, select them in the list and review the selection before applying the change.

## Receipts and reimbursements

Scan or select a receipt and check its date, total and payment method. Aresium reads the image on the device and keeps the confirmed details and text. A matched card receipt and its bank payment count once. Link cash spending to a withdrawal to avoid counting the same cash twice.

For a shared purchase, open the expense and link the incoming payments that paid you back. You choose each amount. With subtraction enabled, only your share counts as spending and the linked reimbursement drops out of income. Both payments must be in the currency Aresium adds up in.

## Protect your data

The lock is optional. When enabled it applies at launch and after more than ten seconds in the background. Widgets hide amounts and local reminders omit financial details. Keep an export somewhere you control before relying on a separate code. **Forgot the code?** deletes local data. The same applies to the data deletion action in Settings. Copies you exported elsewhere remain there.

Bank files and the ledger are processed locally. Sharing a supported column layout is optional. The bank request and format forms send the bank name, app version and language, plus the confirmed layout when sharing a format. A pending submission can be retried later. Contact & support sends the message, name, reply address and details shown in the form. Opening a legal page or a licence link contacts that website. Reminders are scheduled locally.
