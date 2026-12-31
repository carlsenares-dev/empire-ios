# Using Aresium

## Start with a file

With no data yet, Aresium opens on First run: **Import**, **How do I get my file?**, **Look around with sample data** and **Restore from an export**. Look around shows the app's tabs on made-up payments; nothing you do there reaches your data or settings, and **Done** brings you back. Settings → Help opens it again later.

Choose **Import** → **Choose file** and select an export from your bank. The bank guide under Help describes where to find the export command. Aresium reads supported CSV, CAMT XML, MT940 and spreadsheet layouts, including supported files inside ZIP archives. The files in one ZIP must have the same format; unzip others and import them one by one. You can also send a file from Files or drop it into the app.

If the columns are unfamiliar, check the date, amount and name against the preview before you confirm. Where dates or amounts can be read two ways, an iPhone set to the United Kingdom or the United States starts with the way used there. When most payments in the file would count as money coming in, as with a card that lists purchases without a minus, the window says so and names one. If that is wrong, answer **No**, and the next suggestion follows. Aresium remembers the columns you confirm for the next files of that table. It asks again when it can't read one with them, and after you delete the last import that was read with them.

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

When you pay with PayPal and PayPal takes the money from your bank, the purchase is in both files. With both files imported, Aresium counts it once: the purchase from PayPal’s file, because that one names the shop. It doesn’t matter which file came first, or whether you had sorted the bank payment already.

Aresium recognises the two by PayPal’s own record of the money it took: the same amount and currency, booked by the bank on the same day or up to ten days later. A purchase that PayPal collected in several parts goes with each of their bank payments, as long as the parts together cost no more than the purchase. Money you moved from PayPal to your bank is a transfer on both sides, unless you sorted the bank’s side as income: then it counts as you sorted it.

If you had put the bank payment into a category, by hand or with a receipt, the purchase takes over that category and its extra ones. It doesn’t if you chose a category for the purchase yourself, or left it unsorted on purpose. The bank payment keeps its category too, so nothing is lost if you delete the PayPal import later. If Aresium had sorted it by itself, it is not sorted at first then and gets its category back the next time Aresium sorts, for example after an import. If several equal payments could belong to several equal purchases, the category is taken over only when it is the same for all of them.

The import result says how many purchases you paid for with PayPal. Tap the line to see the bank payments. It also stays on screen until you close it if you had sorted one of them. After the update that brought this, the Month screen says once how many payments had counted twice before; past months can show less spending than they did.

A bank payment that doesn’t count says **The purchase in PayPal’s file counts** on its page. Changing its category would change nothing, so the page and the long press offer **Count this one too** instead, and a selection leaves it out. Use it when the payment belongs to another purchase, for example because someone else pays from the same account. If the payment has no category yet, Aresium asks for one first. It then counts beside the purchase through every later import and in backups, until you tap **Count once**, take its category away, or move it to **Own transfers** or **Savings & investing**. Putting it into another category keeps it counting, and it never teaches Aresium anything about the shop. **Count once** changes no total while the payment is in **Cash withdrawals** or has a repayment linked to it: such a payment counts beside the purchase anyway, and the line at the bottom says that it still counts.

Four limits to know:

- If two people pay the same amount in the same days and only one of them imports PayPal’s file, the total is right, but the purchase can take over the other person’s category.
- If the bank payment for a purchase is in none of your files, for example because PayPal took it from an account you haven’t imported, and another payment to PayPal has the same amount within the ten days, Aresium takes that one for it. It then doesn’t count until you tap **Count this one too**.
- A payment you let count leaves its category on the purchase, if the purchase had taken it over. Change it there if it doesn’t fit.
- If you change the category on a receipt later, the purchase doesn’t follow. It keeps the category it took over.

A second line in the import result names payments that **may count twice**: a bank payment that counts, and a purchase of the same amount in PayPal’s file that could be the same one. Aresium leaves both in the totals when PayPal’s file has no record that ties them together, when PayPal collected more than the purchase cost, for example because it tried twice, or when you linked a repayment or cash to the bank payment. Check each one against your PayPal activity. If the purchase already counts, open the bank payment and change its category to **Own transfers**. This changes only that payment; the shop’s other and future payments stay as they are. The line also names money that came from PayPal and that you sorted as income, when PayPal’s file has the withdrawal. If the sale is in PayPal’s file, that money belongs in **Own transfers** too; otherwise leave it as it is.

A third line names bank payments to PayPal that **don’t count** although PayPal’s file has no match for them. On the days a PayPal file covers, and three days on both sides, Aresium leaves every bank payment to PayPal that you haven’t sorted yourself out of the totals, because the purchases count from the file. A purchase can be missing there: another PayPal account paid for it, it is from before the file’s first day or after its last, or a month is missing inside a ZIP. The payment then counts nowhere. Tap the line and check the payments in PayPal. If PayPal has a file with the missing days, import it. Otherwise open the payment and choose its category: it counts from then on and leaves the list. Leave instalments, Pay Later debits and part payments as they are when the full purchase already counts, or it counts twice.

For these two lines a match is a purchase or funding entry of the same amount and currency from 45 days before the bank payment to three days after it, and each entry matches one bank payment. If two people paid the same amount and the file has one purchase, one of the two payments is named; it can be either. Payments you put into Own transfers or Savings & investing yourself aren’t named. Both lines carry over to later results until nothing is left in them, or until you close or discard the result or quit the app. If you remove PayPal’s import while a result is open, a payment that may count twice stays listed there as long as it counts.

On a shop’s page the payments under **Not counted** say when PayPal is the reason: **The purchase in PayPal’s file counts**, or **No match in PayPal’s file: doesn’t count**.

#### PayPal purchases paid by card

If you pay with PayPal and PayPal takes the money from a credit card, your bank only shows the card’s bill: one sum for everything you paid with that card. Each purchase then counts from PayPal’s file, and the whole bill counts as well. Aresium asks about this in the import result, and behind the quiet line **PayPal purchases may count twice** on the Month screen until you answer: are all cards you use at PayPal paid from this account? If several accounts have card bills, you choose one of them.

After **Yes**, every purchase stays in its month, at its shop and in its category, and that account’s card bills count without what you paid by card at PayPal. A bill’s page shows what the bank took, what counts, and the purchases that were taken off. What the bank booked and your balances don’t change. You can change the answer at any time in Settings → **Lists** → **PayPal purchases by card**; it applies to all months.

Answer **No**, or **Another account, or several**, if cards you use at PayPal are paid from more than one account, also when one of them isn’t in Aresium, or if you import the card’s own file. Everything then counts as it is in the files, card bills in full. The same holds until you answer.

After a **Yes**, Aresium asks again when another bank or card account comes in, because it could be the card’s own account or pay one of your cards, and when the account you named is gone. Until you answer again, card bills count in full. A **No** stays until you change it in Settings.

What to know:

- No file says which bill a purchase is on. Aresium takes the oldest purchases off the earliest bills that fit, so a single month can be off by a purchase that was on the next bill.
- A bill fits if the bank booked it 14 to 62 days after PayPal charged the card (21 to 62 in pounds and dollars) and the bank’s text clearly calls it a card bill, such as “Kreditkartenabrechnung”.
- Where Aresium isn’t sure, it takes nothing off, and both count. That is so for a purchase that isn’t completed at PayPal, that PayPal’s file doesn’t tie to its card payment, or that may have been refunded. It is also so when that account’s files have a gap of more than a week between the purchase and 100 days after it, or when you left one of them out.
- If you moved a payment on that account into **Own transfers** or **Savings & investing** yourself, it could be the bill that a purchase is on. Purchases from around that time are then not taken off any bill, and Aresium may not ask at all. Transfers that Aresium recognises by itself don’t matter here. A card bill that somebody paid you back for in part never gets smaller itself.
- If the answer is wrong, for example because another account pays one of the cards, or used to pay it, months can show less spending than you had. Change it in Settings.

## Currency

Aresium adds up in one currency. Totals, averages, balances and the widget count only the payments in it. Payments in other currencies are listed on the month's page under **Foreign currency** and count in no total. Nothing is converted.

The first file you import decides which currency that is. If you add cash or a receipt first, it is the currency of your iPhone's region. To change it, open Settings → **Currency** and pick another. Your payments, categories and names stay as they are; only what the totals count changes.

Some files don't say which currency their amounts are in. Aresium then shows a line such as **Amounts in EUR · Change** before it saves anything. If it is wrong, tap **Change** and pick the right one: a payment keeps the currency it was imported with.

In pounds and dollars, a bank file without an account number also shows a line such as **Account: Everyday · 12 new, 3 already there · Change**. Aresium proposes the account that took files of this kind before. For a new kind, or when several accounts took one, you choose. **Change** lists your accounts with the day of their last payment. In other currencies the line shows only when several accounts took files of this kind.

PayPal's file sometimes writes dates that can be read in two ways, such as 05/11/2026. Aresium shows both, with the days the file would cover. In pounds and dollars it takes a file only whole: when a booking can't be read or PayPal hasn't completed a payment, nothing is imported and the result says what to do. If PayPal payments from the same days are stored already from its short file, or in pounds and dollars with another day or amount, the result names the import to delete and the days to download again. Where every day of that import is the 12th or earlier, day and month may have been swapped, so it names both periods.

## Read your months

Aresium has four tabs: **Month**, **History**, **Accounts** and **Search**. Each tab keeps its place while you look at another. In the tab bar the chosen tab's icon is chrome in your accent, whatever **Chrome** is set to; the others are grey (on iOS 26 the bar keeps the system's icons).

**Month** shows the chosen month's result as the large number, with the month's name under it, and two cards for **Income** and **Expenses**. Notices, such as categories still to choose or payments to check, appear under the cards only when there is something to do. While payments of any month wait to be sorted, a quiet line under the notices says how many, such as **26 not sorted**, and opens Quick sort. It is hidden while an import runs and while the offer after an import waits for an answer. A line of the same kind, **PayPal purchases may count twice**, stands there while that question is open (see [PayPal purchases paid by card](#paypal-purchases-paid-by-card)). **Months** lists every month by year, each year with its result and the chosen month's year open: tap a year to show or hide its months, and a month to show it above. History has its own tab. The latest month can be incomplete and reads "so far". During the first days of a month, Month can open on the previous month.

Tap a card to open the month's page on that side. On Expenses a bar measures the month against its income: the largest categories, the rest, and what is left, with how much of the income was spent. In a month without income the bar shows the expenses alone. Each category follows with its amount and its share, then Not sorted, Cash and what was not counted. The payment count under the bar (**128 payments ›**) lists the month's payments day by day.

Tap a category to open its payments in that month: the month's total for the category, then the payments day by day. At the end, **<category> in every month** opens the category's overview: its total over all months (each month as its own page counts it), its average month, a graph over the months and every month with its amount. Hold the graph and slide to read each month; tap a month, in the list or the graph, to open its payments.

**History** shows one year on the side you choose: its total, its average month with the fixed costs, a graph of its months and its categories with their share of the year. Tap a month in the graph to open its page. A category opens its overview for the year shown. With more than one year, choose the year in the title. **Search** finds a name across all months. It lists up to 50 names and tells you how many matched if there are more. The total includes all matching names, even those below the cutoff. The usual exclusions still apply.

**Accounts** shows the latest balances and their total, with a graph of the total at each month’s end. **As of** gives the later of the closing balance date and the last booking included in that balance. A booking in another currency, a future booking or one found only in files you left out cannot advance that date. If all balances are current today, the total says **Today on your accounts**. If their dates differ, **Oldest balance** gives the earliest one. The total still uses each account’s latest balance. Open an account to see its balance at the end of each month, how it changed and where the balance comes from; choose a month in its list. Where a balance is missing, **Enter balance** adds one for that month's end. If the account is in debt, type a minus in front. **Edit** changes or removes a balance you typed. An account with payments only in another currency is not part of the total.

Settings → **Look** holds every display choice. **Colours:** the **Appearance** (like the iPhone, light, dark, or Wine once it is on), the **Accent** (silver, gold, rose gold, blue, green or red) and, for a colour, whether it colours everything or only the large numbers and the name, and whether **Category icons** are steel or in each category's colour. **Chrome:** everywhere, or only on the big number and the graph (the default). Then the app icon. The widgets follow the Appearance, and the home screen's light or dark when it is like the iPhone. Settings → **Lists** chooses whether to **Add up same names** in every list, your own names, whether money paid back is taken off, and which account pays the cards you use at PayPal. A tap on the name at the end of the Month screen turns **Wine** on or off.

- Income less expenses gives the result. A refund appears on the incoming side. Savings and own transfers are separate from both totals.
- A missing balance means there is no reliable starting point. Enter a known balance or import a statement that includes one.
- The monthly average uses complete eligible months. Open fixed costs to review recurring payments and their next expected dates. Mark a payment **Not fixed** if the recurrence is coincidental.

## Correct names and categories

Open a category in a month to see its payments. Tap a name to rename it or open the name's history. Search also finds earlier bank spellings. Adding up repeated names changes the list presentation and leaves exports unchanged.

Choose the categories you want to use. In Settings or after an import, unticking a category you created asks you to delete it and what Aresium learned for it. If it holds payments, cash entries or unjoined receipts, choose where to move them. Joined receipts follow the same choice. Payments lose the category wherever it was an extra. If only joined receipts have the category, they lose it when you confirm. Dismiss the question to keep the category.

Quick sort groups unsorted payments by name and direction. Open it from the line on **Month**, from the card at the top of a month's **Not sorted** list, or from the offer after an import. **Skip** leaves a card for the next time. **Leave unsorted** keeps its payments out of Quick sort for good: they still count as Not sorted, stand under **Left unsorted** at the end of that list and can be sorted there at any time. The next payment of the same name comes up again, and sorting its card takes the earlier ones along. When changing a category, read the scope of the choice before saving. Applying it to a shop can affect future imports. A category usually reaches the shop's other spellings at the bank too. Savings & investing and Own transfers leave your totals, so they hold only for payments with exactly the same name. Choices from before this rule stay as they are: a purchase that was hidden stays hidden, and a name that learned one of these two categories keeps it for new payments until you give one of its payments another category. Some payments name only a payment service, such as Klarna or SumUp, and not the shop. A category or name you give one of them applies to that payment alone: Aresium asks nothing, remembers nothing, and Quick sort shows each one on its own. An older choice for such a payment service keeps sorting new payments until you give one of its payments another category; that ends it, and payments already sorted keep theirs. A name you gave a payment service earlier stays. To edit several payments together, select them in the list and review the selection before applying the change.

## Receipts and reimbursements

Scan or select a receipt and check its date, total and payment method. If the date Aresium reads is after today on your iPhone, the check shows today, marks the date as missing and drops the time. This applies only to new scans. You can choose Canadian or Australian dollars (CAD or AUD) beside the total. Aresium reads the image on the device and keeps the confirmed details and text. A matched card receipt and its bank payment count once. Link cash spending to a withdrawal to avoid counting the same cash twice. When adding or editing a cash entry, moving its date before the selected withdrawal or cash received resets **Paid from** to **Automatic**.

For a shared purchase, open the expense and link the incoming payments that paid you back. You choose each amount. Linking another share of the same repayment to the same purchase adds it to the first share. The pen changes the linked amount. If too little is left when you save, Aresium refuses the new share. With subtraction enabled, only your share counts as spending and the linked reimbursement drops out of income. Both payments must be in the currency Aresium adds up in.

## Protect your data

The lock is optional. It stays on this iPhone. When you move your payments to a new iPhone, Aresium can tell you once that a lock you previously set is off. You may also see this notice if a change to the lock was interrupted. Choose **Settings** to go straight to **Lock**, or **OK** to dismiss the notice. When enabled it applies at launch and after more than ten seconds in the background. Widgets hide amounts and local reminders omit financial details. Keep an export somewhere you control before relying on a separate code. **Forgot the code?** deletes local data. The same applies to the data deletion action in Settings. Copies you exported elsewhere remain there.

Bank files and the ledger are processed locally. Sharing a supported column layout is optional. The bank request and format forms send the bank name, app version and language, plus the confirmed layout when sharing a format. No payments are sent. Check the column names in the preview for personal information before sending. A pending submission can be retried later. Contact & support sends the message, name, reply address and details shown in the form. Opening a legal page or a licence link contacts that website. Reminders are scheduled locally.
