# UK and US bank files and PayPal files

CSV files in the layouts UK and US banks and PayPal give for download, for the tests only: they are not in the app.
**Every row is made up**: names, shops' towns, references, account numbers and amounts. Only the layout is copied: the
headings and their order, the lines above them, quoting, line endings, date and amount formats, and which column carries
the sign. The files and their answers (`<file>.read.json`: how the engine reads the file with the options of its own
country, or why it refuses it) are byte for byte those of the
[engine](https://github.com/carlsenares-dev/aresium) in `src/engine/fixtures/uk-us/`, at the commit in
`Aresium/Aresium/Engine/engine-version.txt`. An answer named after a ZIP or an Excel file is for one that the tests make of
these files.

The main files hold September and October 2026. Each has a second file (`*.2.csv`) from 18 October to 14 November; the rows
both files share are the same lines.

**A run against an assumed layout proves the app, not the bank's file.** No bank here describes its CSV on its own help
pages. "Confirmed" means that a linked public source shows it; only a real download can
confirm the rest.

## Layouts

| File | Confirmed | Assumed |
|---|---|---|
| `monzo.csv`, `monzo.2.csv` | The 18 columns, day first, a signed `Amount` in the account's currency beside the shop's `Local amount`, a negative `Money Out`: [bank2hledger](https://github.com/AfonsoNeto/bank2hledger/blob/main/crates/bank2hledger/src/profiles/monzo_csv.rs), and with two more columns (`Balance`, `Balance currency`) [hledger's Monzo rules](https://github.com/simonmichael/hledger/blob/main/examples/csv/banking/monzo.csv.rules). CRLF line endings: every line of bank2hledger's [test file](https://github.com/AfonsoNeto/bank2hledger/blob/main/crates/bank2hledger/tests/fixtures/monzo-sample.csv) | Oldest row first; the text of a pot transfer |
| `lloyds.csv`, `lloyds.2.csv` | Header with a last comma ([a test file's header](https://github.com/Metasaura/ofxstatement-lloyds/blob/main/tests/sample-statement.csv)), sort code after an apostrophe, debit and credit both positive, newest first, the type codes and card, faster-payment and foreign-purchase texts: [ofxstatement-lloyds](https://github.com/Metasaura/ofxstatement-lloyds/blob/main/src/ofxstatement_lloyds/plugin.py), [lloyds](https://github.com/ggirtsou/lloyds/blob/master/main.go), [full-fledged-hledger](https://github.com/adept/full-fledged-hledger/blob/master/02-getting-data-in/import/lloyds/lloyds.rules) | That the rows have no last comma; which amounts come without decimals: here every credit of the first file (`2150`, `15`) and some debits (`950`, `40`), next to `64.00` |
| `barclays-uk.csv` | The six columns and a signed `Amount`: [moany](https://github.com/alunwcom-products/moany/blob/main/src/main/java/com/alunw/moany/model/BarclaysCsvStatementV1.java) | Seen in a public sample only: a TAB before every `Number` but the first, `Memo` as the payee padded to 22 characters, a TAB, the reference and a TAB, a last line of one TAB, newest first |
| `barclays-uk.whole.csv` | | The rows of `barclays-uk.csv` with `-50` and `-2.9` for `-50.00` and `-2.90`, as a spreadsheet writes numbers |
| `chase.csv`, `chase.2.csv` | Checking: the header, month first, quoted `Description`, one more comma in the rows than in the header, `Details` and `Type`: [plutus](https://github.com/nickjj/plutus/blob/main/src/importers/README.md), [radish](https://github.com/jonstokes/radish/blob/master/spec/interactors/import_chase_csv_spec.rb), [buffet](https://github.com/nicholasbs/buffet/blob/master/lib/buffet/csv_parser.rb). The type `LOAN_PMT` of a payment to Chase's own card: [beancount-starter](https://github.com/ArthurFDLR/beancount-starter/blob/main/ledger/banking/chase-checking.bean) | CRLF; the texts of a foreign purchase, its fee and a transfer to another bank |
| `chase-card.csv` | Purchases negative, payments positive without a `Category`, an empty `Memo`: [plutus](https://github.com/nickjj/plutus/blob/main/src/importers/README.md), [beancount-multitool](https://github.com/rlan/beancount-multitool/blob/main/docs/institutions/chase_sp_card.md), [Banana's Chase import](https://github.com/BananaAccounting/Universal/blob/master/extensions/import/chase/ch.banana.uni.import.chase.js), [go-ynabler](https://github.com/mschilli/go-ynabler/blob/master/chase.go) | A refund's type `Return`; the texts of payments and foreign purchases |
| `bofa.csv`, `bofa.2.csv` | Five summary lines and a blank line above the header, an opening-balance row without an amount, quoted amounts with thousands separators, oldest first: [Banana's Bank of America import](https://github.com/BananaAccounting/USA/blob/master/ImportExtensions/bank_of_america_import_bank_statement/ch.banana.america.import.boa.js), [go-ynabler](https://github.com/mschilli/go-ynabler/blob/master/bofa.go), [buffet](https://github.com/nicholasbs/buffet/blob/master/lib/buffet/csv_parser.rb). The text of a card purchase: [Pennyful](https://github.com/VishruthR/Pennyful/blob/main/src-tauri/src/importers/bank_of_america.rs) | CRLF; the texts of refunds and the foreign fee |
| `paypal-gb.csv`, `paypal-gb.2.csv` | The 41 columns with UK labels: the header line of a public parser's test file from 2020. `Transaction ID`, `Gross`, `Fee`, `Net` and `Reference Txn ID` are in every download of PayPal's [Activity Download report](https://developer.paypal.com/reports/activity-download) today | That a personal account in the UK downloads this layout today; day-first dates (PayPal says only that the format follows the account's country); LF line endings |
| `paypal-us.csv` | The 41 columns with US labels: [hledger's PayPal rules](https://github.com/simonmichael/hledger/blob/main/examples/csv/other/paypal-2018.csv.rules). `MM/DD/YYYY` for US accounts: PayPal's report page. The hledger rules show unpadded dates (`1/1/2018`) for 2018 | That a personal account in the US downloads this layout today |
| `paypal-gb-15.csv` | | 15 columns without `Gross` and `Net`; seen in public samples only, and in no current PayPal page |
| `paypal-gb-short.csv`, `paypal-us-short.csv` | The 10 columns with `Time zone`: [accountmerge](https://github.com/huin/accountmerge/blob/master/src/importers/paypal_csv.rs), and the same columns in [paypal-history](https://github.com/cmbuckley/paypal-history/blob/main/lib/Parser/Csv.php) | `TimeZone` and month-first dates in the US |
| `uk-month-names.csv` | Nationwide's current account: three account lines and a blank line above the header, dates such as `13 Nov 2026`, money out and money in apart, both positive and with a pound sign: [accountmerge](https://github.com/huin/accountmerge/blob/master/src/importers/nationwide_csv.rs), [tally](https://github.com/tinkermesomething/tally/blob/main/tests/bank-formats.test.ts), whose test also has the Windows-1252 encoding | CRLF; newest first; the transaction types and texts |

## Expected sums of each file

Added up from the raw rows, without the engine and without the app. An import of one file into an empty Aresium stores exactly
these payments. Its months show less where a row is neither income nor spending: Monzo's pot transfers, and PayPal's own
deposits and withdrawals.

| File | Month | Money in | Money out | Rows |
|---|---|---:|---:|---:|
| `monzo.csv` | 2026-09 | 1,250.49 | 2,213.63 | 11 |
| | 2026-10 | 1,309.70 | 826.49 | 14 |
| `monzo.2.csv` | 2026-10 | 1,294.70 | 256.45 | 8 |
| | 2026-11 | 0.00 | 595.63 | 6 |
| `lloyds.csv` | 2026-09 | 2,395.00 | 1,154.98 | 12 |
| | 2026-10 | 2,365.00 | 1,623.24 | 13 |
| `lloyds.2.csv` | 2026-10 | 2,350.00 | 61.95 | 7 |
| | 2026-11 | 0.42 | 1,068.89 | 6 |
| `barclays-uk.csv`, `barclays-uk.whole.csv` | 2026-09 | 1,380.00 | 744.15 | 8 |
| | 2026-10 | 1,400.00 | 734.84 | 9 |
| `paypal-gb.csv`, in GBP | 2026-09 | 1,399.47 | 1,372.62 | 14 |
| | 2026-10 | 56.57 | 48.97 | 11 |
| `paypal-gb.csv`, in USD | 2026-09 | 25.00 | 25.00 | 2 |
| | 2026-10 | 25.00 | 25.00 | 2 |
| `paypal-gb.2.csv`, in GBP | 2026-10 | 19.60 | 12.00 | 3 |
| | 2026-11 | 20.47 | 20.47 | 6 |
| `paypal-gb.2.csv`, in USD | 2026-10 | 25.00 | 25.00 | 2 |
| `uk-month-names.csv` | 2026-09 | 1,580.00 | 844.26 | 6 |
| | 2026-10 | 1,604.99 | 796.29 | 7 |
| | 2026-11 | 0.00 | 752.15 | 2 |
| `chase.csv` | 2026-09 | 2,570.00 | 2,365.84 | 11 |
| | 2026-10 | 7,369.50 | 2,493.43 | 14 |
| `chase.2.csv` | 2026-10 | 2,450.00 | 396.35 | 6 |
| | 2026-11 | 2,450.00 | 1,803.73 | 5 |
| `chase-card.csv` | 2026-09 | 420.00 | 1,453.24 | 6 |
| | 2026-10 | 330.25 | 269.29 | 8 |
| `bofa.csv` | 2026-09 | 1,875.00 | 1,562.92 | 8 |
| | 2026-10 | 4,062.30 | 1,445.94 | 10 |
| `bofa.2.csv` | 2026-10 | 1,875.00 | 84.80 | 4 |
| | 2026-11 | 1,875.00 | 1,296.94 | 4 |
| `paypal-us.csv` | 2026-09 | 1,302.97 | 1,302.97 | 12 |
| | 2026-10 | 22.97 | 22.97 | 6 |

The three PayPal files without `Gross` and `Net` (`paypal-gb-15.csv` and the two `short` ones) are refused. Bank of America's
opening-balance row is no payment.

## Expected sums of two stores

Every bank in an account of its own, a row that two files share once. "Payments" are those counted as income or spending.

**UK**, region United Kingdom, home currency GBP: `monzo.csv`, `monzo.2.csv`, `lloyds.csv`, `paypal-gb.csv`

| Month | Money in | Money out | Payments |
|---|---:|---:|---:|
| 2026-09 | 3,692.49 | 3,293.25 | 25 |
| 2026-10 | 3,660.80 | 2,482.72 | 32 |
| 2026-11 | 0.00 | 595.63 | 6 |

The files hold 85 payments. 22 are not counted:

- the banks' PayPal lines from three days before the PayPal file's first day to three days after its last one, as the PayPal
  purchase counts instead: 9.99, 1,249.00 and 9.99 on Monzo; 5.99, 38.00 and 5.99 on Lloyds;
- PayPal's eight deposits from the bank or card, and the 45.00 moved from PayPal to Lloyds, on both sides;
- Monzo's two pot transfers, 100.00 out in September and 50.00 in in October;
- PayPal's four rows in USD, which are in another currency.

**US**, region United States, home currency USD: `chase.csv`, `chase.2.csv`, `bofa.csv`, `paypal-us.csv`

| Month | Money in | Money out | Payments |
|---|---:|---:|---:|
| 2026-09 | 4,445.00 | 5,112.75 | 21 |
| 2026-10 | 11,431.80 | 3,943.36 | 25 |
| 2026-11 | 2,450.00 | 1,803.73 | 5 |

The files hold 66 payments. 15 are not counted: the banks' PayPal lines in the PayPal file's days (11.99, 42.00 and 11.99 on
Chase; 6.99, 58.00 and 6.99 on Bank of America) and PayPal's nine deposits.

### Known limits in these sums

- Money moved between two of the person's banks counts **twice, once as spending and once as income**, as these files name no
  account on the other side: 200.00 from Monzo to Lloyds in September and in October, 300.00 from Chase to Bank of America in
  October.
- The payments of a card's bill (420.00 in September and 310.25 in October on Chase) count as spending. With the card's own
  file (`chase-card.csv`) its purchases count too, and the payment once more as income.
- A bank's PayPal line after the PayPal file's days counts, as it is the purchase's only record: 9.99 on Monzo and 11.99 on
  Chase in November.
- A purchase for 25.00 USD from a GBP balance counts as its GBP conversion row (20.15 out in September), its refund as the
  other one (19.60 in in October).
- Refunds count as income.

## By hand, on a TestFlight build

1. Set the iPhone's region to United Kingdom or United States, and start with an empty Aresium.
2. Put the store's four files in Files.
3. Open each in Aresium, in the order above, and answer Yes when the payments shown look right. Give each bank an account of its
   own; a bank's second file belongs to the account of the first.
4. Compare September, October and November with the store's table.
