// Run from the repository root with Node. Synthetic rows only, no service or account required.
import fs from 'node:fs';
import '../Aresium/Aresium/Engine/aresium-engine.js';

const engine = globalThis.AresiumEngine;
const tests = 'Aresium/AresiumTests/';
const write = (name, value) => fs.writeFileSync(tests + name, JSON.stringify(value) + '\n');
const pad = n => String(n).padStart(2, '0');
const categories = [
  ['Groceries', 'ShoppingCart', '#26E07A'], ['Rent', 'House', '#6366FF'],
  ['Clothes', 'Shirt', '#FF5CC8'], ['Income', 'Wallet', '#25E07A']
].map(([name, icon, color]) => ({ name, icon, color, kind: name === 'Income' ? 'income' : 'spend' }));

function grid(count, size) {
  const months = Array.from({length: count}, (_, i) => {
    const year = 2025 - Math.floor((count - 1 - i) / 12);
    const month = i % 12;
    const partial = i === count - 1;
    const days = partial ? 10 : new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
    const short = 'Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec'.split(' ')[month];
    return {key: year + '-' + pad(month + 1), year, month, days, partial, short, label: short + ' ' + year};
  });
  const transactions = Array.from({length: size}, (_, i) => {
    const month = months[i % count];
    const n = Math.floor(i / count);
    const date = month.key + '-' + pad(1 + n % month.days);
    const categoryName = ['Rent', 'Groceries', 'Income', 'Groceries'][n % 4];
    const amount = categoryName === 'Income' ? 100 : -(n % 20 + 1) * 5;
    const tags = n % 4 === 3 ? ['Rent'] : [];
    return {id: 'grid-' + i, date, place: 'Fictional stall ' + i % 31, city: '', categoryName, tags, amount};
  }).sort((a,b) => a.date.localeCompare(b.date));
  const balanceByDay = {};
  let balance = 100;
  let index = 0;
  for (const month of months) for (let day = 1; day <= month.days; day++) {
    const key = month.key + '-' + pad(day);
    while (transactions[index]?.date === key) balance += transactions[index++].amount;
    balanceByDay[key] = balance;
  }
  return {months, categories, transactions, balanceByDay, openingBalance: 100,
          databaseCategoryNames: categories.map(c => c.name)};
}

const source = grid(10, 100);
const sample = engine.buildDashboard(source);
// The read-only dashboard can offer the picker in a different order.
sample.pick.spend = ['Rent', 'Groceries', 'Clothes'];
write('server-dashboard.sample.json', sample);
function lists(categories, income) {
  const results = {};
  for (const {name} of categories) {
    const months = [], txns = {};
    for (const {key} of sample.months) {
      const rows = sample.transactions.filter(t => t.month === key &&
        (income ? t.incomeBuckets : t.categoriesIn).includes(name));
      const total = rows.reduce((sum, t) => sum + Math.abs(t.amount), 0);
      if (total) months.push([key, total]);
      txns[key] = rows.map(t => [t.id, (income ? t.incomeBuckets[0] : t.categoryName) !== name]);
    }
    results[name] = {months, txns};
  }
  return results;
}
write('server-dashboard.expected.json', {spend: lists(sample.categories, false),
      income: lists(sample.incomeBuckets, true), pick: sample.pick});
for (const [file, parser] of [['vrbank.csv', 'parseVrBankCsv'], ['paypal.csv', 'parsePaypalCsv'], ['camt.xml', 'parseCamt']]) {
  write('Engine/' + file + '.expected.json', engine[parser](fs.readFileSync(tests + 'Engine/' + file, 'utf8')));
}

// Widget gallery and the Debug dashboard exercise the legacy read-only JSON contract.
// Three months of a fictional market stall. Include overlapping tags, a refund and a transfer.
function gallery() {
  const months = ['August', 'September', 'October'].map((word, i) => ({
    key: '2025-' + pad(i + 8), label: word + ' 2025', short: word.slice(0, 3),
    year: 2025, month: i + 8, days: [31, 30, 25][i], partial: i === 2
  }));
  const meta = [
    ['Groceries', 'ShoppingCart', '#E8B85C'], ['Dining', 'Utensils', '#F47894'],
    ['Transport', 'TrainFront', '#5BA9F2'], ['Home', 'House', '#A28AE8'],
    ['Salary', 'Wallet', engine.categoryLook('salary').color, 'income'], ['Savings', 'Repeat', '#60C6C0', 'transfer'],
    ['Uncategorised', 'CircleHelp', engine.categoryLook('not-sorted').color],
    ['Refunds', 'RotateCcw', '#34E27A', 'income'], // The engine's generic income-bucket fallback.
    ['Other', 'CircleHelp', engine.categoryLook('other').color, 'income']
  ].map(([name, icon, color, kind = 'spend']) => ({name, icon, color, kind}));
  const categories = meta.slice(0, 7), incomeBuckets = [meta[4], meta[5], meta[7], meta[8]];
  const places = ['Fable Market', 'Fable Cafe', 'Moon Tram', 'Fable Hall', 'Fable Workshop',
                  'Demo Transfer', 'Demo Credit'];
  const rows = [
    [[1,4,3000], [2,3,-800], [4,0,-60], [7,1,-30], [10,2,-40], [16,0,-40], [20,1,-35], [24,5,-100]],
    [[1,4,3000], [2,3,-800], [5,0,-70], [9,2,-40], [12,1,-30,0], [18,0,-50], [21,1,-45], [25,5,100]],
    [[1,4,3200,5], [2,3,-800], [3,0,-80], [6,2,-40], [8,0,10], [12,1,-30,0], [15,0,-50], [18,6,25], [21,1,-40]]
  ];
  const transactions = [];
  rows.forEach((list, i) => {
    const month = months[i].key;
    for (const [day, index, amount, tag] of list) {
      const categoryName = meta[index].name;
      const tags = tag === undefined ? [] : [meta[tag].name];
      const categoriesIn = [categoryName, ...tags];
      const incomeBuckets = amount < 0 ? [] : index === 0 ? ['Refunds'] : index === 6 ? ['Other'] : categoriesIn;
      transactions.push({id: 'sample-' + pad(transactions.length + 1), date: month + '-' + pad(day),
                         day, month, amount, categoryName, tags, place: places[index], city: 'Fabletown',
                         categoriesIn, incomeBuckets});
    }
  });
  const sum = list => list.reduce((n, t) => n + t.amount, 0);
  const spend = ts => -sum(ts.filter(t => t.amount < 0 && t.categoryName !== 'Savings'));
  const income = ts => sum(ts.filter(t => t.amount > 0));
  const balance = ts => 500 + sum(ts);
  const days = (month, ts, fn, running = false) => Array.from({length: month.days}, (_, i) => {
    const key = month.key + '-' + pad(i + 1);
    return fn(ts.filter(t => running ? t.date <= key : t.date === key));
  });
  const series = (names, credit) => Object.fromEntries(names.map(({name}) => {
    const ts = transactions.filter(t => (credit ? t.incomeBuckets : t.categoriesIn).includes(name));
    const total = a => credit ? sum(a) : -sum(a);
    const perDay = Object.fromEntries(months.map(m => [m.key, days(m, ts, total)]));
    return [name, {months: Object.values(perDay).map(list => list.reduce((a,b) => a+b, 0)), days: perDay}];
  }));
  const spending = series(categories, false), credits = series(incomeBuckets, true);
  const ranked = (series, i) => Object.entries(series).map(([name, s]) => ({
    name, total: i === undefined ? s.months.reduce((x,y) => x+y, 0) : s.months[i]
  })).filter(r => r.total > 0 && (series === credits || r.name !== 'Savings')).sort((a,b) => b.total - a.total);
  const totals = (ts, i) => ({expense: spend(ts), income: income(ts), categories: ranked(spending,i),
                               incomeBuckets: ranked(credits,i)});
  const byMonth = {};
  const overview = {expense: [], income: [], balance: []};
  months.forEach((month,i) => {
    const ts = transactions.filter(t => t.month === month.key);
    const dayBalance = days(month, transactions, balance, true);
    const endBalance = dayBalance.at(-1);
    byMonth[month.key] = {...totals(ts,i), endBalance, dayBalance, dayExpense: days(month,ts,spend),
                          dayExpenseRunning: days(month,ts,spend,true), dayIncome: days(month,ts,income)};
    overview.expense.push(spend(ts));
    overview.income.push(income(ts));
    overview.balance.push(endBalance);
  });
  return {version: 2, months, categories, incomeBuckets, transactions, overview, total: totals(transactions),
          byMonth, spend: spending, income: credits, pick: {spend: ['Home','Groceries','Dining','Transport'],
          income: ['Salary','Savings']}};
}
fs.writeFileSync('Aresium/AresiumShared/dashboard.sample.json', JSON.stringify(gallery(), null, 2) + '\n');
