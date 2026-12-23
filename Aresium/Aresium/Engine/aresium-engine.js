"use strict";
var __AresiumEngine = (() => {
  var __create = Object.create;
  var __defProp = Object.defineProperty;
  var __getOwnPropDesc = Object.getOwnPropertyDescriptor;
  var __getOwnPropNames = Object.getOwnPropertyNames;
  var __getProtoOf = Object.getPrototypeOf;
  var __hasOwnProp = Object.prototype.hasOwnProperty;
  var __defNormalProp = (obj, key, value) => key in obj ? __defProp(obj, key, { enumerable: true, configurable: true, writable: true, value }) : obj[key] = value;
  var __commonJS = (cb, mod) => function __require() {
    try {
      return mod || (0, cb[__getOwnPropNames(cb)[0]])((mod = { exports: {} }).exports, mod), mod.exports;
    } catch (e) {
      throw mod = 0, e;
    }
  };
  var __export = (target, all) => {
    for (var name in all)
      __defProp(target, name, { get: all[name], enumerable: true });
  };
  var __copyProps = (to, from2, except, desc) => {
    if (from2 && typeof from2 === "object" || typeof from2 === "function") {
      for (let key of __getOwnPropNames(from2))
        if (!__hasOwnProp.call(to, key) && key !== except)
          __defProp(to, key, { get: () => from2[key], enumerable: !(desc = __getOwnPropDesc(from2, key)) || desc.enumerable });
    }
    return to;
  };
  var __toESM = (mod, isNodeMode, target) => (target = mod != null ? __create(__getProtoOf(mod)) : {}, __copyProps(
    // If the importer is in node compatibility mode or this is not an ESM
    // file that has been converted to a CommonJS file using a Babel-
    // compatible transform (i.e. "__esModule" has not been set), then set
    // "default" to the CommonJS "module.exports" for node compatibility.
    isNodeMode || !mod || !mod.__esModule ? __defProp(target, "default", { value: mod, enumerable: true }) : target,
    mod
  ));
  var __toCommonJS = (mod) => __copyProps(__defProp({}, "__esModule", { value: true }), mod);
  var __publicField = (obj, key, value) => __defNormalProp(obj, typeof key !== "symbol" ? key + "" : key, value);

  // src/engine/readers/header-words.cjs
  var require_header_words = __commonJS({
    "src/engine/readers/header-words.cjs"(exports2, module) {
      "use strict";
      var WORDS = {
        date: [
          "buchungstag",
          "buchungsdatum",
          "buchung",
          "datum",
          "date",
          "bookingdate",
          "completeddate",
          "transactiondate",
          "umsatztag",
          "belegdatum",
          "booked",
          "tag"
        ],
        valueDate: ["valuta", "valutadatum", "wertstellung", "wert", "valuedate"],
        amount: ["betrag", "umsatz", "amount", "summe", "value", "total", "betrageur", "amounteur"],
        debit: ["soll", "belastung", "debit", "ausgang", "ausgabe", "moneyout", "paidout", "withdrawal", "lastschrift"],
        credit: ["haben", "gutschrift", "credit", "eingang", "einnahme", "moneyin", "paidin", "deposit"],
        balance: ["saldo", "kontostand", "balance", "guthaben", "saldonachbuchung", "runningbalance"],
        counterparty: [
          "zahlungsbeteiligter",
          "namezahlungsbeteiligter",
          "beguenstigter",
          "zahlungspflichtiger",
          "empfaenger",
          "auftraggeber",
          "name",
          "payee",
          "payer",
          "partner",
          "partnername",
          "merchant",
          "counterparty",
          "haendler",
          "gegenpartei",
          "gegenseite",
          "beguenstigterzahlungspflichtiger",
          "auftraggeberempfaenger",
          "recipient",
          "sender"
        ],
        text: [
          "verwendungszweck",
          "zweck",
          "purpose",
          "reference",
          "paymentreference",
          "referenz",
          "memo",
          "description",
          "beschreibung",
          "details",
          "buchungsdetails",
          "text",
          "notes",
          "notiz",
          "betreff",
          "vorgangverwendungszweck",
          "information",
          "buchungsinformation"
        ],
        kind: ["buchungstext", "umsatzart", "vorgang", "type", "transactiontype", "art", "buchungsart", "umsatztyp", "typ"],
        iban: ["iban", "kontonummer", "accountnumber", "konto", "partneriban", "ibanzahlungsbeteiligter", "kontonummeriban"],
        accountIban: ["auftragskonto", "ibanauftragskonto", "eigeneiban", "ownaccount"],
        currency: ["waehrung", "currency", "ccy"],
        reference: ["transactionid", "transaktionsid", "transaktionscode", "referenznummer", "buchungsreferenz", "id"],
        status: ["status", "state", "zustand", "info"]
      };
      function headerKey2(name) {
        return name.normalize("NFC").toLowerCase().replace(/ä/g, "ae").replace(/ö/g, "oe").replace(/ü/g, "ue").replace(/ß/g, "ss").replace(/€/g, "eur").replace(/[^a-z0-9]/g, "");
      }
      var SHARE_WORDS = {
        amount: ["brutto", "gross"]
      };
      var DATE_LABELS = /* @__PURE__ */ new Map([
        ["starteddate", "date"],
        ["datumdesbeginns", "datum"],
        ["datumdesabschlusses", "datum"]
      ]);
      var keyForRole = (key, role) => role === "date" ? DATE_LABELS.get(key) ?? key : key;
      function wordScore3(header, role) {
        const key = headerKey2(header);
        let best = 0;
        for (const word of WORDS[role]) {
          const fits = word.length <= 4 ? key === word || key === `${word}eur` : key.includes(word);
          if (fits && word.length > best) best = word.length;
        }
        return best;
      }
      var PAIR_AMOUNTS = ["amount", "betrag", "umsatz"];
      var PAIR_LABELS = new Map(["debit", "credit"].flatMap((side) => WORDS[side].flatMap((word) => [
        [word, { side, compound: false }],
        ...PAIR_AMOUNTS.flatMap((amount2) => [word + amount2, amount2 + word].map((label) => [label, { side, compound: true }]))
      ])).concat(PAIR_AMOUNTS.map((amount2) => [amount2, { side: "amount", compound: false }])));
      function pairLabel2(header) {
        return PAIR_LABELS.get(headerKey2(header)) ?? null;
      }
      function namedSides2(header) {
        const words2 = header.split(/[^\p{L}\p{N}]+/u).map(pairLabel2);
        return ["debit", "credit"].filter((side) => wordScore3(header, side) > 0 || words2.some((label) => label?.side === side));
      }
      function hasHeaderWords2(header, columns) {
        const matches = (index, roles, suffixes2) => {
          if (!Number.isInteger(index) || index < 0 || index >= header.length) return false;
          const key = headerKey2(header[index]);
          return roles.some((role) => {
            const label = keyForRole(key, role);
            const words2 = [...WORDS[role], ...SHARE_WORDS[role] ?? []];
            return words2.some((word) => suffixes2.some((suffix) => label === word + suffix));
          });
        };
        if (header.length === 0) return true;
        if (!matches(columns.date, ["date", "valueDate"], [""])) return false;
        const moneySuffixes = ["", "eur", "ineur"];
        if (columns.amount !== void 0) return matches(columns.amount, ["amount", "debit", "credit"], moneySuffixes);
        return columns.debit !== columns.credit && matches(columns.debit, ["debit", "amount"], moneySuffixes) && matches(columns.credit, ["credit", "amount"], moneySuffixes);
      }
      module.exports = { headerKey: headerKey2, wordScore: wordScore3, hasHeaderWords: hasHeaderWords2, pairLabel: pairLabel2, namedSides: namedSides2 };
    }
  });

  // src/engine/index.ts
  var index_exports = {};
  __export(index_exports, {
    AMOUNT_LIMIT: () => AMOUNT_LIMIT,
    BANK_PROFILES: () => BANK_PROFILES,
    BUILT_IN_CATEGORIES: () => BUILT_IN_CATEGORIES,
    CATEGORY_LOOK: () => CATEGORY_LOOK,
    CUSTOM_CATEGORY_LOOK: () => CUSTOM_CATEGORY_LOOK,
    DEFAULT_CATEGORIES: () => DEFAULT_CATEGORIES,
    DEFAULT_HOME_CURRENCY: () => DEFAULT_HOME_CURRENCY,
    FIRST_YEAR: () => FIRST_YEAR,
    HOME_CURRENCIES: () => HOME_CURRENCIES,
    LAST_YEAR: () => LAST_YEAR,
    NAME_LIMIT: () => NAME_LIMIT,
    OWN_TRANSFERS: () => OWN_TRANSFERS,
    STARTER_RULES: () => STARTER_RULES,
    applyPlan: () => applyPlan,
    buildDashboard: () => buildDashboard2,
    buildDashboardSource: () => buildDashboardSource,
    buildLedgerDashboard: () => buildLedgerDashboard,
    cardMerchant: () => cardMerchant,
    categoryLook: () => categoryLook,
    decodeBankFile: () => decodeBankFile,
    detectBankFile: () => detectBankFile,
    emptyLedgerSettings: () => emptyLedgerSettings,
    findLocalPlace: () => findLocalPlace,
    fixedCostEntries: () => fixedCostEntries,
    fixedCostList: () => fixedCostList,
    guessCsvLayout: () => guessCsvLayout2,
    indexLocalPlaces: () => indexLocalPlaces,
    learn: () => learn,
    looksPersonal: () => looksPersonal,
    matchReceipt: () => matchReceipt,
    merchantKey: () => merchantKey,
    monthlyAverage: () => monthlyAverage,
    nextFixedDay: () => nextFixedDay,
    ownTransfers: () => ownTransfers,
    parseCamt: () => parseCamt2,
    parsePaypalCsv: () => parsePaypalCsv3,
    parseVrBankCsv: () => parseVrBankCsv2,
    paybackChoices: () => paybackChoices,
    paypalTopUps: () => paypalTopUps,
    planPaybacks: () => planPaybacks,
    quickSortGroups: () => quickSortGroups,
    readBankFile: () => readBankFile2,
    readBankText: () => readBankText2,
    readCamt: () => readCamt2,
    readCsv: () => readCsv2,
    readMt940: () => readMt9402,
    readReceipt: () => readReceipt2,
    readingsOfUnknownFile: () => readingsOfUnknownFile2,
    selectionSummary: () => selectionSummary,
    serviceOnlyKeys: () => serviceOnlyKeys,
    setLocalPlaces: () => setLocalPlaces,
    shareableLayout: () => shareableLayout,
    shopIdentities: () => shopIdentities,
    sortPayments: () => sortPayments,
    starterCategory: () => starterCategory,
    validatePaybackLinks: () => validatePaybackLinks,
    version: () => version
  });

  // node_modules/csv-parse/dist/esm/sync.js
  var global$1 = typeof global !== "undefined" ? global : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : {};
  var lookup = [];
  var revLookup = [];
  var Arr = typeof Uint8Array !== "undefined" ? Uint8Array : Array;
  var inited = false;
  function init() {
    inited = true;
    var code = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    for (var i2 = 0, len = code.length; i2 < len; ++i2) {
      lookup[i2] = code[i2];
      revLookup[code.charCodeAt(i2)] = i2;
    }
    revLookup["-".charCodeAt(0)] = 62;
    revLookup["_".charCodeAt(0)] = 63;
  }
  function toByteArray(b64) {
    if (!inited) {
      init();
    }
    var i2, j, l, tmp, placeHolders, arr4;
    var len = b64.length;
    if (len % 4 > 0) {
      throw new Error("Invalid string. Length must be a multiple of 4");
    }
    placeHolders = b64[len - 2] === "=" ? 2 : b64[len - 1] === "=" ? 1 : 0;
    arr4 = new Arr(len * 3 / 4 - placeHolders);
    l = placeHolders > 0 ? len - 4 : len;
    var L = 0;
    for (i2 = 0, j = 0; i2 < l; i2 += 4, j += 3) {
      tmp = revLookup[b64.charCodeAt(i2)] << 18 | revLookup[b64.charCodeAt(i2 + 1)] << 12 | revLookup[b64.charCodeAt(i2 + 2)] << 6 | revLookup[b64.charCodeAt(i2 + 3)];
      arr4[L++] = tmp >> 16 & 255;
      arr4[L++] = tmp >> 8 & 255;
      arr4[L++] = tmp & 255;
    }
    if (placeHolders === 2) {
      tmp = revLookup[b64.charCodeAt(i2)] << 2 | revLookup[b64.charCodeAt(i2 + 1)] >> 4;
      arr4[L++] = tmp & 255;
    } else if (placeHolders === 1) {
      tmp = revLookup[b64.charCodeAt(i2)] << 10 | revLookup[b64.charCodeAt(i2 + 1)] << 4 | revLookup[b64.charCodeAt(i2 + 2)] >> 2;
      arr4[L++] = tmp >> 8 & 255;
      arr4[L++] = tmp & 255;
    }
    return arr4;
  }
  function tripletToBase64(num) {
    return lookup[num >> 18 & 63] + lookup[num >> 12 & 63] + lookup[num >> 6 & 63] + lookup[num & 63];
  }
  function encodeChunk(uint8, start, end) {
    var tmp;
    var output = [];
    for (var i2 = start; i2 < end; i2 += 3) {
      tmp = (uint8[i2] << 16) + (uint8[i2 + 1] << 8) + uint8[i2 + 2];
      output.push(tripletToBase64(tmp));
    }
    return output.join("");
  }
  function fromByteArray(uint8) {
    if (!inited) {
      init();
    }
    var tmp;
    var len = uint8.length;
    var extraBytes = len % 3;
    var output = "";
    var parts = [];
    var maxChunkLength = 16383;
    for (var i2 = 0, len2 = len - extraBytes; i2 < len2; i2 += maxChunkLength) {
      parts.push(encodeChunk(uint8, i2, i2 + maxChunkLength > len2 ? len2 : i2 + maxChunkLength));
    }
    if (extraBytes === 1) {
      tmp = uint8[len - 1];
      output += lookup[tmp >> 2];
      output += lookup[tmp << 4 & 63];
      output += "==";
    } else if (extraBytes === 2) {
      tmp = (uint8[len - 2] << 8) + uint8[len - 1];
      output += lookup[tmp >> 10];
      output += lookup[tmp >> 4 & 63];
      output += lookup[tmp << 2 & 63];
      output += "=";
    }
    parts.push(output);
    return parts.join("");
  }
  function read(buffer, offset, isLE, mLen, nBytes) {
    var e, m;
    var eLen = nBytes * 8 - mLen - 1;
    var eMax = (1 << eLen) - 1;
    var eBias = eMax >> 1;
    var nBits = -7;
    var i2 = isLE ? nBytes - 1 : 0;
    var d = isLE ? -1 : 1;
    var s = buffer[offset + i2];
    i2 += d;
    e = s & (1 << -nBits) - 1;
    s >>= -nBits;
    nBits += eLen;
    for (; nBits > 0; e = e * 256 + buffer[offset + i2], i2 += d, nBits -= 8) {
    }
    m = e & (1 << -nBits) - 1;
    e >>= -nBits;
    nBits += mLen;
    for (; nBits > 0; m = m * 256 + buffer[offset + i2], i2 += d, nBits -= 8) {
    }
    if (e === 0) {
      e = 1 - eBias;
    } else if (e === eMax) {
      return m ? NaN : (s ? -1 : 1) * Infinity;
    } else {
      m = m + Math.pow(2, mLen);
      e = e - eBias;
    }
    return (s ? -1 : 1) * m * Math.pow(2, e - mLen);
  }
  function write(buffer, value, offset, isLE, mLen, nBytes) {
    var e, m, c;
    var eLen = nBytes * 8 - mLen - 1;
    var eMax = (1 << eLen) - 1;
    var eBias = eMax >> 1;
    var rt = mLen === 23 ? Math.pow(2, -24) - Math.pow(2, -77) : 0;
    var i2 = isLE ? 0 : nBytes - 1;
    var d = isLE ? 1 : -1;
    var s = value < 0 || value === 0 && 1 / value < 0 ? 1 : 0;
    value = Math.abs(value);
    if (isNaN(value) || value === Infinity) {
      m = isNaN(value) ? 1 : 0;
      e = eMax;
    } else {
      e = Math.floor(Math.log(value) / Math.LN2);
      if (value * (c = Math.pow(2, -e)) < 1) {
        e--;
        c *= 2;
      }
      if (e + eBias >= 1) {
        value += rt / c;
      } else {
        value += rt * Math.pow(2, 1 - eBias);
      }
      if (value * c >= 2) {
        e++;
        c /= 2;
      }
      if (e + eBias >= eMax) {
        m = 0;
        e = eMax;
      } else if (e + eBias >= 1) {
        m = (value * c - 1) * Math.pow(2, mLen);
        e = e + eBias;
      } else {
        m = value * Math.pow(2, eBias - 1) * Math.pow(2, mLen);
        e = 0;
      }
    }
    for (; mLen >= 8; buffer[offset + i2] = m & 255, i2 += d, m /= 256, mLen -= 8) {
    }
    e = e << mLen | m;
    eLen += mLen;
    for (; eLen > 0; buffer[offset + i2] = e & 255, i2 += d, e /= 256, eLen -= 8) {
    }
    buffer[offset + i2 - d] |= s * 128;
  }
  var toString = {}.toString;
  var isArray = Array.isArray || function(arr4) {
    return toString.call(arr4) == "[object Array]";
  };
  var INSPECT_MAX_BYTES = 50;
  Buffer2.TYPED_ARRAY_SUPPORT = global$1.TYPED_ARRAY_SUPPORT !== void 0 ? global$1.TYPED_ARRAY_SUPPORT : true;
  kMaxLength();
  function kMaxLength() {
    return Buffer2.TYPED_ARRAY_SUPPORT ? 2147483647 : 1073741823;
  }
  function createBuffer(that, length) {
    if (kMaxLength() < length) {
      throw new RangeError("Invalid typed array length");
    }
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      that = new Uint8Array(length);
      that.__proto__ = Buffer2.prototype;
    } else {
      if (that === null) {
        that = new Buffer2(length);
      }
      that.length = length;
    }
    return that;
  }
  function Buffer2(arg, encodingOrOffset, length) {
    if (!Buffer2.TYPED_ARRAY_SUPPORT && !(this instanceof Buffer2)) {
      return new Buffer2(arg, encodingOrOffset, length);
    }
    if (typeof arg === "number") {
      if (typeof encodingOrOffset === "string") {
        throw new Error(
          "If encoding is specified then the first argument must be a string"
        );
      }
      return allocUnsafe(this, arg);
    }
    return from(this, arg, encodingOrOffset, length);
  }
  Buffer2.poolSize = 8192;
  Buffer2._augment = function(arr4) {
    arr4.__proto__ = Buffer2.prototype;
    return arr4;
  };
  function from(that, value, encodingOrOffset, length) {
    if (typeof value === "number") {
      throw new TypeError('"value" argument must not be a number');
    }
    if (typeof ArrayBuffer !== "undefined" && value instanceof ArrayBuffer) {
      return fromArrayBuffer(that, value, encodingOrOffset, length);
    }
    if (typeof value === "string") {
      return fromString(that, value, encodingOrOffset);
    }
    return fromObject(that, value);
  }
  Buffer2.from = function(value, encodingOrOffset, length) {
    return from(null, value, encodingOrOffset, length);
  };
  if (Buffer2.TYPED_ARRAY_SUPPORT) {
    Buffer2.prototype.__proto__ = Uint8Array.prototype;
    Buffer2.__proto__ = Uint8Array;
    if (typeof Symbol !== "undefined" && Symbol.species && Buffer2[Symbol.species] === Buffer2) ;
  }
  function assertSize(size) {
    if (typeof size !== "number") {
      throw new TypeError('"size" argument must be a number');
    } else if (size < 0) {
      throw new RangeError('"size" argument must not be negative');
    }
  }
  function alloc(that, size, fill2, encoding) {
    assertSize(size);
    if (size <= 0) {
      return createBuffer(that, size);
    }
    if (fill2 !== void 0) {
      return typeof encoding === "string" ? createBuffer(that, size).fill(fill2, encoding) : createBuffer(that, size).fill(fill2);
    }
    return createBuffer(that, size);
  }
  Buffer2.alloc = function(size, fill2, encoding) {
    return alloc(null, size, fill2, encoding);
  };
  function allocUnsafe(that, size) {
    assertSize(size);
    that = createBuffer(that, size < 0 ? 0 : checked(size) | 0);
    if (!Buffer2.TYPED_ARRAY_SUPPORT) {
      for (var i2 = 0; i2 < size; ++i2) {
        that[i2] = 0;
      }
    }
    return that;
  }
  Buffer2.allocUnsafe = function(size) {
    return allocUnsafe(null, size);
  };
  Buffer2.allocUnsafeSlow = function(size) {
    return allocUnsafe(null, size);
  };
  function fromString(that, string, encoding) {
    if (typeof encoding !== "string" || encoding === "") {
      encoding = "utf8";
    }
    if (!Buffer2.isEncoding(encoding)) {
      throw new TypeError('"encoding" must be a valid string encoding');
    }
    var length = byteLength(string, encoding) | 0;
    that = createBuffer(that, length);
    var actual = that.write(string, encoding);
    if (actual !== length) {
      that = that.slice(0, actual);
    }
    return that;
  }
  function fromArrayLike(that, array) {
    var length = array.length < 0 ? 0 : checked(array.length) | 0;
    that = createBuffer(that, length);
    for (var i2 = 0; i2 < length; i2 += 1) {
      that[i2] = array[i2] & 255;
    }
    return that;
  }
  function fromArrayBuffer(that, array, byteOffset, length) {
    array.byteLength;
    if (byteOffset < 0 || array.byteLength < byteOffset) {
      throw new RangeError("'offset' is out of bounds");
    }
    if (array.byteLength < byteOffset + (length || 0)) {
      throw new RangeError("'length' is out of bounds");
    }
    if (byteOffset === void 0 && length === void 0) {
      array = new Uint8Array(array);
    } else if (length === void 0) {
      array = new Uint8Array(array, byteOffset);
    } else {
      array = new Uint8Array(array, byteOffset, length);
    }
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      that = array;
      that.__proto__ = Buffer2.prototype;
    } else {
      that = fromArrayLike(that, array);
    }
    return that;
  }
  function fromObject(that, obj) {
    if (internalIsBuffer(obj)) {
      var len = checked(obj.length) | 0;
      that = createBuffer(that, len);
      if (that.length === 0) {
        return that;
      }
      obj.copy(that, 0, 0, len);
      return that;
    }
    if (obj) {
      if (typeof ArrayBuffer !== "undefined" && obj.buffer instanceof ArrayBuffer || "length" in obj) {
        if (typeof obj.length !== "number" || isnan(obj.length)) {
          return createBuffer(that, 0);
        }
        return fromArrayLike(that, obj);
      }
      if (obj.type === "Buffer" && isArray(obj.data)) {
        return fromArrayLike(that, obj.data);
      }
    }
    throw new TypeError("First argument must be a string, Buffer, ArrayBuffer, Array, or array-like object.");
  }
  function checked(length) {
    if (length >= kMaxLength()) {
      throw new RangeError("Attempt to allocate Buffer larger than maximum size: 0x" + kMaxLength().toString(16) + " bytes");
    }
    return length | 0;
  }
  Buffer2.isBuffer = isBuffer;
  function internalIsBuffer(b) {
    return !!(b != null && b._isBuffer);
  }
  Buffer2.compare = function compare(a, b) {
    if (!internalIsBuffer(a) || !internalIsBuffer(b)) {
      throw new TypeError("Arguments must be Buffers");
    }
    if (a === b) return 0;
    var x2 = a.length;
    var y = b.length;
    for (var i2 = 0, len = Math.min(x2, y); i2 < len; ++i2) {
      if (a[i2] !== b[i2]) {
        x2 = a[i2];
        y = b[i2];
        break;
      }
    }
    if (x2 < y) return -1;
    if (y < x2) return 1;
    return 0;
  };
  Buffer2.isEncoding = function isEncoding(encoding) {
    switch (String(encoding).toLowerCase()) {
      case "hex":
      case "utf8":
      case "utf-8":
      case "ascii":
      case "latin1":
      case "binary":
      case "base64":
      case "ucs2":
      case "ucs-2":
      case "utf16le":
      case "utf-16le":
        return true;
      default:
        return false;
    }
  };
  Buffer2.concat = function concat(list2, length) {
    if (!isArray(list2)) {
      throw new TypeError('"list" argument must be an Array of Buffers');
    }
    if (list2.length === 0) {
      return Buffer2.alloc(0);
    }
    var i2;
    if (length === void 0) {
      length = 0;
      for (i2 = 0; i2 < list2.length; ++i2) {
        length += list2[i2].length;
      }
    }
    var buffer = Buffer2.allocUnsafe(length);
    var pos = 0;
    for (i2 = 0; i2 < list2.length; ++i2) {
      var buf = list2[i2];
      if (!internalIsBuffer(buf)) {
        throw new TypeError('"list" argument must be an Array of Buffers');
      }
      buf.copy(buffer, pos);
      pos += buf.length;
    }
    return buffer;
  };
  function byteLength(string, encoding) {
    if (internalIsBuffer(string)) {
      return string.length;
    }
    if (typeof ArrayBuffer !== "undefined" && typeof ArrayBuffer.isView === "function" && (ArrayBuffer.isView(string) || string instanceof ArrayBuffer)) {
      return string.byteLength;
    }
    if (typeof string !== "string") {
      string = "" + string;
    }
    var len = string.length;
    if (len === 0) return 0;
    var loweredCase = false;
    for (; ; ) {
      switch (encoding) {
        case "ascii":
        case "latin1":
        case "binary":
          return len;
        case "utf8":
        case "utf-8":
        case void 0:
          return utf8ToBytes(string).length;
        case "ucs2":
        case "ucs-2":
        case "utf16le":
        case "utf-16le":
          return len * 2;
        case "hex":
          return len >>> 1;
        case "base64":
          return base64ToBytes(string).length;
        default:
          if (loweredCase) return utf8ToBytes(string).length;
          encoding = ("" + encoding).toLowerCase();
          loweredCase = true;
      }
    }
  }
  Buffer2.byteLength = byteLength;
  function slowToString(encoding, start, end) {
    var loweredCase = false;
    if (start === void 0 || start < 0) {
      start = 0;
    }
    if (start > this.length) {
      return "";
    }
    if (end === void 0 || end > this.length) {
      end = this.length;
    }
    if (end <= 0) {
      return "";
    }
    end >>>= 0;
    start >>>= 0;
    if (end <= start) {
      return "";
    }
    if (!encoding) encoding = "utf8";
    while (true) {
      switch (encoding) {
        case "hex":
          return hexSlice(this, start, end);
        case "utf8":
        case "utf-8":
          return utf8Slice(this, start, end);
        case "ascii":
          return asciiSlice(this, start, end);
        case "latin1":
        case "binary":
          return latin1Slice(this, start, end);
        case "base64":
          return base64Slice(this, start, end);
        case "ucs2":
        case "ucs-2":
        case "utf16le":
        case "utf-16le":
          return utf16leSlice(this, start, end);
        default:
          if (loweredCase) throw new TypeError("Unknown encoding: " + encoding);
          encoding = (encoding + "").toLowerCase();
          loweredCase = true;
      }
    }
  }
  Buffer2.prototype._isBuffer = true;
  function swap(b, n, m) {
    var i2 = b[n];
    b[n] = b[m];
    b[m] = i2;
  }
  Buffer2.prototype.swap16 = function swap16() {
    var len = this.length;
    if (len % 2 !== 0) {
      throw new RangeError("Buffer size must be a multiple of 16-bits");
    }
    for (var i2 = 0; i2 < len; i2 += 2) {
      swap(this, i2, i2 + 1);
    }
    return this;
  };
  Buffer2.prototype.swap32 = function swap32() {
    var len = this.length;
    if (len % 4 !== 0) {
      throw new RangeError("Buffer size must be a multiple of 32-bits");
    }
    for (var i2 = 0; i2 < len; i2 += 4) {
      swap(this, i2, i2 + 3);
      swap(this, i2 + 1, i2 + 2);
    }
    return this;
  };
  Buffer2.prototype.swap64 = function swap64() {
    var len = this.length;
    if (len % 8 !== 0) {
      throw new RangeError("Buffer size must be a multiple of 64-bits");
    }
    for (var i2 = 0; i2 < len; i2 += 8) {
      swap(this, i2, i2 + 7);
      swap(this, i2 + 1, i2 + 6);
      swap(this, i2 + 2, i2 + 5);
      swap(this, i2 + 3, i2 + 4);
    }
    return this;
  };
  Buffer2.prototype.toString = function toString2() {
    var length = this.length | 0;
    if (length === 0) return "";
    if (arguments.length === 0) return utf8Slice(this, 0, length);
    return slowToString.apply(this, arguments);
  };
  Buffer2.prototype.equals = function equals(b) {
    if (!internalIsBuffer(b)) throw new TypeError("Argument must be a Buffer");
    if (this === b) return true;
    return Buffer2.compare(this, b) === 0;
  };
  Buffer2.prototype.inspect = function inspect() {
    var str = "";
    var max2 = INSPECT_MAX_BYTES;
    if (this.length > 0) {
      str = this.toString("hex", 0, max2).match(/.{2}/g).join(" ");
      if (this.length > max2) str += " ... ";
    }
    return "<Buffer " + str + ">";
  };
  Buffer2.prototype.compare = function compare2(target, start, end, thisStart, thisEnd) {
    if (!internalIsBuffer(target)) {
      throw new TypeError("Argument must be a Buffer");
    }
    if (start === void 0) {
      start = 0;
    }
    if (end === void 0) {
      end = target ? target.length : 0;
    }
    if (thisStart === void 0) {
      thisStart = 0;
    }
    if (thisEnd === void 0) {
      thisEnd = this.length;
    }
    if (start < 0 || end > target.length || thisStart < 0 || thisEnd > this.length) {
      throw new RangeError("out of range index");
    }
    if (thisStart >= thisEnd && start >= end) {
      return 0;
    }
    if (thisStart >= thisEnd) {
      return -1;
    }
    if (start >= end) {
      return 1;
    }
    start >>>= 0;
    end >>>= 0;
    thisStart >>>= 0;
    thisEnd >>>= 0;
    if (this === target) return 0;
    var x2 = thisEnd - thisStart;
    var y = end - start;
    var len = Math.min(x2, y);
    var thisCopy = this.slice(thisStart, thisEnd);
    var targetCopy = target.slice(start, end);
    for (var i2 = 0; i2 < len; ++i2) {
      if (thisCopy[i2] !== targetCopy[i2]) {
        x2 = thisCopy[i2];
        y = targetCopy[i2];
        break;
      }
    }
    if (x2 < y) return -1;
    if (y < x2) return 1;
    return 0;
  };
  function bidirectionalIndexOf(buffer, val, byteOffset, encoding, dir) {
    if (buffer.length === 0) return -1;
    if (typeof byteOffset === "string") {
      encoding = byteOffset;
      byteOffset = 0;
    } else if (byteOffset > 2147483647) {
      byteOffset = 2147483647;
    } else if (byteOffset < -2147483648) {
      byteOffset = -2147483648;
    }
    byteOffset = +byteOffset;
    if (isNaN(byteOffset)) {
      byteOffset = dir ? 0 : buffer.length - 1;
    }
    if (byteOffset < 0) byteOffset = buffer.length + byteOffset;
    if (byteOffset >= buffer.length) {
      if (dir) return -1;
      else byteOffset = buffer.length - 1;
    } else if (byteOffset < 0) {
      if (dir) byteOffset = 0;
      else return -1;
    }
    if (typeof val === "string") {
      val = Buffer2.from(val, encoding);
    }
    if (internalIsBuffer(val)) {
      if (val.length === 0) {
        return -1;
      }
      return arrayIndexOf(buffer, val, byteOffset, encoding, dir);
    } else if (typeof val === "number") {
      val = val & 255;
      if (Buffer2.TYPED_ARRAY_SUPPORT && typeof Uint8Array.prototype.indexOf === "function") {
        if (dir) {
          return Uint8Array.prototype.indexOf.call(buffer, val, byteOffset);
        } else {
          return Uint8Array.prototype.lastIndexOf.call(buffer, val, byteOffset);
        }
      }
      return arrayIndexOf(buffer, [val], byteOffset, encoding, dir);
    }
    throw new TypeError("val must be string, number or Buffer");
  }
  function arrayIndexOf(arr4, val, byteOffset, encoding, dir) {
    var indexSize = 1;
    var arrLength = arr4.length;
    var valLength = val.length;
    if (encoding !== void 0) {
      encoding = String(encoding).toLowerCase();
      if (encoding === "ucs2" || encoding === "ucs-2" || encoding === "utf16le" || encoding === "utf-16le") {
        if (arr4.length < 2 || val.length < 2) {
          return -1;
        }
        indexSize = 2;
        arrLength /= 2;
        valLength /= 2;
        byteOffset /= 2;
      }
    }
    function read2(buf, i3) {
      if (indexSize === 1) {
        return buf[i3];
      } else {
        return buf.readUInt16BE(i3 * indexSize);
      }
    }
    var i2;
    if (dir) {
      var foundIndex = -1;
      for (i2 = byteOffset; i2 < arrLength; i2++) {
        if (read2(arr4, i2) === read2(val, foundIndex === -1 ? 0 : i2 - foundIndex)) {
          if (foundIndex === -1) foundIndex = i2;
          if (i2 - foundIndex + 1 === valLength) return foundIndex * indexSize;
        } else {
          if (foundIndex !== -1) i2 -= i2 - foundIndex;
          foundIndex = -1;
        }
      }
    } else {
      if (byteOffset + valLength > arrLength) byteOffset = arrLength - valLength;
      for (i2 = byteOffset; i2 >= 0; i2--) {
        var found = true;
        for (var j = 0; j < valLength; j++) {
          if (read2(arr4, i2 + j) !== read2(val, j)) {
            found = false;
            break;
          }
        }
        if (found) return i2;
      }
    }
    return -1;
  }
  Buffer2.prototype.includes = function includes(val, byteOffset, encoding) {
    return this.indexOf(val, byteOffset, encoding) !== -1;
  };
  Buffer2.prototype.indexOf = function indexOf(val, byteOffset, encoding) {
    return bidirectionalIndexOf(this, val, byteOffset, encoding, true);
  };
  Buffer2.prototype.lastIndexOf = function lastIndexOf(val, byteOffset, encoding) {
    return bidirectionalIndexOf(this, val, byteOffset, encoding, false);
  };
  function hexWrite(buf, string, offset, length) {
    offset = Number(offset) || 0;
    var remaining2 = buf.length - offset;
    if (!length) {
      length = remaining2;
    } else {
      length = Number(length);
      if (length > remaining2) {
        length = remaining2;
      }
    }
    var strLen = string.length;
    if (strLen % 2 !== 0) throw new TypeError("Invalid hex string");
    if (length > strLen / 2) {
      length = strLen / 2;
    }
    for (var i2 = 0; i2 < length; ++i2) {
      var parsed = parseInt(string.substr(i2 * 2, 2), 16);
      if (isNaN(parsed)) return i2;
      buf[offset + i2] = parsed;
    }
    return i2;
  }
  function utf8Write(buf, string, offset, length) {
    return blitBuffer(utf8ToBytes(string, buf.length - offset), buf, offset, length);
  }
  function asciiWrite(buf, string, offset, length) {
    return blitBuffer(asciiToBytes(string), buf, offset, length);
  }
  function latin1Write(buf, string, offset, length) {
    return asciiWrite(buf, string, offset, length);
  }
  function base64Write(buf, string, offset, length) {
    return blitBuffer(base64ToBytes(string), buf, offset, length);
  }
  function ucs2Write(buf, string, offset, length) {
    return blitBuffer(utf16leToBytes(string, buf.length - offset), buf, offset, length);
  }
  Buffer2.prototype.write = function write2(string, offset, length, encoding) {
    if (offset === void 0) {
      encoding = "utf8";
      length = this.length;
      offset = 0;
    } else if (length === void 0 && typeof offset === "string") {
      encoding = offset;
      length = this.length;
      offset = 0;
    } else if (isFinite(offset)) {
      offset = offset | 0;
      if (isFinite(length)) {
        length = length | 0;
        if (encoding === void 0) encoding = "utf8";
      } else {
        encoding = length;
        length = void 0;
      }
    } else {
      throw new Error(
        "Buffer.write(string, encoding, offset[, length]) is no longer supported"
      );
    }
    var remaining2 = this.length - offset;
    if (length === void 0 || length > remaining2) length = remaining2;
    if (string.length > 0 && (length < 0 || offset < 0) || offset > this.length) {
      throw new RangeError("Attempt to write outside buffer bounds");
    }
    if (!encoding) encoding = "utf8";
    var loweredCase = false;
    for (; ; ) {
      switch (encoding) {
        case "hex":
          return hexWrite(this, string, offset, length);
        case "utf8":
        case "utf-8":
          return utf8Write(this, string, offset, length);
        case "ascii":
          return asciiWrite(this, string, offset, length);
        case "latin1":
        case "binary":
          return latin1Write(this, string, offset, length);
        case "base64":
          return base64Write(this, string, offset, length);
        case "ucs2":
        case "ucs-2":
        case "utf16le":
        case "utf-16le":
          return ucs2Write(this, string, offset, length);
        default:
          if (loweredCase) throw new TypeError("Unknown encoding: " + encoding);
          encoding = ("" + encoding).toLowerCase();
          loweredCase = true;
      }
    }
  };
  Buffer2.prototype.toJSON = function toJSON() {
    return {
      type: "Buffer",
      data: Array.prototype.slice.call(this._arr || this, 0)
    };
  };
  function base64Slice(buf, start, end) {
    if (start === 0 && end === buf.length) {
      return fromByteArray(buf);
    } else {
      return fromByteArray(buf.slice(start, end));
    }
  }
  function utf8Slice(buf, start, end) {
    end = Math.min(buf.length, end);
    var res = [];
    var i2 = start;
    while (i2 < end) {
      var firstByte = buf[i2];
      var codePoint = null;
      var bytesPerSequence = firstByte > 239 ? 4 : firstByte > 223 ? 3 : firstByte > 191 ? 2 : 1;
      if (i2 + bytesPerSequence <= end) {
        var secondByte, thirdByte, fourthByte, tempCodePoint;
        switch (bytesPerSequence) {
          case 1:
            if (firstByte < 128) {
              codePoint = firstByte;
            }
            break;
          case 2:
            secondByte = buf[i2 + 1];
            if ((secondByte & 192) === 128) {
              tempCodePoint = (firstByte & 31) << 6 | secondByte & 63;
              if (tempCodePoint > 127) {
                codePoint = tempCodePoint;
              }
            }
            break;
          case 3:
            secondByte = buf[i2 + 1];
            thirdByte = buf[i2 + 2];
            if ((secondByte & 192) === 128 && (thirdByte & 192) === 128) {
              tempCodePoint = (firstByte & 15) << 12 | (secondByte & 63) << 6 | thirdByte & 63;
              if (tempCodePoint > 2047 && (tempCodePoint < 55296 || tempCodePoint > 57343)) {
                codePoint = tempCodePoint;
              }
            }
            break;
          case 4:
            secondByte = buf[i2 + 1];
            thirdByte = buf[i2 + 2];
            fourthByte = buf[i2 + 3];
            if ((secondByte & 192) === 128 && (thirdByte & 192) === 128 && (fourthByte & 192) === 128) {
              tempCodePoint = (firstByte & 15) << 18 | (secondByte & 63) << 12 | (thirdByte & 63) << 6 | fourthByte & 63;
              if (tempCodePoint > 65535 && tempCodePoint < 1114112) {
                codePoint = tempCodePoint;
              }
            }
        }
      }
      if (codePoint === null) {
        codePoint = 65533;
        bytesPerSequence = 1;
      } else if (codePoint > 65535) {
        codePoint -= 65536;
        res.push(codePoint >>> 10 & 1023 | 55296);
        codePoint = 56320 | codePoint & 1023;
      }
      res.push(codePoint);
      i2 += bytesPerSequence;
    }
    return decodeCodePointsArray(res);
  }
  var MAX_ARGUMENTS_LENGTH = 4096;
  function decodeCodePointsArray(codePoints) {
    var len = codePoints.length;
    if (len <= MAX_ARGUMENTS_LENGTH) {
      return String.fromCharCode.apply(String, codePoints);
    }
    var res = "";
    var i2 = 0;
    while (i2 < len) {
      res += String.fromCharCode.apply(
        String,
        codePoints.slice(i2, i2 += MAX_ARGUMENTS_LENGTH)
      );
    }
    return res;
  }
  function asciiSlice(buf, start, end) {
    var ret = "";
    end = Math.min(buf.length, end);
    for (var i2 = start; i2 < end; ++i2) {
      ret += String.fromCharCode(buf[i2] & 127);
    }
    return ret;
  }
  function latin1Slice(buf, start, end) {
    var ret = "";
    end = Math.min(buf.length, end);
    for (var i2 = start; i2 < end; ++i2) {
      ret += String.fromCharCode(buf[i2]);
    }
    return ret;
  }
  function hexSlice(buf, start, end) {
    var len = buf.length;
    if (!start || start < 0) start = 0;
    if (!end || end < 0 || end > len) end = len;
    var out = "";
    for (var i2 = start; i2 < end; ++i2) {
      out += toHex(buf[i2]);
    }
    return out;
  }
  function utf16leSlice(buf, start, end) {
    var bytes = buf.slice(start, end);
    var res = "";
    for (var i2 = 0; i2 < bytes.length; i2 += 2) {
      res += String.fromCharCode(bytes[i2] + bytes[i2 + 1] * 256);
    }
    return res;
  }
  Buffer2.prototype.slice = function slice(start, end) {
    var len = this.length;
    start = ~~start;
    end = end === void 0 ? len : ~~end;
    if (start < 0) {
      start += len;
      if (start < 0) start = 0;
    } else if (start > len) {
      start = len;
    }
    if (end < 0) {
      end += len;
      if (end < 0) end = 0;
    } else if (end > len) {
      end = len;
    }
    if (end < start) end = start;
    var newBuf;
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      newBuf = this.subarray(start, end);
      newBuf.__proto__ = Buffer2.prototype;
    } else {
      var sliceLen = end - start;
      newBuf = new Buffer2(sliceLen, void 0);
      for (var i2 = 0; i2 < sliceLen; ++i2) {
        newBuf[i2] = this[i2 + start];
      }
    }
    return newBuf;
  };
  function checkOffset(offset, ext, length) {
    if (offset % 1 !== 0 || offset < 0) throw new RangeError("offset is not uint");
    if (offset + ext > length) throw new RangeError("Trying to access beyond buffer length");
  }
  Buffer2.prototype.readUIntLE = function readUIntLE(offset, byteLength2, noAssert) {
    offset = offset | 0;
    byteLength2 = byteLength2 | 0;
    if (!noAssert) checkOffset(offset, byteLength2, this.length);
    var val = this[offset];
    var mul = 1;
    var i2 = 0;
    while (++i2 < byteLength2 && (mul *= 256)) {
      val += this[offset + i2] * mul;
    }
    return val;
  };
  Buffer2.prototype.readUIntBE = function readUIntBE(offset, byteLength2, noAssert) {
    offset = offset | 0;
    byteLength2 = byteLength2 | 0;
    if (!noAssert) {
      checkOffset(offset, byteLength2, this.length);
    }
    var val = this[offset + --byteLength2];
    var mul = 1;
    while (byteLength2 > 0 && (mul *= 256)) {
      val += this[offset + --byteLength2] * mul;
    }
    return val;
  };
  Buffer2.prototype.readUInt8 = function readUInt8(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 1, this.length);
    return this[offset];
  };
  Buffer2.prototype.readUInt16LE = function readUInt16LE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 2, this.length);
    return this[offset] | this[offset + 1] << 8;
  };
  Buffer2.prototype.readUInt16BE = function readUInt16BE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 2, this.length);
    return this[offset] << 8 | this[offset + 1];
  };
  Buffer2.prototype.readUInt32LE = function readUInt32LE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 4, this.length);
    return (this[offset] | this[offset + 1] << 8 | this[offset + 2] << 16) + this[offset + 3] * 16777216;
  };
  Buffer2.prototype.readUInt32BE = function readUInt32BE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 4, this.length);
    return this[offset] * 16777216 + (this[offset + 1] << 16 | this[offset + 2] << 8 | this[offset + 3]);
  };
  Buffer2.prototype.readIntLE = function readIntLE(offset, byteLength2, noAssert) {
    offset = offset | 0;
    byteLength2 = byteLength2 | 0;
    if (!noAssert) checkOffset(offset, byteLength2, this.length);
    var val = this[offset];
    var mul = 1;
    var i2 = 0;
    while (++i2 < byteLength2 && (mul *= 256)) {
      val += this[offset + i2] * mul;
    }
    mul *= 128;
    if (val >= mul) val -= Math.pow(2, 8 * byteLength2);
    return val;
  };
  Buffer2.prototype.readIntBE = function readIntBE(offset, byteLength2, noAssert) {
    offset = offset | 0;
    byteLength2 = byteLength2 | 0;
    if (!noAssert) checkOffset(offset, byteLength2, this.length);
    var i2 = byteLength2;
    var mul = 1;
    var val = this[offset + --i2];
    while (i2 > 0 && (mul *= 256)) {
      val += this[offset + --i2] * mul;
    }
    mul *= 128;
    if (val >= mul) val -= Math.pow(2, 8 * byteLength2);
    return val;
  };
  Buffer2.prototype.readInt8 = function readInt8(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 1, this.length);
    if (!(this[offset] & 128)) return this[offset];
    return (255 - this[offset] + 1) * -1;
  };
  Buffer2.prototype.readInt16LE = function readInt16LE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 2, this.length);
    var val = this[offset] | this[offset + 1] << 8;
    return val & 32768 ? val | 4294901760 : val;
  };
  Buffer2.prototype.readInt16BE = function readInt16BE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 2, this.length);
    var val = this[offset + 1] | this[offset] << 8;
    return val & 32768 ? val | 4294901760 : val;
  };
  Buffer2.prototype.readInt32LE = function readInt32LE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 4, this.length);
    return this[offset] | this[offset + 1] << 8 | this[offset + 2] << 16 | this[offset + 3] << 24;
  };
  Buffer2.prototype.readInt32BE = function readInt32BE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 4, this.length);
    return this[offset] << 24 | this[offset + 1] << 16 | this[offset + 2] << 8 | this[offset + 3];
  };
  Buffer2.prototype.readFloatLE = function readFloatLE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 4, this.length);
    return read(this, offset, true, 23, 4);
  };
  Buffer2.prototype.readFloatBE = function readFloatBE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 4, this.length);
    return read(this, offset, false, 23, 4);
  };
  Buffer2.prototype.readDoubleLE = function readDoubleLE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 8, this.length);
    return read(this, offset, true, 52, 8);
  };
  Buffer2.prototype.readDoubleBE = function readDoubleBE(offset, noAssert) {
    if (!noAssert) checkOffset(offset, 8, this.length);
    return read(this, offset, false, 52, 8);
  };
  function checkInt(buf, value, offset, ext, max2, min) {
    if (!internalIsBuffer(buf)) throw new TypeError('"buffer" argument must be a Buffer instance');
    if (value > max2 || value < min) throw new RangeError('"value" argument is out of bounds');
    if (offset + ext > buf.length) throw new RangeError("Index out of range");
  }
  Buffer2.prototype.writeUIntLE = function writeUIntLE(value, offset, byteLength2, noAssert) {
    value = +value;
    offset = offset | 0;
    byteLength2 = byteLength2 | 0;
    if (!noAssert) {
      var maxBytes = Math.pow(2, 8 * byteLength2) - 1;
      checkInt(this, value, offset, byteLength2, maxBytes, 0);
    }
    var mul = 1;
    var i2 = 0;
    this[offset] = value & 255;
    while (++i2 < byteLength2 && (mul *= 256)) {
      this[offset + i2] = value / mul & 255;
    }
    return offset + byteLength2;
  };
  Buffer2.prototype.writeUIntBE = function writeUIntBE(value, offset, byteLength2, noAssert) {
    value = +value;
    offset = offset | 0;
    byteLength2 = byteLength2 | 0;
    if (!noAssert) {
      var maxBytes = Math.pow(2, 8 * byteLength2) - 1;
      checkInt(this, value, offset, byteLength2, maxBytes, 0);
    }
    var i2 = byteLength2 - 1;
    var mul = 1;
    this[offset + i2] = value & 255;
    while (--i2 >= 0 && (mul *= 256)) {
      this[offset + i2] = value / mul & 255;
    }
    return offset + byteLength2;
  };
  Buffer2.prototype.writeUInt8 = function writeUInt8(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 1, 255, 0);
    if (!Buffer2.TYPED_ARRAY_SUPPORT) value = Math.floor(value);
    this[offset] = value & 255;
    return offset + 1;
  };
  function objectWriteUInt16(buf, value, offset, littleEndian) {
    if (value < 0) value = 65535 + value + 1;
    for (var i2 = 0, j = Math.min(buf.length - offset, 2); i2 < j; ++i2) {
      buf[offset + i2] = (value & 255 << 8 * (littleEndian ? i2 : 1 - i2)) >>> (littleEndian ? i2 : 1 - i2) * 8;
    }
  }
  Buffer2.prototype.writeUInt16LE = function writeUInt16LE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 2, 65535, 0);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value & 255;
      this[offset + 1] = value >>> 8;
    } else {
      objectWriteUInt16(this, value, offset, true);
    }
    return offset + 2;
  };
  Buffer2.prototype.writeUInt16BE = function writeUInt16BE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 2, 65535, 0);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value >>> 8;
      this[offset + 1] = value & 255;
    } else {
      objectWriteUInt16(this, value, offset, false);
    }
    return offset + 2;
  };
  function objectWriteUInt32(buf, value, offset, littleEndian) {
    if (value < 0) value = 4294967295 + value + 1;
    for (var i2 = 0, j = Math.min(buf.length - offset, 4); i2 < j; ++i2) {
      buf[offset + i2] = value >>> (littleEndian ? i2 : 3 - i2) * 8 & 255;
    }
  }
  Buffer2.prototype.writeUInt32LE = function writeUInt32LE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 4, 4294967295, 0);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset + 3] = value >>> 24;
      this[offset + 2] = value >>> 16;
      this[offset + 1] = value >>> 8;
      this[offset] = value & 255;
    } else {
      objectWriteUInt32(this, value, offset, true);
    }
    return offset + 4;
  };
  Buffer2.prototype.writeUInt32BE = function writeUInt32BE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 4, 4294967295, 0);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value >>> 24;
      this[offset + 1] = value >>> 16;
      this[offset + 2] = value >>> 8;
      this[offset + 3] = value & 255;
    } else {
      objectWriteUInt32(this, value, offset, false);
    }
    return offset + 4;
  };
  Buffer2.prototype.writeIntLE = function writeIntLE(value, offset, byteLength2, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) {
      var limit2 = Math.pow(2, 8 * byteLength2 - 1);
      checkInt(this, value, offset, byteLength2, limit2 - 1, -limit2);
    }
    var i2 = 0;
    var mul = 1;
    var sub = 0;
    this[offset] = value & 255;
    while (++i2 < byteLength2 && (mul *= 256)) {
      if (value < 0 && sub === 0 && this[offset + i2 - 1] !== 0) {
        sub = 1;
      }
      this[offset + i2] = (value / mul >> 0) - sub & 255;
    }
    return offset + byteLength2;
  };
  Buffer2.prototype.writeIntBE = function writeIntBE(value, offset, byteLength2, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) {
      var limit2 = Math.pow(2, 8 * byteLength2 - 1);
      checkInt(this, value, offset, byteLength2, limit2 - 1, -limit2);
    }
    var i2 = byteLength2 - 1;
    var mul = 1;
    var sub = 0;
    this[offset + i2] = value & 255;
    while (--i2 >= 0 && (mul *= 256)) {
      if (value < 0 && sub === 0 && this[offset + i2 + 1] !== 0) {
        sub = 1;
      }
      this[offset + i2] = (value / mul >> 0) - sub & 255;
    }
    return offset + byteLength2;
  };
  Buffer2.prototype.writeInt8 = function writeInt8(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 1, 127, -128);
    if (!Buffer2.TYPED_ARRAY_SUPPORT) value = Math.floor(value);
    if (value < 0) value = 255 + value + 1;
    this[offset] = value & 255;
    return offset + 1;
  };
  Buffer2.prototype.writeInt16LE = function writeInt16LE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 2, 32767, -32768);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value & 255;
      this[offset + 1] = value >>> 8;
    } else {
      objectWriteUInt16(this, value, offset, true);
    }
    return offset + 2;
  };
  Buffer2.prototype.writeInt16BE = function writeInt16BE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 2, 32767, -32768);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value >>> 8;
      this[offset + 1] = value & 255;
    } else {
      objectWriteUInt16(this, value, offset, false);
    }
    return offset + 2;
  };
  Buffer2.prototype.writeInt32LE = function writeInt32LE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 4, 2147483647, -2147483648);
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value & 255;
      this[offset + 1] = value >>> 8;
      this[offset + 2] = value >>> 16;
      this[offset + 3] = value >>> 24;
    } else {
      objectWriteUInt32(this, value, offset, true);
    }
    return offset + 4;
  };
  Buffer2.prototype.writeInt32BE = function writeInt32BE(value, offset, noAssert) {
    value = +value;
    offset = offset | 0;
    if (!noAssert) checkInt(this, value, offset, 4, 2147483647, -2147483648);
    if (value < 0) value = 4294967295 + value + 1;
    if (Buffer2.TYPED_ARRAY_SUPPORT) {
      this[offset] = value >>> 24;
      this[offset + 1] = value >>> 16;
      this[offset + 2] = value >>> 8;
      this[offset + 3] = value & 255;
    } else {
      objectWriteUInt32(this, value, offset, false);
    }
    return offset + 4;
  };
  function checkIEEE754(buf, value, offset, ext, max2, min) {
    if (offset + ext > buf.length) throw new RangeError("Index out of range");
    if (offset < 0) throw new RangeError("Index out of range");
  }
  function writeFloat(buf, value, offset, littleEndian, noAssert) {
    if (!noAssert) {
      checkIEEE754(buf, value, offset, 4);
    }
    write(buf, value, offset, littleEndian, 23, 4);
    return offset + 4;
  }
  Buffer2.prototype.writeFloatLE = function writeFloatLE(value, offset, noAssert) {
    return writeFloat(this, value, offset, true, noAssert);
  };
  Buffer2.prototype.writeFloatBE = function writeFloatBE(value, offset, noAssert) {
    return writeFloat(this, value, offset, false, noAssert);
  };
  function writeDouble(buf, value, offset, littleEndian, noAssert) {
    if (!noAssert) {
      checkIEEE754(buf, value, offset, 8);
    }
    write(buf, value, offset, littleEndian, 52, 8);
    return offset + 8;
  }
  Buffer2.prototype.writeDoubleLE = function writeDoubleLE(value, offset, noAssert) {
    return writeDouble(this, value, offset, true, noAssert);
  };
  Buffer2.prototype.writeDoubleBE = function writeDoubleBE(value, offset, noAssert) {
    return writeDouble(this, value, offset, false, noAssert);
  };
  Buffer2.prototype.copy = function copy(target, targetStart, start, end) {
    if (!start) start = 0;
    if (!end && end !== 0) end = this.length;
    if (targetStart >= target.length) targetStart = target.length;
    if (!targetStart) targetStart = 0;
    if (end > 0 && end < start) end = start;
    if (end === start) return 0;
    if (target.length === 0 || this.length === 0) return 0;
    if (targetStart < 0) {
      throw new RangeError("targetStart out of bounds");
    }
    if (start < 0 || start >= this.length) throw new RangeError("sourceStart out of bounds");
    if (end < 0) throw new RangeError("sourceEnd out of bounds");
    if (end > this.length) end = this.length;
    if (target.length - targetStart < end - start) {
      end = target.length - targetStart + start;
    }
    var len = end - start;
    var i2;
    if (this === target && start < targetStart && targetStart < end) {
      for (i2 = len - 1; i2 >= 0; --i2) {
        target[i2 + targetStart] = this[i2 + start];
      }
    } else if (len < 1e3 || !Buffer2.TYPED_ARRAY_SUPPORT) {
      for (i2 = 0; i2 < len; ++i2) {
        target[i2 + targetStart] = this[i2 + start];
      }
    } else {
      Uint8Array.prototype.set.call(
        target,
        this.subarray(start, start + len),
        targetStart
      );
    }
    return len;
  };
  Buffer2.prototype.fill = function fill(val, start, end, encoding) {
    if (typeof val === "string") {
      if (typeof start === "string") {
        encoding = start;
        start = 0;
        end = this.length;
      } else if (typeof end === "string") {
        encoding = end;
        end = this.length;
      }
      if (val.length === 1) {
        var code = val.charCodeAt(0);
        if (code < 256) {
          val = code;
        }
      }
      if (encoding !== void 0 && typeof encoding !== "string") {
        throw new TypeError("encoding must be a string");
      }
      if (typeof encoding === "string" && !Buffer2.isEncoding(encoding)) {
        throw new TypeError("Unknown encoding: " + encoding);
      }
    } else if (typeof val === "number") {
      val = val & 255;
    }
    if (start < 0 || this.length < start || this.length < end) {
      throw new RangeError("Out of range index");
    }
    if (end <= start) {
      return this;
    }
    start = start >>> 0;
    end = end === void 0 ? this.length : end >>> 0;
    if (!val) val = 0;
    var i2;
    if (typeof val === "number") {
      for (i2 = start; i2 < end; ++i2) {
        this[i2] = val;
      }
    } else {
      var bytes = internalIsBuffer(val) ? val : utf8ToBytes(new Buffer2(val, encoding).toString());
      var len = bytes.length;
      for (i2 = 0; i2 < end - start; ++i2) {
        this[i2 + start] = bytes[i2 % len];
      }
    }
    return this;
  };
  var INVALID_BASE64_RE = /[^+\/0-9A-Za-z-_]/g;
  function base64clean(str) {
    str = stringtrim(str).replace(INVALID_BASE64_RE, "");
    if (str.length < 2) return "";
    while (str.length % 4 !== 0) {
      str = str + "=";
    }
    return str;
  }
  function stringtrim(str) {
    if (str.trim) return str.trim();
    return str.replace(/^\s+|\s+$/g, "");
  }
  function toHex(n) {
    if (n < 16) return "0" + n.toString(16);
    return n.toString(16);
  }
  function utf8ToBytes(string, units) {
    units = units || Infinity;
    var codePoint;
    var length = string.length;
    var leadSurrogate = null;
    var bytes = [];
    for (var i2 = 0; i2 < length; ++i2) {
      codePoint = string.charCodeAt(i2);
      if (codePoint > 55295 && codePoint < 57344) {
        if (!leadSurrogate) {
          if (codePoint > 56319) {
            if ((units -= 3) > -1) bytes.push(239, 191, 189);
            continue;
          } else if (i2 + 1 === length) {
            if ((units -= 3) > -1) bytes.push(239, 191, 189);
            continue;
          }
          leadSurrogate = codePoint;
          continue;
        }
        if (codePoint < 56320) {
          if ((units -= 3) > -1) bytes.push(239, 191, 189);
          leadSurrogate = codePoint;
          continue;
        }
        codePoint = (leadSurrogate - 55296 << 10 | codePoint - 56320) + 65536;
      } else if (leadSurrogate) {
        if ((units -= 3) > -1) bytes.push(239, 191, 189);
      }
      leadSurrogate = null;
      if (codePoint < 128) {
        if ((units -= 1) < 0) break;
        bytes.push(codePoint);
      } else if (codePoint < 2048) {
        if ((units -= 2) < 0) break;
        bytes.push(
          codePoint >> 6 | 192,
          codePoint & 63 | 128
        );
      } else if (codePoint < 65536) {
        if ((units -= 3) < 0) break;
        bytes.push(
          codePoint >> 12 | 224,
          codePoint >> 6 & 63 | 128,
          codePoint & 63 | 128
        );
      } else if (codePoint < 1114112) {
        if ((units -= 4) < 0) break;
        bytes.push(
          codePoint >> 18 | 240,
          codePoint >> 12 & 63 | 128,
          codePoint >> 6 & 63 | 128,
          codePoint & 63 | 128
        );
      } else {
        throw new Error("Invalid code point");
      }
    }
    return bytes;
  }
  function asciiToBytes(str) {
    var byteArray = [];
    for (var i2 = 0; i2 < str.length; ++i2) {
      byteArray.push(str.charCodeAt(i2) & 255);
    }
    return byteArray;
  }
  function utf16leToBytes(str, units) {
    var c, hi, lo;
    var byteArray = [];
    for (var i2 = 0; i2 < str.length; ++i2) {
      if ((units -= 2) < 0) break;
      c = str.charCodeAt(i2);
      hi = c >> 8;
      lo = c % 256;
      byteArray.push(lo);
      byteArray.push(hi);
    }
    return byteArray;
  }
  function base64ToBytes(str) {
    return toByteArray(base64clean(str));
  }
  function blitBuffer(src, dst, offset, length) {
    for (var i2 = 0; i2 < length; ++i2) {
      if (i2 + offset >= dst.length || i2 >= src.length) break;
      dst[i2 + offset] = src[i2];
    }
    return i2;
  }
  function isnan(val) {
    return val !== val;
  }
  function isBuffer(obj) {
    return obj != null && (!!obj._isBuffer || isFastBuffer(obj) || isSlowBuffer(obj));
  }
  function isFastBuffer(obj) {
    return !!obj.constructor && typeof obj.constructor.isBuffer === "function" && obj.constructor.isBuffer(obj);
  }
  function isSlowBuffer(obj) {
    return typeof obj.readFloatLE === "function" && typeof obj.slice === "function" && isFastBuffer(obj.slice(0, 0));
  }
  var CsvError = class _CsvError extends Error {
    constructor(code, message, options, ...contexts) {
      if (Array.isArray(message)) message = message.join(" ").trim();
      super(message);
      if (Error.captureStackTrace !== void 0) {
        Error.captureStackTrace(this, _CsvError);
      }
      this.code = code;
      for (const context of contexts) {
        for (const key in context) {
          const value = context[key];
          this[key] = isBuffer(value) ? value.toString(options.encoding) : value == null ? value : JSON.parse(JSON.stringify(value));
        }
      }
    }
  };
  var is_object = function(obj) {
    return typeof obj === "object" && obj !== null && !Array.isArray(obj);
  };
  var normalize_columns_array = function(columns) {
    const normalizedColumns = [];
    for (let i2 = 0, l = columns.length; i2 < l; i2++) {
      const column = columns[i2];
      if (column === void 0 || column === null || column === false) {
        normalizedColumns[i2] = { disabled: true };
      } else if (typeof column === "string") {
        normalizedColumns[i2] = { name: column };
      } else if (is_object(column)) {
        if (typeof column.name !== "string") {
          throw new CsvError("CSV_OPTION_COLUMNS_MISSING_NAME", [
            "Option columns missing name:",
            `property "name" is required at position ${i2}`,
            "when column is an object literal"
          ]);
        }
        normalizedColumns[i2] = column;
      } else {
        throw new CsvError("CSV_INVALID_COLUMN_DEFINITION", [
          "Invalid column definition:",
          "expect a string or a literal object,",
          `got ${JSON.stringify(column)} at position ${i2}`
        ]);
      }
    }
    return normalizedColumns;
  };
  var ResizeableBuffer = class {
    constructor(size = 100) {
      this.size = size;
      this.length = 0;
      this.buf = Buffer2.allocUnsafe(size);
    }
    prepend(val) {
      if (isBuffer(val)) {
        const length = this.length + val.length;
        if (length >= this.size) {
          this.resize();
          if (length >= this.size) {
            throw Error("INVALID_BUFFER_STATE");
          }
        }
        const buf = this.buf;
        this.buf = Buffer2.allocUnsafe(this.size);
        val.copy(this.buf, 0);
        buf.copy(this.buf, val.length);
        this.length += val.length;
      } else {
        const length = this.length++;
        if (length === this.size) {
          this.resize();
        }
        const buf = this.clone();
        this.buf[0] = val;
        buf.copy(this.buf, 1, 0, length);
      }
    }
    append(val) {
      const length = this.length++;
      if (length === this.size) {
        this.resize();
      }
      this.buf[length] = val;
    }
    clone() {
      return Buffer2.from(this.buf.slice(0, this.length));
    }
    resize() {
      const length = this.length;
      this.size = this.size * 2;
      const buf = Buffer2.allocUnsafe(this.size);
      this.buf.copy(buf, 0, 0, length);
      this.buf = buf;
    }
    toString(encoding) {
      if (encoding) {
        return this.buf.slice(0, this.length).toString(encoding);
      } else {
        return Uint8Array.prototype.slice.call(this.buf.slice(0, this.length));
      }
    }
    toJSON() {
      return this.toString("utf8");
    }
    reset() {
      this.length = 0;
    }
  };
  var np = 12;
  var cr$1 = 13;
  var nl$1 = 10;
  var space = 32;
  var tab = 9;
  var init_state = function(options) {
    return {
      bomSkipped: false,
      bufBytesStart: 0,
      castField: options.cast_function,
      commenting: false,
      // Current error encountered by a record
      error: void 0,
      enabled: options.from_line === 1,
      escaping: false,
      escapeIsQuote: isBuffer(options.escape) && isBuffer(options.quote) && Buffer2.compare(options.escape, options.quote) === 0,
      // columns can be `false`, `true`, `Array`
      expectedRecordLength: Array.isArray(options.columns) ? options.columns.length : void 0,
      field: new ResizeableBuffer(20),
      firstLineToHeaders: options.cast_first_line_to_header,
      needMoreDataSize: Math.max(
        // Skip if the remaining buffer smaller than comment
        options.comment !== null ? options.comment.length : 0,
        ...options.delimiter.map((delimiter) => delimiter.length),
        // Skip if the remaining buffer can be escape sequence
        options.quote !== null ? options.quote.length : 0
      ),
      previousBuf: void 0,
      quoting: false,
      stop: false,
      rawBuffer: new ResizeableBuffer(100),
      record: [],
      recordHasError: false,
      record_length: 0,
      recordDelimiterMaxLength: options.record_delimiter.length === 0 ? 0 : Math.max(...options.record_delimiter.map((v) => v.length)),
      trimChars: [
        Buffer2.from(" ", options.encoding)[0],
        Buffer2.from("	", options.encoding)[0]
      ],
      wasQuoting: false,
      wasRowDelimiter: false,
      timchars: [
        Buffer2.from(Buffer2.from([cr$1], "utf8").toString(), options.encoding),
        Buffer2.from(Buffer2.from([nl$1], "utf8").toString(), options.encoding),
        Buffer2.from(Buffer2.from([np], "utf8").toString(), options.encoding),
        Buffer2.from(Buffer2.from([space], "utf8").toString(), options.encoding),
        Buffer2.from(Buffer2.from([tab], "utf8").toString(), options.encoding)
      ]
    };
  };
  var underscore = function(str) {
    return str.replace(/([A-Z])/g, function(_, match) {
      return "_" + match.toLowerCase();
    });
  };
  var normalize_options = function(opts) {
    const options = {};
    for (const opt in opts) {
      options[underscore(opt)] = opts[opt];
    }
    if (options.encoding === void 0 || options.encoding === true) {
      options.encoding = "utf8";
    } else if (options.encoding === null || options.encoding === false) {
      options.encoding = null;
    } else if (typeof options.encoding !== "string" && options.encoding !== null) {
      throw new CsvError(
        "CSV_INVALID_OPTION_ENCODING",
        [
          "Invalid option encoding:",
          "encoding must be a string or null to return a buffer,",
          `got ${JSON.stringify(options.encoding)}`
        ],
        options
      );
    }
    if (options.bom === void 0 || options.bom === null || options.bom === false) {
      options.bom = false;
    } else if (options.bom !== true) {
      throw new CsvError(
        "CSV_INVALID_OPTION_BOM",
        [
          "Invalid option bom:",
          "bom must be true,",
          `got ${JSON.stringify(options.bom)}`
        ],
        options
      );
    }
    options.cast_function = null;
    if (options.cast === void 0 || options.cast === null || options.cast === false || options.cast === "") {
      options.cast = void 0;
    } else if (typeof options.cast === "function") {
      options.cast_function = options.cast;
      options.cast = true;
    } else if (options.cast !== true) {
      throw new CsvError(
        "CSV_INVALID_OPTION_CAST",
        [
          "Invalid option cast:",
          "cast must be true or a function,",
          `got ${JSON.stringify(options.cast)}`
        ],
        options
      );
    }
    if (options.cast_date === void 0 || options.cast_date === null || options.cast_date === false || options.cast_date === "") {
      options.cast_date = false;
    } else if (options.cast_date === true) {
      options.cast_date = function(value) {
        const date2 = Date.parse(value);
        return !isNaN(date2) ? new Date(date2) : value;
      };
    } else if (typeof options.cast_date !== "function") {
      throw new CsvError(
        "CSV_INVALID_OPTION_CAST_DATE",
        [
          "Invalid option cast_date:",
          "cast_date must be true or a function,",
          `got ${JSON.stringify(options.cast_date)}`
        ],
        options
      );
    }
    options.cast_first_line_to_header = null;
    if (options.columns === true) {
      options.cast_first_line_to_header = void 0;
    } else if (typeof options.columns === "function") {
      options.cast_first_line_to_header = options.columns;
      options.columns = true;
    } else if (Array.isArray(options.columns)) {
      options.columns = normalize_columns_array(options.columns);
    } else if (options.columns === void 0 || options.columns === null || options.columns === false) {
      options.columns = false;
    } else {
      throw new CsvError(
        "CSV_INVALID_OPTION_COLUMNS",
        [
          "Invalid option columns:",
          "expect an array, a function or true,",
          `got ${JSON.stringify(options.columns)}`
        ],
        options
      );
    }
    if (options.group_columns_by_name === void 0 || options.group_columns_by_name === null || options.group_columns_by_name === false) {
      options.group_columns_by_name = false;
    } else if (options.group_columns_by_name !== true) {
      throw new CsvError(
        "CSV_INVALID_OPTION_GROUP_COLUMNS_BY_NAME",
        [
          "Invalid option group_columns_by_name:",
          "expect an boolean,",
          `got ${JSON.stringify(options.group_columns_by_name)}`
        ],
        options
      );
    } else if (options.columns === false) {
      throw new CsvError(
        "CSV_INVALID_OPTION_GROUP_COLUMNS_BY_NAME",
        [
          "Invalid option group_columns_by_name:",
          "the `columns` mode must be activated."
        ],
        options
      );
    }
    if (options.comment === void 0 || options.comment === null || options.comment === false || options.comment === "") {
      options.comment = null;
    } else {
      if (typeof options.comment === "string") {
        options.comment = Buffer2.from(options.comment, options.encoding);
      }
      if (!isBuffer(options.comment)) {
        throw new CsvError(
          "CSV_INVALID_OPTION_COMMENT",
          [
            "Invalid option comment:",
            "comment must be a buffer or a string,",
            `got ${JSON.stringify(options.comment)}`
          ],
          options
        );
      }
    }
    if (options.comment_no_infix === void 0 || options.comment_no_infix === null || options.comment_no_infix === false) {
      options.comment_no_infix = false;
    } else if (options.comment_no_infix !== true) {
      throw new CsvError(
        "CSV_INVALID_OPTION_COMMENT",
        [
          "Invalid option comment_no_infix:",
          "value must be a boolean,",
          `got ${JSON.stringify(options.comment_no_infix)}`
        ],
        options
      );
    }
    const delimiter_json = JSON.stringify(options.delimiter);
    if (!Array.isArray(options.delimiter))
      options.delimiter = [options.delimiter];
    if (options.delimiter.length === 0) {
      throw new CsvError(
        "CSV_INVALID_OPTION_DELIMITER",
        [
          "Invalid option delimiter:",
          "delimiter must be a non empty string or buffer or array of string|buffer,",
          `got ${delimiter_json}`
        ],
        options
      );
    }
    options.delimiter = options.delimiter.map(function(delimiter) {
      if (delimiter === void 0 || delimiter === null || delimiter === false) {
        return Buffer2.from(",", options.encoding);
      }
      if (typeof delimiter === "string") {
        delimiter = Buffer2.from(delimiter, options.encoding);
      }
      if (!isBuffer(delimiter) || delimiter.length === 0) {
        throw new CsvError(
          "CSV_INVALID_OPTION_DELIMITER",
          [
            "Invalid option delimiter:",
            "delimiter must be a non empty string or buffer or array of string|buffer,",
            `got ${delimiter_json}`
          ],
          options
        );
      }
      return delimiter;
    });
    if (options.escape === void 0 || options.escape === true) {
      options.escape = Buffer2.from('"', options.encoding);
    } else if (typeof options.escape === "string") {
      options.escape = Buffer2.from(options.escape, options.encoding);
    } else if (options.escape === null || options.escape === false) {
      options.escape = null;
    }
    if (options.escape !== null) {
      if (!isBuffer(options.escape)) {
        throw new Error(
          `Invalid Option: escape must be a buffer, a string or a boolean, got ${JSON.stringify(options.escape)}`
        );
      }
    }
    if (options.from === void 0 || options.from === null) {
      options.from = 1;
    } else {
      if (typeof options.from === "string" && /\d+/.test(options.from)) {
        options.from = parseInt(options.from);
      }
      if (Number.isInteger(options.from)) {
        if (options.from < 0) {
          throw new Error(
            `Invalid Option: from must be a positive integer, got ${JSON.stringify(opts.from)}`
          );
        }
      } else {
        throw new Error(
          `Invalid Option: from must be an integer, got ${JSON.stringify(options.from)}`
        );
      }
    }
    if (options.from_line === void 0 || options.from_line === null) {
      options.from_line = 1;
    } else {
      if (typeof options.from_line === "string" && /\d+/.test(options.from_line)) {
        options.from_line = parseInt(options.from_line);
      }
      if (Number.isInteger(options.from_line)) {
        if (options.from_line <= 0) {
          throw new Error(
            `Invalid Option: from_line must be a positive integer greater than 0, got ${JSON.stringify(opts.from_line)}`
          );
        }
      } else {
        throw new Error(
          `Invalid Option: from_line must be an integer, got ${JSON.stringify(opts.from_line)}`
        );
      }
    }
    if (options.ignore_last_delimiters === void 0 || options.ignore_last_delimiters === null) {
      options.ignore_last_delimiters = false;
    } else if (typeof options.ignore_last_delimiters === "number") {
      options.ignore_last_delimiters = Math.floor(options.ignore_last_delimiters);
      if (options.ignore_last_delimiters === 0) {
        options.ignore_last_delimiters = false;
      }
    } else if (typeof options.ignore_last_delimiters !== "boolean") {
      throw new CsvError(
        "CSV_INVALID_OPTION_IGNORE_LAST_DELIMITERS",
        [
          "Invalid option `ignore_last_delimiters`:",
          "the value must be a boolean value or an integer,",
          `got ${JSON.stringify(options.ignore_last_delimiters)}`
        ],
        options
      );
    }
    if (options.ignore_last_delimiters === true && options.columns === false) {
      throw new CsvError(
        "CSV_IGNORE_LAST_DELIMITERS_REQUIRES_COLUMNS",
        [
          "The option `ignore_last_delimiters`",
          "requires the activation of the `columns` option"
        ],
        options
      );
    }
    if (options.info === void 0 || options.info === null || options.info === false) {
      options.info = false;
    } else if (options.info !== true) {
      throw new Error(
        `Invalid Option: info must be true, got ${JSON.stringify(options.info)}`
      );
    }
    if (options.max_record_size === void 0 || options.max_record_size === null || options.max_record_size === false) {
      options.max_record_size = 0;
    } else if (Number.isInteger(options.max_record_size) && options.max_record_size >= 0) ;
    else if (typeof options.max_record_size === "string" && /\d+/.test(options.max_record_size)) {
      options.max_record_size = parseInt(options.max_record_size);
    } else {
      throw new Error(
        `Invalid Option: max_record_size must be a positive integer, got ${JSON.stringify(options.max_record_size)}`
      );
    }
    if (options.objname === void 0 || options.objname === null || options.objname === false) {
      options.objname = void 0;
    } else if (isBuffer(options.objname)) {
      if (options.objname.length === 0) {
        throw new Error(`Invalid Option: objname must be a non empty buffer`);
      }
      if (options.encoding === null) ;
      else {
        options.objname = options.objname.toString(options.encoding);
      }
    } else if (typeof options.objname === "string") {
      if (options.objname.length === 0) {
        throw new Error(`Invalid Option: objname must be a non empty string`);
      }
    } else if (typeof options.objname === "number") ;
    else {
      throw new Error(
        `Invalid Option: objname must be a string or a buffer, got ${options.objname}`
      );
    }
    if (options.objname !== void 0) {
      if (typeof options.objname === "number") {
        if (options.columns !== false) {
          throw Error(
            "Invalid Option: objname index cannot be combined with columns or be defined as a field"
          );
        }
      } else {
        if (options.columns === false) {
          throw Error(
            "Invalid Option: objname field must be combined with columns or be defined as an index"
          );
        }
      }
    }
    if (options.on_record === void 0 || options.on_record === null) {
      options.on_record = void 0;
    } else if (typeof options.on_record !== "function") {
      throw new CsvError(
        "CSV_INVALID_OPTION_ON_RECORD",
        [
          "Invalid option `on_record`:",
          "expect a function,",
          `got ${JSON.stringify(options.on_record)}`
        ],
        options
      );
    }
    if (options.on_skip !== void 0 && options.on_skip !== null && typeof options.on_skip !== "function") {
      throw new Error(
        `Invalid Option: on_skip must be a function, got ${JSON.stringify(options.on_skip)}`
      );
    }
    if (options.quote === null || options.quote === false || options.quote === "") {
      options.quote = null;
    } else {
      if (options.quote === void 0 || options.quote === true) {
        options.quote = Buffer2.from('"', options.encoding);
      } else if (typeof options.quote === "string") {
        options.quote = Buffer2.from(options.quote, options.encoding);
      }
      if (!isBuffer(options.quote)) {
        throw new Error(
          `Invalid Option: quote must be a buffer or a string, got ${JSON.stringify(options.quote)}`
        );
      }
    }
    if (options.raw === void 0 || options.raw === null || options.raw === false) {
      options.raw = false;
    } else if (options.raw !== true) {
      throw new Error(
        `Invalid Option: raw must be true, got ${JSON.stringify(options.raw)}`
      );
    }
    if (options.record_delimiter === void 0) {
      options.record_delimiter = [];
    } else if (typeof options.record_delimiter === "string" || isBuffer(options.record_delimiter)) {
      if (options.record_delimiter.length === 0) {
        throw new CsvError(
          "CSV_INVALID_OPTION_RECORD_DELIMITER",
          [
            "Invalid option `record_delimiter`:",
            "value must be a non empty string or buffer,",
            `got ${JSON.stringify(options.record_delimiter)}`
          ],
          options
        );
      }
      options.record_delimiter = [options.record_delimiter];
    } else if (!Array.isArray(options.record_delimiter)) {
      throw new CsvError(
        "CSV_INVALID_OPTION_RECORD_DELIMITER",
        [
          "Invalid option `record_delimiter`:",
          "value must be a string, a buffer or array of string|buffer,",
          `got ${JSON.stringify(options.record_delimiter)}`
        ],
        options
      );
    }
    options.record_delimiter = options.record_delimiter.map(function(rd, i2) {
      if (typeof rd !== "string" && !isBuffer(rd)) {
        throw new CsvError(
          "CSV_INVALID_OPTION_RECORD_DELIMITER",
          [
            "Invalid option `record_delimiter`:",
            "value must be a string, a buffer or array of string|buffer",
            `at index ${i2},`,
            `got ${JSON.stringify(rd)}`
          ],
          options
        );
      } else if (rd.length === 0) {
        throw new CsvError(
          "CSV_INVALID_OPTION_RECORD_DELIMITER",
          [
            "Invalid option `record_delimiter`:",
            "value must be a non empty string or buffer",
            `at index ${i2},`,
            `got ${JSON.stringify(rd)}`
          ],
          options
        );
      }
      if (typeof rd === "string") {
        rd = Buffer2.from(rd, options.encoding);
      }
      return rd;
    });
    if (typeof options.relax_column_count === "boolean") ;
    else if (options.relax_column_count === void 0 || options.relax_column_count === null) {
      options.relax_column_count = false;
    } else {
      throw new Error(
        `Invalid Option: relax_column_count must be a boolean, got ${JSON.stringify(options.relax_column_count)}`
      );
    }
    if (typeof options.relax_column_count_less === "boolean") ;
    else if (options.relax_column_count_less === void 0 || options.relax_column_count_less === null) {
      options.relax_column_count_less = false;
    } else {
      throw new Error(
        `Invalid Option: relax_column_count_less must be a boolean, got ${JSON.stringify(options.relax_column_count_less)}`
      );
    }
    if (typeof options.relax_column_count_more === "boolean") ;
    else if (options.relax_column_count_more === void 0 || options.relax_column_count_more === null) {
      options.relax_column_count_more = false;
    } else {
      throw new Error(
        `Invalid Option: relax_column_count_more must be a boolean, got ${JSON.stringify(options.relax_column_count_more)}`
      );
    }
    if (typeof options.relax_quotes === "boolean") ;
    else if (options.relax_quotes === void 0 || options.relax_quotes === null) {
      options.relax_quotes = false;
    } else {
      throw new Error(
        `Invalid Option: relax_quotes must be a boolean, got ${JSON.stringify(options.relax_quotes)}`
      );
    }
    if (typeof options.skip_empty_lines === "boolean") ;
    else if (options.skip_empty_lines === void 0 || options.skip_empty_lines === null) {
      options.skip_empty_lines = false;
    } else {
      throw new Error(
        `Invalid Option: skip_empty_lines must be a boolean, got ${JSON.stringify(options.skip_empty_lines)}`
      );
    }
    if (typeof options.skip_records_with_empty_values === "boolean") ;
    else if (options.skip_records_with_empty_values === void 0 || options.skip_records_with_empty_values === null) {
      options.skip_records_with_empty_values = false;
    } else {
      throw new Error(
        `Invalid Option: skip_records_with_empty_values must be a boolean, got ${JSON.stringify(options.skip_records_with_empty_values)}`
      );
    }
    if (typeof options.skip_records_with_error === "boolean") ;
    else if (options.skip_records_with_error === void 0 || options.skip_records_with_error === null) {
      options.skip_records_with_error = false;
    } else {
      throw new Error(
        `Invalid Option: skip_records_with_error must be a boolean, got ${JSON.stringify(options.skip_records_with_error)}`
      );
    }
    if (options.rtrim === void 0 || options.rtrim === null || options.rtrim === false) {
      options.rtrim = false;
    } else if (options.rtrim !== true) {
      throw new Error(
        `Invalid Option: rtrim must be a boolean, got ${JSON.stringify(options.rtrim)}`
      );
    }
    if (options.ltrim === void 0 || options.ltrim === null || options.ltrim === false) {
      options.ltrim = false;
    } else if (options.ltrim !== true) {
      throw new Error(
        `Invalid Option: ltrim must be a boolean, got ${JSON.stringify(options.ltrim)}`
      );
    }
    if (options.trim === void 0 || options.trim === null || options.trim === false) {
      options.trim = false;
    } else if (options.trim !== true) {
      throw new Error(
        `Invalid Option: trim must be a boolean, got ${JSON.stringify(options.trim)}`
      );
    }
    if (options.trim === true && opts.ltrim !== false) {
      options.ltrim = true;
    } else if (options.ltrim !== true) {
      options.ltrim = false;
    }
    if (options.trim === true && opts.rtrim !== false) {
      options.rtrim = true;
    } else if (options.rtrim !== true) {
      options.rtrim = false;
    }
    if (options.to === void 0 || options.to === null) {
      options.to = -1;
    } else {
      if (typeof options.to === "string" && /\d+/.test(options.to)) {
        options.to = parseInt(options.to);
      }
      if (Number.isInteger(options.to)) {
        if (options.to <= 0) {
          throw new Error(
            `Invalid Option: to must be a positive integer greater than 0, got ${JSON.stringify(opts.to)}`
          );
        }
      } else {
        throw new Error(
          `Invalid Option: to must be an integer, got ${JSON.stringify(opts.to)}`
        );
      }
    }
    if (options.to_line === void 0 || options.to_line === null) {
      options.to_line = -1;
    } else {
      if (typeof options.to_line === "string" && /\d+/.test(options.to_line)) {
        options.to_line = parseInt(options.to_line);
      }
      if (Number.isInteger(options.to_line)) {
        if (options.to_line <= 0) {
          throw new Error(
            `Invalid Option: to_line must be a positive integer greater than 0, got ${JSON.stringify(opts.to_line)}`
          );
        }
      } else {
        throw new Error(
          `Invalid Option: to_line must be an integer, got ${JSON.stringify(opts.to_line)}`
        );
      }
    }
    return options;
  };
  var isRecordEmpty = function(record) {
    return record.every(
      (field2) => field2 == null || field2.toString && field2.toString().trim() === ""
    );
  };
  var cr = 13;
  var nl = 10;
  var boms = {
    // Note, the following are equals:
    // Buffer.from("\ufeff")
    // Buffer.from([239, 187, 191])
    // Buffer.from('EFBBBF', 'hex')
    utf8: Buffer2.from([239, 187, 191]),
    // Note, the following are equals:
    // Buffer.from "\ufeff", 'utf16le
    // Buffer.from([255, 254])
    utf16le: Buffer2.from([255, 254])
  };
  var transform = function(original_options = {}) {
    const info = {
      bytes: 0,
      comment_lines: 0,
      empty_lines: 0,
      invalid_field_length: 0,
      lines: 1,
      records: 0
    };
    const options = normalize_options(original_options);
    return {
      info,
      original_options,
      options,
      state: init_state(options),
      __needMoreData: function(i2, bufLen, end) {
        if (end) return false;
        const { encoding, escape, quote } = this.options;
        const { quoting, needMoreDataSize, recordDelimiterMaxLength } = this.state;
        const numOfCharLeft = bufLen - i2 - 1;
        const requiredLength = Math.max(
          needMoreDataSize,
          // Skip if the remaining buffer smaller than record delimiter
          // If "record_delimiter" is yet to be discovered:
          // 1. It is equals to `[]` and "recordDelimiterMaxLength" equals `0`
          // 2. We set the length to windows line ending in the current encoding
          // Note, that encoding is known from user or bom discovery at that point
          // recordDelimiterMaxLength,
          recordDelimiterMaxLength === 0 ? Buffer2.from("\r\n", encoding).length : recordDelimiterMaxLength,
          // Skip if remaining buffer can be an escaped quote
          quoting ? (escape === null ? 0 : escape.length) + quote.length : 0,
          // Skip if remaining buffer can be record delimiter following the closing quote
          quoting ? quote.length + recordDelimiterMaxLength : 0
        );
        return numOfCharLeft < requiredLength;
      },
      // Central parser implementation
      parse: function(nextBuf, end, push, close) {
        const {
          bom,
          comment_no_infix,
          encoding,
          from_line,
          ltrim,
          max_record_size,
          raw,
          relax_quotes,
          rtrim,
          skip_empty_lines,
          to,
          to_line
        } = this.options;
        let { comment, escape, quote, record_delimiter } = this.options;
        const { bomSkipped, previousBuf, rawBuffer, escapeIsQuote } = this.state;
        let buf;
        if (previousBuf === void 0) {
          if (nextBuf === void 0) {
            close();
            return;
          } else {
            buf = nextBuf;
          }
        } else if (previousBuf !== void 0 && nextBuf === void 0) {
          buf = previousBuf;
        } else {
          buf = Buffer2.concat([previousBuf, nextBuf]);
        }
        if (bomSkipped === false) {
          if (bom === false) {
            this.state.bomSkipped = true;
          } else if (buf.length < 3) {
            if (end === false) {
              this.state.previousBuf = buf;
              return;
            }
          } else {
            for (const encoding2 in boms) {
              if (boms[encoding2].compare(buf, 0, boms[encoding2].length) === 0) {
                const bomLength = boms[encoding2].length;
                this.state.bufBytesStart += bomLength;
                buf = buf.slice(bomLength);
                this.options = normalize_options({
                  ...this.original_options,
                  encoding: encoding2
                });
                ({ comment, escape, quote } = this.options);
                break;
              }
            }
            this.state.bomSkipped = true;
          }
        }
        const bufLen = buf.length;
        let pos;
        for (pos = 0; pos < bufLen; pos++) {
          if (this.__needMoreData(pos, bufLen, end)) {
            break;
          }
          if (this.state.wasRowDelimiter === true) {
            this.info.lines++;
            this.state.wasRowDelimiter = false;
          }
          if (to_line !== -1 && this.info.lines > to_line) {
            this.state.stop = true;
            close();
            return;
          }
          if (this.state.quoting === false && record_delimiter.length === 0) {
            const record_delimiterCount = this.__autoDiscoverRecordDelimiter(
              buf,
              pos
            );
            if (record_delimiterCount) {
              record_delimiter = this.options.record_delimiter;
            }
          }
          const chr = buf[pos];
          if (raw === true) {
            rawBuffer.append(chr);
          }
          if ((chr === cr || chr === nl) && this.state.wasRowDelimiter === false) {
            this.state.wasRowDelimiter = true;
          }
          if (this.state.escaping === true) {
            this.state.escaping = false;
          } else {
            if (escape !== null && this.state.quoting === true && this.__isEscape(buf, pos, chr) && pos + escape.length < bufLen) {
              if (escapeIsQuote) {
                if (this.__isQuote(buf, pos + escape.length)) {
                  this.state.escaping = true;
                  pos += escape.length - 1;
                  continue;
                }
              } else {
                this.state.escaping = true;
                pos += escape.length - 1;
                continue;
              }
            }
            if (this.state.commenting === false && this.__isQuote(buf, pos)) {
              if (this.state.quoting === true) {
                const nextChr = buf[pos + quote.length];
                const isNextChrTrimable = rtrim && this.__isCharTrimable(buf, pos + quote.length);
                const isNextChrComment = comment !== null && this.__compareBytes(comment, buf, pos + quote.length, nextChr);
                const isNextChrDelimiter = this.__isDelimiter(
                  buf,
                  pos + quote.length,
                  nextChr
                );
                const isNextChrRecordDelimiter = record_delimiter.length === 0 ? this.__autoDiscoverRecordDelimiter(buf, pos + quote.length) : this.__isRecordDelimiter(nextChr, buf, pos + quote.length);
                if (escape !== null && this.__isEscape(buf, pos, chr) && this.__isQuote(buf, pos + escape.length)) {
                  pos += escape.length - 1;
                } else if (!nextChr || isNextChrDelimiter || isNextChrRecordDelimiter || isNextChrComment || isNextChrTrimable) {
                  this.state.quoting = false;
                  this.state.wasQuoting = true;
                  pos += quote.length - 1;
                  continue;
                } else if (relax_quotes === false) {
                  const err2 = this.__error(
                    new CsvError(
                      "CSV_INVALID_CLOSING_QUOTE",
                      [
                        "Invalid Closing Quote:",
                        `got "${String.fromCharCode(nextChr)}"`,
                        `at line ${this.info.lines}`,
                        "instead of delimiter, record delimiter, trimable character",
                        "(if activated) or comment"
                      ],
                      this.options,
                      this.__infoField()
                    )
                  );
                  if (err2 !== void 0) return err2;
                } else {
                  this.state.quoting = false;
                  this.state.wasQuoting = true;
                  this.state.field.prepend(quote);
                  pos += quote.length - 1;
                }
              } else {
                if (this.state.field.length !== 0) {
                  if (relax_quotes === false) {
                    const info2 = this.__infoField();
                    const bom2 = Object.keys(boms).map(
                      (b) => boms[b].equals(this.state.field.toString()) ? b : false
                    ).filter(Boolean)[0];
                    const err2 = this.__error(
                      new CsvError(
                        "INVALID_OPENING_QUOTE",
                        [
                          "Invalid Opening Quote:",
                          `a quote is found on field ${JSON.stringify(info2.column)} at line ${info2.lines}, value is ${JSON.stringify(this.state.field.toString(encoding))}`,
                          bom2 ? `(${bom2} bom)` : void 0
                        ],
                        this.options,
                        info2,
                        {
                          field: this.state.field
                        }
                      )
                    );
                    if (err2 !== void 0) return err2;
                  }
                } else {
                  this.state.quoting = true;
                  pos += quote.length - 1;
                  continue;
                }
              }
            }
            if (this.state.quoting === false) {
              const recordDelimiterLength = this.__isRecordDelimiter(
                chr,
                buf,
                pos
              );
              if (recordDelimiterLength !== 0) {
                const skipCommentLine = this.state.commenting && this.state.wasQuoting === false && this.state.record.length === 0 && this.state.field.length === 0;
                if (skipCommentLine) {
                  this.info.comment_lines++;
                } else {
                  if (this.state.enabled === false && this.info.lines + (this.state.wasRowDelimiter === true ? 1 : 0) >= from_line) {
                    this.state.enabled = true;
                    this.__resetField();
                    this.__resetRecord();
                    pos += recordDelimiterLength - 1;
                    continue;
                  }
                  if (skip_empty_lines === true && this.state.wasQuoting === false && this.state.record.length === 0 && this.state.field.length === 0) {
                    this.info.empty_lines++;
                    pos += recordDelimiterLength - 1;
                    continue;
                  }
                  this.info.bytes = this.state.bufBytesStart + pos;
                  const errField = this.__onField();
                  if (errField !== void 0) return errField;
                  this.info.bytes = this.state.bufBytesStart + pos + recordDelimiterLength;
                  const errRecord = this.__onRecord(push);
                  if (errRecord !== void 0) return errRecord;
                  if (to !== -1 && this.info.records >= to) {
                    this.state.stop = true;
                    close();
                    return;
                  }
                }
                this.state.commenting = false;
                pos += recordDelimiterLength - 1;
                continue;
              }
              if (this.state.commenting) {
                continue;
              }
              if (comment !== null && (comment_no_infix === false || this.state.record.length === 0 && this.state.field.length === 0)) {
                const commentCount = this.__compareBytes(comment, buf, pos, chr);
                if (commentCount !== 0) {
                  this.state.commenting = true;
                  continue;
                }
              }
              const delimiterLength = this.__isDelimiter(buf, pos, chr);
              if (delimiterLength !== 0) {
                this.info.bytes = this.state.bufBytesStart + pos;
                const errField = this.__onField();
                if (errField !== void 0) return errField;
                pos += delimiterLength - 1;
                continue;
              }
            }
          }
          if (this.state.commenting === false) {
            if (max_record_size !== 0 && this.state.record_length + this.state.field.length > max_record_size) {
              return this.__error(
                new CsvError(
                  "CSV_MAX_RECORD_SIZE",
                  [
                    "Max Record Size:",
                    "record exceed the maximum number of tolerated bytes",
                    `of ${max_record_size}`,
                    `at line ${this.info.lines}`
                  ],
                  this.options,
                  this.__infoField()
                )
              );
            }
          }
          const lappend = ltrim === false || this.state.quoting === true || this.state.field.length !== 0 || !this.__isCharTrimable(buf, pos);
          const rappend = rtrim === false || this.state.wasQuoting === false;
          if (lappend === true && rappend === true) {
            this.state.field.append(chr);
          } else if (rtrim === true && !this.__isCharTrimable(buf, pos)) {
            return this.__error(
              new CsvError(
                "CSV_NON_TRIMABLE_CHAR_AFTER_CLOSING_QUOTE",
                [
                  "Invalid Closing Quote:",
                  "found non trimable byte after quote",
                  `at line ${this.info.lines}`
                ],
                this.options,
                this.__infoField()
              )
            );
          } else {
            if (lappend === false) {
              pos += this.__isCharTrimable(buf, pos) - 1;
            }
            continue;
          }
        }
        if (end === true) {
          if (this.state.quoting === true) {
            const err2 = this.__error(
              new CsvError(
                "CSV_QUOTE_NOT_CLOSED",
                [
                  "Quote Not Closed:",
                  `the parsing is finished with an opening quote at line ${this.info.lines}`
                ],
                this.options,
                this.__infoField()
              )
            );
            if (err2 !== void 0) return err2;
          } else {
            if (this.state.wasQuoting === true || this.state.record.length !== 0 || this.state.field.length !== 0) {
              this.info.bytes = this.state.bufBytesStart + pos;
              const errField = this.__onField();
              if (errField !== void 0) return errField;
              const errRecord = this.__onRecord(push);
              if (errRecord !== void 0) return errRecord;
            } else if (this.state.wasRowDelimiter === true) {
              this.info.empty_lines++;
            } else if (this.state.commenting === true) {
              this.info.comment_lines++;
            }
          }
        } else {
          this.state.bufBytesStart += pos;
          this.state.previousBuf = buf.slice(pos);
        }
        if (this.state.wasRowDelimiter === true) {
          this.info.lines++;
          this.state.wasRowDelimiter = false;
        }
      },
      __onRecord: function(push) {
        const {
          columns,
          group_columns_by_name,
          encoding,
          info: info2,
          from: from2,
          relax_column_count,
          relax_column_count_less,
          relax_column_count_more,
          raw,
          skip_records_with_empty_values
        } = this.options;
        const { enabled, record } = this.state;
        if (enabled === false) {
          return this.__resetRecord();
        }
        const recordLength = record.length;
        if (columns === true) {
          if (skip_records_with_empty_values === true && isRecordEmpty(record)) {
            this.__resetRecord();
            return;
          }
          return this.__firstLineToColumns(record);
        }
        if (columns === false && this.info.records === 0) {
          this.state.expectedRecordLength = recordLength;
        }
        if (recordLength !== this.state.expectedRecordLength) {
          const err2 = columns === false ? new CsvError(
            "CSV_RECORD_INCONSISTENT_FIELDS_LENGTH",
            [
              "Invalid Record Length:",
              `expect ${this.state.expectedRecordLength},`,
              `got ${recordLength} on line ${this.info.lines}`
            ],
            this.options,
            this.__infoField(),
            {
              record
            }
          ) : new CsvError(
            "CSV_RECORD_INCONSISTENT_COLUMNS",
            [
              "Invalid Record Length:",
              `columns length is ${columns.length},`,
              // rename columns
              `got ${recordLength} on line ${this.info.lines}`
            ],
            this.options,
            this.__infoField(),
            {
              record
            }
          );
          if (relax_column_count === true || relax_column_count_less === true && recordLength < this.state.expectedRecordLength || relax_column_count_more === true && recordLength > this.state.expectedRecordLength) {
            this.info.invalid_field_length++;
            this.state.error = err2;
          } else {
            const finalErr = this.__error(err2);
            if (finalErr) return finalErr;
          }
        }
        if (skip_records_with_empty_values === true && isRecordEmpty(record)) {
          this.__resetRecord();
          return;
        }
        if (this.state.recordHasError === true) {
          this.__resetRecord();
          this.state.recordHasError = false;
          return;
        }
        this.info.records++;
        if (from2 === 1 || this.info.records >= from2) {
          const { objname } = this.options;
          if (columns !== false) {
            const obj = {};
            for (let i2 = 0, l = record.length; i2 < l; i2++) {
              if (columns[i2] === void 0 || columns[i2].disabled) continue;
              if (group_columns_by_name === true && obj[columns[i2].name] !== void 0) {
                if (Array.isArray(obj[columns[i2].name])) {
                  obj[columns[i2].name] = obj[columns[i2].name].concat(record[i2]);
                } else {
                  obj[columns[i2].name] = [obj[columns[i2].name], record[i2]];
                }
              } else {
                obj[columns[i2].name] = record[i2];
              }
            }
            if (raw === true || info2 === true) {
              const extRecord = Object.assign(
                { record: obj },
                raw === true ? { raw: this.state.rawBuffer.toString(encoding) } : {},
                info2 === true ? { info: this.__infoRecord() } : {}
              );
              const err2 = this.__push(
                objname === void 0 ? extRecord : [obj[objname], extRecord],
                push
              );
              if (err2) {
                return err2;
              }
            } else {
              const err2 = this.__push(
                objname === void 0 ? obj : [obj[objname], obj],
                push
              );
              if (err2) {
                return err2;
              }
            }
          } else {
            if (raw === true || info2 === true) {
              const extRecord = Object.assign(
                { record },
                raw === true ? { raw: this.state.rawBuffer.toString(encoding) } : {},
                info2 === true ? { info: this.__infoRecord() } : {}
              );
              const err2 = this.__push(
                objname === void 0 ? extRecord : [record[objname], extRecord],
                push
              );
              if (err2) {
                return err2;
              }
            } else {
              const err2 = this.__push(
                objname === void 0 ? record : [record[objname], record],
                push
              );
              if (err2) {
                return err2;
              }
            }
          }
        }
        this.__resetRecord();
      },
      __firstLineToColumns: function(record) {
        const { firstLineToHeaders } = this.state;
        try {
          const headers = firstLineToHeaders === void 0 ? record : firstLineToHeaders.call(null, record);
          if (!Array.isArray(headers)) {
            return this.__error(
              new CsvError(
                "CSV_INVALID_COLUMN_MAPPING",
                [
                  "Invalid Column Mapping:",
                  "expect an array from column function,",
                  `got ${JSON.stringify(headers)}`
                ],
                this.options,
                this.__infoField(),
                {
                  headers
                }
              )
            );
          }
          const normalizedHeaders = normalize_columns_array(headers);
          this.state.expectedRecordLength = normalizedHeaders.length;
          this.options.columns = normalizedHeaders;
          this.__resetRecord();
          return;
        } catch (err2) {
          return err2;
        }
      },
      __resetRecord: function() {
        if (this.options.raw === true) {
          this.state.rawBuffer.reset();
        }
        this.state.error = void 0;
        this.state.record = [];
        this.state.record_length = 0;
      },
      __onField: function() {
        const { cast, encoding, rtrim, max_record_size } = this.options;
        const { enabled, wasQuoting } = this.state;
        if (enabled === false) {
          return this.__resetField();
        }
        let field2 = this.state.field.toString(encoding);
        if (rtrim === true && wasQuoting === false) {
          field2 = field2.trimRight();
        }
        if (cast === true) {
          const [err2, f] = this.__cast(field2);
          if (err2 !== void 0) return err2;
          field2 = f;
        }
        this.state.record.push(field2);
        if (max_record_size !== 0 && typeof field2 === "string") {
          this.state.record_length += field2.length;
        }
        this.__resetField();
      },
      __resetField: function() {
        this.state.field.reset();
        this.state.wasQuoting = false;
      },
      __push: function(record, push) {
        const { on_record } = this.options;
        if (on_record !== void 0) {
          const info2 = this.__infoRecord();
          try {
            record = on_record.call(null, record, info2);
          } catch (err2) {
            return err2;
          }
          if (record === void 0 || record === null) {
            return;
          }
        }
        push(record);
      },
      // Return a tuple with the error and the casted value
      __cast: function(field2) {
        const { columns, relax_column_count } = this.options;
        const isColumns = Array.isArray(columns);
        if (isColumns === true && relax_column_count && this.options.columns.length <= this.state.record.length) {
          return [void 0, void 0];
        }
        if (this.state.castField !== null) {
          try {
            const info2 = this.__infoField();
            return [void 0, this.state.castField.call(null, field2, info2)];
          } catch (err2) {
            return [err2];
          }
        }
        if (this.__isFloat(field2)) {
          return [void 0, parseFloat(field2)];
        } else if (this.options.cast_date !== false) {
          const info2 = this.__infoField();
          return [void 0, this.options.cast_date.call(null, field2, info2)];
        }
        return [void 0, field2];
      },
      // Helper to test if a character is a space or a line delimiter
      __isCharTrimable: function(buf, pos) {
        const isTrim = (buf2, pos2) => {
          const { timchars } = this.state;
          loop1: for (let i2 = 0; i2 < timchars.length; i2++) {
            const timchar = timchars[i2];
            for (let j = 0; j < timchar.length; j++) {
              if (timchar[j] !== buf2[pos2 + j]) continue loop1;
            }
            return timchar.length;
          }
          return 0;
        };
        return isTrim(buf, pos);
      },
      // Keep it in case we implement the `cast_int` option
      // __isInt(value){
      //   // return Number.isInteger(parseInt(value))
      //   // return !isNaN( parseInt( obj ) );
      //   return /^(\-|\+)?[1-9][0-9]*$/.test(value)
      // }
      __isFloat: function(value) {
        return value - parseFloat(value) + 1 >= 0;
      },
      __compareBytes: function(sourceBuf, targetBuf, targetPos, firstByte) {
        if (sourceBuf[0] !== firstByte) return 0;
        const sourceLength = sourceBuf.length;
        for (let i2 = 1; i2 < sourceLength; i2++) {
          if (sourceBuf[i2] !== targetBuf[targetPos + i2]) return 0;
        }
        return sourceLength;
      },
      __isDelimiter: function(buf, pos, chr) {
        const { delimiter, ignore_last_delimiters } = this.options;
        if (ignore_last_delimiters === true && this.state.record.length === this.options.columns.length - 1) {
          return 0;
        } else if (ignore_last_delimiters !== false && typeof ignore_last_delimiters === "number" && this.state.record.length === ignore_last_delimiters - 1) {
          return 0;
        }
        loop1: for (let i2 = 0; i2 < delimiter.length; i2++) {
          const del = delimiter[i2];
          if (del[0] === chr) {
            for (let j = 1; j < del.length; j++) {
              if (del[j] !== buf[pos + j]) continue loop1;
            }
            return del.length;
          }
        }
        return 0;
      },
      __isRecordDelimiter: function(chr, buf, pos) {
        const { record_delimiter } = this.options;
        const recordDelimiterLength = record_delimiter.length;
        loop1: for (let i2 = 0; i2 < recordDelimiterLength; i2++) {
          const rd = record_delimiter[i2];
          const rdLength = rd.length;
          if (rd[0] !== chr) {
            continue;
          }
          for (let j = 1; j < rdLength; j++) {
            if (rd[j] !== buf[pos + j]) {
              continue loop1;
            }
          }
          return rd.length;
        }
        return 0;
      },
      __isEscape: function(buf, pos, chr) {
        const { escape } = this.options;
        if (escape === null) return false;
        const l = escape.length;
        if (escape[0] === chr) {
          for (let i2 = 0; i2 < l; i2++) {
            if (escape[i2] !== buf[pos + i2]) {
              return false;
            }
          }
          return true;
        }
        return false;
      },
      __isQuote: function(buf, pos) {
        const { quote } = this.options;
        if (quote === null) return false;
        const l = quote.length;
        for (let i2 = 0; i2 < l; i2++) {
          if (quote[i2] !== buf[pos + i2]) {
            return false;
          }
        }
        return true;
      },
      __autoDiscoverRecordDelimiter: function(buf, pos) {
        const { encoding } = this.options;
        const rds = [
          // Important, the windows line ending must be before mac os 9
          Buffer2.from("\r\n", encoding),
          Buffer2.from("\n", encoding),
          Buffer2.from("\r", encoding)
        ];
        loop: for (let i2 = 0; i2 < rds.length; i2++) {
          const l = rds[i2].length;
          for (let j = 0; j < l; j++) {
            if (rds[i2][j] !== buf[pos + j]) {
              continue loop;
            }
          }
          this.options.record_delimiter.push(rds[i2]);
          this.state.recordDelimiterMaxLength = rds[i2].length;
          return rds[i2].length;
        }
        return 0;
      },
      __error: function(msg) {
        const { encoding, raw, skip_records_with_error } = this.options;
        const err2 = typeof msg === "string" ? new Error(msg) : msg;
        if (skip_records_with_error) {
          this.state.recordHasError = true;
          if (this.options.on_skip !== void 0) {
            this.options.on_skip(
              err2,
              raw ? this.state.rawBuffer.toString(encoding) : void 0
            );
          }
          return void 0;
        } else {
          return err2;
        }
      },
      __infoDataSet: function() {
        return {
          ...this.info,
          columns: this.options.columns
        };
      },
      __infoRecord: function() {
        const { columns, raw, encoding } = this.options;
        return {
          ...this.__infoDataSet(),
          error: this.state.error,
          header: columns === true,
          index: this.state.record.length,
          raw: raw ? this.state.rawBuffer.toString(encoding) : void 0
        };
      },
      __infoField: function() {
        const { columns } = this.options;
        const isColumns = Array.isArray(columns);
        return {
          ...this.__infoRecord(),
          column: isColumns === true ? columns.length > this.state.record.length ? columns[this.state.record.length].name : null : this.state.record.length,
          quoting: this.state.wasQuoting
        };
      }
    };
  };
  var parse = function(data, opts = {}) {
    if (typeof data === "string") {
      data = Buffer2.from(data);
    }
    const records = opts && opts.objname ? {} : [];
    const parser4 = transform(opts);
    const push = (record) => {
      if (parser4.options.objname === void 0) records.push(record);
      else {
        records[record[0]] = record[1];
      }
    };
    const close = () => {
    };
    const err1 = parser4.parse(data, false, push, close);
    if (err1 !== void 0) throw err1;
    const err2 = parser4.parse(void 0, true, push, close);
    if (err2 !== void 0) throw err2;
    return records;
  };

  // src/engine/readers/compat/sha1.ts
  function sha1(text2) {
    const bytes = [];
    for (const char of text2) {
      let cp = char.codePointAt(0);
      if (cp >= 55296 && cp <= 57343) cp = 65533;
      if (cp < 128) bytes.push(cp);
      else if (cp < 2048) bytes.push(192 | cp >>> 6, 128 | cp & 63);
      else if (cp < 65536) bytes.push(224 | cp >>> 12, 128 | cp >>> 6 & 63, 128 | cp & 63);
      else bytes.push(240 | cp >>> 18, 128 | cp >>> 12 & 63, 128 | cp >>> 6 & 63, 128 | cp & 63);
    }
    const bitLength = bytes.length * 8;
    bytes.push(128);
    while (bytes.length % 64 !== 56) bytes.push(0);
    const high = Math.floor(bitLength / 4294967296), low = bitLength >>> 0;
    for (const word of [high, low]) {
      bytes.push(word >>> 24 & 255, word >>> 16 & 255, word >>> 8 & 255, word & 255);
    }
    const rotate = (n, bits2) => n << bits2 | n >>> 32 - bits2;
    let h0 = 1732584193, h1 = 4023233417, h2 = 2562383102, h3 = 271733878, h4 = 3285377520;
    const words2 = new Int32Array(80);
    for (let offset = 0; offset < bytes.length; offset += 64) {
      for (let i2 = 0; i2 < 16; i2++) {
        const p = offset + i2 * 4;
        words2[i2] = bytes[p] << 24 | bytes[p + 1] << 16 | bytes[p + 2] << 8 | bytes[p + 3];
      }
      for (let i2 = 16; i2 < 80; i2++) words2[i2] = rotate(words2[i2 - 3] ^ words2[i2 - 8] ^ words2[i2 - 14] ^ words2[i2 - 16], 1);
      let a = h0, b = h1, c = h2, d = h3, e = h4;
      for (let i2 = 0; i2 < 80; i2++) {
        const f = i2 < 20 ? b & c | ~b & d : i2 < 40 ? b ^ c ^ d : i2 < 60 ? b & c | b & d | c & d : b ^ c ^ d;
        const k = i2 < 20 ? 1518500249 : i2 < 40 ? 1859775393 : i2 < 60 ? 2400959708 : 3395469782;
        const next = rotate(a, 5) + f + e + k + words2[i2] | 0;
        e = d;
        d = c;
        c = rotate(b, 30);
        b = a;
        a = next;
      }
      h0 = h0 + a | 0;
      h1 = h1 + b | 0;
      h2 = h2 + c | 0;
      h3 = h3 + d | 0;
      h4 = h4 + e | 0;
    }
    return [h0, h1, h2, h3, h4].map((n) => (n >>> 0).toString(16).padStart(8, "0")).join("");
  }

  // src/engine/dates.ts
  var FIRST_YEAR = 1970;
  var LAST_YEAR = 2100;
  var daysInMonth = (y, m) => new Date(Date.UTC(y, m, 0)).getUTCDate();
  function parseDay(value) {
    const match = typeof value === "string" ? /^(\d{4})-(\d{2})-(\d{2})/.exec(value) : null;
    if (!match) return null;
    const [y, m, d] = [Number(match[1]), Number(match[2]), Number(match[3])];
    return m >= 1 && m <= 12 && d >= 1 && d <= daysInMonth(y, m) ? { y, m, d } : null;
  }
  var dayNumber = (day2) => Date.UTC(day2.y, day2.m - 1, day2.d) / 864e5;
  function inReadableYears(value) {
    const day2 = parseDay(value);
    return day2 !== null && day2.y >= FIRST_YEAR && day2.y <= LAST_YEAR;
  }

  // src/engine/readers/compat/util.ts
  function parseAmount(input) {
    let v = input.trim().replace(/\s/g, "").replace(/[€$]/g, "");
    if (v.includes(",") && v.includes(".")) {
      if (v.lastIndexOf(",") > v.lastIndexOf(".")) v = v.replace(/\./g, "").replace(",", ".");
      else v = v.replace(/,/g, "");
    } else if (v.includes(",")) {
      v = v.replace(",", ".");
    }
    return v || "0";
  }
  function fullYear(y) {
    return y.length === 2 ? 2e3 + Number(y) : Number(y);
  }
  function parseDateFlexible(input, slashOrder = "month-first") {
    const t = input.trim();
    let m = /^(\d{4})-(\d{1,2})-(\d{1,2})(?:$|[\sT,])/.exec(t) ?? /^(\d{4})(\d{2})(\d{2})$/.exec(t);
    if (m) return calendarDay(+m[1], +m[2], +m[3]);
    m = /^(\d{1,2})\.(\d{1,2})\.(\d{2}|\d{4})(?:$|[\sT,])/.exec(t);
    if (m) return calendarDay(fullYear(m[3]), +m[2], +m[1]);
    m = /^(\d{1,2})\/(\d{1,2})\/(\d{2}|\d{4})(?:$|[\sT,])/.exec(t);
    if (m && slashOrder === "month-first") return calendarDay(fullYear(m[3]), +m[1], +m[2]);
    if (m && slashOrder === "day-first") return calendarDay(fullYear(m[3]), +m[2], +m[1]);
    return /* @__PURE__ */ new Date(NaN);
  }
  function slashDateOrder(cells) {
    let dayFirst = false, monthFirst = false;
    for (const cell2 of cells) {
      const m = /^(\d{1,2})\/(\d{1,2})\//.exec(cell2.trim());
      if (!m) continue;
      if (+m[1] > 12) dayFirst = true;
      if (+m[2] > 12) monthFirst = true;
    }
    if (dayFirst && monthFirst) return null;
    return dayFirst ? "day-first" : "month-first";
  }
  function calendarDay(year, month, day2) {
    const date2 = new Date(Date.UTC(year, month - 1, day2));
    const real = year >= FIRST_YEAR && year <= LAST_YEAR && date2.getUTCMonth() === month - 1 && date2.getUTCDate() === day2;
    return real ? date2 : /* @__PURE__ */ new Date(NaN);
  }
  function currencyCode(input) {
    const code = typeof input === "string" ? input.trim().toUpperCase() : "";
    return code || void 0;
  }
  function sameCurrency(a, b) {
    return (currencyCode(a) ?? "EUR") === (currencyCode(b) ?? "EUR");
  }
  function isEuro(code) {
    return sameCurrency(code, "EUR");
  }
  function isHome(code, home) {
    return (currencyCode(code) ?? home) === home;
  }
  function pick(row, candidates) {
    for (const c of candidates) if (row[c] !== void 0 && row[c].trim() !== "") return row[c].trim();
    return void 0;
  }

  // src/engine/readers/compat/errors.ts
  var texts = {
    camtDocument: { en: "This file is not a CAMT bank statement.", de: "Diese Datei ist kein CAMT-Kontoauszug." },
    camtType: { en: "Use a CAMT.052 or CAMT.053 bank statement.", de: "Verwende einen Kontoauszug im Format CAMT.052 oder CAMT.053." },
    paypalColumns: { en: "Required columns are missing from the PayPal CSV file.", de: "In der PayPal-CSV-Datei fehlen erforderliche Spalten." },
    bankColumns: { en: "Required columns are missing from the VR Bank CSV file.", de: "In der VR-Bank-CSV-Datei fehlen erforderliche Spalten." },
    invalidFile: { en: "This file could not be read. Check the export and try again.", de: "Diese Datei konnte nicht gelesen werden. Pr\xFCfe den Export und versuch es noch einmal." },
    importFailed: { en: "This file could not be imported. Try again in a minute.", de: "Diese Datei konnte nicht importiert werden. Versuch es in einer Minute noch einmal." }
  };
  var ImportFileError = class extends Error {
    constructor(key) {
      super(texts[key].en);
      __publicField(this, "key", key);
    }
  };

  // src/engine/readers/compat/vrbank-csv.ts
  var COLS = {
    ownIban: ["IBAN Auftragskonto", "Auftragskonto", "Kontonummer Auftragskonto"],
    booking: ["Buchungstag", "Buchung", "Buchungsdatum"],
    value: ["Valutadatum", "Wertstellung", "Valuta"],
    name: [
      "Name Zahlungsbeteiligter",
      "Beguenstigter/Zahlungspflichtiger",
      "Beg\xFCnstigter/Zahlungspflichtiger",
      "Auftraggeber/Empf\xE4nger",
      "Empf\xE4nger/Zahlungspflichtiger",
      "Zahlungsbeteiligter"
    ],
    bookingText: ["Buchungstext", "Buchungsart", "Umsatzart", "Vorgang"],
    purpose: ["Verwendungszweck", "Vorgang/Verwendungszweck", "Verwendungszweck 1"],
    amount: ["Betrag", "Umsatz", "Betrag (EUR)"],
    currency: ["Waehrung", "W\xE4hrung"],
    sign: ["Soll/Haben", "S/H", "Soll-/Haben", "Soll-/Habenkennzeichen"],
    balance: ["Saldo nach Buchung", "Saldo"]
  };
  function detectDelimiter(content) {
    const firstLine = content.split(/\r?\n/)[0] ?? "";
    return (firstLine.match(/;/g)?.length ?? 0) >= (firstLine.match(/,/g)?.length ?? 0) ? ";" : ",";
  }
  function parseVrBankCsv(content, readDate = parseDateFlexible) {
    const rows = parse(content, {
      columns: true,
      delimiter: detectDelimiter(content),
      skip_empty_lines: true,
      bom: true,
      relax_column_count: true,
      trim: true
    });
    if (rows.length === 0) {
      return { source: "bank", account: { name: "VR Bank", currency: "EUR" }, transactions: [] };
    }
    const headers = Object.keys(rows[0]);
    const hasAmount = COLS.amount.some((c) => headers.includes(c));
    const hasDate = COLS.booking.some((c) => headers.includes(c));
    if (!hasAmount || !hasDate) {
      throw new ImportFileError("bankColumns");
    }
    let iban;
    let currency = "EUR";
    const transactions = [];
    for (const row of rows) {
      const rawAmount = pick(row, COLS.amount);
      if (rawAmount === void 0) continue;
      let amount2 = parseAmount(rawAmount);
      const sh = pick(row, COLS.sign);
      if (sh && /^(s|d|soll)/i.test(sh) && !amount2.startsWith("-")) amount2 = `-${amount2}`;
      iban = iban || pick(row, COLS.ownIban);
      const ccy = currencyCode(pick(row, COLS.currency)) ?? "EUR";
      currency = ccy;
      const bookingDate = readDate(pick(row, COLS.booking) ?? "");
      if (Number.isNaN(bookingDate.getTime())) continue;
      const valueRaw = pick(row, COLS.value);
      const valueDate = valueRaw ? readDate(valueRaw) : null;
      const purpose = pick(row, COLS.purpose) || pick(row, COLS.bookingText) || "(no description)";
      const counterparty = pick(row, COLS.name) || null;
      const balanceRaw = pick(row, COLS.balance);
      const externalId = sha1(`${bookingDate.toISOString()}|${amount2}|${purpose}|${counterparty ?? ""}`).slice(0, 24);
      transactions.push({
        externalId,
        bookingDate,
        valueDate: valueDate && !Number.isNaN(valueDate.getTime()) ? valueDate : null,
        amount: amount2,
        balance: balanceRaw ? parseAmount(balanceRaw) : null,
        currency: ccy,
        description: purpose,
        counterparty,
        raw: row
      });
    }
    return {
      source: "bank",
      account: { name: iban ? `VR Bank \u2022\u2022${iban.slice(-4)}` : "VR Bank", iban, currency },
      transactions
    };
  }

  // node_modules/fast-xml-parser/src/util.js
  var nameStartChar = ":A-Za-z_\\u00C0-\\u00D6\\u00D8-\\u00F6\\u00F8-\\u02FF\\u0370-\\u037D\\u037F-\\u1FFF\\u200C-\\u200D\\u2070-\\u218F\\u2C00-\\u2FEF\\u3001-\\uD7FF\\uF900-\\uFDCF\\uFDF0-\\uFFFD";
  var nameChar = nameStartChar + "\\-.\\d\\u00B7\\u0300-\\u036F\\u203F-\\u2040";
  var nameRegexp = "[" + nameStartChar + "][" + nameChar + "]*";
  var regexName = new RegExp("^" + nameRegexp + "$");
  function getAllMatches(string, regex) {
    const matches = [];
    let match = regex.exec(string);
    while (match) {
      const allmatches = [];
      allmatches.startIndex = regex.lastIndex - match[0].length;
      const len = match.length;
      for (let index = 0; index < len; index++) {
        allmatches.push(match[index]);
      }
      matches.push(allmatches);
      match = regex.exec(string);
    }
    return matches;
  }
  var isName = function(string) {
    const match = regexName.exec(string);
    return !(match === null || typeof match === "undefined");
  };
  function isExist(v) {
    return typeof v !== "undefined";
  }
  var DANGEROUS_PROPERTY_NAMES = [
    // '__proto__',
    // 'constructor',
    // 'prototype',
    "hasOwnProperty",
    "toString",
    "valueOf",
    "__defineGetter__",
    "__defineSetter__",
    "__lookupGetter__",
    "__lookupSetter__"
  ];
  var criticalProperties = ["__proto__", "constructor", "prototype"];

  // node_modules/fast-xml-parser/src/validator.js
  var defaultOptions = {
    allowBooleanAttributes: false,
    //A tag can have attributes without any value
    unpairedTags: []
  };
  function validate(xmlData, options) {
    options = Object.assign({}, defaultOptions, options);
    const tags = [];
    let tagFound = false;
    let reachedRoot = false;
    if (xmlData[0] === "\uFEFF") {
      xmlData = xmlData.substr(1);
    }
    for (let i2 = 0; i2 < xmlData.length; i2++) {
      if (xmlData[i2] === "<" && xmlData[i2 + 1] === "?") {
        i2 += 2;
        i2 = readPI(xmlData, i2);
        if (i2.err) return i2;
      } else if (xmlData[i2] === "<") {
        let tagStartPos = i2;
        i2++;
        if (xmlData[i2] === "!") {
          i2 = readCommentAndCDATA(xmlData, i2);
          continue;
        } else {
          let closingTag = false;
          if (xmlData[i2] === "/") {
            closingTag = true;
            i2++;
          }
          let tagName = "";
          for (; i2 < xmlData.length && xmlData[i2] !== ">" && xmlData[i2] !== " " && xmlData[i2] !== "	" && xmlData[i2] !== "\n" && xmlData[i2] !== "\r"; i2++) {
            tagName += xmlData[i2];
          }
          tagName = tagName.trim();
          if (tagName[tagName.length - 1] === "/") {
            tagName = tagName.substring(0, tagName.length - 1);
            i2--;
          }
          if (!validateTagName(tagName)) {
            let msg;
            if (tagName.trim().length === 0) {
              msg = "Invalid space after '<'.";
            } else {
              msg = "Tag '" + tagName + "' is an invalid name.";
            }
            return getErrorObject("InvalidTag", msg, getLineNumberForPosition(xmlData, i2));
          }
          const result = readAttributeStr(xmlData, i2);
          if (result === false) {
            return getErrorObject("InvalidAttr", "Attributes for '" + tagName + "' have open quote.", getLineNumberForPosition(xmlData, i2));
          }
          let attrStr = result.value;
          i2 = result.index;
          if (attrStr[attrStr.length - 1] === "/") {
            const attrStrStart = i2 - attrStr.length;
            attrStr = attrStr.substring(0, attrStr.length - 1);
            const isValid = validateAttributeString(attrStr, options);
            if (isValid === true) {
              tagFound = true;
            } else {
              return getErrorObject(isValid.err.code, isValid.err.msg, getLineNumberForPosition(xmlData, attrStrStart + isValid.err.line));
            }
          } else if (closingTag) {
            if (!result.tagClosed) {
              return getErrorObject("InvalidTag", "Closing tag '" + tagName + "' doesn't have proper closing.", getLineNumberForPosition(xmlData, i2));
            } else if (attrStr.trim().length > 0) {
              return getErrorObject("InvalidTag", "Closing tag '" + tagName + "' can't have attributes or invalid starting.", getLineNumberForPosition(xmlData, tagStartPos));
            } else if (tags.length === 0) {
              return getErrorObject("InvalidTag", "Closing tag '" + tagName + "' has not been opened.", getLineNumberForPosition(xmlData, tagStartPos));
            } else {
              const otg = tags.pop();
              if (tagName !== otg.tagName) {
                let openPos = getLineNumberForPosition(xmlData, otg.tagStartPos);
                return getErrorObject(
                  "InvalidTag",
                  "Expected closing tag '" + otg.tagName + "' (opened in line " + openPos.line + ", col " + openPos.col + ") instead of closing tag '" + tagName + "'.",
                  getLineNumberForPosition(xmlData, tagStartPos)
                );
              }
              if (tags.length == 0) {
                reachedRoot = true;
              }
            }
          } else {
            const isValid = validateAttributeString(attrStr, options);
            if (isValid !== true) {
              return getErrorObject(isValid.err.code, isValid.err.msg, getLineNumberForPosition(xmlData, i2 - attrStr.length + isValid.err.line));
            }
            if (reachedRoot === true) {
              return getErrorObject("InvalidXml", "Multiple possible root nodes found.", getLineNumberForPosition(xmlData, i2));
            } else if (options.unpairedTags.indexOf(tagName) !== -1) {
            } else {
              tags.push({ tagName, tagStartPos });
            }
            tagFound = true;
          }
          for (i2++; i2 < xmlData.length; i2++) {
            if (xmlData[i2] === "<") {
              if (xmlData[i2 + 1] === "!") {
                i2++;
                i2 = readCommentAndCDATA(xmlData, i2);
                continue;
              } else if (xmlData[i2 + 1] === "?") {
                i2 = readPI(xmlData, ++i2);
                if (i2.err) return i2;
              } else {
                break;
              }
            } else if (xmlData[i2] === "&") {
              const afterAmp = validateAmpersand(xmlData, i2);
              if (afterAmp == -1)
                return getErrorObject("InvalidChar", "char '&' is not expected.", getLineNumberForPosition(xmlData, i2));
              i2 = afterAmp;
            } else {
              if (reachedRoot === true && !isWhiteSpace(xmlData[i2])) {
                return getErrorObject("InvalidXml", "Extra text at the end", getLineNumberForPosition(xmlData, i2));
              }
            }
          }
          if (xmlData[i2] === "<") {
            i2--;
          }
        }
      } else {
        if (isWhiteSpace(xmlData[i2])) {
          continue;
        }
        return getErrorObject("InvalidChar", "char '" + xmlData[i2] + "' is not expected.", getLineNumberForPosition(xmlData, i2));
      }
    }
    if (!tagFound) {
      return getErrorObject("InvalidXml", "Start tag expected.", 1);
    } else if (tags.length == 1) {
      return getErrorObject("InvalidTag", "Unclosed tag '" + tags[0].tagName + "'.", getLineNumberForPosition(xmlData, tags[0].tagStartPos));
    } else if (tags.length > 0) {
      return getErrorObject("InvalidXml", "Invalid '" + JSON.stringify(tags.map((t) => t.tagName), null, 4).replace(/\r?\n/g, "") + "' found.", { line: 1, col: 1 });
    }
    return true;
  }
  function isWhiteSpace(char) {
    return char === " " || char === "	" || char === "\n" || char === "\r";
  }
  function readPI(xmlData, i2) {
    const start = i2;
    for (; i2 < xmlData.length; i2++) {
      if (xmlData[i2] == "?" || xmlData[i2] == " ") {
        const tagname = xmlData.substr(start, i2 - start);
        if (i2 > 5 && tagname === "xml") {
          return getErrorObject("InvalidXml", "XML declaration allowed only at the start of the document.", getLineNumberForPosition(xmlData, i2));
        } else if (xmlData[i2] == "?" && xmlData[i2 + 1] == ">") {
          i2++;
          break;
        } else {
          continue;
        }
      }
    }
    return i2;
  }
  function readCommentAndCDATA(xmlData, i2) {
    if (xmlData.length > i2 + 5 && xmlData[i2 + 1] === "-" && xmlData[i2 + 2] === "-") {
      for (i2 += 3; i2 < xmlData.length; i2++) {
        if (xmlData[i2] === "-" && xmlData[i2 + 1] === "-" && xmlData[i2 + 2] === ">") {
          i2 += 2;
          break;
        }
      }
    } else if (xmlData.length > i2 + 8 && xmlData[i2 + 1] === "D" && xmlData[i2 + 2] === "O" && xmlData[i2 + 3] === "C" && xmlData[i2 + 4] === "T" && xmlData[i2 + 5] === "Y" && xmlData[i2 + 6] === "P" && xmlData[i2 + 7] === "E") {
      let angleBracketsCount = 1;
      for (i2 += 8; i2 < xmlData.length; i2++) {
        if (xmlData[i2] === "<") {
          angleBracketsCount++;
        } else if (xmlData[i2] === ">") {
          angleBracketsCount--;
          if (angleBracketsCount === 0) {
            break;
          }
        }
      }
    } else if (xmlData.length > i2 + 9 && xmlData[i2 + 1] === "[" && xmlData[i2 + 2] === "C" && xmlData[i2 + 3] === "D" && xmlData[i2 + 4] === "A" && xmlData[i2 + 5] === "T" && xmlData[i2 + 6] === "A" && xmlData[i2 + 7] === "[") {
      for (i2 += 8; i2 < xmlData.length; i2++) {
        if (xmlData[i2] === "]" && xmlData[i2 + 1] === "]" && xmlData[i2 + 2] === ">") {
          i2 += 2;
          break;
        }
      }
    }
    return i2;
  }
  var doubleQuote = '"';
  var singleQuote = "'";
  function readAttributeStr(xmlData, i2) {
    let attrStr = "";
    let startChar = "";
    let tagClosed = false;
    for (; i2 < xmlData.length; i2++) {
      if (xmlData[i2] === doubleQuote || xmlData[i2] === singleQuote) {
        if (startChar === "") {
          startChar = xmlData[i2];
        } else if (startChar !== xmlData[i2]) {
        } else {
          startChar = "";
        }
      } else if (xmlData[i2] === ">") {
        if (startChar === "") {
          tagClosed = true;
          break;
        }
      }
      attrStr += xmlData[i2];
    }
    if (startChar !== "") {
      return false;
    }
    return {
      value: attrStr,
      index: i2,
      tagClosed
    };
  }
  function scanAttributeTokens(attrStr) {
    const tokens = [];
    const len = attrStr.length;
    let i2 = 0;
    while (i2 < len) {
      const tokenStart = i2;
      while (i2 < len && isWhiteSpace(attrStr[i2])) i2++;
      if (i2 >= len) break;
      if (attrStr[i2] === "=") {
        i2++;
        continue;
      }
      const leadingWs = attrStr.slice(tokenStart, i2);
      const nameStart = i2;
      while (i2 < len && !isWhiteSpace(attrStr[i2]) && attrStr[i2] !== "=") i2++;
      const name = attrStr.slice(nameStart, i2);
      let equalsGroup;
      let j = i2;
      while (j < len && isWhiteSpace(attrStr[j])) j++;
      if (j < len && attrStr[j] === "=") {
        equalsGroup = attrStr.slice(i2, j + 1);
        i2 = j + 1;
      }
      let quoteChar;
      let value;
      let k = i2;
      while (k < len && isWhiteSpace(attrStr[k])) k++;
      if (k < len && (attrStr[k] === '"' || attrStr[k] === "'")) {
        const valueStart = k + 1;
        const closeIdx = attrStr.indexOf(attrStr[k], valueStart);
        if (closeIdx !== -1) {
          quoteChar = attrStr[k];
          value = attrStr.slice(valueStart, closeIdx);
          i2 = closeIdx + 1;
        }
      }
      const token = { startIndex: tokenStart };
      token[1] = leadingWs;
      token[2] = name;
      token[3] = equalsGroup;
      token[4] = quoteChar !== void 0 ? true : void 0;
      token[5] = quoteChar;
      token[6] = value;
      tokens.push(token);
    }
    return tokens;
  }
  function validateAttributeString(attrStr, options) {
    const matches = scanAttributeTokens(attrStr);
    const attrNames = {};
    for (let i2 = 0; i2 < matches.length; i2++) {
      if (matches[i2][1].length === 0) {
        return getErrorObject("InvalidAttr", "Attribute '" + matches[i2][2] + "' has no space in starting.", getPositionFromMatch(matches[i2]));
      } else if (matches[i2][3] !== void 0 && matches[i2][4] === void 0) {
        return getErrorObject("InvalidAttr", "Attribute '" + matches[i2][2] + "' is without value.", getPositionFromMatch(matches[i2]));
      } else if (matches[i2][3] === void 0 && !options.allowBooleanAttributes) {
        return getErrorObject("InvalidAttr", "boolean attribute '" + matches[i2][2] + "' is not allowed.", getPositionFromMatch(matches[i2]));
      }
      const attrName = matches[i2][2];
      if (!validateAttrName(attrName)) {
        return getErrorObject("InvalidAttr", "Attribute '" + attrName + "' is an invalid name.", getPositionFromMatch(matches[i2]));
      }
      if (!Object.prototype.hasOwnProperty.call(attrNames, attrName)) {
        attrNames[attrName] = 1;
      } else {
        return getErrorObject("InvalidAttr", "Attribute '" + attrName + "' is repeated.", getPositionFromMatch(matches[i2]));
      }
    }
    return true;
  }
  function validateNumberAmpersand(xmlData, i2) {
    let re = /\d/;
    if (xmlData[i2] === "x") {
      i2++;
      re = /[\da-fA-F]/;
    }
    for (; i2 < xmlData.length; i2++) {
      if (xmlData[i2] === ";")
        return i2;
      if (!xmlData[i2].match(re))
        break;
    }
    return -1;
  }
  function validateAmpersand(xmlData, i2) {
    i2++;
    if (xmlData[i2] === ";")
      return -1;
    if (xmlData[i2] === "#") {
      i2++;
      return validateNumberAmpersand(xmlData, i2);
    }
    let count = 0;
    for (; i2 < xmlData.length; i2++, count++) {
      if (xmlData[i2].match(/\w/) && count < 20)
        continue;
      if (xmlData[i2] === ";")
        break;
      return -1;
    }
    return i2;
  }
  function getErrorObject(code, message, lineNumber) {
    return {
      err: {
        code,
        msg: message,
        line: lineNumber.line || lineNumber,
        col: lineNumber.col
      }
    };
  }
  function validateAttrName(attrName) {
    return isName(attrName);
  }
  function validateTagName(tagname) {
    return isName(tagname);
  }
  function getLineNumberForPosition(xmlData, index) {
    const lines = xmlData.substring(0, index).split(/\r?\n/);
    return {
      line: lines.length,
      // column number is last line's length + 1, because column numbering starts at 1:
      col: lines[lines.length - 1].length + 1
    };
  }
  function getPositionFromMatch(match) {
    return match.startIndex + match[1].length;
  }

  // node_modules/@nodable/entities/src/entities.js
  var CURRENCY = {
    cent: "\xA2",
    pound: "\xA3",
    curren: "\xA4",
    yen: "\xA5",
    euro: "\u20AC",
    dollar: "$",
    fnof: "\u0192",
    inr: "\u20B9",
    af: "\u060B",
    birr: "\u1265\u122D",
    peso: "\u20B1",
    rub: "\u20BD",
    won: "\u20A9",
    yuan: "\xA5",
    cedil: "\xB8"
  };
  var XML = {
    amp: "&",
    apos: "'",
    gt: ">",
    lt: "<",
    quot: '"'
  };
  var COMMON_HTML = {
    nbsp: "\xA0",
    copy: "\xA9",
    reg: "\xAE",
    trade: "\u2122",
    mdash: "\u2014",
    ndash: "\u2013",
    hellip: "\u2026",
    laquo: "\xAB",
    raquo: "\xBB",
    lsquo: "\u2018",
    rsquo: "\u2019",
    ldquo: "\u201C",
    rdquo: "\u201D",
    bull: "\u2022",
    para: "\xB6",
    sect: "\xA7",
    deg: "\xB0",
    frac12: "\xBD",
    frac14: "\xBC",
    frac34: "\xBE"
  };

  // node_modules/@nodable/entities/src/EntityDecoder.js
  var ENTITY_ACTION = Object.freeze({
    /** Resolve and expand the entity normally. */
    ALLOW: "allow",
    /** Silently skip this entity — it will not be registered. */
    BLOCK: "block",
    /** Throw an error, aborting entity registration entirely. */
    THROW: "throw"
  });
  var SPECIAL_CHARS = new Set("!?\\\\/[]$%{}^&*()<>|+");
  function validateEntityName(name) {
    if (name[0] === "#") {
      throw new Error(`[EntityReplacer] Invalid character '#' in entity name: "${name}"`);
    }
    for (const ch of name) {
      if (SPECIAL_CHARS.has(ch)) {
        throw new Error(`[EntityReplacer] Invalid character '${ch}' in entity name: "${name}"`);
      }
    }
    return name;
  }
  function mergeEntityMaps(...maps) {
    const out = /* @__PURE__ */ Object.create(null);
    for (const map of maps) {
      if (!map) continue;
      for (const key of Object.keys(map)) {
        const raw = map[key];
        if (typeof raw === "string") {
          out[key] = raw;
        } else if (raw && typeof raw === "object" && raw.val !== void 0) {
          const val = raw.val;
          if (typeof val === "string") {
            out[key] = val;
          }
        }
      }
    }
    return out;
  }
  var LIMIT_TIER_EXTERNAL = "external";
  var LIMIT_TIER_BASE = "base";
  var LIMIT_TIER_ALL = "all";
  function parseLimitTiers(raw) {
    if (!raw || raw === LIMIT_TIER_EXTERNAL) return /* @__PURE__ */ new Set([LIMIT_TIER_EXTERNAL]);
    if (raw === LIMIT_TIER_ALL) return /* @__PURE__ */ new Set([LIMIT_TIER_ALL]);
    if (raw === LIMIT_TIER_BASE) return /* @__PURE__ */ new Set([LIMIT_TIER_BASE]);
    if (Array.isArray(raw)) return new Set(raw);
    return /* @__PURE__ */ new Set([LIMIT_TIER_EXTERNAL]);
  }
  var NCR_LEVEL = Object.freeze({ allow: 0, leave: 1, remove: 2, throw: 3 });
  var XML10_ALLOWED_C0 = /* @__PURE__ */ new Set([9, 10, 13]);
  function parseNCRConfig(ncr) {
    if (!ncr) {
      return { xmlVersion: 1, onLevel: NCR_LEVEL.allow, nullLevel: NCR_LEVEL.remove };
    }
    const xmlVersion = ncr.xmlVersion === 1.1 ? 1.1 : 1;
    const onLevel = NCR_LEVEL[ncr.onNCR] ?? NCR_LEVEL.allow;
    const nullLevel = NCR_LEVEL[ncr.nullNCR] ?? NCR_LEVEL.remove;
    const clampedNull = Math.max(nullLevel, NCR_LEVEL.remove);
    return { xmlVersion, onLevel, nullLevel: clampedNull };
  }
  var EntityDecoder = class {
    /**
     * @param {object} [options]
     * @param {object|null}  [options.namedEntities]        — extra named entities merged into base map
     * @param {object}  [options.limit]                 — security limits
     * @param {number}       [options.limit.maxTotalExpansions=0]  — 0 = unlimited
     * @param {number}       [options.limit.maxExpandedLength=0]   — 0 = unlimited
     * @param {'external'|'base'|'all'|string[]} [options.limit.applyLimitsTo='external']
     *   Which entity tiers count against the security limits:
     *   - 'external' (default) — only input/runtime + persistent external entities
     *   - 'base'               — only DEFAULT_XML_ENTITIES + namedEntities
     *   - 'all'                — every entity regardless of tier
     *   - string[]             — explicit combination, e.g. ['external', 'base']
     * @param {((resolved: string, original: string) => string)|null} [options.postCheck=null]
     * @param {string[]} [options.remove=[]] — entity names (e.g. ['nbsp', '#13']) to delete (replace with empty string)
     * @param {string[]} [options.leave=[]]  — entity names to keep as literal (unchanged in output)
     * @param {object}   [options.ncr]       — Numeric Character Reference controls
     * @param {1.0|1.1}  [options.ncr.xmlVersion=1.0]
     *   XML version governing which codepoint ranges are restricted:
     *   - 1.0 — C0 controls U+0001–U+001F (except U+0009/000A/000D) are prohibited
     *   - 1.1 — C0 controls are allowed when written as NCRs; C1 (U+007F–U+009F) decoded as-is
     * @param {'allow'|'leave'|'remove'|'throw'} [options.ncr.onNCR='allow']
     *   Base action for numeric references. Severity order: allow < leave < remove < throw.
     *   For codepoint ranges that carry a minimum level (surrogates → remove, XML 1.0 C0 → remove),
     *   the effective action is max(onNCR, rangeMinimum).
     * @param {'remove'|'throw'} [options.ncr.nullNCR='remove']
     *   Action for U+0000 (null). 'allow' and 'leave' are clamped to 'remove' since null is never safe.
     * @param {((name: string, value: string) => 'allow'|'block'|'throw')|null} [options.onExternalEntity=null]
     *   Hook called when an external entity is registered via `setExternalEntities()` or
     *   `addExternalEntity()`. Return `ENTITY_ACTION.ALLOW` to accept the entity,
     *   `ENTITY_ACTION.BLOCK` to silently skip it, or `ENTITY_ACTION.THROW` to abort with an error.
     * @param {((name: string, value: string) => 'allow'|'block'|'throw')|null} [options.onInputEntity=null]
     *   Hook called when an input entity is registered via `addInputEntities()`. Return
     *   `ENTITY_ACTION.ALLOW` to accept, `ENTITY_ACTION.BLOCK` to silently skip, or
     *   `ENTITY_ACTION.THROW` to abort with an error.
     */
    constructor(options = {}) {
      this._limit = options.limit || {};
      this._maxTotalExpansions = this._limit.maxTotalExpansions || 0;
      this._maxExpandedLength = this._limit.maxExpandedLength || 0;
      this._postCheck = typeof options.postCheck === "function" ? options.postCheck : (r) => r;
      this._limitTiers = parseLimitTiers(this._limit.applyLimitsTo ?? LIMIT_TIER_EXTERNAL);
      this._numericAllowed = options.numericAllowed ?? true;
      this._baseMap = mergeEntityMaps(XML, options.namedEntities || null);
      this._externalMap = /* @__PURE__ */ Object.create(null);
      this._inputMap = /* @__PURE__ */ Object.create(null);
      this._totalExpansions = 0;
      this._expandedLength = 0;
      this._removeSet = new Set(options.remove && Array.isArray(options.remove) ? options.remove : []);
      this._leaveSet = new Set(options.leave && Array.isArray(options.leave) ? options.leave : []);
      const ncrCfg = parseNCRConfig(options.ncr);
      this._ncrXmlVersion = ncrCfg.xmlVersion;
      this._ncrOnLevel = ncrCfg.onLevel;
      this._ncrNullLevel = ncrCfg.nullLevel;
      this._onExternalEntity = typeof options.onExternalEntity === "function" ? options.onExternalEntity : null;
      this._onInputEntity = typeof options.onInputEntity === "function" ? options.onInputEntity : null;
    }
    // -------------------------------------------------------------------------
    // Private: registration hook dispatch
    // -------------------------------------------------------------------------
    /**
     * Invoke a registration hook for a single entity name/value pair.
     * Returns true when the entity should be accepted, false when it should be
     * silently skipped (BLOCK), and throws when the hook returns THROW.
     *
     * @param {((name: string, value: string) => 'allow'|'block'|'throw')|null} hook
     * @param {string} name
     * @param {string} value
     * @param {string} context  — used in error messages ('external' | 'input')
     * @returns {boolean}  true = accept, false = skip
     */
    _applyRegistrationHook(hook, name, value, context) {
      if (!hook) return true;
      const action = hook(name, value);
      if (action === ENTITY_ACTION.BLOCK) return false;
      if (action === ENTITY_ACTION.THROW) {
        throw new Error(
          `[EntityDecoder] Registration of ${context} entity "&${name};" was rejected by hook`
        );
      }
      return true;
    }
    // -------------------------------------------------------------------------
    // Persistent external entity registration
    // -------------------------------------------------------------------------
    /**
     * Replace the full set of persistent external entities.
     * All keys are validated — throws on invalid characters.
     * If `onExternalEntity` is set, it is called once per entry; entries that
     * return `ENTITY_ACTION.BLOCK` are silently omitted, `ENTITY_ACTION.THROW`
     * aborts the whole call.
     * @param {Record<string, string | { regex?: RegExp, val: string }>} map
     */
    setExternalEntities(map) {
      if (map) {
        for (const key of Object.keys(map)) {
          validateEntityName(key);
        }
      }
      if (!this._onExternalEntity) {
        this._externalMap = mergeEntityMaps(map);
        return;
      }
      const flat = mergeEntityMaps(map);
      const filtered = /* @__PURE__ */ Object.create(null);
      for (const [name, value] of Object.entries(flat)) {
        if (this._applyRegistrationHook(this._onExternalEntity, name, value, "external")) {
          filtered[name] = value;
        }
      }
      this._externalMap = filtered;
    }
    /**
     * Add a single persistent external entity.
     * If `onExternalEntity` is set it is called before the entity is stored;
     * `ENTITY_ACTION.BLOCK` silently skips storage, `ENTITY_ACTION.THROW` raises.
     * @param {string} key
     * @param {string} value
     */
    addExternalEntity(key, value) {
      validateEntityName(key);
      if (typeof value === "string" && value.indexOf("&") === -1) {
        if (this._applyRegistrationHook(this._onExternalEntity, key, value, "external")) {
          this._externalMap[key] = value;
        }
      }
    }
    // -------------------------------------------------------------------------
    // Input / runtime entity registration (per document)
    // -------------------------------------------------------------------------
    /**
     * Inject DOCTYPE entities for the current document.
     * Also resets per-document expansion counters.
     * If `onInputEntity` is set it is called once per entry; entries returning
     * `ENTITY_ACTION.BLOCK` are silently omitted, `ENTITY_ACTION.THROW` aborts.
     * @param {Record<string, string | { regx?: RegExp, regex?: RegExp, val: string }>} map
     */
    addInputEntities(map) {
      this._totalExpansions = 0;
      this._expandedLength = 0;
      if (!this._onInputEntity) {
        this._inputMap = mergeEntityMaps(map);
        return;
      }
      const flat = mergeEntityMaps(map);
      const filtered = /* @__PURE__ */ Object.create(null);
      for (const [name, value] of Object.entries(flat)) {
        if (this._applyRegistrationHook(this._onInputEntity, name, value, "input")) {
          filtered[name] = value;
        }
      }
      this._inputMap = filtered;
    }
    // -------------------------------------------------------------------------
    // Per-document reset
    // -------------------------------------------------------------------------
    /**
     * Wipe input/runtime entities and reset counters.
     * Call this before processing each new document.
     * @returns {this}
     */
    reset() {
      this._inputMap = /* @__PURE__ */ Object.create(null);
      this._totalExpansions = 0;
      this._expandedLength = 0;
      return this;
    }
    // -------------------------------------------------------------------------
    // XML version (can be set after construction, e.g. once parser reads <?xml?>)
    // -------------------------------------------------------------------------
    /**
     * Update the XML version used for NCR classification.
     * Call this as soon as the document's `<?xml version="...">` declaration is parsed.
     * @param {1.0|1.1|number} version
     */
    setXmlVersion(version2) {
      this._ncrXmlVersion = version2 === 1.1 ? 1.1 : 1;
    }
    // -------------------------------------------------------------------------
    // Primary API
    // -------------------------------------------------------------------------
    /**
     * Replace all entity references in `str` in a single pass.
     *
     * @param {string} str
     * @returns {string}
     */
    decode(str) {
      if (typeof str !== "string" || str.length === 0) return str;
      if (str.indexOf("&") === -1) return str;
      const original = str;
      const chunks = [];
      const len = str.length;
      let last2 = 0;
      let i2 = 0;
      const limitExpansions = this._maxTotalExpansions > 0;
      const limitLength = this._maxExpandedLength > 0;
      const checkLimits = limitExpansions || limitLength;
      while (i2 < len) {
        if (str.charCodeAt(i2) !== 38) {
          i2++;
          continue;
        }
        let j = i2 + 1;
        while (j < len && str.charCodeAt(j) !== 59 && j - i2 <= 32) j++;
        if (j >= len || str.charCodeAt(j) !== 59) {
          i2++;
          continue;
        }
        const token = str.slice(i2 + 1, j);
        if (token.length === 0) {
          i2++;
          continue;
        }
        let replacement;
        let tier;
        if (this._removeSet.has(token)) {
          replacement = "";
          if (tier === void 0) {
            tier = LIMIT_TIER_EXTERNAL;
          }
        } else if (this._leaveSet.has(token)) {
          i2++;
          continue;
        } else if (token.charCodeAt(0) === 35) {
          const ncrResult = this._resolveNCR(token);
          if (ncrResult === void 0) {
            i2++;
            continue;
          }
          replacement = ncrResult;
          tier = LIMIT_TIER_BASE;
        } else {
          const resolved = this._resolveName(token);
          replacement = resolved?.value;
          tier = resolved?.tier;
        }
        if (replacement === void 0) {
          i2++;
          continue;
        }
        if (i2 > last2) chunks.push(str.slice(last2, i2));
        chunks.push(replacement);
        last2 = j + 1;
        i2 = last2;
        if (checkLimits && this._tierCounts(tier)) {
          if (limitExpansions) {
            this._totalExpansions++;
            if (this._totalExpansions > this._maxTotalExpansions) {
              throw new Error(
                `[EntityReplacer] Entity expansion count limit exceeded: ${this._totalExpansions} > ${this._maxTotalExpansions}`
              );
            }
          }
          if (limitLength) {
            const delta = replacement.length - (token.length + 2);
            if (delta > 0) {
              this._expandedLength += delta;
              if (this._expandedLength > this._maxExpandedLength) {
                throw new Error(
                  `[EntityReplacer] Expanded content length limit exceeded: ${this._expandedLength} > ${this._maxExpandedLength}`
                );
              }
            }
          }
        }
      }
      if (last2 < len) chunks.push(str.slice(last2));
      const result = chunks.length === 0 ? str : chunks.join("");
      return this._postCheck(result, original);
    }
    // -------------------------------------------------------------------------
    // Private: limit tier check
    // -------------------------------------------------------------------------
    /**
     * Returns true if a resolved entity of the given tier should count
     * against the expansion/length limits.
     * @param {string} tier  — LIMIT_TIER_EXTERNAL | LIMIT_TIER_BASE
     * @returns {boolean}
     */
    _tierCounts(tier) {
      if (this._limitTiers.has(LIMIT_TIER_ALL)) return true;
      return this._limitTiers.has(tier);
    }
    // -------------------------------------------------------------------------
    // Private: entity resolution
    // -------------------------------------------------------------------------
    /**
     * Resolve a named entity token (without & and ;).
     * Priority: inputMap > externalMap > baseMap
     * Returns the resolved value tagged with its limit tier.
     *
     * @param {string} name
     * @returns {{ value: string, tier: string }|undefined}
     */
    _resolveName(name) {
      if (name in this._inputMap) return { value: this._inputMap[name], tier: LIMIT_TIER_EXTERNAL };
      if (name in this._externalMap) return { value: this._externalMap[name], tier: LIMIT_TIER_EXTERNAL };
      if (name in this._baseMap) return { value: this._baseMap[name], tier: LIMIT_TIER_BASE };
      return void 0;
    }
    /**
     * Classify a codepoint and return the minimum action level that must be applied.
     * Returns -1 when no minimum is imposed (normal allow path).
     *
     * Ranges checked (in priority order):
     *   1. U+0000            — null, governed by nullNCR (always ≥ remove)
     *   2. U+D800–U+DFFF     — surrogates, always prohibited (min: remove)
     *   3. U+0001–U+001F \ {0x09,0x0A,0x0D}  — XML 1.0 restricted C0 (min: remove)
     *      (skipped in XML 1.1 — C0 controls are allowed when written as NCRs)
     *
     * @param {number} cp  — codepoint
     * @returns {number}   — minimum NCR_LEVEL value, or -1 for no restriction
     */
    _classifyNCR(cp) {
      if (cp === 0) return this._ncrNullLevel;
      if (cp >= 55296 && cp <= 57343) return NCR_LEVEL.remove;
      if (this._ncrXmlVersion === 1) {
        if (cp >= 1 && cp <= 31 && !XML10_ALLOWED_C0.has(cp)) return NCR_LEVEL.remove;
      }
      return -1;
    }
    /**
     * Execute a resolved NCR action.
     *
     * @param {number} action   — NCR_LEVEL value
     * @param {string} token    — raw token (e.g. '#38') for error messages
     * @param {number} cp       — codepoint, used only for error messages
     * @returns {string|undefined}
     *   - decoded character string  → 'allow'
     *   - ''                        → 'remove'
     *   - undefined                 → 'leave' (caller must skip past '&' only)
     *   - throws Error              → 'throw'
     */
    _applyNCRAction(action, token, cp) {
      switch (action) {
        case NCR_LEVEL.allow:
          return String.fromCodePoint(cp);
        case NCR_LEVEL.remove:
          return "";
        case NCR_LEVEL.leave:
          return void 0;
        // signal: keep literal
        case NCR_LEVEL.throw:
          throw new Error(
            `[EntityDecoder] Prohibited numeric character reference &${token}; (U+${cp.toString(16).toUpperCase().padStart(4, "0")})`
          );
        default:
          return String.fromCodePoint(cp);
      }
    }
    /**
     * Full NCR resolution pipeline for a numeric token.
     *
     * Steps:
     *   1. Parse the codepoint (decimal or hex).
     *   2. Validate the raw codepoint range (NaN, <0, >0x10FFFF).
     *   3. If numericAllowed is false and no minimum restriction applies → leave as-is.
     *   4. Classify the codepoint to find the minimum required action level.
     *   5. Resolve effective action = max(onNCR, minimum).
     *   6. Apply and return.
     *
     * @param {string} token  — e.g. '#38', '#x26', '#X26'
     * @returns {string|undefined}
     *   - string (incl. '')  — replacement ('' = remove)
     *   - undefined          — leave original &token; as-is
     */
    _resolveNCR(token) {
      const second = token.charCodeAt(1);
      let cp;
      if (second === 120 || second === 88) {
        cp = parseInt(token.slice(2), 16);
      } else {
        cp = parseInt(token.slice(1), 10);
      }
      if (Number.isNaN(cp) || cp < 0 || cp > 1114111) return void 0;
      const minimum = this._classifyNCR(cp);
      if (!this._numericAllowed && minimum < NCR_LEVEL.remove) return void 0;
      const effective = minimum === -1 ? this._ncrOnLevel : Math.max(this._ncrOnLevel, minimum);
      return this._applyNCRAction(effective, token, cp);
    }
  };

  // node_modules/fast-xml-parser/src/xmlparser/OptionsBuilder.js
  var defaultOnDangerousProperty = (name) => {
    if (DANGEROUS_PROPERTY_NAMES.includes(name)) {
      return "__" + name;
    }
    return name;
  };
  var defaultOptions2 = {
    preserveOrder: false,
    attributeNamePrefix: "@_",
    attributesGroupName: false,
    textNodeName: "#text",
    ignoreAttributes: true,
    removeNSPrefix: false,
    // remove NS from tag name or attribute name if true
    allowBooleanAttributes: false,
    //a tag can have attributes without any value
    //ignoreRootElement : false,
    parseTagValue: true,
    parseAttributeValue: false,
    trimValues: true,
    //Trim string values of tag and attributes
    cdataPropName: false,
    numberParseOptions: {
      hex: true,
      leadingZeros: true,
      eNotation: true,
      unicode: false
    },
    tagValueProcessor: function(tagName, val) {
      return val;
    },
    attributeValueProcessor: function(attrName, val) {
      return val;
    },
    stopNodes: [],
    //nested tags will not be parsed even for errors
    alwaysCreateTextNode: false,
    isArray: () => false,
    commentPropName: false,
    unpairedTags: [],
    processEntities: true,
    htmlEntities: false,
    entityDecoder: null,
    ignoreDeclaration: false,
    ignorePiTags: false,
    transformTagName: false,
    transformAttributeName: false,
    updateTag: function(tagName, jPath, attrs) {
      return tagName;
    },
    // skipEmptyListItem: false
    captureMetaData: false,
    maxNestedTags: 100,
    strictReservedNames: true,
    jPath: true,
    // if true, pass jPath string to callbacks; if false, pass matcher instance
    onDangerousProperty: defaultOnDangerousProperty
  };
  function validatePropertyName(propertyName, optionName) {
    if (typeof propertyName !== "string") {
      return;
    }
    const normalized = propertyName.toLowerCase();
    if (DANGEROUS_PROPERTY_NAMES.some((dangerous) => normalized === dangerous.toLowerCase())) {
      throw new Error(
        `[SECURITY] Invalid ${optionName}: "${propertyName}" is a reserved JavaScript keyword that could cause prototype pollution`
      );
    }
    if (criticalProperties.some((dangerous) => normalized === dangerous.toLowerCase())) {
      throw new Error(
        `[SECURITY] Invalid ${optionName}: "${propertyName}" is a reserved JavaScript keyword that could cause prototype pollution`
      );
    }
  }
  function normalizeProcessEntities(value, htmlEntities) {
    if (typeof value === "boolean") {
      return {
        enabled: value,
        // true or false
        maxEntitySize: 1e4,
        maxExpansionDepth: 1e4,
        maxTotalExpansions: Infinity,
        maxExpandedLength: 1e5,
        maxEntityCount: 1e3,
        allowedTags: null,
        tagFilter: null,
        appliesTo: "all"
      };
    }
    if (typeof value === "object" && value !== null) {
      return {
        enabled: value.enabled !== false,
        maxEntitySize: Math.max(1, value.maxEntitySize ?? 1e4),
        maxExpansionDepth: Math.max(1, value.maxExpansionDepth ?? 1e4),
        maxTotalExpansions: Math.max(1, value.maxTotalExpansions ?? Infinity),
        maxExpandedLength: Math.max(1, value.maxExpandedLength ?? 1e5),
        maxEntityCount: Math.max(1, value.maxEntityCount ?? 1e3),
        allowedTags: value.allowedTags ?? null,
        tagFilter: value.tagFilter ?? null,
        appliesTo: value.appliesTo ?? "all"
      };
    }
    return normalizeProcessEntities(true);
  }
  var buildOptions = function(options) {
    const built = Object.assign({}, defaultOptions2, options);
    const propertyNameOptions = [
      { value: built.attributeNamePrefix, name: "attributeNamePrefix" },
      { value: built.attributesGroupName, name: "attributesGroupName" },
      { value: built.textNodeName, name: "textNodeName" },
      { value: built.cdataPropName, name: "cdataPropName" },
      { value: built.commentPropName, name: "commentPropName" }
    ];
    for (const { value, name } of propertyNameOptions) {
      if (value) {
        validatePropertyName(value, name);
      }
    }
    if (built.onDangerousProperty === null) {
      built.onDangerousProperty = defaultOnDangerousProperty;
    }
    built.processEntities = normalizeProcessEntities(built.processEntities, built.htmlEntities);
    built.unpairedTagsSet = new Set(built.unpairedTags);
    if (built.stopNodes && Array.isArray(built.stopNodes)) {
      built.stopNodes = built.stopNodes.map((node2) => {
        if (typeof node2 === "string" && node2.startsWith("*.")) {
          return ".." + node2.substring(2);
        }
        return node2;
      });
    }
    return built;
  };

  // node_modules/fast-xml-parser/src/xmlparser/xmlNode.js
  var METADATA_SYMBOL;
  if (typeof Symbol !== "function") {
    METADATA_SYMBOL = "@@xmlMetadata";
  } else {
    METADATA_SYMBOL = /* @__PURE__ */ Symbol("XML Node Metadata");
  }
  var XmlNode = class {
    constructor(tagname) {
      this.tagname = tagname;
      this.child = [];
      this[":@"] = /* @__PURE__ */ Object.create(null);
    }
    add(key, val) {
      if (key === "__proto__") key = "#__proto__";
      this.child.push({ [key]: val });
    }
    addChild(node2, startIndex) {
      if (node2.tagname === "__proto__") node2.tagname = "#__proto__";
      if (node2[":@"] && Object.keys(node2[":@"]).length > 0) {
        this.child.push({ [node2.tagname]: node2.child, [":@"]: node2[":@"] });
      } else {
        this.child.push({ [node2.tagname]: node2.child });
      }
      this.addStartIndex(startIndex);
    }
    addStartIndex(startIndex) {
      if (startIndex !== void 0) {
        this.child[this.child.length - 1][METADATA_SYMBOL] = { startIndex };
      }
    }
    addEndIndex(endIndex) {
      const lastChild = this.child[this.child.length - 1];
      if (lastChild !== void 0 && lastChild[METADATA_SYMBOL] !== void 0 && lastChild[METADATA_SYMBOL].endIndex === void 0) {
        lastChild[METADATA_SYMBOL].endIndex = endIndex;
      }
    }
    /** symbol used for metadata */
    static getMetaDataSymbol() {
      return METADATA_SYMBOL;
    }
  };

  // node_modules/xml-naming/src/index.js
  var nameStartChar10 = ":A-Za-z_\xC0-\xD6\xD8-\xF6\xF8-\u02FF\u0370-\u037D\u037F-\u0486\u0488-\u1FFF\u200C-\u200D\u2070-\u218F\u2C00-\u2FEF\u3001-\uD7FF\uF900-\uFDCF\uFDF0-\uFFFD";
  var nameChar10 = nameStartChar10 + "\\-\\.\\d\xB7\u0300-\u036F\u203F-\u2040";
  var nameStartChar11 = ":A-Za-z_\xC0-\u02FF\u0370-\u037D\u037F-\u0486\u0488-\u1FFF\u200C-\u200D\u2070-\u218F\u2C00-\u2FEF\u3001-\uD7FF\uF900-\uFDCF\uFDF0-\uFFFD\u{10000}-\u{EFFFF}";
  var nameChar11 = nameStartChar11 + "\\-\\.\\d\xB7\u0300-\u036F\u0487\u203F-\u2040";
  var XML_WS = "\\x20\\x09\\x0D\\x0A";
  var buildRegexes = (startChar, char, flags = "") => {
    const ncStart = startChar.replace(":", "");
    const ncChar = char.replace(":", "");
    const ncNamePat = `[${ncStart}][${ncChar}]*`;
    return {
      name: new RegExp(`^[${startChar}][${char}]*$`, flags),
      ncName: new RegExp(`^${ncNamePat}$`, flags),
      qName: new RegExp(`^${ncNamePat}(?::${ncNamePat})?$`, flags),
      nmToken: new RegExp(`^[${char}]+$`, flags),
      nmTokens: new RegExp(`^[${char}]+(?:[${XML_WS}]+[${char}]+)*$`, flags)
    };
  };
  var regexes10 = buildRegexes(nameStartChar10, nameChar10);
  var regexes11 = buildRegexes(nameStartChar11, nameChar11, "u");
  var nameStartCharAscii = ":A-Za-z_";
  var nameCharAscii = nameStartCharAscii + "\\-\\.\\d";
  var regexesAscii = buildRegexes(nameStartCharAscii, nameCharAscii);
  var getRegexes = (xmlVersion = "1.0", asciiOnly = false) => {
    if (asciiOnly) return regexesAscii;
    return xmlVersion === "1.1" ? regexes11 : regexes10;
  };
  var qName = (str, { xmlVersion = "1.0", asciiOnly = false } = {}) => typeof str === "string" && getRegexes(xmlVersion, asciiOnly).qName.test(str);

  // node_modules/fast-xml-parser/src/xmlparser/DocTypeReader.js
  var DocTypeReader = class {
    constructor(options, xmlVersion) {
      this.suppressValidationErr = !options;
      this.options = options;
      this.xmlVersion = xmlVersion || 1;
    }
    setXmlVersion(xmlVersion = 1) {
      this.xmlVersion = xmlVersion;
    }
    readDocType(xmlData, i2) {
      const entities = /* @__PURE__ */ Object.create(null);
      let entityCount = 0;
      if (xmlData[i2 + 3] === "O" && xmlData[i2 + 4] === "C" && xmlData[i2 + 5] === "T" && xmlData[i2 + 6] === "Y" && xmlData[i2 + 7] === "P" && xmlData[i2 + 8] === "E") {
        i2 = i2 + 9;
        let angleBracketsCount = 1;
        let hasBody = false, comment = false;
        let quoteChar = null;
        let exp = "";
        for (; i2 < xmlData.length; i2++) {
          if (quoteChar !== null) {
            if (xmlData[i2] === quoteChar) quoteChar = null;
            exp += xmlData[i2];
            continue;
          }
          if (!hasBody && !comment && (xmlData[i2] === '"' || xmlData[i2] === "'")) {
            quoteChar = xmlData[i2];
            exp += xmlData[i2];
            continue;
          }
          if (xmlData[i2] === "<" && !comment) {
            if (hasBody && hasSeq(xmlData, "!ENTITY", i2)) {
              i2 += 7;
              let entityName, val;
              [entityName, val, i2] = this.readEntityExp(xmlData, i2 + 1, this.suppressValidationErr);
              if (val.indexOf("&") === -1) {
                if (this.options.enabled !== false && this.options.maxEntityCount != null && entityCount >= this.options.maxEntityCount) {
                  throw new Error(
                    `Entity count (${entityCount + 1}) exceeds maximum allowed (${this.options.maxEntityCount})`
                  );
                }
                entities[entityName] = val;
                entityCount++;
              }
            } else if (hasBody && hasSeq(xmlData, "!ELEMENT", i2)) {
              i2 += 8;
              const { index } = this.readElementExp(xmlData, i2 + 1);
              i2 = index;
            } else if (hasBody && hasSeq(xmlData, "!ATTLIST", i2)) {
              i2 += 8;
            } else if (hasBody && hasSeq(xmlData, "!NOTATION", i2)) {
              i2 += 9;
              const { index } = this.readNotationExp(xmlData, i2 + 1, this.suppressValidationErr);
              i2 = index;
            } else if (hasSeq(xmlData, "!--", i2)) comment = true;
            else throw new Error(`Invalid DOCTYPE`);
            angleBracketsCount++;
            exp = "";
          } else if (xmlData[i2] === ">") {
            if (comment) {
              if (xmlData[i2 - 1] === "-" && xmlData[i2 - 2] === "-") {
                comment = false;
                angleBracketsCount--;
              }
            } else {
              angleBracketsCount--;
            }
            if (angleBracketsCount === 0) {
              break;
            }
          } else if (xmlData[i2] === "[") {
            hasBody = true;
          } else {
            exp += xmlData[i2];
          }
        }
        if (quoteChar !== null || angleBracketsCount !== 0) {
          throw new Error(`Unclosed DOCTYPE`);
        }
      } else {
        throw new Error(`Invalid Tag instead of DOCTYPE`);
      }
      return { entities, i: i2 };
    }
    readEntityExp(xmlData, i2) {
      i2 = skipWhitespace(xmlData, i2);
      const startIndex = i2;
      while (i2 < xmlData.length && !/\s/.test(xmlData[i2]) && xmlData[i2] !== '"' && xmlData[i2] !== "'") {
        i2++;
      }
      let entityName = xmlData.substring(startIndex, i2);
      validateEntityName2(entityName, { xmlVersion: this.xmlVersion });
      i2 = skipWhitespace(xmlData, i2);
      if (!this.suppressValidationErr) {
        if (xmlData.substring(i2, i2 + 6).toUpperCase() === "SYSTEM") {
          throw new Error("External entities are not supported");
        } else if (xmlData[i2] === "%") {
          throw new Error("Parameter entities are not supported");
        }
      }
      let entityValue = "";
      [i2, entityValue] = this.readIdentifierVal(xmlData, i2, "entity");
      if (this.options.enabled !== false && this.options.maxEntitySize != null && entityValue.length > this.options.maxEntitySize) {
        throw new Error(
          `Entity "${entityName}" size (${entityValue.length}) exceeds maximum allowed size (${this.options.maxEntitySize})`
        );
      }
      i2--;
      return [entityName, entityValue, i2];
    }
    readNotationExp(xmlData, i2) {
      i2 = skipWhitespace(xmlData, i2);
      const startIndex = i2;
      while (i2 < xmlData.length && !/\s/.test(xmlData[i2])) {
        i2++;
      }
      let notationName = xmlData.substring(startIndex, i2);
      !this.suppressValidationErr && validateEntityName2(notationName, { xmlVersion: this.xmlVersion });
      i2 = skipWhitespace(xmlData, i2);
      const identifierType = xmlData.substring(i2, i2 + 6).toUpperCase();
      if (!this.suppressValidationErr && identifierType !== "SYSTEM" && identifierType !== "PUBLIC") {
        throw new Error(`Expected SYSTEM or PUBLIC, found "${identifierType}"`);
      }
      i2 += identifierType.length;
      i2 = skipWhitespace(xmlData, i2);
      let publicIdentifier = null;
      let systemIdentifier = null;
      if (identifierType === "PUBLIC") {
        [i2, publicIdentifier] = this.readIdentifierVal(xmlData, i2, "publicIdentifier");
        i2 = skipWhitespace(xmlData, i2);
        if (xmlData[i2] === '"' || xmlData[i2] === "'") {
          [i2, systemIdentifier] = this.readIdentifierVal(xmlData, i2, "systemIdentifier");
        }
      } else if (identifierType === "SYSTEM") {
        [i2, systemIdentifier] = this.readIdentifierVal(xmlData, i2, "systemIdentifier");
        if (!this.suppressValidationErr && !systemIdentifier) {
          throw new Error("Missing mandatory system identifier for SYSTEM notation");
        }
      }
      return { notationName, publicIdentifier, systemIdentifier, index: --i2 };
    }
    readIdentifierVal(xmlData, i2, type) {
      let identifierVal = "";
      const startChar = xmlData[i2];
      if (startChar !== '"' && startChar !== "'") {
        throw new Error(`Expected quoted string, found "${startChar}"`);
      }
      i2++;
      const startIndex = i2;
      while (i2 < xmlData.length && xmlData[i2] !== startChar) {
        i2++;
      }
      identifierVal = xmlData.substring(startIndex, i2);
      if (xmlData[i2] !== startChar) {
        throw new Error(`Unterminated ${type} value`);
      }
      i2++;
      return [i2, identifierVal];
    }
    readElementExp(xmlData, i2) {
      i2 = skipWhitespace(xmlData, i2);
      const startIndex = i2;
      while (i2 < xmlData.length && !/\s/.test(xmlData[i2])) {
        i2++;
      }
      let elementName = xmlData.substring(startIndex, i2);
      if (!this.suppressValidationErr && !qName(elementName, { xmlVersion: this.xmlVersion })) {
        throw new Error(`Invalid element name: "${elementName}"`);
      }
      i2 = skipWhitespace(xmlData, i2);
      let contentModel = "";
      if (xmlData[i2] === "E" && hasSeq(xmlData, "MPTY", i2)) i2 += 4;
      else if (xmlData[i2] === "A" && hasSeq(xmlData, "NY", i2)) i2 += 2;
      else if (xmlData[i2] === "(") {
        i2++;
        const startIndex2 = i2;
        while (i2 < xmlData.length && xmlData[i2] !== ")") {
          i2++;
        }
        contentModel = xmlData.substring(startIndex2, i2);
        if (xmlData[i2] !== ")") {
          throw new Error("Unterminated content model");
        }
      } else if (!this.suppressValidationErr) {
        throw new Error(`Invalid Element Expression, found "${xmlData[i2]}"`);
      }
      return {
        elementName,
        contentModel: contentModel.trim(),
        index: i2
      };
    }
    readAttlistExp(xmlData, i2) {
      i2 = skipWhitespace(xmlData, i2);
      let startIndex = i2;
      while (i2 < xmlData.length && !/\s/.test(xmlData[i2])) {
        i2++;
      }
      let elementName = xmlData.substring(startIndex, i2);
      validateEntityName2(elementName, { xmlVersion: this.xmlVersion });
      i2 = skipWhitespace(xmlData, i2);
      startIndex = i2;
      while (i2 < xmlData.length && !/\s/.test(xmlData[i2])) {
        i2++;
      }
      let attributeName = xmlData.substring(startIndex, i2);
      if (!validateEntityName2(attributeName, { xmlVersion: this.xmlVersion })) {
        throw new Error(`Invalid attribute name: "${attributeName}"`);
      }
      i2 = skipWhitespace(xmlData, i2);
      let attributeType = "";
      if (xmlData.substring(i2, i2 + 8).toUpperCase() === "NOTATION") {
        attributeType = "NOTATION";
        i2 += 8;
        i2 = skipWhitespace(xmlData, i2);
        if (xmlData[i2] !== "(") {
          throw new Error(`Expected '(', found "${xmlData[i2]}"`);
        }
        i2++;
        let allowedNotations = [];
        while (i2 < xmlData.length && xmlData[i2] !== ")") {
          const startIndex2 = i2;
          while (i2 < xmlData.length && xmlData[i2] !== "|" && xmlData[i2] !== ")") {
            i2++;
          }
          let notation = xmlData.substring(startIndex2, i2);
          notation = notation.trim();
          if (!validateEntityName2(notation, { xmlVersion: this.xmlVersion })) {
            throw new Error(`Invalid notation name: "${notation}"`);
          }
          allowedNotations.push(notation);
          if (xmlData[i2] === "|") {
            i2++;
            i2 = skipWhitespace(xmlData, i2);
          }
        }
        if (xmlData[i2] !== ")") {
          throw new Error("Unterminated list of notations");
        }
        i2++;
        attributeType += " (" + allowedNotations.join("|") + ")";
      } else {
        const startIndex2 = i2;
        while (i2 < xmlData.length && !/\s/.test(xmlData[i2])) {
          i2++;
        }
        attributeType += xmlData.substring(startIndex2, i2);
        const validTypes = ["CDATA", "ID", "IDREF", "IDREFS", "ENTITY", "ENTITIES", "NMTOKEN", "NMTOKENS"];
        if (!this.suppressValidationErr && !validTypes.includes(attributeType.toUpperCase())) {
          throw new Error(`Invalid attribute type: "${attributeType}"`);
        }
      }
      i2 = skipWhitespace(xmlData, i2);
      let defaultValue = "";
      if (xmlData.substring(i2, i2 + 8).toUpperCase() === "#REQUIRED") {
        defaultValue = "#REQUIRED";
        i2 += 8;
      } else if (xmlData.substring(i2, i2 + 7).toUpperCase() === "#IMPLIED") {
        defaultValue = "#IMPLIED";
        i2 += 7;
      } else {
        [i2, defaultValue] = this.readIdentifierVal(xmlData, i2, "ATTLIST");
      }
      return {
        elementName,
        attributeName,
        attributeType,
        defaultValue,
        index: i2
      };
    }
  };
  var skipWhitespace = (data, index) => {
    while (index < data.length && /\s/.test(data[index])) {
      index++;
    }
    return index;
  };
  function hasSeq(data, seq, i2) {
    for (let j = 0; j < seq.length; j++) {
      if (seq[j] !== data[i2 + j + 1]) return false;
    }
    return true;
  }
  function validateEntityName2(name, xmlVersion) {
    if (qName(name, { xmlVersion }))
      return name;
    else
      throw new Error(`Invalid entity name ${name}`);
  }

  // node_modules/anynum/digitTable.js
  var SCRIPT_ZEROS = [
    // Basic Latin (ASCII) — included for completeness / pass-through
    48,
    // 0-9
    // Arabic scripts
    1632,
    // Arabic-Indic ٠١٢٣٤٥٦٧٨٩
    1776,
    // Extended Arabic-Indic (Urdu/Persian/Sindhi) ۰۱۲۳
    // Indic scripts
    2406,
    // Devanagari ०१२३४५६७८९
    2534,
    // Bengali ০১২৩৪৫৬৭৮৯
    2662,
    // Gurmukhi ੦੧੨੩੪੫੬੭੮੯
    2790,
    // Gujarati ૦૧૨૩૪૫૬૭૮૯
    2918,
    // Odia ୦୧୨୩୪୫୬୭୮୯
    3046,
    // Tamil ௦௧௨௩௪௫௬௭௮௯
    3174,
    // Telugu ౦౧౨౩౪౫౬౭౮౯
    3302,
    // Kannada ೦೧೨೩೪೫೬೭೮೯
    3430,
    // Malayalam ൦൧൨൩൪൫൬൭൮൯
    3558,
    // Sinhala Archaic ෦෧෨෩෪෫෬෭෮෯
    // Southeast Asian scripts
    3664,
    // Thai ๐๑๒๓๔๕๖๗๘๙
    3792,
    // Lao ໐໑໒໓໔໕໖໗໘໙
    3872,
    // Tibetan ༠༡༢༣༤༥༦༧༨༩
    4160,
    // Myanmar ၀၁၂၃၄၅၆၇၈၉
    4240,
    // Myanmar Shan ႐႑႒႓႔႕႖႗႘႙
    6112,
    // Khmer ០១២៣៤៥៦៧៨៩
    6160,
    // Mongolian ᠐᠑᠒᠓᠔᠕᠖᠗᠘᠙
    6470,
    // Limbu ᥆᥇᥈᥉᥊᥋᥌᥍᥎᥏
    6608,
    // New Tai Lue ᧐᧑᧒᧓᧔᧕᧖᧗᧘᧙
    6784,
    // Tai Tham Hora ᪀᪁᪂᪃᪄᪅᪆᪇᪈᪉
    6800,
    // Tai Tham Tham ᪐᪑᪒᪓᪔᪕᪖᪗᪘᪙
    6992,
    // Balinese ᭐᭑᭒᭓᭔᭕᭖᭗᭘᭙
    7088,
    // Sundanese ᮰᮱᮲᮳᮴᮵᮶᮷᮸᮹
    7232,
    // Lepcha ᱀᱁᱂᱃᱄᱅᱆᱇᱈᱉
    7248,
    // Ol Chiki ᱐᱑᱒᱓᱔᱕᱖᱗᱘᱙
    // Fullwidth (CJK context)
    65296,
    // Fullwidth ０１２３４５６７８９
    // Mathematical digit variants (Unicode math block)
    120782,
    // Mathematical Bold
    120792,
    // Mathematical Double-Struck
    120802,
    // Mathematical Sans-Serif
    120812,
    // Mathematical Sans-Serif Bold
    120822,
    // Mathematical Monospace
    // Other scripts
    66720,
    // Osmanya 𐒠𐒡𐒢𐒣𐒤𐒥𐒦𐒧𐒨𐒩
    68912,
    // Hanifi Rohingya 𐴰𐴱𐴲𐴳𐴴𐴵𐴶𐴷𐴸𐴹
    69734,
    // Brahmi 𑁦𑁧𑁨𑁩𑁪𑁫𑁬𑁭𑁮𑁯
    69872,
    // Sora Sompeng 𑃰𑃱𑃲𑃳𑃴𑃵𑃶𑃷𑃸𑃹
    69942,
    // Chakma 𑄶𑄷𑄸𑄹𑄺𑄻𑄼𑄽𑄾𑄿
    70096,
    // Sharada 𑇐𑇑𑇒𑇓𑇔𑇕𑇖𑇗𑇘𑇙
    70384,
    // Khudawadi 𑋰𑋱𑋲𑋳𑋴𑋵𑋶𑋷𑋸𑋹
    70736,
    // Newa 𑑐𑑑𑑒𑑓𑑔𑑕𑑖𑑗𑑘𑑙
    70864,
    // Tirhuta 𑓐𑓑𑓒𑓓𑓔𑓕𑓖𑓗𑓘𑓙
    71248,
    // Modi 𑙐𑙑𑙒𑙓𑙔𑙕𑙖𑙗𑙘𑙙
    71360,
    // Takri 𑛀𑛁𑛂𑛃𑛄𑛅𑛆𑛇𑛈𑛉
    71472,
    // Ahom 𑜰𑜱𑜲𑜳𑜴𑜵𑜶𑜷𑜸𑜹
    71904,
    // Warang Citi 𑣠𑣡𑣢𑣣𑣤𑣥𑣦𑣧𑣨𑣩
    72016,
    // Dives Akuru 𑥐𑥑𑥒𑥓𑥔𑥕𑥖𑥗𑥘𑥙
    72688,
    // Khitan Small Script 𑯰𑯱𑯲𑯳𑯴𑯵𑯶𑯷𑯸𑯹
    72784,
    // Bhaiksuki 𑱐𑱑𑱒𑱓𑱔𑱕𑱖𑱗𑱘𑱙
    73040,
    // Masaram Gondi 𑵐𑵑𑵒𑵓𑵔𑵕𑵖𑵗𑵘𑵙
    73120,
    // Gunjala Gondi 𑶠𑶡𑶢𑶣𑶤𑶥𑶦𑶧𑶨𑶩
    73552,
    // Kawi 𑽐𑽑𑽒𑽓𑽔𑽕𑽖𑽗𑽘𑽙
    92768,
    // Mro 𖩠𖩡𖩢𖩣𖩤𖩥𖩦𖩧𖩨𖩩
    92864,
    // Tangsa 𖫀𖫁𖫂𖫃𖫄𖫅𖫆𖫇𖫈𖫉
    93008,
    // Pahawh Hmong 𖭐𖭑𖭒𖭓𖭔𖭕𖭖𖭗𖭘𖭙
    123200,
    // Nyiakeng Puachue Hmong 𞅀𞅁𞅂𞅃𞅄𞅅𞅆𞅇𞅈𞅉
    123632,
    // Wancho 𞋰𞋱𞋲𞋳𞋴𞋵𞋶𞋷𞋸𞋹
    124144,
    // Nag Mundari 𞓰𞓱𞓲𞓳𞓴𞓵𞓶𞓷𞓸𞓹
    125264,
    // Adlam 𞥐𞥑𞥒𞥓𞥔𞥕𞥖𞥗𞥘𞥙
    130032
    // Segmented digit symbols 🯰🯱🯲🯳🯴🯵🯶🯷🯸🯹
  ];
  var NOT_DIGIT = 255;
  var HIGH_MAP = /* @__PURE__ */ new Map();
  var LOW_MAX = 65535;
  var LOW_MIN = 1632;
  var TABLE_OFFSET = LOW_MIN;
  var TABLE_SIZE = LOW_MAX - LOW_MIN + 1;
  var TABLE = new Uint8Array(TABLE_SIZE).fill(NOT_DIGIT);
  for (const zero of SCRIPT_ZEROS) {
    for (let d = 0; d < 10; d++) {
      const cp = zero + d;
      if (cp <= LOW_MAX) {
        TABLE[cp - TABLE_OFFSET] = d;
      } else {
        HIGH_MAP.set(cp, d);
      }
    }
  }

  // node_modules/anynum/anynum.js
  var CHAR_0 = 48;
  var CHAR_9 = 57;
  var CHAR_MINUS = 45;
  var MINUS_SET = /* @__PURE__ */ new Set([8722, 65293, 65123]);
  function anynum(str) {
    if (typeof str !== "string") return str;
    const len = str.length;
    if (len === 0) return str;
    let firstHit = -1;
    for (let i2 = 0; i2 < len; i2++) {
      const cc = str.charCodeAt(i2);
      if (cc >= CHAR_0 && cc <= CHAR_9 || cc === CHAR_MINUS) continue;
      if (cc < TABLE_OFFSET) {
        if (MINUS_SET.has(cc)) {
          firstHit = i2;
          break;
        }
        continue;
      }
      if (cc >= 55296 && cc <= 56319) {
        if (i2 + 1 < len) {
          const low = str.charCodeAt(i2 + 1);
          if (low >= 56320 && low <= 57343) {
            const cp = 65536 + (cc - 55296 << 10) + (low - 56320);
            if (HIGH_MAP.has(cp)) {
              firstHit = i2;
              break;
            }
          }
        }
        continue;
      }
      if (TABLE[cc - TABLE_OFFSET] !== NOT_DIGIT || MINUS_SET.has(cc)) {
        firstHit = i2;
        break;
      }
    }
    if (firstHit === -1) return str;
    const chars = [];
    if (firstHit > 0) chars.push(str.slice(0, firstHit));
    for (let i2 = firstHit; i2 < len; i2++) {
      const cc = str.charCodeAt(i2);
      if (cc >= CHAR_0 && cc <= CHAR_9 || cc === CHAR_MINUS) {
        chars.push(str[i2]);
        continue;
      }
      if (cc < TABLE_OFFSET) {
        chars.push(MINUS_SET.has(cc) ? "-" : str[i2]);
        continue;
      }
      if (cc >= 55296 && cc <= 56319) {
        if (i2 + 1 < len) {
          const low = str.charCodeAt(i2 + 1);
          if (low >= 56320 && low <= 57343) {
            const cp = 65536 + (cc - 55296 << 10) + (low - 56320);
            const d2 = HIGH_MAP.get(cp);
            if (d2 !== void 0) {
              chars.push(String.fromCharCode(d2 + 48));
              i2++;
              continue;
            }
          }
        }
        chars.push(str[i2]);
        continue;
      }
      if (MINUS_SET.has(cc)) {
        chars.push("-");
        continue;
      }
      const d = TABLE[cc - TABLE_OFFSET];
      chars.push(d !== NOT_DIGIT ? String.fromCharCode(d + 48) : str[i2]);
    }
    return chars.join("");
  }
  var anynum_default = anynum;

  // node_modules/strnum/strnum.js
  var hexRegex = /^[-+]?0x[a-fA-F0-9]+$/;
  var binRegex = /^0b[01]+$/;
  var octRegex = /^0o[0-7]+$/;
  var numRegex = /^([\-\+])?(0*)([0-9]*(\.[0-9]*)?)$/;
  var consider = {
    hex: true,
    binary: false,
    octal: false,
    leadingZeros: true,
    decimalPoint: ".",
    eNotation: true,
    //skipLike: /regex/,
    infinity: "original",
    // "null", "infinity" (Infinity type), "string" ("Infinity" (the string literal))
    unicode: false
  };
  function toNumber(str, options = {}) {
    options = Object.assign({}, consider, options);
    if (!str || typeof str !== "string") return str;
    let trimmedStr = str.trim();
    if (trimmedStr.length === 0) return str;
    else if (options.skipLike !== void 0 && options.skipLike.test(trimmedStr)) return str;
    else if (trimmedStr === "0") return 0;
    if (options.unicode) {
      trimmedStr = anynum_default(trimmedStr);
      if (trimmedStr === "0") return 0;
    }
    if (options.hex && hexRegex.test(trimmedStr)) {
      return parse_int(trimmedStr, 16);
    } else if (options.binary && binRegex.test(trimmedStr)) {
      return parse_int(trimmedStr, 2);
    } else if (options.octal && octRegex.test(trimmedStr)) {
      return parse_int(trimmedStr, 8);
    } else if (!isFinite(trimmedStr)) {
      const num = Number(trimmedStr);
      if (Number.isNaN(num)) return str;
      return handleInfinity(str, num, options);
    } else if (trimmedStr.includes("e") || trimmedStr.includes("E")) {
      return resolveEnotation(str, trimmedStr, options);
    } else {
      const match = numRegex.exec(trimmedStr);
      if (match) {
        const sign = match[1] || "";
        const leadingZeros = match[2];
        let numTrimmedByZeros = trimZeros(match[3]);
        const decimalAdjacentToLeadingZeros = sign ? (
          // 0., -00., 000.
          trimmedStr[leadingZeros.length + 1] === "."
        ) : trimmedStr[leadingZeros.length] === ".";
        if (!options.leadingZeros && (leadingZeros.length > 1 || leadingZeros.length === 1 && !decimalAdjacentToLeadingZeros)) {
          return str;
        } else {
          const num = Number(trimmedStr);
          const parsedStr = String(num);
          if (num === 0) return num;
          if (parsedStr.search(/[eE]/) !== -1) {
            if (options.eNotation) return num;
            else return str;
          } else if (trimmedStr.indexOf(".") !== -1) {
            if (parsedStr === "0") return num;
            else if (parsedStr === numTrimmedByZeros) return num;
            else if (parsedStr === `${sign}${numTrimmedByZeros}`) return num;
            else return str;
          }
          let n = leadingZeros ? numTrimmedByZeros : trimmedStr;
          if (leadingZeros) {
            return n === parsedStr || sign + n === parsedStr ? num : str;
          } else {
            return n === parsedStr || n === sign + parsedStr ? num : str;
          }
        }
      } else {
        return str;
      }
    }
  }
  var eNotationRegx = /^([-+])?(0*)(\d*(\.\d*)?[eE][-\+]?\d+)$/;
  function resolveEnotation(str, trimmedStr, options) {
    if (!options.eNotation) return str;
    const notation = trimmedStr.match(eNotationRegx);
    if (notation) {
      let sign = notation[1] || "";
      const eChar = notation[3].indexOf("e") === -1 ? "E" : "e";
      const leadingZeros = notation[2];
      const eAdjacentToLeadingZeros = sign ? (
        // 0E.
        trimmedStr[leadingZeros.length + 1] === eChar
      ) : trimmedStr[leadingZeros.length] === eChar;
      if (leadingZeros.length > 1 && eAdjacentToLeadingZeros) return str;
      else if (leadingZeros.length === 1 && (notation[3].startsWith(`.${eChar}`) || notation[3][0] === eChar)) {
        return Number(trimmedStr);
      } else if (leadingZeros.length > 0) {
        if (options.leadingZeros && !eAdjacentToLeadingZeros) {
          return Number(trimmedStr);
        } else return str;
      } else {
        return Number(trimmedStr);
      }
    } else {
      return str;
    }
  }
  function trimZeros(numStr) {
    if (numStr && numStr.indexOf(".") !== -1) {
      let end = numStr.length;
      while (end > 0 && numStr.charCodeAt(end - 1) === 48) end--;
      numStr = numStr.slice(0, end);
      if (numStr === ".") numStr = "0";
      else if (numStr[0] === ".") numStr = "0" + numStr;
      else if (numStr[numStr.length - 1] === ".") numStr = numStr.substring(0, numStr.length - 1);
      return numStr;
    }
    return numStr;
  }
  function parse_int(numStr, base) {
    const str = numStr.trim();
    if (base === 2 || base === 8) numStr = str.substring(2);
    if (parseInt) return parseInt(numStr, base);
    else if (Number.parseInt) return Number.parseInt(numStr, base);
    else if (window && window.parseInt) return window.parseInt(numStr, base);
    else throw new Error("parseInt, Number.parseInt, window.parseInt are not supported");
  }
  function handleInfinity(str, num, options) {
    const isPositive = num === Infinity;
    switch (options.infinity.toLowerCase()) {
      case "null":
        return null;
      case "infinity":
        return num;
      // Return Infinity or -Infinity
      case "string":
        return isPositive ? "Infinity" : "-Infinity";
      case "original":
      default:
        return str;
    }
  }

  // node_modules/fast-xml-parser/src/ignoreAttributes.js
  function getIgnoreAttributesFn(ignoreAttributes) {
    if (typeof ignoreAttributes === "function") {
      return ignoreAttributes;
    }
    if (Array.isArray(ignoreAttributes)) {
      return (attrName) => {
        for (const pattern of ignoreAttributes) {
          if (typeof pattern === "string" && attrName === pattern) {
            return true;
          }
          if (pattern instanceof RegExp && pattern.test(attrName)) {
            return true;
          }
        }
      };
    }
    return () => false;
  }

  // node_modules/path-expression-matcher/src/Expression.js
  var Expression = class {
    /**
     * Create a new Expression
     * @param {string} pattern - Pattern string (e.g., "root.users.user", "..user[id]")
     * @param {Object} options - Configuration options
     * @param {string} options.separator - Path separator (default: '.')
     */
    constructor(pattern, options = {}, data) {
      this.pattern = pattern;
      this.separator = options.separator || ".";
      this.segments = this._parse(pattern);
      this.data = data;
      this._hasDeepWildcard = this.segments.some((seg) => seg.type === "deep-wildcard");
      this._hasAttributeCondition = this.segments.some((seg) => seg.attrName !== void 0);
      this._hasPositionSelector = this.segments.some((seg) => seg.position !== void 0);
    }
    /**
     * Parse pattern string into segments
     * @private
     * @param {string} pattern - Pattern to parse
     * @returns {Array} Array of segment objects
     */
    _parse(pattern) {
      const segments = [];
      let i2 = 0;
      let currentPart = "";
      while (i2 < pattern.length) {
        if (pattern[i2] === this.separator) {
          if (i2 + 1 < pattern.length && pattern[i2 + 1] === this.separator) {
            if (currentPart.trim()) {
              segments.push(this._parseSegment(currentPart.trim()));
              currentPart = "";
            }
            segments.push({ type: "deep-wildcard" });
            i2 += 2;
          } else {
            if (currentPart.trim()) {
              segments.push(this._parseSegment(currentPart.trim()));
            }
            currentPart = "";
            i2++;
          }
        } else {
          currentPart += pattern[i2];
          i2++;
        }
      }
      if (currentPart.trim()) {
        segments.push(this._parseSegment(currentPart.trim()));
      }
      return segments;
    }
    /**
     * Parse a single segment
     * @private
     * @param {string} part - Segment string (e.g., "user", "ns::user", "user[id]", "ns::user:first")
     * @returns {Object} Segment object
     */
    _parseSegment(part) {
      const segment = { type: "tag" };
      let bracketContent = null;
      let withoutBrackets = part;
      const bracketMatch = part.match(/^([^\[]+)(\[[^\]]*\])(.*)$/);
      if (bracketMatch) {
        withoutBrackets = bracketMatch[1] + bracketMatch[3];
        if (bracketMatch[2]) {
          const content = bracketMatch[2].slice(1, -1);
          if (content) {
            bracketContent = content;
          }
        }
      }
      let namespace = void 0;
      let tagAndPosition = withoutBrackets;
      if (withoutBrackets.includes("::")) {
        const nsIndex = withoutBrackets.indexOf("::");
        namespace = withoutBrackets.substring(0, nsIndex).trim();
        tagAndPosition = withoutBrackets.substring(nsIndex + 2).trim();
        if (!namespace) {
          throw new Error(`Invalid namespace in pattern: ${part}`);
        }
      }
      let tag = void 0;
      let positionMatch = null;
      if (tagAndPosition.includes(":")) {
        const colonIndex = tagAndPosition.lastIndexOf(":");
        const tagPart = tagAndPosition.substring(0, colonIndex).trim();
        const posPart = tagAndPosition.substring(colonIndex + 1).trim();
        const isPositionKeyword = ["first", "last", "odd", "even"].includes(posPart) || /^nth\(\d+\)$/.test(posPart);
        if (isPositionKeyword) {
          tag = tagPart;
          positionMatch = posPart;
        } else {
          tag = tagAndPosition;
        }
      } else {
        tag = tagAndPosition;
      }
      if (!tag) {
        throw new Error(`Invalid segment pattern: ${part}`);
      }
      segment.tag = tag;
      if (namespace) {
        segment.namespace = namespace;
      }
      if (bracketContent) {
        if (bracketContent.includes("=")) {
          const eqIndex = bracketContent.indexOf("=");
          segment.attrName = bracketContent.substring(0, eqIndex).trim();
          segment.attrValue = bracketContent.substring(eqIndex + 1).trim();
        } else {
          segment.attrName = bracketContent.trim();
        }
      }
      if (positionMatch) {
        const nthMatch = positionMatch.match(/^nth\((\d+)\)$/);
        if (nthMatch) {
          segment.position = "nth";
          segment.positionValue = parseInt(nthMatch[1], 10);
        } else {
          segment.position = positionMatch;
        }
      }
      return segment;
    }
    /**
     * Get the number of segments
     * @returns {number}
     */
    get length() {
      return this.segments.length;
    }
    /**
     * Check if expression contains deep wildcard
     * @returns {boolean}
     */
    hasDeepWildcard() {
      return this._hasDeepWildcard;
    }
    /**
     * Check if expression has attribute conditions
     * @returns {boolean}
     */
    hasAttributeCondition() {
      return this._hasAttributeCondition;
    }
    /**
     * Check if expression has position selectors
     * @returns {boolean}
     */
    hasPositionSelector() {
      return this._hasPositionSelector;
    }
    /**
     * Get string representation
     * @returns {string}
     */
    toString() {
      return this.pattern;
    }
  };

  // node_modules/path-expression-matcher/src/ExpressionSet.js
  var ExpressionSet = class {
    constructor() {
      this._byDepthAndTag = /* @__PURE__ */ new Map();
      this._wildcardByDepth = /* @__PURE__ */ new Map();
      this._deepWildcards = [];
      this._deepByTerminalTag = /* @__PURE__ */ new Map();
      this._patterns = /* @__PURE__ */ new Set();
      this._sealed = false;
    }
    /**
     * Add an Expression to the set.
     * Duplicate patterns (same pattern string) are silently ignored.
     *
     * @param {import('./Expression.js').default} expression - A pre-constructed Expression instance
     * @returns {this} for chaining
     * @throws {TypeError} if called after seal()
     *
     * @example
     * set.add(new Expression('root.users.user'));
     * set.add(new Expression('..script'));
     */
    add(expression) {
      if (this._sealed) {
        throw new TypeError(
          "ExpressionSet is sealed. Create a new ExpressionSet to add more expressions."
        );
      }
      if (this._patterns.has(expression.pattern)) return this;
      this._patterns.add(expression.pattern);
      if (expression.hasDeepWildcard()) {
        const lastSeg2 = expression.segments[expression.segments.length - 1];
        if (lastSeg2 && lastSeg2.type !== "deep-wildcard" && lastSeg2.tag !== "*") {
          const tag2 = lastSeg2.tag;
          if (!this._deepByTerminalTag.has(tag2)) this._deepByTerminalTag.set(tag2, []);
          this._deepByTerminalTag.get(tag2).push(expression);
        } else {
          this._deepWildcards.push(expression);
        }
        return this;
      }
      const depth = expression.length;
      const lastSeg = expression.segments[expression.segments.length - 1];
      const tag = lastSeg?.tag;
      if (!tag || tag === "*") {
        if (!this._wildcardByDepth.has(depth)) this._wildcardByDepth.set(depth, []);
        this._wildcardByDepth.get(depth).push(expression);
      } else {
        const key = `${depth}:${tag}`;
        if (!this._byDepthAndTag.has(key)) this._byDepthAndTag.set(key, []);
        this._byDepthAndTag.get(key).push(expression);
      }
      return this;
    }
    /**
     * Add multiple expressions at once.
     *
     * @param {import('./Expression.js').default[]} expressions - Array of Expression instances
     * @returns {this} for chaining
     *
     * @example
     * set.addAll([
     *   new Expression('root.users.user'),
     *   new Expression('root.config.setting'),
     * ]);
     */
    addAll(expressions) {
      for (const expr of expressions) this.add(expr);
      return this;
    }
    /**
     * Check whether a pattern string is already present in the set.
     *
     * @param {import('./Expression.js').default} expression
     * @returns {boolean}
     */
    has(expression) {
      return this._patterns.has(expression.pattern);
    }
    /**
     * Number of expressions in the set.
     * @type {number}
     */
    get size() {
      return this._patterns.size;
    }
    /**
     * Seal the set against further modifications.
     * Useful to prevent accidental mutations after config is built.
     * Calling add() or addAll() on a sealed set throws a TypeError.
     *
     * @returns {this}
     */
    seal() {
      this._sealed = true;
      return this;
    }
    /**
     * Whether the set has been sealed.
     * @type {boolean}
     */
    get isSealed() {
      return this._sealed;
    }
    /**
     * Test whether the matcher's current path matches any expression in the set.
     *
     * Evaluation order (cheapest → most expensive):
     *  1. Exact depth + tag bucket  — O(1) lookup, typically 0–2 expressions
     *  2. Depth-only wildcard bucket — O(1) lookup, rare
     *  3. Deep-wildcard list         — always checked, but usually small
     *
     * @param {import('./Matcher.js').default} matcher - Matcher instance (or readOnly view)
     * @returns {boolean} true if any expression matches the current path
     *
     * @example
     * if (stopNodes.matchesAny(matcher)) {
     *   // handle stop node
     * }
     */
    matchesAny(matcher3) {
      return this.findMatch(matcher3) !== null;
    }
    /**
    * Find and return the first Expression that matches the matcher's current path.
    *
    * Uses the same evaluation order as matchesAny (cheapest → most expensive):
    *  1. Exact depth + tag bucket
    *  2. Depth-only wildcard bucket
    *  3. Deep-wildcard list
    *
    * @param {import('./Matcher.js').default} matcher - Matcher instance (or readOnly view)
    * @returns {import('./Expression.js').default | null} the first matching Expression, or null
    *
    * @example
    * const expr = stopNodes.findMatch(matcher);
    * if (expr) {
    *   // access expr.config, expr.pattern, etc.
    * }
    */
    findMatch(matcher3) {
      const depth = matcher3.getDepth();
      const tag = matcher3.getCurrentTag();
      const exactKey = `${depth}:${tag}`;
      const exactBucket = this._byDepthAndTag.get(exactKey);
      if (exactBucket) {
        for (let i2 = 0; i2 < exactBucket.length; i2++) {
          if (matcher3.matches(exactBucket[i2])) return exactBucket[i2];
        }
      }
      const wildcardBucket = this._wildcardByDepth.get(depth);
      if (wildcardBucket) {
        for (let i2 = 0; i2 < wildcardBucket.length; i2++) {
          if (matcher3.matches(wildcardBucket[i2])) return wildcardBucket[i2];
        }
      }
      const deepBucket = this._deepByTerminalTag.get(tag);
      if (deepBucket) {
        for (let i2 = 0; i2 < deepBucket.length; i2++) {
          if (matcher3.matches(deepBucket[i2])) return deepBucket[i2];
        }
      }
      for (let i2 = 0; i2 < this._deepWildcards.length; i2++) {
        if (matcher3.matches(this._deepWildcards[i2])) return this._deepWildcards[i2];
      }
      return null;
    }
  };

  // node_modules/path-expression-matcher/src/Matcher.js
  var MatcherView = class {
    /**
     * @param {Matcher} matcher - The parent Matcher instance to read from.
     */
    constructor(matcher3) {
      this._matcher = matcher3;
    }
    /**
     * Get the path separator used by the parent matcher.
     * @returns {string}
     */
    get separator() {
      return this._matcher.separator;
    }
    /**
     * Get current tag name.
     * @returns {string|undefined}
     */
    getCurrentTag() {
      const path = this._matcher.path;
      return path.length > 0 ? path[path.length - 1].tag : void 0;
    }
    /**
     * Get current namespace.
     * @returns {string|undefined}
     */
    getCurrentNamespace() {
      const path = this._matcher.path;
      return path.length > 0 ? path[path.length - 1].namespace : void 0;
    }
    /**
     * Get current node's attribute value.
     * @param {string} attrName
     * @returns {*}
     */
    getAttrValue(attrName) {
      const path = this._matcher.path;
      if (path.length === 0) return void 0;
      return path[path.length - 1].values?.[attrName];
    }
    /**
     * Check if current node has an attribute.
     * @param {string} attrName
     * @returns {boolean}
     */
    hasAttr(attrName) {
      const path = this._matcher.path;
      if (path.length === 0) return false;
      const current = path[path.length - 1];
      return current.values !== void 0 && attrName in current.values;
    }
    /**
     * Get the value of a "kept" attribute from the nearest ancestor (or
     * current node) that declared it via `push(tag, attrs, ns, { keep: [...] })`.
     * @param {string} attrName
     * @returns {*}
     */
    getAnyParentAttr(attrName) {
      return this._matcher.getAnyParentAttr(attrName);
    }
    /**
     * Check whether any ancestor (or the current node) kept the given
     * attribute via `push(tag, attrs, ns, { keep: [...] })`.
     * @param {string} attrName
     * @returns {boolean}
     */
    hasAnyParentAttr(attrName) {
      return this._matcher.hasAnyParentAttr(attrName);
    }
    /**
     * Get current node's sibling position (child index in parent).
     * @returns {number}
     */
    getPosition() {
      const path = this._matcher.path;
      if (path.length === 0) return -1;
      return path[path.length - 1].position ?? 0;
    }
    /**
     * Get current node's repeat counter (occurrence count of this tag name).
     * @returns {number}
     */
    getCounter() {
      const path = this._matcher.path;
      if (path.length === 0) return -1;
      return path[path.length - 1].counter ?? 0;
    }
    /**
     * Get current node's sibling index (alias for getPosition).
     * @returns {number}
     * @deprecated Use getPosition() or getCounter() instead
     */
    getIndex() {
      return this.getPosition();
    }
    /**
     * Get current path depth.
     * @returns {number}
     */
    getDepth() {
      return this._matcher.path.length;
    }
    /**
     * Get path as string.
     * @param {string} [separator] - Optional separator (uses default if not provided)
     * @param {boolean} [includeNamespace=true]
     * @returns {string}
     */
    toString(separator, includeNamespace = true) {
      return this._matcher.toString(separator, includeNamespace);
    }
    /**
     * Get path as array of tag names.
     * @returns {string[]}
     */
    toArray() {
      return this._matcher.path.map((n) => n.tag);
    }
    /**
     * Match current path against an Expression.
     * @param {Expression} expression
     * @returns {boolean}
     */
    matches(expression) {
      return this._matcher.matches(expression);
    }
    /**
     * Match any expression in the given set against the current path.
     * @param {ExpressionSet} exprSet
     * @returns {boolean}
     */
    matchesAny(exprSet) {
      return exprSet.matchesAny(this._matcher);
    }
  };
  var Matcher = class {
    /**
     * Create a new Matcher.
     * @param {Object} [options={}]
     * @param {string} [options.separator='.'] - Default path separator
     */
    constructor(options = {}) {
      this.separator = options.separator || ".";
      this.path = [];
      this.siblingStacks = [];
      this._pathStringCache = null;
      this._view = new MatcherView(this);
      this._keptAttrs = [];
    }
    /**
     * Push a new tag onto the path.
     * @param {string} tagName
     * @param {Object|null} [attrValues=null]
     * @param {string|null} [namespace=null]
     * @param {Object|null} [options=null]
     * @param {string[]} [options.keep] - Names of attributes (from attrValues)
     */
    push(tagName, attrValues = null, namespace = null, options = null) {
      this._pathStringCache = null;
      if (this.path.length > 0) {
        this.path[this.path.length - 1].values = void 0;
      }
      const currentLevel = this.path.length;
      let level = this.siblingStacks[currentLevel];
      if (!level) {
        level = { counts: /* @__PURE__ */ new Map(), total: 0 };
        this.siblingStacks[currentLevel] = level;
      }
      const siblingKey = namespace ? `${namespace}:${tagName}` : tagName;
      const counter = level.counts.get(siblingKey) || 0;
      const position = level.total;
      level.counts.set(siblingKey, counter + 1);
      level.total++;
      const node2 = {
        tag: tagName,
        position,
        counter
      };
      if (namespace !== null && namespace !== void 0) {
        node2.namespace = namespace;
      }
      if (attrValues !== null && attrValues !== void 0) {
        node2.values = attrValues;
      }
      this.path.push(node2);
      const depth = this.path.length;
      const keep = options !== null ? options.keep : null;
      if (keep !== null && keep !== void 0 && keep.length > 0 && attrValues) {
        for (let i2 = 0; i2 < keep.length; i2++) {
          const name = keep[i2];
          if (attrValues[name] !== void 0) {
            this._keptAttrs.push({ depth, name, value: attrValues[name] });
          }
        }
      }
    }
    /**
     * Pop the last tag from the path.
     * @returns {Object|undefined} The popped node
     */
    pop() {
      if (this.path.length === 0) return void 0;
      this._pathStringCache = null;
      const node2 = this.path.pop();
      if (this.siblingStacks.length > this.path.length + 1) {
        this.siblingStacks.length = this.path.length + 1;
      }
      const poppedDepth = this.path.length + 1;
      while (this._keptAttrs.length > 0 && this._keptAttrs[this._keptAttrs.length - 1].depth >= poppedDepth) {
        this._keptAttrs.pop();
      }
      return node2;
    }
    /**
     * Update current node's attribute values.
     * Useful when attributes are parsed after push.
     * @param {Object} attrValues
     */
    updateCurrent(attrValues) {
      if (this.path.length > 0) {
        const current = this.path[this.path.length - 1];
        if (attrValues !== null && attrValues !== void 0) {
          current.values = attrValues;
        }
      }
    }
    /**
     * Get current tag name.
     * @returns {string|undefined}
     */
    getCurrentTag() {
      return this.path.length > 0 ? this.path[this.path.length - 1].tag : void 0;
    }
    /**
     * Get current namespace.
     * @returns {string|undefined}
     */
    getCurrentNamespace() {
      return this.path.length > 0 ? this.path[this.path.length - 1].namespace : void 0;
    }
    /**
     * Get current node's attribute value.
     * @param {string} attrName
     * @returns {*}
     */
    getAttrValue(attrName) {
      if (this.path.length === 0) return void 0;
      return this.path[this.path.length - 1].values?.[attrName];
    }
    /**
     * Check if current node has an attribute.
     * @param {string} attrName
     * @returns {boolean}
     */
    hasAttr(attrName) {
      if (this.path.length === 0) return false;
      const current = this.path[this.path.length - 1];
      return current.values !== void 0 && attrName in current.values;
    }
    /**
     * Get the value of a "kept" attribute from the nearest ancestor (or
     * current node) that declared it via `push(tag, attrs, ns, { keep: [...] })`.
     * Unlike getAttrValue(), this works regardless of how deep the path has
     * gone since the attribute was pushed — but only for attribute names that
     * were explicitly marked with `keep` at push time. Cost is proportional to
     * the number of currently-kept attributes (typically 0-3), not path depth.
     * @param {string} attrName
     * @returns {*} the value, or undefined if no ancestor kept this attribute
     */
    getAnyParentAttr(attrName) {
      const kept = this._keptAttrs;
      for (let i2 = kept.length - 1; i2 >= 0; i2--) {
        if (kept[i2].name === attrName) return kept[i2].value;
      }
      return void 0;
    }
    /**
     * Check whether any ancestor (or the current node) kept the given
     * attribute via `push(tag, attrs, ns, { keep: [...] })`.
     * @param {string} attrName
     * @returns {boolean}
     */
    hasAnyParentAttr(attrName) {
      const kept = this._keptAttrs;
      for (let i2 = kept.length - 1; i2 >= 0; i2--) {
        if (kept[i2].name === attrName) return true;
      }
      return false;
    }
    /**
     * Get current node's sibling position (child index in parent).
     * @returns {number}
     */
    getPosition() {
      if (this.path.length === 0) return -1;
      return this.path[this.path.length - 1].position ?? 0;
    }
    /**
     * Get current node's repeat counter (occurrence count of this tag name).
     * @returns {number}
     */
    getCounter() {
      if (this.path.length === 0) return -1;
      return this.path[this.path.length - 1].counter ?? 0;
    }
    /**
     * Get current node's sibling index (alias for getPosition).
     * @returns {number}
     * @deprecated Use getPosition() or getCounter() instead
     */
    getIndex() {
      return this.getPosition();
    }
    /**
     * Get current path depth.
     * @returns {number}
     */
    getDepth() {
      return this.path.length;
    }
    /**
     * Get path as string.
     * @param {string} [separator] - Optional separator (uses default if not provided)
     * @param {boolean} [includeNamespace=true]
     * @returns {string}
     */
    toString(separator, includeNamespace = true) {
      const sep2 = separator || this.separator;
      const isDefault = sep2 === this.separator && includeNamespace === true;
      if (isDefault) {
        if (this._pathStringCache !== null) {
          return this._pathStringCache;
        }
        const result = this.path.map(
          (n) => n.namespace ? `${n.namespace}:${n.tag}` : n.tag
        ).join(sep2);
        this._pathStringCache = result;
        return result;
      }
      return this.path.map(
        (n) => includeNamespace && n.namespace ? `${n.namespace}:${n.tag}` : n.tag
      ).join(sep2);
    }
    /**
     * Get path as array of tag names.
     * @returns {string[]}
     */
    toArray() {
      return this.path.map((n) => n.tag);
    }
    /**
     * Reset the path to empty.
     */
    reset() {
      this._pathStringCache = null;
      this.path = [];
      this.siblingStacks = [];
      this._keptAttrs = [];
    }
    /**
     * Match current path against an Expression.
     * @param {Expression} expression
     * @returns {boolean}
     */
    matches(expression) {
      const segments = expression.segments;
      if (segments.length === 0) {
        return false;
      }
      if (expression.hasDeepWildcard()) {
        return this._matchWithDeepWildcard(segments);
      }
      return this._matchSimple(segments);
    }
    /**
     * @private
     */
    _matchSimple(segments) {
      if (this.path.length !== segments.length) {
        return false;
      }
      for (let i2 = 0; i2 < segments.length; i2++) {
        if (!this._matchSegment(segments[i2], this.path[i2], i2 === this.path.length - 1)) {
          return false;
        }
      }
      return true;
    }
    /**
     * @private
     */
    _matchWithDeepWildcard(segments) {
      let pathIdx = this.path.length - 1;
      let segIdx = segments.length - 1;
      while (segIdx >= 0 && pathIdx >= 0) {
        const segment = segments[segIdx];
        if (segment.type === "deep-wildcard") {
          segIdx--;
          if (segIdx < 0) {
            return true;
          }
          const nextSeg = segments[segIdx];
          let found = false;
          for (let i2 = pathIdx; i2 >= 0; i2--) {
            if (this._matchSegment(nextSeg, this.path[i2], i2 === this.path.length - 1)) {
              pathIdx = i2 - 1;
              segIdx--;
              found = true;
              break;
            }
          }
          if (!found) {
            return false;
          }
        } else {
          if (!this._matchSegment(segment, this.path[pathIdx], pathIdx === this.path.length - 1)) {
            return false;
          }
          pathIdx--;
          segIdx--;
        }
      }
      return segIdx < 0;
    }
    /**
     * @private
     */
    _matchSegment(segment, node2, isCurrentNode) {
      if (segment.tag !== "*" && segment.tag !== node2.tag) {
        return false;
      }
      if (segment.namespace !== void 0) {
        if (segment.namespace !== "*" && segment.namespace !== node2.namespace) {
          return false;
        }
      }
      if (segment.attrName !== void 0) {
        if (!isCurrentNode) {
          return false;
        }
        if (!node2.values || !(segment.attrName in node2.values)) {
          return false;
        }
        if (segment.attrValue !== void 0) {
          if (String(node2.values[segment.attrName]) !== String(segment.attrValue)) {
            return false;
          }
        }
      }
      if (segment.position !== void 0) {
        if (!isCurrentNode) {
          return false;
        }
        const counter = node2.counter ?? 0;
        if (segment.position === "first" && counter !== 0) {
          return false;
        } else if (segment.position === "odd" && counter % 2 !== 1) {
          return false;
        } else if (segment.position === "even" && counter % 2 !== 0) {
          return false;
        } else if (segment.position === "nth" && counter !== segment.positionValue) {
          return false;
        }
      }
      return true;
    }
    /**
     * Match any expression in the given set against the current path.
     * @param {ExpressionSet} exprSet
     * @returns {boolean}
     */
    matchesAny(exprSet) {
      return exprSet.matchesAny(this);
    }
    /**
     * Create a snapshot of current state.
     * @returns {Object}
     */
    snapshot() {
      return {
        path: this.path.map((node2) => ({ ...node2 })),
        siblingStacks: this.siblingStacks.map((level) => level ? { counts: new Map(level.counts), total: level.total } : level),
        keptAttrs: this._keptAttrs.map((entry) => ({ ...entry }))
      };
    }
    /**
     * Restore state from snapshot.
     * @param {Object} snapshot
     */
    restore(snapshot) {
      this._pathStringCache = null;
      this.path = snapshot.path.map((node2) => ({ ...node2 }));
      this.siblingStacks = snapshot.siblingStacks.map((level) => level ? { counts: new Map(level.counts), total: level.total } : level);
      this._keptAttrs = (snapshot.keptAttrs || []).map((entry) => ({ ...entry }));
    }
    /**
     * Return the read-only {@link MatcherView} for this matcher.
     *
     * The same instance is returned on every call — no allocation occurs.
     * It always reflects the current parser state and is safe to pass to
     * user callbacks without risk of accidental mutation.
     *
     * @returns {MatcherView}
     *
     * @example
     * const view = matcher.readOnly();
     * // pass view to callbacks — it stays in sync automatically
     * view.matches(expr);       // ✓
     * view.getCurrentTag();     // ✓
     * // view.push(...)         // ✗ method does not exist — caught by TypeScript
     */
    readOnly() {
      return this._view;
    }
  };

  // node_modules/is-unsafe/src/contexts/html.js
  var HTML_PATTERNS = [
    {
      id: "html-script-open",
      description: "<script opening tag",
      pattern: /<script[\s>/]/i
    },
    {
      id: "html-script-close",
      description: "<\/script closing tag",
      pattern: /<\/script[\s>]/i
    },
    {
      id: "html-javascript-protocol",
      description: "javascript: URI scheme (with optional whitespace/encoding)",
      // Handles j&#x61;vascript:, j\u0061vascript:, and whitespace variants
      pattern: /j[\t\n\r ]*a[\t\n\r ]*v[\t\n\r ]*a[\t\n\r ]*s[\t\n\r ]*c[\t\n\r ]*r[\t\n\r ]*i[\t\n\r ]*p[\t\n\r ]*t[\t\n\r ]*:/i
    },
    {
      id: "html-vbscript-protocol",
      description: "vbscript: URI scheme",
      pattern: /vbscript[\t\n\r ]*:/i
    },
    {
      id: "html-data-html",
      description: "data:text/html URI \u2014 can execute scripts in browsers",
      pattern: /data[\t\n\r ]*:[\t\n\r ]*text\/html/i
    },
    {
      id: "html-data-xhtml",
      description: "data:application/xhtml+xml URI",
      pattern: /data[\t\n\r ]*:[\t\n\r ]*application\/xhtml/i
    },
    {
      id: "html-data-svg",
      description: "data:image/svg+xml URI \u2014 can execute scripts",
      pattern: /data[\t\n\r ]*:[\t\n\r ]*image\/svg\+xml/i
    },
    {
      id: "html-inline-event-handler",
      description: "Inline event handler attributes: onclick=, onerror=, onload=, etc.",
      // \bon ensures we match a word boundary so "phonetic=" is not caught
      pattern: /\bon\w{1,30}\s*=/i
    },
    {
      id: "html-entity-obfuscated-script",
      description: "HTML-entity-encoded <script (e.g. &#x3C;script or &lt;script)",
      // Entities include optional trailing semicolon: &#x3C; or &#x3C (both valid in HTML5)
      pattern: /(?:&#x0*3[Cc];?|&#0*60;?|&lt;)\s*script/i
    },
    {
      id: "html-entity-obfuscated-javascript",
      description: 'HTML-entity-encoded javascript: (partial \u2014 catches common &#106; or &#x6a; for "j")',
      pattern: /(?:&#x0*6[Aa];?|&#0*106;?)\s*(?:&#x0*61;?|a)[\s\S]{0,80}script\s*:/i
    },
    {
      id: "html-style-expression",
      description: "CSS expression() \u2014 IE-era code execution in style attributes",
      pattern: /style[\s\S]{0,20}expression\s*\(/i
    },
    {
      id: "html-object-embed",
      description: "<object or <embed tags that can load active content",
      pattern: /<(?:object|embed)[\s>/]/i
    },
    {
      id: "html-base-tag",
      description: "<base href= \u2014 can hijack all relative URLs on a page",
      pattern: /<base[\s>]/i
    },
    {
      id: "html-meta-refresh",
      description: '<meta http-equiv="refresh" \u2014 can redirect users',
      pattern: /<meta[\s\S]{0,40}http-equiv[\s\S]{0,20}refresh/i
    },
    {
      id: "html-srcdoc",
      description: "srcdoc= attribute on iframes \u2014 embeds HTML that can run scripts",
      pattern: /srcdoc\s*=/i
    },
    {
      id: "html-iframe",
      description: "<iframe tag",
      pattern: /<iframe[\s>/]/i
    },
    {
      id: "html-form",
      description: "<form tag \u2014 can be used for phishing / credential harvesting injection",
      pattern: /<form[\s>/]/i
    }
  ];
  var html_default = HTML_PATTERNS;

  // node_modules/is-unsafe/src/contexts/xml.js
  var XML_PATTERNS = [
    {
      id: "xml-cdata-injection",
      description: "CDATA section injection: <![CDATA[ breaks out of text node context",
      pattern: /<!\[CDATA\[/i
    },
    {
      id: "xml-cdata-close",
      description: "CDATA close sequence: ]]> can terminate an enclosing CDATA section",
      pattern: /\]\]>/
    },
    {
      id: "xml-processing-instruction",
      description: "XML processing instruction: <?xml-stylesheet or <?php etc.",
      pattern: /<\?(?:xml[\- ]|php|asp)/i
    },
    {
      id: "xml-doctype-injection",
      description: "DOCTYPE declaration embedded in content \u2014 can define entities",
      // Match <!DOCTYPE followed by end-of-string, whitespace, or [ (internal subset)
      pattern: /<!DOCTYPE(?:[\s[]|$)/i
    },
    {
      id: "xml-entity-system",
      description: "SYSTEM keyword \u2014 used in external entity declarations (XXE)",
      pattern: /\bSYSTEM\s+["']/i
    },
    {
      id: "xml-entity-public",
      description: "PUBLIC keyword \u2014 used in external entity declarations (XXE)",
      pattern: /\bPUBLIC\s+["']/i
    },
    {
      id: "xml-entity-declaration",
      description: "<!ENTITY declaration \u2014 defines entities, potential XXE or entity expansion",
      pattern: /<!ENTITY[\s%]/i
    },
    {
      id: "xml-billion-laughs",
      description: "Entity reference chaining / billion laughs: repeated &eX; style references",
      // Heuristic: 3+ consecutive entity refs suggests expansion attack
      pattern: /(?:&\w{1,20};){3,}/
    },
    {
      id: "xml-namespace-confusion",
      description: "xmlns: attribute injection \u2014 can redefine namespaces to confuse parsers",
      // pattern: /\bxmlns\s*(?::\w{1,40})?\s*=/i,
      pattern: /\bxmlns(?::\w{1,40})?\s*=/i
    },
    {
      id: "xml-comment-injection",
      description: "<!-- comment injection \u2014 can hide content from some parsers",
      pattern: /<!--/
    },
    {
      id: "xml-comment-close",
      description: "--> closes an enclosing XML comment",
      pattern: /-->/
    },
    {
      id: "xml-pi-close",
      description: "?> closes an enclosing processing instruction",
      pattern: /\?>/
    }
  ];
  var xml_default = XML_PATTERNS;

  // node_modules/is-unsafe/src/contexts/svg.js
  var SVG_PATTERNS = [
    {
      id: "svg-script-element",
      description: "<script element inside SVG executes JavaScript",
      pattern: /<script[\s>/]/i
    },
    {
      id: "svg-xlink-href-javascript",
      description: "xlink:href with javascript: \u2014 classic SVG XSS via <a> or <use>",
      pattern: /xlink\s*:\s*href\s*=\s*["']?\s*javascript\s*:/i
    },
    {
      id: "svg-href-javascript",
      description: "href= with javascript: in SVG context (<a>, <animate>, etc.)",
      pattern: /href\s*=\s*["']?\s*javascript\s*:/i
    },
    {
      id: "svg-foreignobject",
      description: "<foreignObject embeds HTML inside SVG \u2014 can execute scripts",
      pattern: /<foreignObject[\s>/]/i
    },
    {
      id: "svg-use-external",
      description: "<use xlink:href or href pointing to external resource (non-fragment URL)",
      // Match <use with href= where the value starts with a non-# character (external URL)
      // [\"'][^#] catches quoted values not starting with #; [^\"'#\s>] catches unquoted
      pattern: /<use[\s\S]{0,60}(?:xlink\s*:\s*)?href\s*=\s*(?:["'][^#]|[^"'#\s>])/i
    },
    {
      id: "svg-animate-href",
      description: '<animate attributeName="href" \u2014 can dynamically change href to javascript:',
      pattern: /<animate[\s\S]{0,80}attributeName\s*=\s*["'][\s]*href["']/i
    },
    {
      id: "svg-animate-xlinkhref",
      description: '<animate attributeName="xlink:href"',
      pattern: /<animate[\s\S]{0,80}attributeName\s*=\s*["'][\s]*xlink\s*:\s*href["']/i
    },
    {
      id: "svg-set-javascript",
      description: '<set to="javascript:..." \u2014 sets an attribute to a javascript: URI',
      pattern: /<set[\s\S]{0,80}to\s*=\s*["']?\s*javascript\s*:/i
    },
    {
      id: "svg-event-handler",
      description: "SVG-specific event handler attributes: onload=, onerror=, onactivate=, etc.",
      pattern: /\bon(?:load|error|activate|begin|end|repeat|focus|blur|click|mouse\w{1,20}|key\w{1,20})\s*=/i
    },
    {
      id: "svg-handler-generic",
      description: "Generic on* handler catch-all for SVG attributes",
      pattern: /\bon\w{1,30}\s*=/i
    },
    {
      id: "svg-filter-feimage",
      description: "<feImage href= \u2014 filter primitive that can load external resources",
      pattern: /<feImage[\s\S]{0,80}(?:xlink\s*:\s*)?href\s*=/i
    },
    {
      id: "svg-image-external",
      description: "<image xlink:href with http/https or javascript protocol",
      pattern: /<image[\s\S]{0,80}(?:xlink\s*:\s*)?href\s*=\s*["']?\s*(?:https?|javascript)\s*:/i
    },
    {
      id: "svg-style-javascript",
      description: "style= attribute containing javascript: (e.g. background:url(javascript:...))",
      pattern: /style\s*=[\s\S]{0,60}javascript\s*:/i
    }
  ];
  var svg_default = SVG_PATTERNS;

  // node_modules/is-unsafe/src/contexts/sql.js
  var SQL_PATTERNS = [
    {
      id: "sql-block-comment-open",
      description: "SQL block comment open: /* ... */ \u2014 unusual in legitimate user text",
      pattern: /\/\*/
    },
    {
      id: "sql-union-select",
      description: "UNION SELECT \u2014 most common SQL injection aggregation attack",
      pattern: /\bUNION\s{1,20}(?:ALL\s{1,20})?SELECT\b/i
    },
    {
      id: "sql-drop-table",
      description: "DROP TABLE \u2014 destructive DDL injection",
      pattern: /\bDROP\s{1,20}TABLE\b/i
    },
    {
      id: "sql-drop-database",
      description: "DROP DATABASE \u2014 destructive DDL injection",
      pattern: /\bDROP\s{1,20}DATABASE\b/i
    },
    {
      id: "sql-insert-into",
      description: "INSERT INTO \u2014 data injection",
      pattern: /\bINSERT\s{1,20}INTO\b/i
    },
    {
      id: "sql-delete-from",
      description: "DELETE FROM \u2014 data deletion injection",
      pattern: /\bDELETE\s{1,20}FROM\b/i
    },
    {
      id: "sql-update-set",
      description: "UPDATE ... SET \u2014 data modification injection",
      // Allows arbitrary content between UPDATE and SET (table name, alias, etc.)
      pattern: /\bUPDATE\b[\s\S]{1,60}\bSET\b/i
    },
    {
      id: "sql-exec-xp",
      description: "EXEC xp_ \u2014 MSSQL extended stored procedure execution",
      pattern: /\bEXEC(?:UTE)?\s{1,20}xp_/i
    },
    {
      id: "sql-tautology-string",
      description: `Classic string tautology: ' OR '1'='1 or " OR "1"="1"`,
      // Last quote is optional — injection may truncate it: ' OR '1'='1--
      pattern: /'\s{0,10}OR\s{0,10}'[^']{0,20}'\s*=\s*'[^']{0,20}/i
    },
    {
      id: "sql-tautology-numeric",
      description: "Numeric tautology: OR 1=1",
      pattern: /\bOR\s{1,10}1\s*=\s*1\b/i
    },
    {
      id: "sql-always-true-zero",
      description: "Numeric tautology: OR 0=0",
      pattern: /\bOR\s{1,10}0\s*=\s*0\b/i
    },
    {
      id: "sql-sleep-benchmark",
      description: "Time-based blind injection: SLEEP() or BENCHMARK()",
      pattern: /\b(?:SLEEP|BENCHMARK)\s*\(/i
    },
    {
      id: "sql-waitfor-delay",
      description: "MSSQL time-based blind injection: WAITFOR DELAY",
      pattern: /\bWAITFOR\s{1,20}DELAY\b/i
    },
    {
      id: "sql-char-function",
      description: "CHAR() function \u2014 used to obfuscate injected strings",
      pattern: /\bCHAR\s*\(\s*\d{1,3}/i
    },
    {
      id: "sql-information-schema",
      description: "INFORMATION_SCHEMA \u2014 reconnaissance query for table/column enumeration",
      pattern: /\bINFORMATION_SCHEMA\b/i
    }
  ];
  var sql_default = SQL_PATTERNS;

  // node_modules/is-unsafe/src/contexts/shell.js
  var SHELL_PATTERNS = [
    {
      id: "shell-path-traversal-unix",
      description: "Unix path traversal: ../  \u2014 climbing the directory tree",
      pattern: /\.\.\//
    },
    {
      id: "shell-path-traversal-windows",
      description: "Windows path traversal: ..\\ \u2014 climbing the directory tree",
      pattern: /\.\.\\/
    },
    {
      id: "shell-path-traversal-encoded",
      description: "URL-encoded path traversal: %2e%2e or %2f variants",
      pattern: /%2e%2e|%2f\.\.|\.\.%2f/i
    },
    {
      id: "shell-null-byte",
      description: "Null byte injection: \\x00 or %00 \u2014 truncates strings in C-backed functions",
      pattern: /\x00|%00/
    },
    {
      id: "shell-semicolon",
      description: "Semicolon command separator: cmd1; cmd2",
      pattern: /;/
    },
    {
      id: "shell-pipe",
      description: "Pipe operator: cmd1 | cmd2",
      pattern: /\|/
    },
    {
      id: "shell-and-operator",
      description: "AND operator: cmd1 && cmd2",
      pattern: /&&/
    },
    {
      id: "shell-or-operator",
      description: "OR operator: cmd1 || cmd2",
      pattern: /\|\|/
    },
    {
      id: "shell-backtick",
      description: "Backtick command substitution: `cmd`",
      pattern: /`/
    },
    {
      id: "shell-dollar-paren",
      description: "Dollar-paren command substitution: $(cmd)",
      pattern: /\$\(/
    },
    {
      id: "shell-dollar-brace",
      description: "Dollar-brace variable expansion: ${var} \u2014 can be abused for injection",
      pattern: /\$\{/
    },
    {
      id: "shell-redirect-out",
      description: "Output redirection: cmd > file or cmd >> file",
      pattern: />{1,2}/
    },
    {
      id: "shell-redirect-in",
      description: "Input redirection: cmd < file",
      pattern: /</
    },
    {
      id: "shell-newline-injection",
      description: "Newline injection: \\n or \\r \u2014 can inject new shell commands",
      pattern: /[\n\r]/
    },
    {
      id: "shell-glob-star",
      description: "Glob expansion: * or ? \u2014 can expand to unintended files",
      // Only flag when combined with path separators to reduce false positives
      pattern: /[/\\][*?]/
    },
    {
      id: "shell-absolute-root",
      description: "Absolute root path injection: string starting with / or \\ (Windows UNC)",
      pattern: /^(?:\/|\\\\)/
    },
    {
      id: "shell-windows-drive",
      description: "Windows drive letter path injection: C:\\ or D:/",
      pattern: /^[a-zA-Z]:[/\\]/
    },
    {
      id: "shell-curl-wget",
      description: "curl/wget with URL or flags \u2014 can exfiltrate data or download payloads",
      // Require a URL scheme (http/https/ftp) or a flag (-) to reduce false positives
      // "curl is a tool" won't match; "curl http://..." or "curl -s ..." will
      pattern: /\b(?:curl|wget)\s+(?:https?:\/\/|ftp:\/\/|-)/i
    }
  ];
  var shell_default = SHELL_PATTERNS;

  // node_modules/is-unsafe/src/contexts/redos.js
  var REDOS_PATTERNS = [
    {
      id: "redos-nested-quantifier-plus",
      description: "Nested + quantifier inside a group with outer quantifier: (a+)+, (.+b)*, etc.",
      // Matches any group containing a + quantifier, with an outer * or + — catches (a+)+, (.+b)*, etc.
      pattern: /\([^)]*\+[^)]*\)[+*]/
    },
    {
      id: "redos-nested-quantifier-star",
      description: "Nested * quantifier: (a*)* or (a*)+ \u2014 catastrophic backtracking",
      pattern: /\([^)]*\*[^)]*\)[*+]/
    },
    {
      id: "redos-nested-groups",
      description: "Doubly nested quantified groups: ((a+)+) \u2014 guaranteed catastrophic",
      pattern: /\(\([^)]{0,40}\)[+*]\)[+*]/
    },
    {
      id: "redos-alternation-overlap",
      description: "Overlapping alternation under quantifier: (a|a)+ \u2014 ambiguous NFA paths",
      // Detect repeated identical alternatives under a quantifier
      pattern: /\(([^|()]{1,20})\|(?:\1)(?:\|[^|()]{1,20}){0,5}\)[+*?]{1,2}/
    },
    {
      id: "redos-star-plus-concat",
      description: "(x*x)+ pattern \u2014 triggers super-linear backtracking",
      pattern: /\([^)]{0,10}\*[^)]{0,10}\)[+*]/
    },
    {
      id: "redos-dot-star-greedy",
      description: "(.*){n,} or (.+){n,} \u2014 repeated greedy dot quantifiers",
      pattern: /\(\.[*+]\)\{?\d/
    },
    {
      id: "redos-large-repetition",
      description: "Very large fixed or range repetition count {1000,} or {1000,n} \u2014 denial of service via backtracking",
      // Matches { followed by 4+ digits (≥1000), then optional ,digits }
      pattern: /\{\d{4,}(?:,\d*)?\}/
    },
    {
      id: "redos-catastrophic-alternation",
      description: "Long alternation with many similar branches \u2014 polynomial backtracking risk",
      // Heuristic: 10+ pipe-separated alternatives in a single group
      pattern: /\([^)]{0,200}(?:\|[^|)]{0,50}){9,}\)/
    }
  ];
  var redos_default = REDOS_PATTERNS;

  // node_modules/is-unsafe/src/contexts/nosql.js
  var sep = `["'\\s]*:`;
  var NOSQL_PATTERNS = [
    // ─── MongoDB $ operator injection ────────────────────────────────────────
    {
      id: "nosql-where-operator",
      description: "$where \u2014 executes arbitrary JavaScript server-side in MongoDB",
      pattern: new RegExp(`\\$where${sep}`, "i")
    },
    {
      id: "nosql-ne-operator",
      description: '$ne \u2014 "not equal" operator used to bypass equality checks',
      pattern: new RegExp(`\\$ne${sep}`, "i")
    },
    {
      id: "nosql-gt-operator",
      description: '$gt \u2014 "greater than" used to bypass password/value checks',
      pattern: new RegExp(`\\$gte?${sep}`, "i")
    },
    {
      id: "nosql-lt-operator",
      description: '$lt / $lte \u2014 "less than" bypass variants',
      pattern: new RegExp(`\\$lte?${sep}`, "i")
    },
    {
      id: "nosql-regex-operator",
      description: "$regex \u2014 can be used to extract data character by character (blind injection)",
      pattern: new RegExp(`\\$regex${sep}`, "i")
    },
    {
      id: "nosql-or-operator",
      description: "$or \u2014 logical OR; used to create always-true conditions",
      pattern: new RegExp(`\\$or${sep}\\s*\\[`, "i")
    },
    {
      id: "nosql-and-operator",
      description: "$and \u2014 logical AND operator injection",
      pattern: new RegExp(`\\$and${sep}\\s*\\[`, "i")
    },
    {
      id: "nosql-nor-operator",
      description: "$nor \u2014 logical NOR operator injection",
      pattern: new RegExp(`\\$nor${sep}\\s*\\[`, "i")
    },
    {
      id: "nosql-exists-operator",
      description: "$exists \u2014 can enumerate fields to determine schema",
      pattern: new RegExp(`\\$exists${sep}`, "i")
    },
    {
      id: "nosql-in-operator",
      description: "$in \u2014 matches any value in a list; can enumerate values",
      pattern: new RegExp(`\\$in${sep}\\s*\\[`, "i")
    },
    {
      id: "nosql-expr-operator",
      description: "$expr \u2014 allows aggregation expressions in queries (MongoDB 3.6+)",
      pattern: new RegExp(`\\$expr${sep}`, "i")
    },
    {
      id: "nosql-function-operator",
      description: "$function \u2014 executes arbitrary JavaScript in MongoDB 4.4+",
      pattern: new RegExp(`\\$function${sep}`, "i")
    },
    {
      id: "nosql-accumulator-operator",
      description: "$accumulator \u2014 custom aggregation with arbitrary JS execution",
      pattern: new RegExp(`\\$accumulator${sep}`, "i")
    },
    // ─── Prototype pollution ─────────────────────────────────────────────────
    {
      id: "nosql-proto-pollution",
      description: "__proto__ \u2014 prototype pollution via object key injection",
      pattern: /__proto__/
    },
    {
      id: "nosql-constructor-prototype",
      description: "constructor.prototype \u2014 alternative prototype pollution vector (dot notation or JSON key)",
      // Matches dot-notation (obj.constructor.prototype) and JSON key adjacency
      // ("constructor": {"prototype": ...})
      pattern: /constructor[\s"':.,{\[]*prototype/i
    },
    {
      id: "nosql-proto-bracket",
      description: '["__proto__"] \u2014 bracket-notation prototype pollution',
      pattern: /\[["']__proto__["']\]/
    }
  ];
  var nosql_default = NOSQL_PATTERNS;

  // node_modules/is-unsafe/src/contexts/log.js
  var LOG_PATTERNS = [
    // ─── CRLF / newline injection ─────────────────────────────────────────────
    {
      id: "log-crlf-injection",
      description: "CRLF injection: literal \\r or \\n embeds fake log lines",
      pattern: /[\r\n]/
    },
    {
      id: "log-url-encoded-crlf",
      description: "URL-encoded CRLF: %0d, %0a, %0D, %0A \u2014 decoded by some log parsers",
      pattern: /%0[dDaA]/
    },
    {
      id: "log-unicode-newline",
      description: "Unicode newline variants: U+2028 (line separator), U+2029 (paragraph separator)",
      pattern: /[\u2028\u2029]/
    },
    // ─── Log4Shell / JNDI injection (CVE-2021-44228) ─────────────────────────
    {
      id: "log-log4shell-jndi",
      description: "Log4Shell: ${jndi:...} triggers remote code execution in Apache Log4j",
      pattern: /\$\{jndi\s*:/i
    },
    {
      id: "log-log4shell-obfuscated",
      description: "Obfuscated Log4Shell: ${::-j}... lookup-bypass prefix used to evade WAF detection",
      // ${::- is the Log4j lookup-bypass escape sequence; presence alone is suspicious
      pattern: /\$\{::-/
    },
    {
      id: "log-log4j-lookup",
      description: "Log4j lookup syntax: ${env:...}, ${sys:...}, ${ctx:...} \u2014 data exfiltration",
      pattern: /\$\{(?:env|sys|ctx|main|map|sd|web|docker|k8s|spring)\s*:/i
    },
    // ─── Server-Side Template Injection (SSTI) in log messages ───────────────
    {
      id: "log-ssti-double-brace",
      description: "SSTI double-brace: {{expression}} \u2014 Jinja2, Twig, Handlebars, etc.",
      pattern: /\{\{[\s\S]{0,80}\}\}/
    },
    {
      id: "log-ssti-hash-brace",
      description: "SSTI hash-brace: #{expression} \u2014 Thymeleaf, Velocity, Ruby ERB",
      pattern: /#\{[\s\S]{0,80}\}/
    },
    {
      id: "log-ssti-dollar-brace",
      description: "SSTI/EL injection: ${expression with operators or method calls} \u2014 JSP EL, Freemarker, SpEL",
      // Require that the ${...} content looks like an expression, not a plain variable name.
      // Flags if the content contains: . ( * + operators, or known SSTI keywords.
      // This avoids flagging ${PATH}, ${HOME} etc. (plain shell variables).
      pattern: /\$\{[^}]*(?:\.|\(|\*|\+|\bclass\b|\bruntime\b|\bprocess\b|\bexec\b)[^}]{0,80}\}/i
    },
    {
      id: "log-ssti-percent-tag",
      description: "SSTI ERB/ASP tag: <%= expression %> \u2014 Ruby ERB, ASP",
      pattern: /<%=[\s\S]{0,80}%>/
    },
    // ─── Null byte ────────────────────────────────────────────────────────────
    {
      id: "log-null-byte",
      description: "Null byte: \\x00 or %00 \u2014 can truncate log entries in C-backed loggers",
      pattern: /\x00|%00/
    },
    // ─── ANSI escape injection ────────────────────────────────────────────────
    {
      id: "log-ansi-escape",
      description: "ANSI escape sequence: ESC[ \u2014 can manipulate terminal output when logs are tailed",
      pattern: /\x1b\[/
    }
  ];
  var log_default = LOG_PATTERNS;

  // node_modules/is-unsafe/src/contexts/sql-strict.js
  var SQL_STRICT_EXTRA = [
    {
      id: "sql-line-comment",
      description: "SQL line comment: -- followed by whitespace or end of string",
      pattern: /--(?:\s|$)/
    },
    {
      id: "sql-stacked-query",
      description: "Stacked queries: semicolon immediately followed by a SQL keyword",
      pattern: /;\s{0,10}(?:SELECT|INSERT|UPDATE|DELETE|DROP|CREATE|ALTER|EXEC)\b/i
    },
    {
      id: "sql-hex-encoding",
      description: "Hex-encoded string injection: 0x41414141 style (MySQL)",
      pattern: /\b0x[0-9a-f]{4,}/i
    }
  ];
  var SQL_STRICT_PATTERNS = [...sql_default, ...SQL_STRICT_EXTRA];
  var sql_strict_default = SQL_STRICT_PATTERNS;

  // node_modules/is-unsafe/src/util/decode-entities.js
  var NAMED = Object.freeze({
    colon: ":",
    Tab: "	",
    NewLine: "\n"
  });
  var ENTITY_RE = /&(?:#[xX]0*([0-9a-fA-F]{1,6});?|#0*([0-9]{1,7});?|([a-zA-Z][a-zA-Z0-9]{1,15});)/g;
  function decodeEntities(input) {
    if (input.indexOf("&") === -1) return input;
    return input.replace(ENTITY_RE, (match, hex, dec, name) => {
      if (name !== void 0) {
        return Object.prototype.hasOwnProperty.call(NAMED, name) ? NAMED[name] : match;
      }
      const cp = hex !== void 0 ? parseInt(hex, 16) : parseInt(dec, 10);
      if (!Number.isFinite(cp) || cp > 1114111) return match;
      return String.fromCodePoint(cp);
    });
  }

  // node_modules/is-unsafe/src/index.js
  html_default.label = "HTML";
  xml_default.label = "XML";
  svg_default.label = "SVG";
  html_default.decodeEntities = true;
  xml_default.decodeEntities = true;
  svg_default.decodeEntities = true;
  sql_default.label = "SQL";
  sql_strict_default.label = "SQL-STRICT";
  shell_default.label = "SHELL";
  redos_default.label = "REDOS";
  nosql_default.label = "NOSQL";
  log_default.label = "LOG";
  var VALID_CONTEXTS = Object.freeze({
    HTML: html_default,
    XML: xml_default,
    SVG: svg_default,
    SQL: sql_default,
    "SQL-STRICT": sql_strict_default,
    SHELL: shell_default,
    REDOS: redos_default,
    NOSQL: nosql_default,
    LOG: log_default
  });
  function assertString(value) {
    if (typeof value !== "string") {
      throw new TypeError(
        `is-unsafe: first argument must be a string, got ${typeof value}`
      );
    }
  }
  function assertContext(context) {
    if (context instanceof RegExp) return;
    if (Array.isArray(context)) {
      if (context.length === 0) {
        throw new TypeError("is-unsafe: context must not be an empty array");
      }
      if (Array.isArray(context[0])) {
        for (const list2 of context) {
          if (!Array.isArray(list2) || list2.length === 0) {
            throw new TypeError(
              "is-unsafe: each context in the array must be a non-empty pattern array (PatternList)"
            );
          }
        }
      }
      return;
    }
    throw new TypeError(
      `is-unsafe: second argument must be a PatternList (e.g. HTML), an array of PatternLists (e.g. [HTML, XML]), or a RegExp. Got: ${typeof context}`
    );
  }
  function normalise(context) {
    if (context instanceof RegExp) return { lists: null, regex: context };
    if (Array.isArray(context[0])) return { lists: context, regex: null };
    return { lists: [context], regex: null };
  }
  function decodedCopy(value, list2) {
    if (!list2.decodeEntities) return null;
    const decoded = decodeEntities(value);
    return decoded === value ? null : decoded;
  }
  function matchList(value, list2) {
    const label = list2.label ?? "CUSTOM";
    const decoded = decodedCopy(value, list2);
    for (const rule of list2) {
      if (rule.pattern.test(value) || decoded !== null && rule.pattern.test(decoded)) {
        return { context: label, id: rule.id, description: rule.description, pattern: rule.pattern };
      }
    }
    return null;
  }
  function isUnsafe(value, context) {
    assertString(value);
    assertContext(context);
    const { lists, regex } = normalise(context);
    if (regex) return regex.test(value);
    for (const list2 of lists) {
      if (matchList(value, list2) !== null) return true;
    }
    return false;
  }

  // node_modules/fast-xml-parser/src/xmlparser/OrderedObjParser.js
  function extractRawAttributes(prefixedAttrs, options) {
    if (!prefixedAttrs) return {};
    const attrs = options.attributesGroupName ? prefixedAttrs[options.attributesGroupName] : prefixedAttrs;
    if (!attrs) return {};
    const rawAttrs = {};
    for (const key in attrs) {
      if (key.startsWith(options.attributeNamePrefix)) {
        const rawName = key.substring(options.attributeNamePrefix.length);
        rawAttrs[rawName] = attrs[key];
      } else {
        rawAttrs[key] = attrs[key];
      }
    }
    return rawAttrs;
  }
  function extractNamespace(rawTagName) {
    if (!rawTagName || typeof rawTagName !== "string") return void 0;
    const colonIndex = rawTagName.indexOf(":");
    if (colonIndex !== -1 && colonIndex > 0) {
      const ns = rawTagName.substring(0, colonIndex);
      if (ns !== "xmlns") {
        return ns;
      }
    }
    return void 0;
  }
  var OrderedObjParser = class {
    constructor(options, externalEntities) {
      this.options = options;
      this.currentNode = null;
      this.tagsNodeStack = [];
      this.parseXml = parseXml;
      this.parseTextData = parseTextData;
      this.resolveNameSpace = resolveNameSpace;
      this.buildAttributesMap = buildAttributesMap;
      this.isItStopNode = isItStopNode;
      this.replaceEntitiesValue = replaceEntitiesValue;
      this.readStopNodeData = readStopNodeData;
      this.saveTextToParentTag = saveTextToParentTag;
      this.addChild = addChild;
      this.ignoreAttributesFn = getIgnoreAttributesFn(this.options.ignoreAttributes);
      this.entityExpansionCount = 0;
      this.currentExpandedLength = 0;
      this.doctypefound = false;
      let namedEntities = { ...XML };
      if (this.options.entityDecoder) {
        this.entityDecoder = this.options.entityDecoder;
      } else {
        if (typeof this.options.htmlEntities === "object") namedEntities = this.options.htmlEntities;
        else if (this.options.htmlEntities === true) namedEntities = { ...COMMON_HTML, ...CURRENCY };
        this.entityDecoder = new EntityDecoder({
          namedEntities: { ...namedEntities, ...externalEntities },
          numericAllowed: this.options.htmlEntities,
          limit: {
            maxTotalExpansions: this.options.processEntities.maxTotalExpansions,
            maxExpandedLength: this.options.processEntities.maxExpandedLength,
            applyLimitsTo: this.options.processEntities.appliesTo
          },
          // onExternalEntity: (name, value) => isUnsafe(value) ? 'block' : 'allow',
          onInputEntity: (name, value) => (
            //TODO: VALID_CONTEXTS.HTML should be set only if this.options.htmlEntities
            isUnsafe(value, [html_default, xml_default]) ? ENTITY_ACTION.BLOCK : ENTITY_ACTION.ALLOW
          )
          //postCheck: resolved => resolved
        });
      }
      this.matcher = new Matcher();
      this.readonlyMatcher = this.matcher.readOnly();
      this.isCurrentNodeStopNode = false;
      this.stopNodeExpressionsSet = new ExpressionSet();
      const stopNodesOpts = this.options.stopNodes;
      if (stopNodesOpts && stopNodesOpts.length > 0) {
        for (let i2 = 0; i2 < stopNodesOpts.length; i2++) {
          const stopNodeExp = stopNodesOpts[i2];
          if (typeof stopNodeExp === "string") {
            this.stopNodeExpressionsSet.add(new Expression(stopNodeExp));
          } else if (stopNodeExp instanceof Expression) {
            this.stopNodeExpressionsSet.add(stopNodeExp);
          }
        }
        this.stopNodeExpressionsSet.seal();
      }
    }
  };
  function parseTextData(val, tagName, jPath, dontTrim, hasAttributes, isLeafNode, escapeEntities) {
    const options = this.options;
    if (val !== void 0) {
      if (options.trimValues && !dontTrim) {
        val = val.trim();
      }
      if (val.length > 0) {
        if (!escapeEntities) val = this.replaceEntitiesValue(val, tagName, jPath);
        const jPathOrMatcher = options.jPath ? jPath.toString() : jPath;
        const newval = options.tagValueProcessor(tagName, val, jPathOrMatcher, hasAttributes, isLeafNode);
        if (newval === null || newval === void 0) {
          return val;
        } else if (typeof newval !== typeof val || newval !== val) {
          return newval;
        } else if (options.trimValues) {
          return parseValue(val, options.parseTagValue, options.numberParseOptions);
        } else {
          const trimmedVal = val.trim();
          if (trimmedVal === val) {
            return parseValue(val, options.parseTagValue, options.numberParseOptions);
          } else {
            return val;
          }
        }
      }
    }
  }
  function resolveNameSpace(tagname) {
    if (this.options.removeNSPrefix) {
      const tags = tagname.split(":");
      const prefix = tagname.charAt(0) === "/" ? "/" : "";
      if (tags[0] === "xmlns") {
        return "";
      }
      if (tags.length === 2) {
        tagname = prefix + tags[1];
      }
    }
    return tagname;
  }
  var attrsRegx = /([^\s=]+)\s*(=\s*(?:"([^"]*)"|'([^']*)'))?/gm;
  function attrValue(match) {
    return match[3] !== void 0 ? match[3] : match[4];
  }
  function buildAttributesMap(attrStr, jPath, tagName, force = false) {
    const options = this.options;
    if (force === true || options.ignoreAttributes !== true && typeof attrStr === "string") {
      const matches = getAllMatches(attrStr, attrsRegx);
      const len = matches.length;
      const attrs = {};
      const processedVals = new Array(len);
      let hasRawAttrs = false;
      const rawAttrsForMatcher = {};
      for (let i2 = 0; i2 < len; i2++) {
        const attrName = this.resolveNameSpace(matches[i2][1]);
        const oldVal = attrValue(matches[i2]);
        if (attrName.length && oldVal !== void 0) {
          let val = oldVal;
          if (options.trimValues) val = val.trim();
          val = this.replaceEntitiesValue(val, tagName, this.readonlyMatcher);
          processedVals[i2] = val;
          rawAttrsForMatcher[attrName] = val;
          hasRawAttrs = true;
        }
      }
      if (hasRawAttrs && typeof jPath === "object" && jPath.updateCurrent) {
        jPath.updateCurrent(rawAttrsForMatcher);
      }
      const jPathStr = options.jPath ? jPath.toString() : this.readonlyMatcher;
      let hasAttrs = false;
      for (let i2 = 0; i2 < len; i2++) {
        const attrName = this.resolveNameSpace(matches[i2][1]);
        if (this.ignoreAttributesFn(attrName, jPathStr)) continue;
        let aName = options.attributeNamePrefix + attrName;
        if (attrName.length) {
          if (options.transformAttributeName) {
            aName = options.transformAttributeName(aName);
          }
          aName = sanitizeName(aName, options);
          if (attrValue(matches[i2]) !== void 0) {
            const oldVal = processedVals[i2];
            const newVal = options.attributeValueProcessor(attrName, oldVal, jPathStr);
            if (newVal === null || newVal === void 0) {
              attrs[aName] = oldVal;
            } else if (typeof newVal !== typeof oldVal || newVal !== oldVal) {
              attrs[aName] = newVal;
            } else {
              attrs[aName] = parseValue(oldVal, options.parseAttributeValue, options.numberParseOptions);
            }
            hasAttrs = true;
          } else if (options.allowBooleanAttributes) {
            attrs[aName] = true;
            hasAttrs = true;
          }
        }
      }
      if (!hasAttrs) return;
      if (options.attributesGroupName && !options.preserveOrder) {
        const attrCollection = {};
        attrCollection[options.attributesGroupName] = attrs;
        return attrCollection;
      }
      return attrs;
    }
  }
  var parseXml = function(xmlData) {
    const options = this.options;
    const crlfPositions = options.captureMetaData ? [] : void 0;
    xmlData = xmlData.replace(/\r\n?/g, options.captureMetaData ? (newline, index) => {
      if (newline.length === 2) {
        crlfPositions.push(index - crlfPositions.length);
      }
      return "\n";
    } : "\n");
    const xmlObj = new XmlNode("!xml");
    let currentNode = xmlObj;
    let textData = "";
    this.matcher.reset();
    this.entityDecoder.reset();
    this.entityExpansionCount = 0;
    this.currentExpandedLength = 0;
    this.doctypefound = false;
    const docTypeReader = new DocTypeReader(options.processEntities);
    const xmlLen = xmlData.length;
    for (let i2 = 0; i2 < xmlLen; i2++) {
      const ch = xmlData[i2];
      if (ch === "<") {
        const c1 = xmlData.charCodeAt(i2 + 1);
        if (c1 === 47) {
          const closeIndex = findClosingIndex(xmlData, ">", i2, "Closing Tag is not closed.");
          let tagName = xmlData.substring(i2 + 2, closeIndex).trim();
          if (options.removeNSPrefix) {
            const colonIndex = tagName.indexOf(":");
            if (colonIndex !== -1) {
              tagName = tagName.substr(colonIndex + 1);
            }
          }
          tagName = transformTagName(options.transformTagName, tagName, "", options).tagName;
          if (currentNode) {
            textData = this.saveTextToParentTag(textData, currentNode, this.readonlyMatcher);
          }
          const lastTagName = this.matcher.getCurrentTag();
          if (tagName && options.unpairedTagsSet.has(tagName)) {
            throw new Error(`Unpaired tag can not be used as closing tag: </${tagName}>`);
          }
          if (lastTagName && options.unpairedTagsSet.has(lastTagName)) {
            this.matcher.pop();
            this.tagsNodeStack.pop();
          }
          this.matcher.pop();
          this.isCurrentNodeStopNode = false;
          currentNode = this.tagsNodeStack.pop() || xmlObj;
          if (options.captureMetaData && currentNode) {
            currentNode.addEndIndex(getOriginalIndex(closeIndex + 1, crlfPositions));
          }
          textData = "";
          i2 = closeIndex;
        } else if (c1 === 63) {
          let tagData = readTagExp(xmlData, i2, false, "?>");
          if (!tagData) throw new Error("Pi Tag is not closed.");
          textData = this.saveTextToParentTag(textData, currentNode, this.readonlyMatcher);
          const attsMap = this.buildAttributesMap(tagData.tagExp, this.matcher, tagData.tagName, true);
          if (attsMap) {
            const ver = attsMap[this.options.attributeNamePrefix + "version"];
            this.entityDecoder.setXmlVersion(Number(ver) || 1);
            docTypeReader.setXmlVersion(Number(ver) || 1);
          }
          if (options.ignoreDeclaration && tagData.tagName === "?xml" || options.ignorePiTags) {
          } else {
            const childNode = new XmlNode(tagData.tagName);
            childNode.add(options.textNodeName, "");
            if (tagData.tagName !== tagData.tagExp && tagData.attrExpPresent && options.ignoreAttributes !== true) {
              childNode[":@"] = attsMap;
            }
            const startIndex = options.captureMetaData ? getOriginalIndex(i2, crlfPositions) : i2;
            this.addChild(currentNode, childNode, this.readonlyMatcher, startIndex);
            if (options.captureMetaData) {
              currentNode.addEndIndex(getOriginalIndex(tagData.closeIndex + 2, crlfPositions));
            }
          }
          i2 = tagData.closeIndex + 1;
        } else if (c1 === 33 && xmlData.charCodeAt(i2 + 2) === 45 && xmlData.charCodeAt(i2 + 3) === 45) {
          const endIndex = findClosingIndex(xmlData, "-->", i2 + 4, "Comment is not closed.");
          if (options.commentPropName) {
            const comment = xmlData.substring(i2 + 4, endIndex - 2);
            textData = this.saveTextToParentTag(textData, currentNode, this.readonlyMatcher);
            currentNode.add(options.commentPropName, [{ [options.textNodeName]: comment }]);
          }
          i2 = endIndex;
        } else if (c1 === 33 && xmlData.charCodeAt(i2 + 2) === 68) {
          if (this.doctypefound) throw new Error("Multiple DOCTYPE declarations found.");
          this.doctypefound = true;
          const result = docTypeReader.readDocType(xmlData, i2);
          this.entityDecoder.addInputEntities(result.entities);
          i2 = result.i;
        } else if (c1 === 33 && xmlData.charCodeAt(i2 + 2) === 91) {
          const closeIndex = findClosingIndex(xmlData, "]]>", i2, "CDATA is not closed.") - 2;
          const tagExp = xmlData.substring(i2 + 9, closeIndex);
          textData = this.saveTextToParentTag(textData, currentNode, this.readonlyMatcher);
          let val = this.parseTextData(tagExp, currentNode.tagname, this.readonlyMatcher, true, false, true, true);
          if (val == void 0) val = "";
          if (options.cdataPropName) {
            currentNode.add(options.cdataPropName, [{ [options.textNodeName]: tagExp }]);
          } else {
            currentNode.add(options.textNodeName, val);
          }
          i2 = closeIndex + 2;
        } else {
          let result = readTagExp(xmlData, i2, options.removeNSPrefix);
          if (!result) {
            const context = xmlData.substring(Math.max(0, i2 - 50), Math.min(xmlLen, i2 + 50));
            throw new Error(`readTagExp returned undefined at position ${i2}. Context: "${context}"`);
          }
          let tagName = result.tagName;
          const rawTagName = result.rawTagName;
          let tagExp = result.tagExp;
          let attrExpPresent = result.attrExpPresent;
          let closeIndex = result.closeIndex;
          ({ tagName, tagExp } = transformTagName(options.transformTagName, tagName, tagExp, options));
          if (options.strictReservedNames && (tagName === options.commentPropName || tagName === options.cdataPropName || tagName === options.textNodeName || tagName === options.attributesGroupName)) {
            throw new Error(`Invalid tag name: ${tagName}`);
          }
          if (currentNode && textData) {
            if (currentNode.tagname !== "!xml") {
              textData = this.saveTextToParentTag(textData, currentNode, this.readonlyMatcher, false);
            }
          }
          const lastTag = currentNode;
          if (lastTag && options.unpairedTagsSet.has(lastTag.tagname)) {
            currentNode = this.tagsNodeStack.pop();
            this.matcher.pop();
          }
          let isSelfClosing = false;
          if (tagExp.length > 0 && tagExp.lastIndexOf("/") === tagExp.length - 1) {
            isSelfClosing = true;
            if (tagName[tagName.length - 1] === "/") {
              tagName = tagName.substr(0, tagName.length - 1);
              tagExp = tagName;
            } else {
              tagExp = tagExp.substr(0, tagExp.length - 1);
            }
            attrExpPresent = tagName !== tagExp;
          }
          let prefixedAttrs = null;
          let rawAttrs = {};
          let namespace = void 0;
          namespace = extractNamespace(rawTagName);
          if (tagName !== xmlObj.tagname) {
            this.matcher.push(tagName, {}, namespace);
          }
          if (tagName !== tagExp && attrExpPresent) {
            prefixedAttrs = this.buildAttributesMap(tagExp, this.matcher, tagName);
            if (prefixedAttrs) {
              rawAttrs = extractRawAttributes(prefixedAttrs, options);
            }
          }
          if (tagName !== xmlObj.tagname) {
            this.isCurrentNodeStopNode = this.isItStopNode();
          }
          const startIndex = options.captureMetaData ? getOriginalIndex(i2, crlfPositions) : i2;
          if (this.isCurrentNodeStopNode) {
            let tagContent = "";
            if (isSelfClosing) {
              i2 = result.closeIndex;
            } else if (options.unpairedTagsSet.has(tagName)) {
              i2 = result.closeIndex;
            } else {
              const result2 = this.readStopNodeData(xmlData, rawTagName, closeIndex + 1);
              if (!result2) throw new Error(`Unexpected end of ${rawTagName}`);
              i2 = result2.i;
              tagContent = result2.tagContent;
            }
            const childNode = new XmlNode(tagName);
            if (prefixedAttrs) {
              childNode[":@"] = prefixedAttrs;
            }
            childNode.add(options.textNodeName, tagContent);
            this.matcher.pop();
            this.isCurrentNodeStopNode = false;
            this.addChild(currentNode, childNode, this.readonlyMatcher, startIndex);
            if (options.captureMetaData) {
              currentNode.addEndIndex(getOriginalIndex(i2 + 1, crlfPositions));
            }
          } else {
            if (isSelfClosing) {
              ({ tagName, tagExp } = transformTagName(options.transformTagName, tagName, tagExp, options));
              const childNode = new XmlNode(tagName);
              if (prefixedAttrs) {
                childNode[":@"] = prefixedAttrs;
              }
              this.addChild(currentNode, childNode, this.readonlyMatcher, startIndex);
              if (options.captureMetaData) {
                currentNode.addEndIndex(getOriginalIndex(closeIndex + 1, crlfPositions));
              }
              this.matcher.pop();
              this.isCurrentNodeStopNode = false;
            } else if (options.unpairedTagsSet.has(tagName)) {
              const childNode = new XmlNode(tagName);
              if (prefixedAttrs) {
                childNode[":@"] = prefixedAttrs;
              }
              this.addChild(currentNode, childNode, this.readonlyMatcher, startIndex);
              if (options.captureMetaData) {
                currentNode.addEndIndex(getOriginalIndex(result.closeIndex + 1, crlfPositions));
              }
              this.matcher.pop();
              this.isCurrentNodeStopNode = false;
              i2 = result.closeIndex;
              continue;
            } else {
              const childNode = new XmlNode(tagName);
              if (this.tagsNodeStack.length > options.maxNestedTags) {
                throw new Error("Maximum nested tags exceeded");
              }
              this.tagsNodeStack.push(currentNode);
              if (prefixedAttrs) {
                childNode[":@"] = prefixedAttrs;
              }
              this.addChild(currentNode, childNode, this.readonlyMatcher, startIndex);
              currentNode = childNode;
            }
            textData = "";
            i2 = closeIndex;
          }
        }
      } else {
        textData += xmlData[i2];
      }
    }
    return xmlObj.child;
  };
  function getOriginalIndex(index, crlfPositions) {
    let low = 0;
    let high = crlfPositions.length;
    while (low < high) {
      const middle = Math.floor((low + high) / 2);
      if (crlfPositions[middle] < index) low = middle + 1;
      else high = middle;
    }
    return index + low;
  }
  function addChild(currentNode, childNode, matcher3, startIndex) {
    if (!this.options.captureMetaData) startIndex = void 0;
    const jPathOrMatcher = this.options.jPath ? matcher3.toString() : matcher3;
    const result = this.options.updateTag(childNode.tagname, jPathOrMatcher, childNode[":@"]);
    if (result === false) {
    } else if (typeof result === "string") {
      childNode.tagname = result;
      currentNode.addChild(childNode, startIndex);
    } else {
      currentNode.addChild(childNode, startIndex);
    }
  }
  function replaceEntitiesValue(val, tagName, jPath) {
    const entityConfig = this.options.processEntities;
    if (!entityConfig || !entityConfig.enabled) {
      return val;
    }
    if (entityConfig.allowedTags) {
      const jPathOrMatcher = this.options.jPath ? jPath.toString() : jPath;
      const allowed = Array.isArray(entityConfig.allowedTags) ? entityConfig.allowedTags.includes(tagName) : entityConfig.allowedTags(tagName, jPathOrMatcher);
      if (!allowed) {
        return val;
      }
    }
    if (entityConfig.tagFilter) {
      const jPathOrMatcher = this.options.jPath ? jPath.toString() : jPath;
      if (!entityConfig.tagFilter(tagName, jPathOrMatcher)) {
        return val;
      }
    }
    return this.entityDecoder.decode(val);
  }
  function saveTextToParentTag(textData, parentNode, matcher3, isLeafNode) {
    if (textData) {
      if (isLeafNode === void 0) isLeafNode = parentNode.child.length === 0;
      textData = this.parseTextData(
        textData,
        parentNode.tagname,
        matcher3,
        false,
        parentNode[":@"] ? Object.keys(parentNode[":@"]).length !== 0 : false,
        isLeafNode
      );
      if (textData !== void 0 && textData !== "")
        parentNode.add(this.options.textNodeName, textData);
      textData = "";
    }
    return textData;
  }
  function isItStopNode() {
    if (this.stopNodeExpressionsSet.size === 0) return false;
    return this.matcher.matchesAny(this.stopNodeExpressionsSet);
  }
  function tagExpWithClosingIndex(xmlData, i2, closingChar = ">") {
    const len = xmlData.length;
    const closeCode0 = closingChar.charCodeAt(0);
    const closeCode1 = closingChar.length > 1 ? closingChar.charCodeAt(1) : -1;
    let result = "";
    let segmentStart = i2;
    for (let index = i2; index < len; index++) {
      const code = xmlData.charCodeAt(index);
      if (code === 34 || code === 39) {
        index = xmlData.indexOf(xmlData[index], index + 1);
        if (index === -1) return;
      } else if (code === closeCode0) {
        if (closeCode1 !== -1) {
          if (xmlData.charCodeAt(index + 1) === closeCode1) {
            result += xmlData.substring(segmentStart, index);
            return { data: result, index };
          }
        } else {
          result += xmlData.substring(segmentStart, index);
          return { data: result, index };
        }
      } else if (code === 9) {
        result += xmlData.substring(segmentStart, index) + " ";
        segmentStart = index + 1;
      }
    }
  }
  function findClosingIndex(xmlData, str, i2, errMsg) {
    const closingIndex = xmlData.indexOf(str, i2);
    if (closingIndex === -1) {
      throw new Error(errMsg);
    } else {
      return closingIndex + str.length - 1;
    }
  }
  function findClosingChar(xmlData, char, i2, errMsg) {
    const closingIndex = xmlData.indexOf(char, i2);
    if (closingIndex === -1) throw new Error(errMsg);
    return closingIndex;
  }
  function readTagExp(xmlData, i2, removeNSPrefix, closingChar = ">") {
    const result = tagExpWithClosingIndex(xmlData, i2 + 1, closingChar);
    if (!result) return;
    let tagExp = result.data;
    const closeIndex = result.index;
    const separatorIndex = tagExp.search(/\s/);
    let tagName = tagExp;
    let attrExpPresent = true;
    if (separatorIndex !== -1) {
      tagName = tagExp.substring(0, separatorIndex);
      tagExp = tagExp.substring(separatorIndex + 1).trimStart();
    }
    const rawTagName = tagName;
    if (removeNSPrefix) {
      const colonIndex = tagName.indexOf(":");
      if (colonIndex !== -1) {
        tagName = tagName.substr(colonIndex + 1);
        attrExpPresent = tagName !== result.data.substr(colonIndex + 1);
      }
    }
    return {
      tagName,
      tagExp,
      closeIndex,
      attrExpPresent,
      rawTagName
    };
  }
  function readStopNodeData(xmlData, tagName, i2) {
    const startIndex = i2;
    let openTagCount = 1;
    let lenient = false;
    let nextGt = -1;
    const xmllen = xmlData.length;
    for (; i2 < xmllen; i2++) {
      if (xmlData[i2] === "<") {
        const c1 = xmlData.charCodeAt(i2 + 1);
        if (c1 === 47) {
          const closeIndex = findClosingChar(xmlData, ">", i2, `${tagName} is not closed`);
          let closeTagName = xmlData.substring(i2 + 2, closeIndex).trim();
          if (closeTagName === tagName) {
            openTagCount--;
            if (openTagCount === 0) {
              return {
                tagContent: xmlData.substring(startIndex, i2),
                i: closeIndex
              };
            }
          }
          i2 = closeIndex;
        } else if (c1 === 63) {
          const closeIndex = findClosingIndex(xmlData, "?>", i2 + 1, "StopNode is not closed.");
          i2 = closeIndex;
        } else if (c1 === 33 && xmlData.charCodeAt(i2 + 2) === 45 && xmlData.charCodeAt(i2 + 3) === 45) {
          const closeIndex = findClosingIndex(xmlData, "-->", i2 + 3, "StopNode is not closed.");
          i2 = closeIndex;
        } else if (c1 === 33 && xmlData.charCodeAt(i2 + 2) === 91) {
          const closeIndex = findClosingIndex(xmlData, "]]>", i2, "StopNode is not closed.") - 2;
          i2 = closeIndex;
        } else {
          const tagData = lenient ? void 0 : readTagExp(xmlData, i2, false);
          if (tagData) {
            const openTagName = tagData.tagName;
            if (openTagName === tagName && tagData.tagExp[tagData.tagExp.length - 1] !== "/") {
              openTagCount++;
            }
            i2 = tagData.closeIndex;
          } else {
            lenient = true;
            if (nextGt < i2) {
              nextGt = xmlData.indexOf(">", i2);
              if (nextGt === -1) return;
            }
            const nextLt = xmlData.indexOf("<", i2 + 1);
            if (nextLt === -1 || nextLt > nextGt) {
              const exp = xmlData.substring(i2 + 1, nextGt);
              const sep2 = exp.search(/\s/);
              const name = sep2 === -1 ? exp : exp.substring(0, sep2);
              if (name === tagName && exp[exp.length - 1] !== "/") openTagCount++;
              i2 = nextGt;
            }
          }
        }
      }
    }
  }
  function parseValue(val, shouldParse, options) {
    if (shouldParse && typeof val === "string") {
      const newval = val.trim();
      if (newval === "true") return true;
      else if (newval === "false") return false;
      else return toNumber(val, options);
    } else {
      if (isExist(val)) {
        return val;
      } else {
        return "";
      }
    }
  }
  function transformTagName(fn, tagName, tagExp, options) {
    if (fn) {
      const newTagName = fn(tagName);
      if (tagExp === tagName) {
        tagExp = newTagName;
      }
      tagName = newTagName;
    }
    tagName = sanitizeName(tagName, options);
    return { tagName, tagExp };
  }
  function sanitizeName(name, options) {
    if (criticalProperties.includes(name)) {
      throw new Error(`[SECURITY] Invalid name: "${name}" is a reserved JavaScript keyword that could cause prototype pollution`);
    } else if (DANGEROUS_PROPERTY_NAMES.includes(name)) {
      return options.onDangerousProperty(name);
    }
    return name;
  }

  // node_modules/fast-xml-parser/src/xmlparser/node2json.js
  var METADATA_SYMBOL2 = XmlNode.getMetaDataSymbol();
  function stripAttributePrefix(attrs, prefix) {
    if (!attrs || typeof attrs !== "object") return {};
    if (!prefix) return attrs;
    const rawAttrs = {};
    for (const key in attrs) {
      if (key.startsWith(prefix)) {
        const rawName = key.substring(prefix.length);
        rawAttrs[rawName] = attrs[key];
      } else {
        rawAttrs[key] = attrs[key];
      }
    }
    return rawAttrs;
  }
  function prettify(node2, options, matcher3, readonlyMatcher) {
    return compress(node2, options, matcher3, readonlyMatcher);
  }
  function compress(arr4, options, matcher3, readonlyMatcher) {
    let text2;
    const compressedObj = {};
    for (let i2 = 0; i2 < arr4.length; i2++) {
      const tagObj = arr4[i2];
      const property = propName(tagObj);
      if (property !== void 0 && property !== options.textNodeName) {
        const rawAttrs = stripAttributePrefix(
          tagObj[":@"] || {},
          options.attributeNamePrefix
        );
        matcher3.push(property, rawAttrs);
      }
      if (property === options.textNodeName) {
        if (text2 === void 0) text2 = tagObj[property];
        else text2 += "" + tagObj[property];
      } else if (property === void 0) {
        continue;
      } else if (tagObj[property]) {
        let val = compress(tagObj[property], options, matcher3, readonlyMatcher);
        const isLeaf = isLeafTag(val, options);
        if (Object.keys(val).length === 0 && options.alwaysCreateTextNode) {
          val[options.textNodeName] = "";
        }
        if (tagObj[":@"]) {
          assignAttributes(val, tagObj[":@"], readonlyMatcher, options);
        } else if (Object.keys(val).length === 1 && val[options.textNodeName] !== void 0 && !options.alwaysCreateTextNode) {
          val = val[options.textNodeName];
        } else if (Object.keys(val).length === 0) {
          if (options.alwaysCreateTextNode) val[options.textNodeName] = "";
          else val = "";
        }
        if (tagObj[METADATA_SYMBOL2] !== void 0 && typeof val === "object" && val !== null) {
          val[METADATA_SYMBOL2] = tagObj[METADATA_SYMBOL2];
        }
        if (compressedObj[property] !== void 0 && Object.prototype.hasOwnProperty.call(compressedObj, property)) {
          if (!Array.isArray(compressedObj[property])) {
            compressedObj[property] = [compressedObj[property]];
          }
          compressedObj[property].push(val);
        } else {
          const jPathOrMatcher = options.jPath ? readonlyMatcher.toString() : readonlyMatcher;
          if (options.isArray(property, jPathOrMatcher, isLeaf)) {
            compressedObj[property] = [val];
          } else {
            compressedObj[property] = val;
          }
        }
        if (property !== void 0 && property !== options.textNodeName) {
          matcher3.pop();
        }
      }
    }
    if (typeof text2 === "string") {
      if (text2.length > 0) compressedObj[options.textNodeName] = text2;
    } else if (text2 !== void 0) compressedObj[options.textNodeName] = text2;
    return compressedObj;
  }
  function propName(obj) {
    const keys = Object.keys(obj);
    for (let i2 = 0; i2 < keys.length; i2++) {
      const key = keys[i2];
      if (key !== ":@") return key;
    }
  }
  function assignAttributes(obj, attrMap, readonlyMatcher, options) {
    if (attrMap) {
      const keys = Object.keys(attrMap);
      const len = keys.length;
      for (let i2 = 0; i2 < len; i2++) {
        const atrrName = keys[i2];
        const rawAttrName = atrrName.startsWith(options.attributeNamePrefix) ? atrrName.substring(options.attributeNamePrefix.length) : atrrName;
        const jPathOrMatcher = options.jPath ? readonlyMatcher.toString() + "." + rawAttrName : readonlyMatcher;
        if (options.isArray(atrrName, jPathOrMatcher, true, true)) {
          obj[atrrName] = [attrMap[atrrName]];
        } else {
          obj[atrrName] = attrMap[atrrName];
        }
      }
    }
  }
  function isLeafTag(obj, options) {
    const { textNodeName } = options;
    const propCount = Object.keys(obj).length;
    if (propCount === 0) {
      return true;
    }
    if (propCount === 1 && (obj[textNodeName] || typeof obj[textNodeName] === "boolean" || obj[textNodeName] === 0)) {
      return true;
    }
    return false;
  }

  // node_modules/fast-xml-parser/src/xmlparser/XMLParser.js
  var XMLParser = class {
    constructor(options) {
      this.externalEntities = {};
      this.options = buildOptions(options);
    }
    /**
     * Parse XML dats to JS object 
     * @param {string|Uint8Array} xmlData 
     * @param {boolean|Object} validationOption 
     */
    parse(xmlData, validationOption) {
      if (typeof xmlData !== "string" && xmlData.toString) {
        if (xmlData instanceof Uint8Array && !(typeof Buffer !== "undefined" && Buffer.isBuffer(xmlData))) {
          xmlData = new TextDecoder("utf-8", { ignoreBOM: true }).decode(xmlData);
        } else {
          xmlData = xmlData.toString();
        }
      } else if (typeof xmlData !== "string") {
        throw new Error("XML data is accepted in String or Bytes[] form.");
      }
      if (validationOption) {
        if (validationOption === true) validationOption = {};
        const result = validate(xmlData, validationOption);
        if (result !== true) {
          throw Error(`${result.err.msg}:${result.err.line}:${result.err.col}`);
        }
      }
      const orderedObjParser = new OrderedObjParser(this.options, this.externalEntities);
      const orderedResult = orderedObjParser.parseXml(xmlData);
      if (this.options.preserveOrder || orderedResult === void 0) return orderedResult;
      else return prettify(orderedResult, this.options, orderedObjParser.matcher, orderedObjParser.readonlyMatcher);
    }
    /**
     * Add Entity which is not by default supported by this library
     * @param {string} key 
     * @param {string} value 
     */
    addEntity(key, value) {
      if (value.indexOf("&") !== -1) {
        throw new Error("Entity value can't have '&'");
      } else if (key.indexOf("&") !== -1 || key.indexOf(";") !== -1) {
        throw new Error("An entity must be set without '&' and ';'. Eg. use '#xD' for '&#xD;'");
      } else if (value === "&") {
        throw new Error("An entity with value '&' is not permitted");
      } else {
        this.externalEntities[key] = value;
      }
    }
    /**
     * Returns a Symbol that can be used to access the metadata
     * property on a node.
     * 
     * If Symbol is not available in the environment, an ordinary property is used
     * and the name of the property is here returned.
     * 
     * The XMLMetaData property is only present when `captureMetaData`
     * is true in the options.
     */
    static getMetaDataSymbol() {
      return XmlNode.getMetaDataSymbol();
    }
  };

  // node_modules/fast-xml-parser/src/fxp.js
  var XMLValidator = {
    validate
  };

  // src/engine/readers/errors.ts
  var BankFileError = class extends Error {
    constructor(code, message, details) {
      super(message);
      __publicField(this, "code", code);
      this.name = "BankFileError";
      if (details) this.details = details;
    }
  };
  function differentDuplicate(booking, member) {
    throw new BankFileError(
      "unknown",
      "Two statements give different payments with the same id. Import the statements separately and check them.",
      member === void 0 ? void 0 : { reason: "duplicateBooking", member, booking }
    );
  }

  // src/engine/readers/xml-entities.ts
  var characters = {
    amp: "&",
    "#38": "&",
    "#x26": "&",
    lt: "<",
    "#60": "<",
    "#x3C": "<",
    gt: ">",
    "#62": ">",
    "#x3E": ">",
    quot: '"',
    "#34": '"',
    "#x22": '"',
    apos: "'",
    "#39": "'",
    "#x27": "'"
  };
  var reference = /&(amp|#38|#x26|lt|#60|#x3C|gt|#62|#x3E|quot|#34|#x22|apos|#39|#x27);/g;
  var decodeXmlReferences = (text2) => text2.includes("&") ? text2.replace(reference, (_, name) => characters[name]) : text2;
  var doctype = () => {
    throw new Error("This XML file has a DOCTYPE.");
  };
  var xmlEntities = {
    setExternalEntities() {
    },
    addInputEntities() {
      doctype();
    },
    reset() {
    },
    decode: decodeXmlReferences,
    setXmlVersion() {
    }
  };
  function parseXml2(parser4, text2) {
    if (typeof text2 !== "string") throw new TypeError("XML is read from text, not bytes.");
    return parser4.parse(text2);
  }

  // src/engine/readers/compat/camt.ts
  var parser = new XMLParser({
    ignoreAttributes: false,
    attributeNamePrefix: "@_",
    parseTagValue: false,
    // keep IBANs / amounts as strings
    entityDecoder: xmlEntities
  });
  function arr(x2) {
    if (x2 === void 0 || x2 === null) return [];
    return Array.isArray(x2) ? x2 : [x2];
  }
  function textOf(node2) {
    if (node2 && typeof node2 === "object" && "#text" in node2) {
      return String(node2["#text"]);
    }
    return node2 == null ? "" : String(node2);
  }
  function camtDate(value) {
    const text2 = textOf(value).trim();
    const day2 = /^(\d{4}-\d{2}-\d{2})(?:(?:Z|[+-]\d{2}:\d{2})?$|T)/.exec(text2)?.[1];
    if (!day2 || Number.isNaN(parseDateFlexible(day2).getTime())) return null;
    if (!text2.includes("T")) return /* @__PURE__ */ new Date(`${day2}T00:00:00Z`);
    const date2 = new Date(text2);
    return Number.isNaN(date2.getTime()) ? null : date2;
  }
  function parseCamt(xml2) {
    const doc = parseXml2(parser, xml2);
    const root = doc.Document;
    if (!root) throw new ImportFileError("camtDocument");
    const container = root.BkToCstmrStmt || root.BkToCstmrAcctRpt;
    if (!container) throw new ImportFileError("camtType");
    const statements = arr(container.Stmt || container.Rpt);
    const transactions = [];
    let iban;
    let currency = "EUR";
    for (const stmt of statements) {
      iban = iban || stmt?.Acct?.Id?.IBAN;
      currency = currencyCode(stmt?.Acct?.Ccy) ?? currency;
      for (const ntry of arr(stmt.Ntry)) {
        const isDebit = ntry.CdtDbtInd === "DBIT";
        const amount2 = `${isDebit ? "-" : ""}${parseAmount(textOf(ntry.Amt))}`;
        const ccy = currencyCode(ntry.Amt && typeof ntry.Amt === "object" ? ntry.Amt["@_Ccy"] : void 0);
        const bookingDate = camtDate(ntry.BookgDt?.Dt || ntry.BookgDt?.DtTm || ntry.ValDt?.Dt);
        if (!bookingDate) throw new BankFileError("unknown", "A payment's date could not be read. Check the file's date format.");
        const valueDate = ntry.ValDt?.Dt ? camtDate(ntry.ValDt.Dt) : null;
        const tx = arr(ntry.NtryDtls?.TxDtls)[0];
        const remittance2 = arr(tx?.RmtInf?.Ustrd).map(textOf).join(" ").trim() || textOf(ntry.AddtlNtryInf).trim() || "(no description)";
        const creditor = tx?.RltdPties?.Cdtr?.Nm;
        const debtor = tx?.RltdPties?.Dbtr?.Nm;
        const counterpartyRaw = (isDebit ? creditor : debtor) || creditor || debtor;
        const counterparty = counterpartyRaw ? String(counterpartyRaw) : null;
        const ref = ntry.AcctSvcrRef || tx?.Refs?.AcctSvcrRef || tx?.Refs?.EndToEndId || tx?.Refs?.TxId;
        const externalId = ref && ref !== "NOTPROVIDED" ? String(ref) : sha1(`${bookingDate.toISOString()}|${amount2}|${remittance2}|${counterparty ?? ""}`).slice(0, 24);
        transactions.push({
          externalId,
          bookingDate,
          valueDate,
          amount: amount2,
          currency: ccy || currency,
          description: remittance2,
          counterparty,
          raw: ntry
        });
      }
    }
    return {
      source: "bank",
      account: { name: iban ? `VR Bank \u2022\u2022${iban.slice(-4)}` : "VR Bank", iban, currency },
      transactions
    };
  }

  // src/engine/readers/compat/paypal-csv.ts
  var COLS2 = {
    date: ["Date", "Datum"],
    name: ["Name"],
    type: ["Type", "Typ"],
    currency: ["Currency", "W\xE4hrung", "Waehrung"],
    net: ["Net", "Netto"],
    gross: ["Gross", "Brutto"],
    id: ["Transaction ID", "Transaktionscode", "Transaktions-ID"],
    impact: ["Auswirkung auf Guthaben", "Balance Impact"],
    from: ["From Email Address", "Absender E-Mail-Adresse"]
  };
  var SKIP_TYPES = /* @__PURE__ */ new Set([
    "Einbehaltung f\xFCr offene Autorisierung",
    "R\xFCckbuchung allgemeiner Einbehaltung",
    "General Authorization",
    "Reserve Hold",
    "Reserve Release"
  ]);
  var FUNDING_TYPE = /bankgutschrift auf paypal|bank deposit to pp account/i;
  function parsePaypalCsv(content) {
    const rows = parse(content, {
      columns: true,
      skip_empty_lines: true,
      bom: true,
      relax_column_count: true
    });
    if (rows.length === 0) {
      return { source: "paypal", account: { name: "PayPal", currency: "EUR" }, transactions: [] };
    }
    const headers = Object.keys(rows[0]);
    const hasId = COLS2.id.some((c) => headers.includes(c));
    const hasAmount = [...COLS2.net, ...COLS2.gross].some((c) => headers.includes(c));
    if (!hasId || !hasAmount) {
      throw new ImportFileError("paypalColumns");
    }
    const slashOrder = slashDateOrder(rows.map((row) => pick(row, COLS2.date) ?? ""));
    let currency = "EUR";
    const transactions = [];
    for (const row of rows) {
      const id = pick(row, COLS2.id);
      if (!id) continue;
      const impact = pick(row, COLS2.impact) ?? "";
      const type = pick(row, COLS2.type) || "PayPal";
      if (impact === "Memo" || impact === "Memo Item") continue;
      if (SKIP_TYPES.has(type)) continue;
      const ccy = currencyCode(pick(row, COLS2.currency)) ?? "EUR";
      currency = ccy;
      const name = pick(row, COLS2.name) || "";
      transactions.push({
        externalId: id,
        bookingDate: parseDateFlexible(pick(row, COLS2.date) ?? "", slashOrder),
        amount: parseAmount(pick(row, COLS2.net) ?? pick(row, COLS2.gross) ?? "0"),
        currency: ccy,
        // Merchant name drives categorisation; fall back to the PayPal type. Bank-funding rows
        // always use the type: PayPal sometimes fills in the merchant's name on them, which
        // made merchant rules grab the top-up instead of the "Transfer" rule.
        description: FUNDING_TYPE.test(type) ? type : name || type,
        counterparty: name || pick(row, COLS2.from) || null,
        raw: row
      });
    }
    return { source: "paypal", account: { name: "PayPal", currency }, transactions };
  }

  // src/engine/currencies.ts
  var ISO_4217 = {
    AED: 2,
    AFN: 2,
    ALL: 2,
    AMD: 2,
    AOA: 2,
    ARS: 2,
    AUD: 2,
    AWG: 2,
    AZN: 2,
    BAM: 2,
    BBD: 2,
    BDT: 2,
    BHD: 3,
    BIF: 0,
    BMD: 2,
    BND: 2,
    BOB: 2,
    BRL: 2,
    BSD: 2,
    BTN: 2,
    BWP: 2,
    BYN: 2,
    BZD: 2,
    CAD: 2,
    CDF: 2,
    CHF: 2,
    CLP: 0,
    CNY: 2,
    COP: 2,
    CRC: 2,
    CUP: 2,
    CVE: 2,
    CZK: 2,
    DJF: 0,
    DKK: 2,
    DOP: 2,
    DZD: 2,
    EGP: 2,
    ERN: 2,
    ETB: 2,
    EUR: 2,
    FJD: 2,
    FKP: 2,
    GBP: 2,
    GEL: 2,
    GHS: 2,
    GIP: 2,
    GMD: 2,
    GNF: 0,
    GTQ: 2,
    GYD: 2,
    HKD: 2,
    HNL: 2,
    HTG: 2,
    HUF: 2,
    IDR: 2,
    ILS: 2,
    INR: 2,
    IQD: 3,
    IRR: 2,
    ISK: 0,
    JMD: 2,
    JOD: 3,
    JPY: 0,
    KES: 2,
    KGS: 2,
    KHR: 2,
    KMF: 0,
    KPW: 2,
    KRW: 0,
    KWD: 3,
    KYD: 2,
    KZT: 2,
    LAK: 2,
    LBP: 2,
    LKR: 2,
    LRD: 2,
    LSL: 2,
    LYD: 3,
    MAD: 2,
    MDL: 2,
    MGA: 2,
    MKD: 2,
    MMK: 2,
    MNT: 2,
    MOP: 2,
    MRU: 2,
    MUR: 2,
    MVR: 2,
    MWK: 2,
    MXN: 2,
    MYR: 2,
    MZN: 2,
    NAD: 2,
    NGN: 2,
    NIO: 2,
    NOK: 2,
    NPR: 2,
    NZD: 2,
    OMR: 3,
    PAB: 2,
    PEN: 2,
    PGK: 2,
    PHP: 2,
    PKR: 2,
    PLN: 2,
    PYG: 0,
    QAR: 2,
    RON: 2,
    RSD: 2,
    RUB: 2,
    RWF: 0,
    SAR: 2,
    SBD: 2,
    SCR: 2,
    SDG: 2,
    SEK: 2,
    SGD: 2,
    SHP: 2,
    SLE: 2,
    SOS: 2,
    SRD: 2,
    SSP: 2,
    STN: 2,
    SVC: 2,
    SYP: 2,
    SZL: 2,
    THB: 2,
    TJS: 2,
    TMT: 2,
    TND: 3,
    TOP: 2,
    TRY: 2,
    TTD: 2,
    TWD: 2,
    TZS: 2,
    UAH: 2,
    UGX: 0,
    USD: 2,
    UYU: 2,
    UZS: 2,
    VED: 2,
    VES: 2,
    VND: 0,
    VUV: 0,
    WST: 2,
    XAF: 0,
    XCD: 2,
    XCG: 2,
    XOF: 0,
    XPF: 0,
    YER: 2,
    ZAR: 2,
    ZMW: 2,
    ZWG: 2
  };
  var hasWholeCurrencyUnits = (code) => code !== void 0 && ISO_4217[code] === 0;
  var isIsoCurrency = (code) => Object.hasOwn(ISO_4217, code);
  var isReadableCurrency = (code) => isIsoCurrency(code) || code === "BGN";
  var CLDR_DECIMALS_DIFFER = Object.freeze([
    "AFN",
    "ALL",
    "COP",
    "HUF",
    "IDR",
    "IRR",
    "KPW",
    "LAK",
    "LBP",
    "MGA",
    "MMK",
    "PKR",
    "RSD",
    "SOS",
    "SYP",
    "YER"
  ]);
  var HOME_CURRENCIES = Object.freeze(Object.fromEntries(
    Object.entries(ISO_4217).filter(([code, decimals]) => (decimals === 0 || decimals === 2) && !CLDR_DECIMALS_DIFFER.includes(code))
  ));
  var DEFAULT_HOME_CURRENCY = "EUR";
  function homeCurrency(value) {
    if (value === void 0 || value === null) return DEFAULT_HOME_CURRENCY;
    const code = typeof value === "string" ? value.trim().toUpperCase() : "";
    if (!Object.hasOwn(HOME_CURRENCIES, code)) {
      throw new Error(`homeCurrency ${JSON.stringify(value)} is not one of the home currencies (HOME_CURRENCIES)`);
    }
    return code;
  }

  // src/engine/readers/values.ts
  var import_header_words = __toESM(require_header_words(), 1);
  var DATE_FORMATS = ["DD.MM.YYYY", "DD.MM.YY", "YYYY-MM-DD", "DD/MM/YYYY", "MM/DD/YYYY", "DD-MM-YYYY", "YYYYMMDD"];
  var DATE_PATTERNS = {
    // order: the match groups holding year, month, day. A time after the date ("2025-01-05 10:20:30") is ignored.
    "DD.MM.YYYY": { re: /^(\d{1,2})\.(\d{1,2})\.(\d{4})(?:$|[\sT,])/, order: [3, 2, 1] },
    "DD.MM.YY": { re: /^(\d{1,2})\.(\d{1,2})\.(\d{2})(?:$|[\sT,])/, order: [3, 2, 1] },
    "YYYY-MM-DD": { re: /^(\d{4})-(\d{1,2})-(\d{1,2})(?:$|[\sT,])/, order: [1, 2, 3] },
    "DD/MM/YYYY": { re: /^(\d{1,2})\/(\d{1,2})\/(\d{4})(?:$|[\sT,])/, order: [3, 2, 1] },
    "MM/DD/YYYY": { re: /^(\d{1,2})\/(\d{1,2})\/(\d{4})(?:$|[\sT,])/, order: [3, 1, 2] },
    "DD-MM-YYYY": { re: /^(\d{1,2})-(\d{1,2})-(\d{4})(?:$|[\sT,])/, order: [3, 2, 1] },
    "YYYYMMDD": { re: /^(\d{4})(\d{2})(\d{2})$/, order: [1, 2, 3] }
  };
  function parseDate(value, format) {
    const { re, order } = DATE_PATTERNS[format];
    const m = re.exec(value.trim());
    if (!m) return null;
    let year = +m[order[0]];
    if (m[order[0]].length === 2) year += 2e3;
    const month = +m[order[1]], day2 = +m[order[2]];
    if (year < FIRST_YEAR || year > LAST_YEAR || month < 1 || month > 12 || day2 < 1) return null;
    if (day2 > new Date(Date.UTC(year, month, 0)).getUTCDate()) return null;
    return `${year}-${String(month).padStart(2, "0")}-${String(day2).padStart(2, "0")}`;
  }
  function columnDateFormats(values, preferred = []) {
    const order = [.../* @__PURE__ */ new Set([...preferred, "MM/DD/YYYY", ...DATE_FORMATS])];
    const counts = order.map((format) => values.filter((value) => parseDate(value, format) !== null).length);
    const most = Math.max(...counts);
    return most === 0 ? [] : order.filter((_, i2) => counts[i2] === most);
  }
  function canonicalAmount(negative, whole, fraction) {
    const intPart = whole.replace(/^0+(?=\d)/, "") || "0";
    let frac = fraction.padEnd(2, "0");
    while (frac.length > 2 && frac.endsWith("0")) frac = frac.slice(0, -1);
    const zero = /^0*$/.test(intPart + frac);
    return `${negative && !zero ? "-" : ""}${intPart}.${frac}`;
  }
  var MINUS = /^[-−–]/;
  function parseAmountStrict(value, format) {
    const clean2 = compactAmount(value).replace(/^(EUR|USD|GBP|CHF|€|\$|£)/i, "").replace(/(EUR|USD|GBP|CHF|€|\$|£)$/i, "");
    return parseDecimal(clean2, format);
  }
  var compactAmount = (value) => value.trim().replace(/[\s  ']/g, "");
  function parseDecimal(value, format) {
    let v = value;
    let negative = false;
    if (/^\(.*\)$/.test(v)) {
      negative = true;
      v = v.slice(1, -1);
    }
    if (MINUS.test(v)) {
      negative = !negative;
      v = v.slice(1);
    } else if (v.startsWith("+")) v = v.slice(1);
    else if (/[-−]$/.test(v)) {
      negative = !negative;
      v = v.slice(0, -1);
    } else if (v.endsWith("+")) v = v.slice(0, -1);
    const [group, decimal] = format === "de" ? [".", ","] : [",", "."];
    const groupRe = group === "." ? "\\." : ",";
    const decimalRe = decimal === "." ? "\\." : ",";
    const re = new RegExp(`^(\\d{1,3}(?:${groupRe}\\d{3})+|\\d+)(?:${decimalRe}(\\d+))?$|^${decimalRe}(\\d+)$`);
    const m = re.exec(v);
    if (!m) return null;
    if (m[3] !== void 0) return canonicalAmount(negative, "0", m[3]);
    return canonicalAmount(negative, m[1].split(group).join(""), m[2] ?? "");
  }
  function monetaryParts(value) {
    let number = compactAmount(value);
    const tokens = [];
    const strip = (token) => {
      const unit2 = decodeCurrencyCell(token);
      tokens.push(unit2);
      return unit2.kind === "valid" || token === "$" ? "" : token;
    };
    number = number.replace(/^([(+\-−–]*)([A-Z]{3}|[€$£])/i, (_, sign, token) => sign + strip(token)).replace(/([A-Z]{3}|[€$£])([-−+)]*)$/i, (_, token, sign) => strip(token) + sign);
    const codes = [...new Set(tokens.flatMap((unit2) => unit2.kind === "valid" ? [unit2.code] : []))];
    const unit = codes.length > 1 ? { kind: "conflicting" } : codes.length === 1 ? { kind: "valid", code: codes[0] } : { kind: tokens.length ? "invalid" : "absent" };
    return { number, unit };
  }
  var singleCommaGroup = /^\(?[+\-−–]?\d{1,3},\d{3}[-−+]?\)?$/;
  function readMonetaryCell(value, format, decimalCommaGroup = false) {
    const { number, unit } = monetaryParts(value);
    const group = singleCommaGroup.test(number);
    const amount2 = parseDecimal(number, group && decimalCommaGroup ? "de" : format);
    const commaGrouped = group ? parseDecimal(number, "en") : null;
    return { amount: amount2, unit, ...commaGrouped ? { commaGrouped } : {} };
  }
  function amountInCurrency(money2, code) {
    return money2.commaGrouped && hasWholeCurrencyUnits(code ?? void 0) ? money2.commaGrouped : money2.amount;
  }
  function monetaryFormatVote(value, code, includeGrouping = true) {
    const { number, unit } = monetaryParts(value);
    const en = parseDecimal(number, "en") !== null, de = parseDecimal(number, "de") !== null;
    if (en !== de) return en ? "en" : "de";
    if (!en) return void 0;
    if (/\d,\d{1,2}(?!\d)/.test(number) || /\d(?:\.\d{3}){2}/.test(number)) return "de";
    if (/\d\.\d{1,2}(?!\d)/.test(number) || /\d(?:,\d{3}){2}/.test(number) || includeGrouping && singleCommaGroup.test(number) && hasWholeCurrencyUnits(code ?? (unit.kind === "valid" ? unit.code : void 0))) return "en";
    return void 0;
  }
  var signCurrency = (sign) => sign === "\u20AC" ? "EUR" : sign === "\xA3" ? "GBP" : sign.toUpperCase();
  var headerCodesWithoutOptions = (header) => [...new Set(header.toUpperCase().match(/\b(EUR|USD|GBP|CHF|JPY|CAD|AUD|CNY|DKK|NOK|SEK|PLN|CZK|HUF)\b/g) ?? [])];
  function decodeCurrencyCell(value) {
    const trimmed = value?.trim() ?? "";
    if (!trimmed) return { kind: "absent" };
    const code = signCurrency(trimmed);
    return isReadableCurrency(code) ? { kind: "valid", code } : { kind: "invalid" };
  }
  var unitList = (value) => {
    const cells = value.split(/\s*(?:\/|\||,|\band\b)\s*/i).map(decodeCurrencyCell);
    return cells.every((cell2) => cell2.kind === "valid") ? [...new Set(cells.map((cell2) => cell2.code))] : [];
  };
  function headerQualifier(header) {
    const trimmed = header.trim();
    const bracket = /^(.*?)\s*((?:\([^()]+\)|\[[^\[\]]+\])(?:\s*[/|,]\s*(?:\([^()]+\)|\[[^\[\]]+\]))*)$/.exec(trimmed);
    const match = bracket ?? /^(.*?)\s+in\s+(.+)$/i.exec(trimmed) ?? /^(.*?\b(?:amount|betrag|umsatz|total|value|debit|credit|soll|haben|balance|saldo|kontostand|fee|gebühr|tax))\s*((?:[A-Z]{3}|[€£])(?:\s*[/|,]\s*(?:[A-Z]{3}|[€£]))*)$/i.exec(trimmed);
    const codes = match ? unitList(bracket ? match[2].replace(/[()\[\]]/g, "") : match[2]) : [];
    return { heading: codes.length && match ? match[1].trim() : trimmed, codes };
  }
  var monetaryHeading = (header) => headerQualifier(header).heading;
  var headerCodes = (header) => headerQualifier(header).codes;
  var isNegative = (amount2) => amount2.startsWith("-");
  var negate = (amount2) => isNegative(amount2) ? amount2.slice(1) : /^0\.0+$/.test(amount2) ? amount2 : `-${amount2}`;
  var absolute = (amount2) => isNegative(amount2) ? amount2.slice(1) : amount2;
  var SCALE = 5;
  function toUnits(amount2) {
    const negative = isNegative(amount2);
    const [whole, fraction = ""] = absolute(amount2).split(".");
    const units = BigInt(whole) * 10n ** BigInt(SCALE) + BigInt(fraction.padEnd(SCALE, "0").slice(0, SCALE) || "0");
    return negative ? -units : units;
  }
  function fromUnits(units) {
    const negative = units < 0n;
    const digits = (negative ? -units : units).toString().padStart(SCALE + 1, "0");
    return canonicalAmount(negative, digits.slice(0, -SCALE), digits.slice(-SCALE));
  }
  var addAmounts = (a, b) => fromUnits(toUnits(a) + toUnits(b));
  var sameAmount = (a, b) => toUnits(a) === toUnits(b);
  function normalizeIban(value) {
    const v = value.replace(/[\s'"]/g, "").toUpperCase();
    if (!/^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$/.test(v)) return null;
    const moved = v.slice(4) + v.slice(0, 4);
    let rest = 0;
    for (const ch of moved) {
      const n = ch >= "A" ? ch.charCodeAt(0) - 55 : +ch;
      rest = n >= 10 ? (rest * 100 + n) % 97 : (rest * 10 + n) % 97;
    }
    return rest === 1 ? v : null;
  }
  function cleanText(...parts) {
    return parts.map((p) => (p ?? "").replace(/\s+/g, " ").trim()).filter(Boolean).join(" ");
  }
  var SEPA_KEYS = /(EREF|KREF|MREF|CRED|DEBT|SVWZ|ABWA|ABWE|COAM|OAMT|IBAN|BIC)\+/g;
  function sepaPaymentText(text2) {
    const keys = [...text2.matchAll(SEPA_KEYS)];
    const svwz = keys.findIndex((m) => m[1] === "SVWZ");
    if (svwz < 0) return cleanText(text2.slice(0, keys[0]?.index ?? text2.length));
    const start = keys[svwz].index + 5;
    const end = keys[svwz + 1]?.index ?? text2.length;
    return cleanText(text2.slice(start, end));
  }
  function statementProblem(reason, bookingDays, start, end) {
    if (start !== null && end !== null && start > end) return { reason };
    const allDated = reason === "skippedBooked" && !bookingDays.includes(null);
    let firstDay = start, lastDay = end;
    for (const day2 of bookingDays) {
      if (!day2) continue;
      if (firstDay === null || day2 < firstDay) firstDay = day2;
      if (lastDay === null || day2 > lastDay) lastDay = day2;
    }
    return {
      reason,
      ...(start !== null || allDated) && firstDay !== null ? { firstDay } : {},
      ...(end !== null || allDated) && lastDay !== null ? { lastDay } : {}
    };
  }
  var accountIdentity = (value) => value.replace(/\s/g, "").toUpperCase();

  // src/engine/readers/paypal.ts
  var amountCell = (raw) => pick(raw, COLS2.net) ?? pick(raw, COLS2.gross) ?? "";
  function numberFormatOf(rows) {
    const headers = Object.keys(rows[0] ?? {});
    const stated = headers.includes("Netto") || headers.includes("Brutto") ? "de" : "en";
    const other = stated === "de" ? "en" : "de";
    const readsIn = (format) => rows.every((raw) => parseAmountStrict(amountCell(raw), format) !== null);
    return !readsIn(stated) && readsIn(other) ? other : stated;
  }
  function parsePaypalCsv2(text2) {
    const file = parsePaypalCsv(text2);
    const format = numberFormatOf(file.transactions.map((t) => t.raw));
    return {
      ...file,
      transactions: file.transactions.map((read2) => {
        const raw = read2.raw;
        const amount2 = parseAmountStrict(amountCell(raw), format);
        if (Number.isNaN(read2.bookingDate.getTime()) || amount2 === null) {
          throw new BankFileError("unknown", "A PayPal row's date or amount could not be read. Download the file again.");
        }
        const payment = { ...read2, amount: amount2 };
        if (pick(raw, ["Name"])) return payment;
        return { ...payment, counterparty: null, description: pick(raw, ["Type", "Typ", "Beschreibung"]) ?? payment.description };
      })
    };
  }

  // src/engine/readers/finish.ts
  var AMOUNT_LIMIT = 1e9;
  var NAME_LIMIT = 1e3;
  var LINE_BREAKS = /[\u0000-\u001F\u007F-\u009F]/g;
  var INVISIBLE = /[\u00AD\u061C\u180E\u200B\u200E\u200F\u202A-\u202E\u2060-\u2064\u2066-\u2069\uFEFF]/g;
  function displayName(value) {
    if (typeof value !== "string") return "";
    const clean2 = value.replace(LINE_BREAKS, " ").replace(INVISIBLE, "").trim();
    if (clean2.length <= NAME_LIMIT) return clean2;
    const head = clean2.slice(0, NAME_LIMIT * 2);
    const characters2 = Array.from(head);
    if (head.length === clean2.length && characters2.length <= NAME_LIMIT) return clean2;
    return characters2.slice(0, NAME_LIMIT).join("").replace(/[\s\u200C\u200D]+$/, "");
  }
  var FINEST_DECIMALS = 3;
  function amountProblem(amount2) {
    const match = typeof amount2 === "string" ? /^-?(\d+)(?:\.(\d+))?$/.exec(amount2) : null;
    if (!match) return "unreadable";
    if (match[1].replace(/^0+(?=\d)/, "").length > String(AMOUNT_LIMIT - 1).length) return "limit";
    return /[1-9]/.test((match[2] ?? "").slice(FINEST_DECIMALS)) ? "decimals" : null;
  }
  function numberProblem(amount2) {
    if (!Number.isFinite(amount2)) return "unreadable";
    if (Math.abs(amount2) >= AMOUNT_LIMIT) return "limit";
    return Number(amount2.toFixed(FINEST_DECIMALS)) !== amount2 ? "decimals" : null;
  }
  function refuseAmount(problem) {
    if (problem === "limit") {
      throw new BankFileError("amountLimit", "A payment's amount is 1,000,000,000 or more. The app counts payments below that.");
    }
    if (problem === "decimals") {
      throw new BankFileError("amountDecimals", "A payment's amount has more than three decimals. Check the file's number format.");
    }
    throw new BankFileError("unknown", "A payment's amount could not be read. Check the file's number format.");
  }
  function finishedPayment(payment) {
    const out = { ...payment, description: displayName(payment.description) || "(no description)" };
    if (payment.counterparty !== void 0) out.counterparty = displayName(payment.counterparty) || null;
    if (payment.valueDate && !inReadableYears(payment.valueDate)) out.valueDate = null;
    return out;
  }
  function checkPayment(payment) {
    const problem = amountProblem(payment.amount) ?? (typeof payment.balance === "string" ? amountProblem(payment.balance) : null);
    if (problem) refuseAmount(problem);
    if (!inReadableYears(payment.bookingDate)) {
      throw new BankFileError("unknown", "A payment's date could not be read. Check the file's date format.");
    }
  }
  var previewOf = (preview) => preview.map(finishedPayment);
  function finishedGuess(guess) {
    const shown2 = guess;
    return {
      ...guess,
      preview: previewOf(guess.preview),
      ...Array.isArray(shown2.header) ? { header: shown2.header.map(displayName) } : {},
      ...Array.isArray(shown2.columns) ? { columns: shown2.columns.map((c) => ({ ...c, header: displayName(c.header), samples: c.samples.map(displayName) })) } : {}
    };
  }
  function finishedFile(file) {
    file.transactions.forEach(checkPayment);
    const out = { ...file, transactions: file.transactions.map(finishedPayment) };
    if (file.account && typeof file.account.name === "string") out.account = { ...file.account, name: displayName(file.account.name) || "Bank" };
    if (file.needsLayout) out.needsLayout = finishedGuess(file.needsLayout);
    return out;
  }
  var finishedPreview = finishedGuess;

  // src/engine/readers/currency.ts
  var statesNothing = (file) => ({ file, stated: /* @__PURE__ */ new Map(), statements: /* @__PURE__ */ new Map() });
  function evidenceOf(file, stated, extra = {}) {
    const rows = file.transactions;
    const codes = /* @__PURE__ */ new Map();
    rows.forEach((row, i2) => {
      if (stated[i2] !== void 0) codes.set(row, stated[i2]);
    });
    const statements = /* @__PURE__ */ new Map();
    (file.statementProblems ?? []).forEach((problem, i2) => {
      const statement = extra.statements?.[i2];
      if (statement) statements.set(problem, { settled: statement.settled, rows: statement.rows.map((j) => rows[j]) });
    });
    return {
      file,
      stated: codes,
      statements,
      ...extra.voters ? { voters: new Set(rows.filter((_, i2) => extra.voters[i2])) } : {},
      ...extra.suggestion ? { suggestion: extra.suggestion } : {}
    };
  }
  function readerCurrency(value, name) {
    if (value === void 0 || value === null) return void 0;
    const code = typeof value === "string" ? value.trim().toUpperCase() : "";
    if (!isReadableCurrency(code)) throw new Error(`${name} ${JSON.stringify(value)} is not a currency code (three letters)`);
    return code;
  }
  function readerOptions(options) {
    if (options === void 0 || options === null) return void 0;
    const defaultCurrency = readerCurrency(options.defaultCurrency, "defaultCurrency");
    const assumedCurrency = readerCurrency(options.assumedCurrency, "assumedCurrency");
    return { ...defaultCurrency ? { defaultCurrency } : {}, ...assumedCurrency ? { assumedCurrency } : {} };
  }
  function statedCode(value) {
    const code = currencyCode(value);
    return code !== void 0 && isReadableCurrency(code) ? code : void 0;
  }
  function votesOf(evidence) {
    const votes = /* @__PURE__ */ new Map();
    for (const row of evidence.file.transactions) {
      const code = evidence.stated.get(row);
      if (code !== void 0 && (evidence.voters?.has(row) ?? true)) votes.set(code, (votes.get(code) ?? 0) + 1);
    }
    return votes;
  }
  function mostVoted(votes) {
    const ranked = [...votes].sort((a, b) => b[1] - a[1]);
    return ranked.length && (ranked.length === 1 || ranked[0][1] > ranked[1][1]) ? ranked[0][0] : null;
  }
  function proposedCurrency(options, fileCurrency, suggestion) {
    return options.assumedCurrency ? [options.assumedCurrency, "choice"] : fileCurrency ? [fileCurrency, "file"] : suggestion ? [suggestion, "layout"] : [options.defaultCurrency ?? "EUR", "default"];
  }
  function withoutCurrency({ currency: _, ...rest }) {
    return rest;
  }
  function amountWithComponents(value, currency, components, member) {
    let amount2 = value;
    for (const component of components ?? []) {
      if (component.currency !== void 0 && component.currency !== currency) {
        throw new BankFileError("unknown", "A payment component uses a different or conflicting currency.", {
          reason: "componentCurrency",
          column: component.column,
          row: component.row,
          component: component.component,
          ...member === void 0 ? {} : { member }
        });
      }
      amount2 = addAmounts(amount2, amountInCurrency({ amount: component.amount, commaGrouped: component.grouped }, currency));
    }
    return amount2;
  }
  function completeBooking(txn, currency, currencyEvidence, balanceCode, grouped, components, member) {
    const amount2 = amountWithComponents(
      amountInCurrency({ amount: txn.amount, commaGrouped: grouped?.amount }, currency),
      currency,
      components,
      member
    );
    const balanceMatches = balanceCode === void 0 || balanceCode === currency;
    const balance = !balanceMatches ? null : amountInCurrency({ amount: txn.balance ?? null, commaGrouped: grouped?.balance }, currency);
    const read2 = {
      ...txn,
      amount: amount2,
      ...txn.balance !== void 0 || !balanceMatches ? { balance } : {},
      currency,
      currencyEvidence
    };
    if (!balanceMatches) delete read2.balanceChecked;
    return read2;
  }
  function sameBooking(a, b) {
    return a.bookingDate === b.bookingDate && a.description === b.description && a.counterparty === b.counterparty && (!a.counterpartyIban || !b.counterpartyIban || a.counterpartyIban === b.counterpartyIban) && sameAmount(a.amount, b.amount) && (a.balance == null || b.balance == null || sameAmount(a.balance, b.balance));
  }
  function groupOverlaps(evidence, proposed) {
    if (!evidence.members || !evidence.groupedIds?.size) return void 0;
    const byId = new Map(evidence.file.transactions.map((row) => [row.externalId, row]));
    const duplicates = new Map(evidence.duplicates);
    const removed = /* @__PURE__ */ new Set();
    const variants = (row) => [{
      txn: row,
      member: evidence.members.get(row).name,
      position: evidence.members.get(row).position,
      code: evidence.stated.get(row),
      votes: evidence.voters?.has(row) ?? true,
      grouped: evidence.groupedAmounts?.get(row),
      components: evidence.components?.get(row),
      balanceCode: evidence.balanceCodes?.get(row)
    }, ...duplicates.get(row) ?? []];
    for (const [row, alternateId] of evidence.groupedIds) {
      const other = byId.get(alternateId);
      if (!other || removed.has(row) || removed.has(other)) continue;
      const written = evidence.stated.get(row), otherWritten = evidence.stated.get(other);
      const currency = written ?? otherWritten ?? proposed;
      if (!hasWholeCurrencyUnits(currency) || written && otherWritten && written !== otherWritten) continue;
      const rowGroup = variants(row), otherGroup = variants(other);
      if (rowGroup.some(({ position }) => otherGroup.some((entry) => entry.position === position))) continue;
      const complete = ({ txn, balanceCode, grouped, components, member }) => completeBooking(txn, currency, "stated", balanceCode, grouped, components, member);
      try {
        if (!sameBooking(complete(rowGroup[0]), complete(otherGroup[0]))) continue;
      } catch (error) {
        if (!(error instanceof BankFileError) || error.details?.reason !== "componentCurrency") throw error;
        continue;
      }
      const keepRow = evidence.stated.has(row) && !evidence.stated.has(other) || evidence.stated.has(row) === evidence.stated.has(other) && rowGroup[0].position < otherGroup[0].position;
      const [keep, drop, dropped] = keepRow ? [row, other, otherGroup] : [other, row, rowGroup];
      duplicates.set(keep, [...duplicates.get(keep) ?? [], ...dropped]);
      removed.add(drop);
    }
    if (!removed.size) return void 0;
    return {
      ...evidence,
      groupedIds: void 0,
      duplicates,
      file: { ...evidence.file, transactions: evidence.file.transactions.filter((row) => !removed.has(row)) }
    };
  }
  function settle(evidence, options) {
    const { file, stated } = evidence;
    if (file.needsLayout) return file;
    const votes = votesOf(evidence);
    const fileCurrency = mostVoted(votes);
    const [proposed, proposedFrom] = proposedCurrency(options, fileCurrency, evidence.suggestion);
    const overlaps = groupOverlaps(evidence, proposed);
    if (overlaps) return settle(overlaps, options);
    const final = /* @__PURE__ */ new Map();
    let skippedZero = 0;
    const transactions = file.transactions.flatMap((row) => {
      const code = stated.get(row);
      const currency = code ?? proposed;
      const duplicates = evidence.duplicates?.get(row);
      const components = evidence.components?.get(row);
      const currencyEvidence = code === void 0 ? "proposed" : "stated";
      const read2 = completeBooking(
        row,
        currency,
        currencyEvidence,
        evidence.balanceCodes?.get(row),
        evidence.groupedAmounts?.get(row),
        components,
        evidence.members?.get(row)?.name
      );
      if (duplicates) {
        const balanceCodes = new Set([evidence.balanceCodes?.get(row), ...duplicates.map((variant) => variant.balanceCode)].filter((code2) => code2 !== void 0));
        for (const variant of duplicates) {
          const other = completeBooking(variant.txn, currency, currencyEvidence, variant.balanceCode, variant.grouped, variant.components, variant.member);
          if (code && variant.code && code !== variant.code || !sameBooking(read2, other)) {
            differentDuplicate(row.externalId, variant.member);
          }
          if (other.balance != null && (read2.balance == null || other.balanceChecked)) {
            read2.balance = other.balance;
            if (other.balanceChecked) read2.balanceChecked = true;
          }
        }
        if (balanceCodes.has(null) || balanceCodes.size > 1) {
          read2.balance = null;
          delete read2.balanceChecked;
        }
      }
      if ((duplicates || components) && sameAmount(read2.amount, "0.00")) {
        skippedZero++;
        return [];
      }
      final.set(row, read2);
      return [read2];
    });
    if (skippedZero && !transactions.length) throw new BankFileError("noTable", "No readable booked payments were found in this file.");
    const byId = new Map(transactions.map((row) => [row.externalId, row.currency]));
    const entryCodes = (rows) => rows.flatMap((row) => {
      const code = final.get(row)?.currency ?? byId.get(row.externalId);
      return code === void 0 ? [] : [code];
    });
    const statementProblems = file.statementProblems?.map((problem) => {
      const statement = evidence.statements.get(problem);
      const codes = statement?.settled !== void 0 ? [statement.settled] : [...new Set(entryCodes(statement?.rows ?? []))].sort();
      return { ...problem, currencies: codes };
    });
    const proposedRows = transactions.filter((row) => row.currencyEvidence === "proposed").length;
    const accountCurrency = fileCurrency ?? (votes.size === 0 ? proposed : void 0);
    const account = file.account && (accountCurrency ? { ...file.account, currency: accountCurrency } : withoutCurrency(file.account));
    return {
      ...file,
      ...skippedZero ? { skipped: (file.skipped ?? 0) + skippedZero } : {},
      ...account ? { account } : {},
      transactions,
      ...statementProblems ? { statementProblems } : {},
      currencyCheck: {
        votes: Object.fromEntries([...votes].sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0)),
        fileCurrency,
        proposed,
        proposedFrom,
        proposedRows
      }
    };
  }

  // src/engine/readers/resolve-row.ts
  var emptyMoney = { amount: null, unit: { kind: "absent" } };
  function readRowMoney(row, columns, format, decimalCommaGroup = false) {
    const read2 = (at) => at === void 0 ? emptyMoney : readMonetaryCell(row[at] ?? "", format, decimalCommaGroup);
    const balance = read2(columns.balance);
    if (columns.amount !== void 0) return { payment: { ...read2(columns.amount), column: columns.amount }, balance };
    const debit = read2(columns.debit), credit = read2(columns.credit);
    if (debit.amount && !/^0\.0+$/.test(debit.amount)) {
      return { payment: {
        ...debit,
        amount: negate(absolute(debit.amount)),
        column: columns.debit,
        ...debit.commaGrouped ? { commaGrouped: negate(absolute(debit.commaGrouped)) } : {}
      }, balance };
    }
    if (credit.amount) return { payment: {
      ...credit,
      amount: absolute(credit.amount),
      column: columns.credit,
      ...credit.commaGrouped ? { commaGrouped: absolute(credit.commaGrouped) } : {}
    }, balance };
    return { payment: { ...debit, column: columns.debit }, balance };
  }
  function createRowResolver(header, columns, map, profileCode) {
    const balanceOwner = map.owners.get(columns.balance ?? -1);
    const balanceCurrency = balanceOwner?.column;
    const carriedPayments = /* @__PURE__ */ new Map();
    let carriedBalance;
    return (row, sourceRow, { payment, balance }, strict = true, retain = true) => {
      const owner = map.owners.get(payment.column ?? -1);
      const binding = owner?.column;
      const paymentCell = decodeCurrencyCell(binding === void 0 ? void 0 : row[binding]);
      const codes = owner?.qualifier ?? [];
      const detail = { column: header[payment.column ?? -1], row: sourceRow };
      if (paymentCell.kind === "valid") {
        if (retain) carriedPayments.set(binding, paymentCell.code);
      } else if (strict && payment.unit.kind === "conflicting") {
        throw new BankFileError("unknown", "A payment amount names conflicting currencies.", { reason: "conflictingUnit", ...detail });
      } else if (strict && codes.length > 1 && payment.unit.kind !== "valid") {
        throw new BankFileError(
          "unknown",
          "The amount column names several currencies without identifying each payment's currency.",
          { reason: "mixedHeader", ...detail }
        );
      }
      const paymentCode = paymentCell.kind === "valid" ? paymentCell.code : payment.unit.kind === "valid" ? payment.unit.code : payment.unit.kind === "conflicting" || codes.length > 1 ? void 0 : (paymentCell.kind === "absent" && binding !== void 0 ? carriedPayments.get(binding) : void 0) ?? codes[0] ?? profileCode;
      const balanceCell = decodeCurrencyCell(balanceCurrency === void 0 ? void 0 : row[balanceCurrency]);
      const balanceHeader = balanceOwner?.qualifier ?? [];
      if (retain && balanceCell.kind === "valid") carriedBalance = balanceCell.code;
      if (!balance.amount) return { payment: paymentCode };
      const written = balanceCell.kind === "valid" ? balanceCell.code : void 0;
      const inline = balance.unit.kind === "valid" ? balance.unit.code : void 0;
      const explicit = new Set([written, inline, ...balanceHeader].filter(Boolean));
      const balanceCode = balance.unit.kind === "conflicting" || explicit.size > 1 ? null : written ?? inline ?? (balanceCell.kind === "absent" ? carriedBalance : void 0) ?? balanceHeader[0];
      return { payment: paymentCode, balance: balanceCode };
    };
  }
  function balanceCanInform(payment, balance) {
    return balance !== null && (payment === void 0 || balance === void 0 || balance === payment);
  }
  function inferenceBalance(amount2, payment, balance) {
    return { amount: balanceCanInform(payment, balance) ? amount2 : null, currency: balance ?? payment };
  }
  function readInferenceBalance(money2, codes) {
    return inferenceBalance(amountInCurrency(money2.balance, codes.balance ?? codes.payment), codes.payment, codes.balance);
  }

  // src/engine/readers/candidate.ts
  var PREVIEW_PAYMENTS = 5;
  function bookingOrder(payments) {
    return [...payments].sort((a, b) => a.bookingDate.localeCompare(b.bookingDate));
  }
  function readCandidate(read2, options) {
    const evidence = read2();
    const file = settle(evidence, options);
    const final = new Map(file.transactions.map((row) => [row.externalId, row.currency]));
    const codes = [...final.values()];
    const mixedUnits = codes.some(hasWholeCurrencyUnits) && codes.some((code) => !hasWholeCurrencyUnits(code));
    const groups2 = [...evidence.commaGroups ?? []].flatMap((row) => final.get(row.externalId) ?? []);
    const numberAmbiguous = mixedUnits && groups2.length > 0 || Boolean(evidence.decimalComma && groups2.some(hasWholeCurrencyUnits));
    return { file, numberAmbiguous, balancesForInference: () => evidence.file.transactions.map((row) => inferenceBalance(amountInCurrency(
      { amount: row.balance ?? null, commaGrouped: evidence.groupedAmounts?.get(row)?.balance },
      evidence.balanceCodes?.get(row) ?? evidence.stated.get(row)
    ), evidence.stated.get(row), evidence.balanceCodes?.get(row))) };
  }
  function firstReadableBinding(layouts, read2) {
    let firstRefusal;
    for (const candidate of layouts) {
      try {
        return { layout: candidate.layout, reading: read2(candidate) };
      } catch (error) {
        if (!(error instanceof BankFileError) || !error.details || layouts.length < 2) throw error;
        firstRefusal ?? (firstRefusal = error);
      }
    }
    if (firstRefusal) throw firstRefusal;
    throw new Error("A reading needs a layout.");
  }
  function previewOf2(file, inBookingOrder = false) {
    const transactions = inBookingOrder ? bookingOrder(file.transactions) : file.transactions;
    return {
      preview: transactions.slice(0, PREVIEW_PAYMENTS),
      ...file.currencyCheck ? { currencyCheck: file.currencyCheck } : {}
    };
  }

  // src/engine/readers/bindings.ts
  var generalLabels = [
    "currency",
    "currency code",
    "ccy",
    "w\xE4hrung",
    "waehrung",
    "payment currency",
    "transaction currency",
    "booking currency",
    "amount currency"
  ];
  var excludedLabels = ["original currency", "account currency", "channel"];
  var scopedAmounts = [
    ["source", ["source amount", "source amount (after fees)"]],
    ["target", ["target amount", "target amount (after fees)"]],
    ["local", ["local amount"]],
    ["debit", ["debit", "debit amount", "betrag soll", "soll"]],
    ["credit", ["credit", "credit amount", "betrag haben", "haben"]]
  ];
  var balanceHeadings = ["balance", "running balance", "saldo", "kontostand", "saldo nach buchung"];
  var componentHeadings = ["fee", "geb\xFChr", "gebuehr", "tax", "add amount"];
  var paymentHeadings = new Set(["amount", "payment amount", "transaction amount", "booking amount", "betrag", "umsatz"].map(import_header_words.headerKey));
  var suffixes = ["currency", "currency code", "ccy", "w\xE4hrung", "waehrung"];
  var profileRoles = {
    ing: { adjacent: "w\xE4hrung", balance: "saldo", payment: "betrag" }
  };
  var unitLabels = (stems) => new Set(stems.flatMap((stem) => suffixes.map((suffix) => (0, import_header_words.headerKey)(stem + " " + suffix))));
  var scopes = new Map(scopedAmounts.flatMap(([scope, amounts]) => amounts.map((heading) => [(0, import_header_words.headerKey)(heading), scope])));
  var scopeLabels = new Map(scopedAmounts.flatMap(([scope, amounts]) => [...unitLabels([scope, ...amounts])].map((label) => [label, scope])));
  var general = new Set(generalLabels.map(import_header_words.headerKey));
  var excluded = new Set(excludedLabels.map(import_header_words.headerKey));
  var balanceLabels = unitLabels(balanceHeadings);
  var componentLabels = unitLabels(componentHeadings);
  var componentKeys = new Set(componentHeadings.map(import_header_words.headerKey));
  function savedAmountPicks(value, width) {
    const valid = (index) => typeof index === "number" && Number.isInteger(index) && index >= 0 && index < width;
    const picks = /* @__PURE__ */ new Map();
    if (value && typeof value === "object" && !Array.isArray(value)) {
      for (const [owner, label] of Object.entries(value)) {
        if (String(Number(owner)) === owner && valid(Number(owner)) && valid(label)) picks.set(Number(owner), label);
      }
    }
    return picks;
  }
  function currencyMap(header, data, columns, profile, saved) {
    const keys = header.map((heading) => (0, import_header_words.headerKey)(monetaryHeading(heading)));
    const qualifiers = header.map(headerCodes);
    const declared = profile ? profileRoles[profile] : void 0;
    const dated = data.filter((row) => DATE_FORMATS.some((format) => parseDate(row[columns.date] ?? "", format) !== null));
    const paymentColumns = columns.amount === void 0 ? [columns.debit, columns.credit] : [columns.amount];
    const payments = paymentColumns.filter((i2) => i2 !== void 0);
    const components = [...columns.fees ?? [], ...columns.addAmounts ?? []];
    const used = /* @__PURE__ */ new Set([columns.date, columns.valueDate, columns.balance, ...payments, ...components]);
    const amountPicks = savedAmountPicks(saved?.currencyByAmount, header.length);
    const savedLabels = /* @__PURE__ */ new Set([saved?.columns.currency, ...amountPicks.values()]);
    const labelColumns = /* @__PURE__ */ new Set();
    const excludedColumns = /* @__PURE__ */ new Set();
    const scopedColumns = /* @__PURE__ */ new Set();
    const componentColumns = /* @__PURE__ */ new Set();
    const labels = keys.flatMap((key, index) => {
      if (scopes.has(key)) scopedColumns.add(index);
      if (componentKeys.has(key)) componentColumns.add(index);
      if (excluded.has(key)) {
        excludedColumns.add(index);
        return [];
      }
      const adjacent = declared && key === (0, import_header_words.headerKey)(declared.adjacent) ? keys[index - 1] : void 0;
      const scope = scopeLabels.get(key);
      const ingBalance = adjacent !== void 0 && adjacent === declared?.balance;
      const type = ingBalance || balanceLabels.has(key) ? "balance" : componentLabels.has(key) ? "component" : scope ? "scoped" : general.has(key) ? "general" : void 0;
      if (!type) return [];
      labelColumns.add(index);
      const active = savedLabels.has(index) || dated.some((row) => decodeCurrencyCell(row[index]).kind === "valid");
      return active && !used.has(index) ? [{ index, key, type, scope, adjacent }] : [];
    });
    const singleBalance = keys.filter((key) => balanceHeadings.some((heading) => (0, import_header_words.headerKey)(heading) === key)).length <= 1;
    const genericBalanceLabels = unitLabels(["balance"]);
    const forOwner = (index, type) => {
      const own = unitLabels([keys[index] ?? ""]);
      return labels.filter((label) => label.type === type && (own.has(label.key) || type === "balance" && (label.adjacent !== void 0 && label.index === index + 1 || singleBalance && genericBalanceLabels.has(label.key)))).map(({ index: index2 }) => index2);
    };
    const named = (index) => labels.filter((label) => label.type === "scoped" && label.scope === scopes.get(keys[index])).map((label) => label.index);
    const generalUnits = labels.filter((label) => label.type === "general" && (label.adjacent === void 0 || label.adjacent !== declared?.payment || payments.includes(label.index - 1))).map(({ index }) => index);
    const scoped = [...scopedColumns].filter((i2) => !used.has(i2) || payments.includes(i2)).filter((i2) => scopes.get(keys[i2]) !== "debit" && scopes.get(keys[i2]) !== "credit");
    const scopedPayment = columns.amount !== void 0 && scoped.includes(columns.amount);
    const unscopedPayment = keys.some((key, index) => paymentHeadings.has(key) && (payments.includes(index) || !used.has(index)));
    const generalOwners = scopedPayment ? unscopedPayment ? [] : scoped.filter((i2) => !named(i2).length) : payments.filter((i2) => !scoped.includes(i2));
    const paymentChoices = (index) => {
      const own = named(index);
      return [.../* @__PURE__ */ new Set([...own, ...generalOwners.includes(index) ? generalUnits : []])].sort((a, b) => a - b);
    };
    const owners = /* @__PURE__ */ new Map();
    for (const index of [...payments, ...components, ...columns.balance === void 0 ? [] : [columns.balance]]) {
      owners.set(index, { qualifier: qualifiers[index] ?? [] });
    }
    const picked = saved?.columns.currency;
    const manual = picked !== void 0 && !labelColumns.has(picked) && !excludedColumns.has(picked) && !used.has(picked);
    const eligible = payments.flatMap(paymentChoices);
    const scopedPick = payments.length > 1 && picked !== void 0 && payments.some((index) => named(index).includes(picked));
    const unconfirmed = Boolean(saved?.name && !saved.currencyColumnConfirmed && generalUnits.includes(picked ?? -1) && new Set(eligible).size > 1);
    const explicit = !scopedPick && !unconfirmed && picked !== void 0 && (manual || eligible.includes(picked));
    const competingOwners = !explicit && scopedPayment && generalOwners.length > 1 && generalUnits.length > 0;
    let mappings = [{}];
    if (competingOwners) {
      mappings = [.../* @__PURE__ */ new Set([...payments, ...generalOwners])].flatMap((amount2) => paymentChoices(amount2).map((currency) => ({ amount: amount2, currency })));
    } else if (explicit) {
      mappings = [{ currency: picked }];
    } else if (payments.length === 1) {
      mappings = (eligible.length ? [...new Set(eligible)] : [void 0]).map((currency) => ({ currency }));
    }
    const ownerChoices = /* @__PURE__ */ new Map();
    if (payments.length > 1) for (const index of payments) {
      const own = named(index);
      if (own.length) {
        ownerChoices.set(index, generalOwners.includes(index) ? [...own, ...generalUnits] : own);
      }
    }
    if (payments.length > 1 && !explicit && generalOwners.length && generalUnits.length) {
      mappings = generalUnits.map((currency) => ({ currency }));
    }
    if (columns.balance !== void 0) ownerChoices.set(columns.balance, forOwner(columns.balance, "balance"));
    for (const index of components) ownerChoices.set(index, forOwner(index, "component"));
    for (const [index, choices] of ownerChoices) {
      const pick2 = amountPicks.get(index) ?? (scopedPick && named(index).includes(picked) ? picked : void 0);
      if (pick2 !== void 0 && (choices.includes(pick2) || generalOwners.includes(index) && generalUnits.includes(pick2))) {
        mappings = mappings.map((mapping) => ({ ...mapping, byAmount: { ...mapping.byAmount, [index]: pick2 } }));
      } else if (choices.length === 1) {
        owners.set(index, { ...owners.get(index), column: choices[0] });
      } else if (choices.length > 1) {
        mappings = mappings.flatMap((mapping) => choices.map((column) => ({ ...mapping, byAmount: { ...mapping.byAmount, [index]: column } })));
      }
    }
    return { owners, qualifiers, labelColumns, excludedColumns, scopedColumns, componentColumns, mappings, generalOwners: new Set(generalOwners), unsure: mappings.length > 1 };
  }
  function currencyCandidates(layout2, map) {
    return map.mappings.map(({ amount: amount2, currency, byAmount }) => {
      const { currency: _, ...columns } = layout2.columns;
      const { currencyByAmount: __, ...rest } = layout2;
      const selected = amount2 === void 0 ? columns : { ...columns, amount: amount2 };
      const owners = new Map(map.owners);
      if (amount2 !== void 0 && amount2 !== columns.amount) {
        owners.delete(columns.amount);
        owners.set(amount2, { qualifier: map.qualifiers[amount2] ?? [] });
      }
      const payment = selected.amount === void 0 ? [selected.debit, selected.credit] : [selected.amount];
      for (const index of payment) {
        if (index === void 0) continue;
        const owner = owners.get(index);
        const shared = selected.amount !== void 0 || map.generalOwners.has(index) ? currency : void 0;
        owners.set(index, { ...owner, column: byAmount?.[index] ?? owner.column ?? shared });
      }
      for (const [index, column] of Object.entries(byAmount ?? {})) {
        owners.set(Number(index), { ...owners.get(Number(index)), column });
      }
      return {
        layout: {
          ...rest,
          columns: currency === void 0 ? selected : { ...selected, currency },
          ...byAmount ? { currencyByAmount: byAmount } : {},
          ...map.unsure && currency !== void 0 ? { currencyColumnConfirmed: true } : {}
        },
        map: { ...map, owners, mappings: [], unsure: false }
      };
    });
  }

  // src/engine/readers/decode.ts
  var WINDOWS_1252_HIGH = [
    8364,
    129,
    8218,
    402,
    8222,
    8230,
    8224,
    8225,
    710,
    8240,
    352,
    8249,
    338,
    141,
    381,
    143,
    144,
    8216,
    8217,
    8220,
    8221,
    8226,
    8211,
    8212,
    732,
    8482,
    353,
    8250,
    339,
    157,
    382,
    376
  ];
  function fromCodePoints(points) {
    let text2 = "";
    for (let i2 = 0; i2 < points.length; i2 += 8192) text2 += String.fromCodePoint(...points.slice(i2, i2 + 8192));
    return text2;
  }
  function utf8(bytes, start) {
    const points = [];
    for (let i2 = start; i2 < bytes.length; ) {
      const b = bytes[i2];
      if (b < 128) {
        points.push(b);
        i2++;
        continue;
      }
      let need, cp, min;
      if (b >= 194 && b <= 223) {
        need = 1;
        cp = b & 31;
        min = 128;
      } else if (b >= 224 && b <= 239) {
        need = 2;
        cp = b & 15;
        min = 2048;
      } else if (b >= 240 && b <= 244) {
        need = 3;
        cp = b & 7;
        min = 65536;
      } else return null;
      for (let k = 1; k <= need; k++) {
        const c = bytes[i2 + k];
        if (c === void 0 || (c & 192) !== 128) return null;
        cp = cp << 6 | c & 63;
      }
      if (cp < min || cp > 1114111 || cp >= 55296 && cp <= 57343) return null;
      points.push(cp);
      i2 += need + 1;
    }
    return fromCodePoints(points);
  }
  function windows1252(bytes) {
    const points = new Array(bytes.length);
    for (let i2 = 0; i2 < bytes.length; i2++) {
      const b = bytes[i2];
      points[i2] = b >= 128 && b <= 159 ? WINDOWS_1252_HIGH[b - 128] : b;
    }
    return fromCodePoints(points);
  }
  var LATIN_15 = {
    164: 8364,
    166: 352,
    168: 353,
    180: 381,
    184: 382,
    188: 338,
    189: 339,
    190: 376
  };
  function latin15(bytes) {
    let euro = false;
    for (let i2 = 0; i2 < bytes.length; i2++) {
      if (bytes[i2] >= 128 && bytes[i2] <= 159) return null;
      if (bytes[i2] === 164) euro = true;
    }
    if (!euro) return null;
    const points = new Array(bytes.length);
    for (let i2 = 0; i2 < bytes.length; i2++) points[i2] = LATIN_15[bytes[i2]] ?? bytes[i2];
    return fromCodePoints(points);
  }
  function utf16(bytes, littleEndian) {
    const units = [];
    for (let i2 = 2; i2 + 1 < bytes.length; i2 += 2) {
      units.push(littleEndian ? bytes[i2] | bytes[i2 + 1] << 8 : bytes[i2] << 8 | bytes[i2 + 1]);
    }
    let text2 = "";
    for (let i2 = 0; i2 < units.length; i2 += 8192) text2 += String.fromCharCode(...units.slice(i2, i2 + 8192));
    return text2;
  }
  function decodeBankFileWithEncoding(bytes) {
    if (bytes[0] === 255 && bytes[1] === 254) return { text: utf16(bytes, true), encoding: "utf-16le" };
    if (bytes[0] === 254 && bytes[1] === 255) return { text: utf16(bytes, false), encoding: "utf-16be" };
    const bom = bytes[0] === 239 && bytes[1] === 187 && bytes[2] === 191;
    const text2 = utf8(bytes, bom ? 3 : 0);
    if (text2 !== null) return { text: text2, encoding: "utf-8" };
    const latin = latin15(bytes);
    if (latin !== null) return { text: latin, encoding: "iso-8859-15" };
    return { text: windows1252(bytes), encoding: "windows-1252" };
  }
  function decodeBankFile(bytes) {
    return decodeBankFileWithEncoding(bytes).text;
  }

  // src/engine/readers/csv.ts
  var SEPARATORS = [";", ",", "	", "|"];
  function splitCsv(text2, separator) {
    return inspectCsv(text2, separator).rows;
  }
  function inspectCsv(text2, separator) {
    const rows = [];
    let row = [];
    let field2 = "";
    let quoted = false;
    let fieldStarted = false;
    let closed = false, damaged = false;
    for (let i2 = 0; i2 < text2.length; i2++) {
      const ch = text2[i2];
      if (quoted) {
        if (ch === '"') {
          if (text2[i2 + 1] === '"') {
            field2 += '"';
            i2++;
          } else {
            quoted = false;
            closed = true;
          }
        } else field2 += ch;
        continue;
      }
      if (ch === '"' && !fieldStarted) {
        quoted = true;
        fieldStarted = true;
        continue;
      }
      if (ch === separator) {
        row.push(field2);
        field2 = "";
        fieldStarted = false;
        closed = false;
        continue;
      }
      if (ch === "\n" || ch === "\r") {
        if (ch === "\r" && text2[i2 + 1] === "\n") i2++;
        row.push(field2);
        rows.push(row);
        row = [];
        field2 = "";
        fieldStarted = false;
        closed = false;
        continue;
      }
      if (closed && ch.trim() !== "") damaged = true;
      field2 += ch;
      if (ch !== " ") fieldStarted = true;
    }
    if (field2 !== "" || row.length > 0) {
      row.push(field2);
      rows.push(row);
    }
    return { rows, damaged: damaged || quoted };
  }
  function countsPerLine(text2, separator, maxLines) {
    const counts = [];
    let count = 0, quoted = false;
    for (let i2 = 0; i2 < text2.length && counts.length < maxLines; i2++) {
      const ch = text2[i2];
      if (ch === '"') quoted = !quoted;
      else if (!quoted && ch === separator) count++;
      else if (!quoted && (ch === "\n" || ch === "\r")) {
        if (ch === "\r" && text2[i2 + 1] === "\n") i2++;
        counts.push(count);
        count = 0;
      }
    }
    if (counts.length < maxLines && count > 0) counts.push(count);
    return counts;
  }
  function detectSeparator(text2) {
    let best = ";", bestScore = -1;
    for (const separator of SEPARATORS) {
      const counts = countsPerLine(text2, separator, 200).filter((n) => n > 0);
      const frequency = /* @__PURE__ */ new Map();
      for (const n of counts) frequency.set(n, (frequency.get(n) ?? 0) + 1);
      let score = 0;
      for (const [n, lines] of frequency) if (n >= 1 && lines * Math.min(n, 4) > score) score = lines * Math.min(n, 4);
      if (score > bestScore) {
        best = separator;
        bestScore = score;
      }
    }
    return best;
  }

  // src/engine/readers/ids.ts
  var hashId = (fields2) => sha1(fields2).slice(0, 24);
  function withOccurrences(candidates) {
    const seen = /* @__PURE__ */ new Map();
    return candidates.map(({ id, fields: fields2 }) => {
      const occurrence = (seen.get(id) ?? 0) + 1;
      seen.set(id, occurrence);
      return occurrence === 1 ? id : hashId(`${fields2}|${occurrence}`);
    });
  }
  var bookingIds = (fields2) => withOccurrences(fields2.map((f) => ({ id: hashId(f), fields: f })));

  // src/engine/readers/bank-profiles.ts
  var GH = "https://github.com/";
  var TRADE_REPUBLIC_MATCH = ["datetime", "date", "category", "type", "amount", "currency", "transaction_id"];
  var BANK_PROFILES = [
    {
      id: "sparkasse-camt",
      bank: "Sparkasse",
      variant: "CSV-CAMT V2 / V8",
      sources: [
        `${GH}omarkohl/ofxstatement-sparkasse-freiburg/blob/9e3213ce80bd73084b233cea2b925fd0b93d3a04/src/ofxstatement/plugins/germany_sparkasse_freiburg.py`
      ],
      separator: ";",
      match: [
        "Auftragskonto",
        "Buchungstag",
        "Valutadatum",
        "Buchungstext",
        "Verwendungszweck",
        "Kundenreferenz (End-to-End)",
        "Beguenstigter/Zahlungspflichtiger",
        "Kontonummer/IBAN",
        "Betrag",
        "Info"
      ],
      dateFormat: ["DD.MM.YY", "DD.MM.YYYY"],
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Valutadatum",
        amount: "Betrag",
        counterparty: ["Beguenstigter/Zahlungspflichtiger"],
        text: ["Verwendungszweck"],
        kind: "Buchungstext",
        iban: "Kontonummer/IBAN",
        accountIban: "Auftragskonto",
        currency: "Waehrung",
        status: "Info"
      },
      skipStatus: ["vorgemerkt"]
    },
    {
      id: "sparkasse-mt940",
      bank: "Sparkasse",
      variant: "CSV-MT940",
      sources: [],
      unconfirmed: "No verified format source. This layout expects the year in each booking date. Rows with day and month alone are skipped.",
      separator: ";",
      match: [
        "Auftragskonto",
        "Buchungstag",
        "Valutadatum",
        "Buchungstext",
        "Verwendungszweck",
        "Beguenstigter/Zahlungspflichtiger",
        "Kontonummer",
        "BLZ",
        "Betrag",
        "Info"
      ],
      dateFormat: ["DD.MM.YY", "DD.MM.YYYY"],
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Valutadatum",
        amount: "Betrag",
        counterparty: ["Beguenstigter/Zahlungspflichtiger"],
        text: ["Verwendungszweck"],
        kind: "Buchungstext",
        iban: "Kontonummer",
        accountIban: "Auftragskonto",
        currency: "Waehrung",
        status: "Info"
      },
      skipStatus: ["vorgemerkt"]
    },
    {
      // Sparda files identify the bank in the account holder’s bank column.
      id: "volksbank",
      bank: "VR Bank",
      // Volksbanken and Raiffeisenbanken
      variant: "Atruvia CSV, since 2022",
      sources: [
        `${GH}Fjanks/beancount-importer-volksbank/blob/6d3d0539a1b17f9959abf49f6475a0416e448a57/beancount_importer_volksbank/__init__.py`
      ],
      unconfirmed: "Sparda variants are assumed to use the same columns.",
      separator: ";",
      match: ["IBAN Auftragskonto", "Buchungstag", "Name Zahlungsbeteiligter", "Betrag"],
      bankInColumn: { column: "Bankname Auftragskonto", names: ["Sparda-Bank"] },
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Valutadatum",
        amount: "Betrag",
        sign: "Soll/Haben",
        counterparty: ["Name Zahlungsbeteiligter"],
        text: ["Verwendungszweck"],
        kind: "Buchungstext",
        iban: "IBAN Zahlungsbeteiligter",
        accountIban: "IBAN Auftragskonto",
        balance: "Saldo nach Buchung",
        currency: ["Waehrung", "W\xE4hrung"]
      },
      reader: "vrbank"
    },
    {
      id: "volksbank-2021",
      bank: "VR Bank",
      // Volksbanken and Raiffeisenbanken
      variant: "Fiducia CSV, 2021\u20132022",
      sources: [
        `${GH}Fjanks/beancount-importer-volksbank/blob/6d3d0539a1b17f9959abf49f6475a0416e448a57/beancount_importer_volksbank/__init__.py`
      ],
      unconfirmed: "The number of preamble and total rows may vary.",
      separator: ";",
      match: ["Buchungstag", "Valuta", "Textschl\xFCssel", "Primanota", "Zahlungsempf\xE4nger", "Vorgang/Verwendungszweck", "Umsatz", "Soll/Haben"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Valuta",
        amount: "Umsatz",
        sign: "Soll/Haben",
        counterparty: ["Zahlungsempf\xE4nger"],
        text: ["Vorgang/Verwendungszweck"],
        iban: "Zahlungsempf\xE4ngerIBAN",
        currency: "W\xE4hrung",
        status: "Kundenreferenz"
      },
      skipStatus: ["anfangssaldo", "endsaldo"]
      // the opening and closing balance lines below the table
    },
    {
      id: "volksbank-classic",
      bank: "VR Bank",
      // Volksbanken and Raiffeisenbanken
      variant: "Fiducia CSV, until 2021",
      sources: [
        `${GH}Fjanks/beancount-importer-volksbank/blob/6d3d0539a1b17f9959abf49f6475a0416e448a57/beancount_importer_volksbank/__init__.py`
      ],
      separator: ";",
      match: ["Buchungstag", "Valuta", "Auftraggeber/Zahlungsempf\xE4nger", "Empf\xE4nger/Zahlungspflichtiger", "Vorgang/Verwendungszweck", "Umsatz"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Valuta",
        amount: "Umsatz",
        sign: 12,
        // the S/H column has a blank name
        counterparty: ["Empf\xE4nger/Zahlungspflichtiger"],
        text: ["Vorgang/Verwendungszweck"],
        iban: "IBAN",
        currency: "W\xE4hrung",
        status: "Kundenreferenz"
      },
      skipStatus: ["anfangssaldo", "endsaldo"]
    },
    {
      id: "ing",
      bank: "ING",
      variant: "Umsatzanzeige",
      sources: [
        `${GH}siddhantgoel/beancount-ing/blob/c2e77c50c367e8adfa5d46d7a7c1c192109dd2f9/beancount_ing/ec.py`
      ],
      unconfirmed: "The Referenz column has no uniqueness guarantee and is excluded from ids.",
      separator: ";",
      match: ["Buchung", "Auftraggeber/Empf\xE4nger", "Buchungstext", "Verwendungszweck", "Betrag"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchung",
        valueDate: ["Wertstellungsdatum", "Valuta"],
        amount: "Betrag",
        counterparty: ["Auftraggeber/Empf\xE4nger"],
        text: ["Verwendungszweck"],
        kind: "Buchungstext",
        balance: "Saldo",
        currency: ["W\xE4hrung (2)", "W\xE4hrung"]
        // with a balance, the first "Währung" is the balance's
      }
    },
    {
      id: "dkb",
      bank: "DKB",
      variant: "Girokonto, since 2023",
      sources: [],
      unconfirmed: "No verified format source. Column names and formats need confirmation.",
      separator: [";", ","],
      match: ["Buchungsdatum", "Wertstellung", "Status", "Zahlungspflichtige*r", "Zahlungsempf\xE4nger*in", "Verwendungszweck", "Umsatztyp"],
      dateFormat: ["DD.MM.YY", "DD.MM.YYYY"],
      numberFormat: "de",
      columns: {
        date: "Buchungsdatum",
        valueDate: "Wertstellung",
        amount: ["Betrag (\u20AC)", "Betrag"],
        payer: "Zahlungspflichtige*r",
        payee: "Zahlungsempf\xE4nger*in",
        text: ["Verwendungszweck"],
        iban: "IBAN",
        status: "Status"
      },
      skipStatus: ["vorgemerkt"]
    },
    {
      id: "dkb-old",
      bank: "DKB",
      variant: "Girokonto, until 2023",
      sources: [
        `${GH}siddhantgoel/beancount-dkb/blob/311828e3760e8091d450cc3fc52afa714fa9b376/beancount_dkb/extractors/ec.py`
      ],
      separator: ";",
      match: ["Buchungstag", "Wertstellung", "Buchungstext", "Auftraggeber / Beg\xFCnstigter", "Verwendungszweck", "Kontonummer", "BLZ", "Betrag (EUR)"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Wertstellung",
        amount: "Betrag (EUR)",
        counterparty: ["Auftraggeber / Beg\xFCnstigter"],
        text: ["Verwendungszweck"],
        kind: "Buchungstext",
        iban: "Kontonummer",
        status: "Buchungstext"
      },
      skipStatus: ["tagessaldo"]
      // balance lines, not payments
    },
    {
      id: "dkb-visa",
      bank: "DKB Visa",
      variant: "Kreditkarte, since 2023",
      sources: [],
      unconfirmed: "No verified format source. Date format and purchase signs are assumed to follow the current account layout.",
      separator: [";", ","],
      match: ["Belegdatum", "Wertstellung", "Status", "Beschreibung", "Umsatztyp", ["Betrag (\u20AC)", "Betrag"]],
      dateFormat: ["DD.MM.YY", "DD.MM.YYYY"],
      numberFormat: "de",
      columns: {
        date: "Belegdatum",
        valueDate: "Wertstellung",
        amount: ["Betrag (\u20AC)", "Betrag"],
        counterparty: ["Beschreibung"],
        status: "Status"
      },
      skipStatus: ["vorgemerkt"]
    },
    {
      id: "dkb-visa-old",
      bank: "DKB Visa",
      variant: "Kreditkarte, until 2023",
      sources: [
        `${GH}siddhantgoel/beancount-dkb/blob/311828e3760e8091d450cc3fc52afa714fa9b376/beancount_dkb/extractors/credit.py`
      ],
      separator: ";",
      match: ["Umsatz abgerechnet und nicht im Saldo enthalten", "Wertstellung", "Belegdatum", "Beschreibung", "Betrag (EUR)"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: { date: "Belegdatum", valueDate: "Wertstellung", amount: "Betrag (EUR)", counterparty: ["Beschreibung"] }
    },
    {
      id: "comdirect",
      bank: "comdirect",
      variant: "Girokonto",
      sources: [
        `${GH}leolabs/you-need-a-parser/blob/cacad521a503c0b905bd350cffe4a6dec6930ee7/packages/ynap-parsers/src/de/comdirect/comdirect.ts`,
        `${GH}pb-/beancount-comdirect/blob/4df0fec5906b91e0072c2381e3790fcd325359c7/beancount_comdirect/accounts.py`
      ],
      separator: ";",
      match: ["Buchungstag", "Wertstellung (Valuta)", "Vorgang", "Buchungstext", "Umsatz in EUR"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: { date: "Buchungstag", valueDate: "Wertstellung (Valuta)", amount: "Umsatz in EUR", text: ["Buchungstext"], kind: "Vorgang" },
      labelledText: {
        labels: ["Auftraggeber", "Empf\xE4nger", "Zahlungspflichtiger", "Kto/IBAN", "BLZ/BIC", "Buchungstext", "Ref"],
        counterparty: ["Empf\xE4nger", "Zahlungspflichtiger", "Auftraggeber"],
        text: ["Buchungstext"]
      }
    },
    {
      id: "comdirect-visa",
      bank: "comdirect Visa",
      variant: "Kreditkarte",
      sources: [],
      unconfirmed: "No verified format source. Only the card section is supported. A combined file has multiple accounts.",
      separator: ";",
      match: ["Buchungstag", "Umsatztag", "Vorgang", "Referenz", "Buchungstext", "Umsatz in EUR"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: { date: "Umsatztag", valueDate: "Buchungstag", amount: "Umsatz in EUR", counterparty: ["Buchungstext"], status: "Buchungstag" },
      skipStatus: ["offen"]
    },
    {
      id: "commerzbank",
      bank: "Commerzbank",
      sources: [
        `${GH}siddhantgoel/beancount-commerzbank/blob/604772fcb4e7dc26cf0382990622247cba758e7d/beancount_commerzbank/ec.py`
      ],
      separator: ";",
      match: ["Buchungstag", "Wertstellung", "Umsatzart", "Buchungstext", "Betrag", "W\xE4hrung"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Wertstellung",
        amount: "Betrag",
        text: ["Buchungstext"],
        kind: "Umsatzart",
        currency: "W\xE4hrung",
        accountIban: ["IBAN Kontoinhaber", "IBAN Auftraggeberkonto"]
        // the account's own IBAN
      },
      labelledText: { labels: ["End-to-End-Ref", "Mandatsref", "Gl\xE4ubiger-ID"], counterparty: [], text: [""] }
    },
    {
      id: "deutsche-bank",
      bank: "Deutsche Bank",
      variant: "since 2023 at Postbank, 2025 at Deutsche Bank",
      sources: [],
      unconfirmed: "No verified format source. Column names and formats need confirmation.",
      separator: ";",
      match: ["Buchungstag", "Wert", "Umsatzart", "Beg\xFCnstigter / Auftraggeber", "Verwendungszweck", "IBAN / Kontonummer", "Betrag", "Soll", "Haben"],
      bankInPreamble: ["Postbank", "Deutsche Bank"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Wert",
        amount: "Betrag",
        counterparty: ["Beg\xFCnstigter / Auftraggeber"],
        text: ["Verwendungszweck"],
        kind: "Umsatzart",
        iban: "IBAN / Kontonummer",
        currency: "W\xE4hrung"
      }
    },
    {
      id: "deutsche-bank-old",
      bank: "Deutsche Bank",
      variant: "until 2025",
      sources: [
        `${GH}BananaAccounting/Germany/blob/ff42561a7dbe2a70a7791bb9aba993eebdb48b98/importApps/deutschebank_import_bank_statement_csv/ch.banana.germany.import.deutschebank.js`
      ],
      separator: ";",
      match: ["Buchungstag", "Wert", "Umsatzart", "Beg\xFCnstigter / Auftraggeber", "Verwendungszweck", "IBAN", "Soll", "Haben"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungstag",
        valueDate: "Wert",
        debit: "Soll",
        credit: "Haben",
        counterparty: ["Beg\xFCnstigter / Auftraggeber"],
        text: ["Verwendungszweck"],
        kind: "Umsatzart",
        iban: "IBAN",
        currency: "W\xE4hrung"
      }
    },
    {
      id: "deutsche-bank-old-en",
      bank: "Deutsche Bank",
      variant: "until 2025, English",
      sources: [],
      unconfirmed: "No verified format source. Column names and formats need confirmation.",
      separator: ";",
      match: ["Booking date", "Value date", "Transaction Type", "Beneficiary / Originator", "Payment Details", "Debit", "Credit"],
      dateFormat: "MM/DD/YYYY",
      numberFormat: "en",
      columns: {
        date: "Booking date",
        valueDate: "Value date",
        debit: "Debit",
        credit: "Credit",
        counterparty: ["Beneficiary / Originator"],
        text: ["Payment Details"],
        kind: "Transaction Type",
        iban: "IBAN",
        currency: "Currency"
      }
    },
    {
      id: "postbank-old",
      bank: "Postbank",
      variant: "Umsatzauskunft, until 2023",
      sources: [],
      unconfirmed: "No verified format source. Column names and formats need confirmation.",
      separator: ";",
      // The booked table (the upcoming payments above it have no value date and no balance column).
      match: ["Buchungsdatum", "Wertstellung", "Umsatzart", "Buchungsdetails", "Auftraggeber", "Empf\xE4nger", "Betrag (\u20AC)", "Saldo (\u20AC)"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungsdatum",
        valueDate: "Wertstellung",
        amount: "Betrag (\u20AC)",
        payer: "Auftraggeber",
        payee: "Empf\xE4nger",
        text: ["Buchungsdetails"],
        kind: "Umsatzart",
        balance: "Saldo (\u20AC)"
      }
    },
    {
      id: "n26",
      bank: "N26",
      variant: "since 2023",
      sources: [],
      unconfirmed: "No verified format source. Only the English column names are specified.",
      separator: ",",
      match: ["Booking Date", "Value Date", "Partner Name", "Partner Iban", "Type", "Payment Reference", "Amount (EUR)"],
      dateFormat: "YYYY-MM-DD",
      numberFormat: "en",
      columns: {
        date: "Booking Date",
        valueDate: "Value Date",
        amount: "Amount (EUR)",
        counterparty: ["Partner Name"],
        iban: "Partner Iban",
        text: ["Payment Reference"]
      }
    },
    {
      id: "n26-old",
      bank: "N26",
      variant: "until 2023",
      sources: [
        `${GH}siddhantgoel/beancount-n26/blob/e53796b58805f8396be4002ac373e0e89f613c58/beancount_n26/__init__.py`
      ],
      unconfirmed: "The German date and number columns accept either format.",
      separator: ",",
      match: [
        ["Date", "Datum"],
        ["Payee", "Empf\xE4nger"],
        ["Account number", "Kontonummer"],
        ["Transaction type", "Transaktionstyp"],
        ["Payment reference", "Verwendungszweck"],
        ["Amount (EUR)", "Betrag (EUR)"]
      ],
      dateFormat: ["YYYY-MM-DD", "DD.MM.YYYY"],
      numberFormat: "either",
      columns: {
        date: ["Date", "Datum"],
        amount: ["Amount (EUR)", "Betrag (EUR)"],
        counterparty: [["Payee", "Empf\xE4nger"]],
        iban: ["Account number", "Kontonummer"],
        text: [["Payment reference", "Verwendungszweck"]]
      }
    },
    {
      id: "revolut",
      bank: "Revolut",
      sources: [
        `${GH}kelvan/money_parser_rs/blob/31343cbc104ff50e947c924f056af96b5c959fd8/src/locale/revolut.rs`,
        `${GH}martinzoeller/revolut-grab-exporter/blob/3c172232391bdaaca8fd83e9fdc72d5c14d31036/internal/infrastructure/csv/reader.go`
      ],
      unconfirmed: "Only completed and abgeschlossen identify booked rows.",
      separator: ",",
      match: [
        ["Type", "Art"],
        ["Product", "Produkt"],
        ["Started Date", "Datum des Beginns"],
        ["Completed Date", "Datum des Abschlusses"],
        ["Description", "Beschreibung"],
        ["Amount", "Betrag"],
        ["State", "Status"]
      ],
      dateFormat: "YYYY-MM-DD",
      numberFormat: "en",
      columns: {
        date: ["Started Date", "Datum des Beginns"],
        valueDate: ["Completed Date", "Datum des Abschlusses"],
        amount: ["Amount", "Betrag"],
        fees: [["Fee", "Geb\xFChr"]],
        counterparty: [["Description", "Beschreibung"]],
        balance: ["Balance", "Kontostand"],
        currency: ["Currency", "W\xE4hrung"],
        status: ["State", "Status"]
      },
      keepStatus: ["completed", "abgeschlossen"]
      // pending, reverted and declined rows moved no money (yet)
    },
    {
      id: "trade-republic",
      bank: "Trade Republic",
      variant: "Transaktionsexport, since 2026",
      sources: [
        `${GH}portfolio-performance/portfolio/blob/2a0ef52a93882c0845596b2c6b834e54f592b7ec/name.abuchen.portfolio/src/name/abuchen/portfolio/datatransfer/traderepublic/TradeRepublicCSVExtractor.java`
      ],
      unconfirmed: "The semicolon variant omits the merchant category code.",
      separator: [",", ";"],
      match: [...TRADE_REPUBLIC_MATCH],
      dateFormat: "YYYY-MM-DD",
      numberFormat: "en",
      columns: {
        date: "date",
        valueDate: "value_date",
        amount: "amount",
        addAmounts: ["fee", "tax"],
        counterparty: ["counterparty_name", "name"],
        iban: "counterparty_iban",
        text: ["payment_reference", "description"],
        currency: "currency",
        reference: "transaction_id"
      }
    },
    {
      id: "consorsbank",
      bank: "Consorsbank",
      sources: [],
      unconfirmed: "No verified format source. Column names and formats need confirmation.",
      separator: ";",
      match: [
        "Buchung",
        "Valuta",
        "Sender / Empf\xE4nger",
        ["IBAN", "IBAN / Konto-Nr."],
        "Buchungstext",
        "Verwendungszweck",
        ["Betrag", "Betrag in EUR"]
      ],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchung",
        valueDate: "Valuta",
        amount: ["Betrag", "Betrag in EUR"],
        counterparty: ["Sender / Empf\xE4nger"],
        iban: ["IBAN", "IBAN / Konto-Nr."],
        text: ["Verwendungszweck"],
        kind: "Buchungstext",
        currency: "W\xE4hrung"
      }
    },
    {
      id: "c24",
      bank: "C24",
      variant: "Smartkonto",
      sources: [
        `${GH}anydef/finreport/blob/bb6aea2c1d14731880d37e94b69d331021b99da8/finreport-rs/c24-csv/src/parser.rs`
      ],
      separator: ",",
      match: ["Transaktionstyp", "Buchungsdatum", "Betrag", "Zahlungsempf\xE4nger", "Verwendungszweck", "Beschreibung"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungsdatum",
        amount: "Betrag",
        counterparty: ["Zahlungsempf\xE4nger"],
        iban: "IBAN",
        text: ["Verwendungszweck", "Beschreibung"],
        kind: "Transaktionstyp"
      }
    },
    {
      id: "amex",
      bank: "American Express",
      sources: [
        `${GH}Galaxy102/openbank-transactions-to-hibiscus/blob/a1c79ef55b38e991a06588267c2a00cb79ead0ca/loaders/amex.py`
      ],
      unconfirmed: "Pending rows and English column titles need confirmation.",
      separator: ",",
      match: ["Datum", "Beschreibung", "Karteninhaber", "Konto #", "Betrag", "Betreff"],
      dateFormat: "DD/MM/YYYY",
      numberFormat: "de",
      columns: { date: "Datum", amount: "Betrag", counterparty: ["Beschreibung"], reference: "Betreff" },
      invertSign: true
      // purchases are positive, payments to the card negative
    },
    {
      id: "targobank",
      bank: "Targobank",
      variant: "Girokonto",
      sources: [
        `${GH}Notausstieg0309/MoneyWatch/blob/200101565c93e35ff8a72df8cf3d7a933b2024e4/src/moneywatch/import_plugins/targobank.py`
      ],
      separator: ";",
      match: [],
      headerless: { columnCount: 7, ibanColumn: 6 },
      dateFormat: "DD.MM.YYYY",
      numberFormat: "either",
      // allow both -5,00 and -5.00
      columns: { date: 0, text: [1], debit: 2, credit: 3, accountIban: 6 }
    },
    {
      id: "barclays",
      bank: "Barclays",
      variant: "Excel export",
      sources: [
        `${GH}sercxanto/go-homebank-csv/blob/5c20f3ed964ceca073fa832f54406703729399ae/pkg/parser/barclaycard.go`
      ],
      unconfirmed: "The first Buchungsdatum column is assumed to be the purchase date.",
      separator: [";", ","],
      match: ["Referenznummer", "Buchungsdatum", "Betrag", "Beschreibung", "Typ", "Status", "Kartennummer"],
      dateFormat: "DD.MM.YYYY",
      numberFormat: "de",
      columns: {
        date: "Buchungsdatum",
        valueDate: "Buchungsdatum (2)",
        amount: "Betrag",
        counterparty: ["Beschreibung"],
        text: [["Details", "H\xE4ndlerdetails"]],
        kind: "Typ",
        reference: "Referenznummer",
        status: "Status"
      },
      skipStatus: ["vorgemerkt"]
    }
  ];
  var euroExports = /* @__PURE__ */ new Set([
    "dkb",
    "dkb-old",
    "dkb-visa",
    "dkb-visa-old",
    "comdirect",
    "comdirect-visa",
    "postbank-old",
    "n26",
    "n26-old",
    "c24",
    "amex",
    "targobank",
    "barclays"
  ]);
  var declaredProfileCurrency = (id) => id !== void 0 && euroExports.has(id) ? "EUR" : void 0;

  // src/engine/readers/profiles.ts
  var formats = (profile) => Array.isArray(profile.dateFormat) ? profile.dateFormat : [profile.dateFormat];
  var names = (column) => Array.isArray(column) ? column : [column];
  function fitsHeaderless(profile, rows) {
    const shape = profile.headerless;
    const first = rows.find((r) => r.some((v) => v.trim() !== ""));
    if (!first || first.length !== shape.columnCount || typeof profile.columns.date !== "number") return false;
    if (!DATE_FORMATS.some((f) => parseDate(first[profile.columns.date] ?? "", f) !== null)) return false;
    return shape.ibanColumn === void 0 || normalizeIban(first[shape.ibanColumn] ?? "") !== null;
  }
  function findProfile(rows, _separator, options) {
    let best = null;
    const observed = options ? rows.slice(0, 60).map((row) => new Set(row.flatMap((value) => [(0, import_header_words.headerKey)(value), (0, import_header_words.headerKey)(monetaryHeading(value))]))) : void 0;
    for (const profile of BANK_PROFILES) {
      if (profile.headerless) {
        if (!best && fitsHeaderless(profile, rows)) best = { profile, headerRow: -1 };
        continue;
      }
      const keys = profile.match.map((m) => (Array.isArray(m) ? m : [m]).map(import_header_words.headerKey));
      const headerRow = observed ? observed.findIndex((present) => keys.every((group) => group.some((key) => present.has(key)))) : findHeaderRow(rows, keys);
      if (headerRow < 0) continue;
      if (!best || best.headerRow < 0 || headerRow < best.headerRow || headerRow === best.headerRow && profile.match.length > best.profile.match.length) best = { profile, headerRow };
    }
    return best;
  }
  function fileNumberFormat(rows, columns, preferred, options) {
    let de = 0, en = 0;
    const reads = (value, format) => (options ? readMonetaryCell(value, format).amount : parseAmountStrict(value, format)) !== null;
    for (const row of rows) for (const j of columns) {
      const v = row[j] ?? "";
      if (reads(v, "de")) de++;
      if (reads(v, "en")) en++;
    }
    return en === de ? preferred : en > de ? "en" : "de";
  }
  function profileDateAmbiguous(profile, rows, headerRow, layout2) {
    if (formats(profile).includes(layout2.dateFormat)) return false;
    const choices = columnDateFormats(rows.slice(headerRow + 1).map((r) => r[layout2.columns.date] ?? ""));
    return choices.includes("DD/MM/YYYY") && choices.includes("MM/DD/YYYY");
  }
  function fileBank(profile, rows, headerRow) {
    const above = rows.slice(0, Math.max(headerRow, 0)).map((r) => r.join(" ").toLowerCase());
    const inPreamble = profile.bankInPreamble?.find((n) => above.some((line) => line.includes(n.toLowerCase())));
    if (inPreamble) return inPreamble;
    const named = profile.bankInColumn;
    if (named && headerRow >= 0) {
      const column = rows[headerRow].findIndex((h) => (0, import_header_words.headerKey)(h) === (0, import_header_words.headerKey)(named.column));
      const cells = column < 0 ? [] : rows.slice(headerRow + 1).map((r) => (r[column] ?? "").toLowerCase());
      const inColumn = named.names.find((n) => cells.some((cell2) => cell2.includes(n.toLowerCase())));
      if (inColumn) return inColumn;
    }
    return profile.bank;
  }
  function profileComponentHeading(profile, role, heading) {
    const key = (0, import_header_words.headerKey)(heading);
    return (profile.columns[role] ?? []).flatMap(names).some((name) => typeof name === "string" && (0, import_header_words.headerKey)(name) === key);
  }
  function profileLayout(profile, rows, headerRow, separator, options) {
    const header = headerRow >= 0 ? trimRow(rows[headerRow]) : [];
    const keys = uniqueHeader(headerRow >= 0 ? rows[headerRow].map((h) => h.trim()) : []).map(import_header_words.headerKey);
    const at = (column) => {
      for (const name of column === void 0 ? [] : names(column)) {
        if (typeof name === "number") return name;
        const i2 = keys.indexOf((0, import_header_words.headerKey)(name));
        if (i2 >= 0) return i2;
        if (options) {
          const base = header.findIndex((value) => (0, import_header_words.headerKey)(monetaryHeading(value)) === (0, import_header_words.headerKey)(name));
          if (base >= 0) return base;
        }
      }
      return void 0;
    };
    const p = profile.columns;
    const columns = { date: at(p.date) ?? -1 };
    for (const role of [
      "valueDate",
      "amount",
      "debit",
      "credit",
      "sign",
      "payer",
      "payee",
      "kind",
      "iban",
      "accountIban",
      "balance",
      "currency",
      "reference",
      "status"
    ]) {
      const i2 = at(p[role]);
      if (i2 !== void 0) columns[role] = i2;
    }
    for (const role of ["counterparty", "text", "fees", "addAmounts"]) {
      const list2 = (p[role] ?? []).map(at).filter((i2) => i2 !== void 0);
      if (list2.length > 0) columns[role] = list2;
    }
    if (options && profile.reader === "vrbank") {
      const sign = at(COLS.sign);
      if (sign !== void 0) columns.sign = sign;
    }
    if (columns.date < 0) return null;
    if (columns.amount === void 0 && (columns.debit === void 0 || columns.credit === void 0)) return null;
    const amountColumns = [columns.amount, columns.debit, columns.credit].filter((i2) => i2 !== void 0);
    const data = rows.slice(headerRow + 1).filter((r) => r.some((v) => v.trim() !== ""));
    const dateFormat2 = columnDateFormats(data.map((r) => r[columns.date] ?? ""), formats(profile))[0] ?? formats(profile)[0];
    const preferred = profile.numberFormat === "either" ? "de" : profile.numberFormat;
    const numberFormat = fileNumberFormat(data, amountColumns, preferred, options);
    const idNumberFormat = options && fileNumberFormat(data, amountColumns, preferred);
    const layout2 = {
      version: 1,
      name: fileBank(profile, rows, headerRow),
      profile: profile.id,
      separator,
      header,
      ...profile.headerless ? { columnCount: profile.headerless.columnCount } : {},
      dateFormat: dateFormat2,
      numberFormat,
      ...idNumberFormat && idNumberFormat !== numberFormat ? { idNumberFormat } : {},
      columns,
      ...profile.skipStatus ? { skipStatus: profile.skipStatus } : {},
      ...profile.keepStatus ? { keepStatus: profile.keepStatus } : {},
      ...profile.invertSign ? { invertSign: true } : {},
      ...profile.currency ? { currency: profile.currency } : {},
      ...profile.labelledText ? { labelledText: profile.labelledText } : {}
    };
    if (options) delete columns.currency;
    return layout2;
  }
  function profileCurrencyMap(profile, rows, headerRow, layout2) {
    return currencyMap(rows[headerRow] ?? [], rows.slice(headerRow + 1), layout2.columns, profile.id);
  }

  // src/engine/readers/guess.ts
  var import_header_words3 = __toESM(require_header_words(), 1);

  // src/engine/readers/money-pair.ts
  var import_header_words2 = __toESM(require_header_words(), 1);
  var SIDES = ["debit", "credit"];
  var isZero = (amount2) => amount2 !== null && /^-?0\.0+$/.test(amount2);
  function clearMoneyPair({ columns, booked, read: read2, hasDecimals, ordinary: ordinary2, wholeUnits }) {
    const cell2 = (row, j) => (row[j] ?? "").trim();
    const labels = columns.map((col) => (0, import_header_words2.pairLabel)(monetaryHeading(col.header)));
    const [debits, credits] = SIDES.map((side) => columns.filter((_, j) => labels[j]?.compound && labels[j].side === side));
    if (debits.length !== 1 || credits.length !== 1) return null;
    const pair = { debit: debits[0].index, credit: credits[0].index };
    if (ordinary2 !== void 0 && ordinary2 !== pair.debit && ordinary2 !== pair.credit) return null;
    const holdsMoney = ({ kind, values }) => {
      const filled2 = values.filter((v) => v !== "" && !isZero(read2(v)));
      return wholeUnits && filled2.length > 0 ? kind === "amount" || kind === "number" : filled2.filter(hasDecimals).length >= filled2.length / 2;
    };
    if (!SIDES.every((side) => holdsMoney(columns[pair[side]]))) return null;
    const amounts = { debit: [], credit: [] };
    for (const row of booked) {
      for (const side of SIDES) {
        const value = cell2(row, pair[side]);
        const amount2 = value === "" ? null : read2(value);
        if (value !== "" && amount2 === null) return null;
        amounts[side].push(isZero(amount2) ? null : amount2);
      }
      if (amounts.debit.at(-1) && amounts.credit.at(-1)) return null;
    }
    const filled = (side) => booked.filter((_, i2) => amounts[side][i2] !== null);
    if (SIDES.every((side) => filled(side).length === 0)) return null;
    const rest = columns.filter((col) => col.index !== pair.debit && col.index !== pair.credit && col.kind !== "date");
    const holdsAmounts = ({ index, kind }) => {
      const cells = booked.map((row) => cell2(row, index)).filter(Boolean).map(read2);
      return (kind === "amount" || cells.every((v) => v !== null)) && cells.some((v) => v !== null && !isZero(v));
    };
    const wholeNumbers = SIDES.every((side) => columns[pair[side]].kind !== "amount");
    const competes = (col) => {
      const heading = monetaryHeading(col.header);
      return holdsAmounts(col) && (labels[col.index]?.side === "amount" || (0, import_header_words2.namedSides)(heading).length > 0 && (0, import_header_words2.wordScore)(heading, "balance") === 0 && (col.kind === "amount" || wholeNumbers || (0, import_header_words2.wordScore)(heading, "amount") > 0));
    };
    if (rest.some(competes)) return null;
    const signs2 = (side) => new Set(booked.flatMap((row, i2) => {
      const amount2 = amounts[side][i2];
      return amount2 === null ? [] : amount2.startsWith("-") ? "-" : cell2(row, pair[side]).includes("+") ? "+" : "none";
    }));
    if (signs2("credit").has("-") || signs2("debit").has("+") || signs2("debit").size > 1) return null;
    if (signs2("debit").has("-") && filled("credit").length === 0) return null;
    for (const { index } of rest) {
      const cells = booked.map((row) => cell2(row, index));
      const marks = cells.map(signMark);
      if (hasBothMarks(cells) && marks.some((mark, i2) => mark === "debit" && amounts.credit[i2] || mark === "credit" && amounts.debit[i2])) return null;
    }
    const units = { debit: /* @__PURE__ */ new Set(), credit: /* @__PURE__ */ new Set() };
    const currencyColumns = (side) => rest.filter((col) => (0, import_header_words2.wordScore)(col.header, "currency") > 0 && (0, import_header_words2.namedSides)(col.header).join() === side);
    const labelsOf = { debit: currencyColumns("debit"), credit: currencyColumns("credit") };
    const code = (row, j) => {
      const unit = decodeCurrencyCell(cell2(row, j));
      return unit.kind === "valid" ? unit.code : void 0;
    };
    for (const side of SIDES) {
      const named = headerCodes(columns[pair[side]].header);
      if (named.length > 1) return null;
      for (const unit of named) units[side].add(unit);
      for (const row of filled(side)) {
        const { unit } = readMonetaryCell(cell2(row, pair[side]), "de");
        if (unit.kind === "conflicting") return null;
        if (unit.kind === "valid") units[side].add(unit.code);
        for (const col of labelsOf[side]) {
          const written = code(row, col.index);
          if (written) units[side].add(written);
        }
      }
    }
    if (units.debit.size && units.credit.size && ![...units.debit].some((unit) => units.credit.has(unit))) return null;
    const exchanged = booked.some((row) => labelsOf.debit.some((out) => labelsOf.credit.some((inn) => {
      const [from2, to] = [code(row, out.index), code(row, inn.index)];
      return from2 !== void 0 && to !== void 0 && from2 !== to;
    })));
    return exchanged ? null : pair;
  }
  function balanceDirection(payments) {
    const balances2 = payments.map((t) => ({ amount: t.balance ?? null, currency: t.currency }));
    const fits = (amounts) => balanceFits(amounts, balances2) >= 0.8;
    const labelled = fits(payments.map((t) => t.amount)), reversed = fits(payments.map((t) => negate(t.amount)));
    return labelled === reversed ? null : labelled ? "labelled" : "reversed";
  }

  // src/engine/readers/guess.ts
  var hasLetter = (v) => /\p{L}/u.test(v);
  var DE_DECIMAL = /\d,\d{1,2}(?!\d)/;
  var EN_DECIMAL = /\d\.\d{1,2}(?!\d)/;
  var isDateLike = (v) => DATE_FORMATS.some((f) => parseDate(v, f) !== null);
  var AMOUNT_ROLES = ["amount", "debit", "credit"];
  var SKIP_STATUS = ["vorgemerkt", "pending", "offen", "reverted", "declined", "failed", "storniert"];
  var SIGN_VALUE = /^(s|h|soll|haben|d|c|db|cr|dbit|crdt|debit|credit|\+|-)$/i;
  var hasDateAndAmountHeaders = (row) => row.some((value) => (0, import_header_words3.wordScore)(value, "date") > 0) && row.some((value) => AMOUNT_ROLES.some((role) => (0, import_header_words3.wordScore)(monetaryHeading(value), role) > 0));
  function findHeader(rows, preferRoles) {
    let first = -1;
    for (let i2 = 0; i2 < Math.min(rows.length, 60); i2++) {
      const cells = trimRow(rows[i2]);
      if (cells.some((v) => /^(plannedamount|forecastamount|budgetamount)/.test((0, import_header_words.headerKey)(v)))) continue;
      const filled = cells.filter(Boolean);
      const recognised = preferRoles && hasDateAndAmountHeaders(cells);
      if (filled.length < (recognised ? 2 : 3) || filled.length < cells.length * 0.6) continue;
      if (!filled.every((v) => hasLetter(v) && !isDateLike(v) && !DE_DECIMAL.test(v) && !EN_DECIMAL.test(v))) continue;
      const next = rows.slice(i2 + 1, i2 + 6).map(trimRow).filter((r) => r.length > 0);
      if (!next.some((r) => r.length >= cells.length - 2 && r.some(isDateLike))) continue;
      if (!preferRoles || recognised) return i2;
      if (first < 0) first = i2;
    }
    return first;
  }
  function bestDateFormat(values) {
    let best = "DD.MM.YYYY", share = 0;
    const full = [];
    for (const format of DATE_FORMATS) {
      const ok = values.filter((v) => parseDate(v, format) !== null).length / Math.max(values.length, 1);
      if (ok > share) {
        best = format;
        share = ok;
      }
      if (ok === 1) full.push(format);
    }
    let ambiguous = false;
    if (full.includes("DD/MM/YYYY") && full.includes("MM/DD/YYYY")) {
      const sorted = (format) => {
        const dates = values.map((v) => parseDate(v, format));
        const up = dates.every((d, i2) => i2 === 0 || dates[i2 - 1] <= d), down = dates.every((d, i2) => i2 === 0 || dates[i2 - 1] >= d);
        return up || down;
      };
      const dm = sorted("DD/MM/YYYY"), md = sorted("MM/DD/YYYY");
      best = md && !dm ? "MM/DD/YYYY" : "DD/MM/YYYY";
      ambiguous = true;
    }
    return { format: best, share, ambiguous };
  }
  function balanceFits(amounts, balances2) {
    let fits = 0, pairs = 0;
    for (let i2 = 1; i2 < amounts.length; i2++) {
      const a0 = amounts[i2 - 1], a1 = amounts[i2];
      const { amount: b0, currency: c0 } = balances2[i2 - 1];
      const { amount: b1, currency: c1 } = balances2[i2];
      if (!a0 || !a1 || !b0 || !b1 || c0 && c1 && c0 !== c1) continue;
      pairs++;
      if (sameAmount(addAmounts(b0, a1), b1) || sameAmount(addAmounts(b1, a0), b0)) fits++;
    }
    return pairs === 0 ? 0 : fits / pairs;
  }
  var filledAmount = (v) => v !== null && !/^-?0\.0+$/.test(v);
  function complementary(a, b) {
    return !a.some((v, i2) => filledAmount(v) && filledAmount(b[i2])) && a.some(filledAmount) && b.some(filledAmount);
  }
  function outAndIn(out, inn) {
    return out.map((v, i2) => filledAmount(v) ? `-${v.replace(/^-/, "")}` : filledAmount(inn[i2]) ? inn[i2].replace(/^-/, "") : null);
  }
  function findTableStart(rows, options) {
    const headerRow = findHeader(rows, options !== void 0);
    if (headerRow >= 0) return { headerRow, width: trimRow(rows[headerRow]).length };
    const filled = rows.filter((r) => r.some((v) => v.trim() !== ""));
    const sample = filled.slice(0, 5);
    const width = sample[0]?.length ?? 0;
    const isData = (r) => r.length === width && trimRow(r).length >= 3 && r.some(isDateLike) && r.some((v) => !isDateLike(v) && (DE_DECIMAL.test(v) || EN_DECIMAL.test(v) || options && [readMonetaryCell(v, "de"), readMonetaryCell(v, "en")].some((cell2) => cell2.amount && cell2.unit.kind === "valid")));
    return sample.length > 0 && sample.every(isData) ? { headerRow: -1, width } : null;
  }
  function guessCsvLayout(text2, options) {
    return analyseCsv(text2, readerOptions(options)).guess;
  }
  function analyseCsv(text2, options) {
    if (options) return analyseCsvTable(checkTable(withoutBom(text2)), options);
    const separator = detectSeparator(text2);
    return analyseCsvTable({ separator, rows: checkedCsvRows(text2, separator) });
  }
  function analyseCsvTable({ separator, rows }, options, inBookingOrder = false, labelledPair = true) {
    const withCurrencies = options !== void 0;
    const wholeUnits = hasWholeCurrencyUnits(options?.assumedCurrency ?? options?.defaultCurrency);
    const table = findTableStart(rows, options);
    if (!table) throw new BankFileError("noTable", "No table with a header row and dates was found in this file.");
    const { headerRow, width } = table;
    const header = headerRow >= 0 ? trimRow(rows[headerRow]) : [];
    const names2 = headerRow >= 0 ? header : Array.from({ length: width }, (_, i2) => `Column ${i2 + 1}`);
    const data = rows.slice(headerRow + 1).map(trimRow).filter((r) => r.length >= Math.ceil(width / 2) && r.some(isDateLike));
    const column = (j) => data.map((r) => r[j] ?? "");
    const heading = (name, role) => withCurrencies && (role === "amount" || role === "debit" || role === "credit" || role === "balance") ? monetaryHeading(name) : name;
    const score = (name, role) => (0, import_header_words3.wordScore)(heading(name, role), role);
    const excluded2 = /* @__PURE__ */ new Set();
    const boundDate = options ? names2.findIndex((name, j) => score(name, "date") > 0 && data.some((row) => isDateLike(row[j] ?? ""))) : -1;
    const anyDate = boundDate >= 0 ? boundDate : options ? names2.findIndex((_, j) => data.some((row) => isDateLike(row[j] ?? ""))) : -1;
    const balanceColumns = options ? names2.flatMap((name, j) => score(name, "balance") > 0 ? [j] : []) : [];
    const matched = options ? findProfile(rows, separator, options) : null;
    const profile = matched?.headerRow === headerRow ? matched.profile.id : void 0;
    const profileCode = profile && declaredProfileCurrency(profile);
    const maps = /* @__PURE__ */ new Map();
    const bind = (columns2) => {
      const key = JSON.stringify(columns2);
      let map = maps.get(key);
      if (!map) {
        map = currencyMap(header, data, columns2, profile);
        maps.set(key, map);
      }
      return map;
    };
    const nominate = (columns2) => ({
      version: 1,
      header,
      separator,
      columns: columns2,
      dateFormat: "YYYY-MM-DD",
      numberFormat: "de"
    });
    const resolversFor = (columns2) => currencyCandidates(nominate(columns2), bind(columns2)).map(({ layout: layout3, map }) => ({
      columns: layout3.columns,
      resolve: createRowResolver(header, layout3.columns, map, profileCode || void 0)
    }));
    const rolesMap = options ? bind({ date: anyDate }) : void 0;
    if (options && anyDate >= 0) {
      const paymentCodes = data.map(() => /* @__PURE__ */ new Set());
      const dated = data.map((row) => isDateLike(row[anyDate] ?? ""));
      for (const [amount2] of names2.entries()) {
        if (amount2 === anyDate || balanceColumns.includes(amount2) || rolesMap?.labelColumns.has(amount2)) continue;
        const columns2 = { date: anyDate, amount: amount2 };
        const resolvers = resolversFor(columns2).filter((candidate) => candidate.columns.amount === amount2);
        for (const [i2, row] of data.entries()) {
          if (!dated[i2] || isDateLike(row[amount2] ?? "")) continue;
          const de2 = readRowMoney(row, columns2, "de");
          const money2 = de2.payment.amount ? de2 : readRowMoney(row, columns2, "en");
          if (!filledAmount(money2.payment.amount)) continue;
          const codes = resolvers.map(({ resolve }) => resolve(row, i2, money2, false).payment);
          for (const code of codes) if (code) paymentCodes[i2].add(code);
        }
      }
      for (const balance of balanceColumns) {
        const columns2 = { date: anyDate, balance };
        const resolvers = resolversFor(columns2);
        const foreign = data.some((row, i2) => {
          if (!dated[i2]) return false;
          const de2 = readRowMoney(row, columns2, "de");
          const money2 = de2.balance.amount ? de2 : readRowMoney(row, columns2, "en");
          if (!money2.balance.amount) return false;
          return resolvers.some(({ resolve }) => {
            const code = resolve(row, i2, money2, false).balance;
            return [...paymentCodes[i2]].some((payment) => !balanceCanInform(payment, code));
          });
        });
        if (foreign) excluded2.add(balance);
      }
    }
    const idTable = options ? findTableStart(rows) ?? table : table;
    const idRows = idTable.headerRow === headerRow && idTable.width === width ? data : rows.slice(idTable.headerRow + 1).map(trimRow).filter((r) => r.length >= Math.ceil(idTable.width / 2) && r.some(isDateLike));
    let idDe = 0, idEn = 0;
    for (const row of idRows) for (const value of row) {
      if (isDateLike(value)) continue;
      if (DE_DECIMAL.test(value)) idDe++;
      if (EN_DECIMAL.test(value)) idEn++;
    }
    let de = 0, en = 0;
    if (options) for (const r of data) for (const [j, v] of r.entries()) {
      if (isDateLike(v) || excluded2.has(j)) continue;
      const vote = monetaryFormatVote(v, void 0, false);
      if (vote === "de") de++;
      if (vote === "en") en++;
    }
    const idNumberFormat = idEn > idDe ? "en" : "de";
    const numberFormat = options ? en > de ? "en" : "de" : idNumberFormat;
    const parse2 = (value) => options ? readMonetaryCell(value, numberFormat).amount : parseAmountStrict(value, numberFormat);
    const decimalMark = numberFormat === "de" ? DE_DECIMAL : EN_DECIMAL;
    const boundBalance = options ? names2.findIndex((name) => score(name, "balance") > 0) : -1;
    const columns = [];
    for (let j = 0; j < width; j++) {
      const all = column(j), values = all.filter(Boolean);
      let kind = "text";
      let dateFormat3, ambiguous = false;
      if (values.length === 0) kind = "empty";
      else {
        const date2 = bestDateFormat(values);
        const amounts = values.filter((v) => parse2(v) !== null).length / values.length;
        const amountLabel = options && AMOUNT_ROLES.some((role) => score(names2[j], role) > 0);
        const balanceLabel = options && score(names2[j], "balance") > 0;
        const ownerMap = anyDate >= 0 && (amountLabel || balanceLabel) ? bind(balanceLabel ? { date: anyDate, balance: j } : {
          date: anyDate,
          amount: j,
          ...boundBalance >= 0 ? { balance: boundBalance } : {}
        }) : void 0;
        const owner = ownerMap?.owners.get(j);
        const labelledMoney = owner?.qualifier.length || owner?.column !== void 0 || ownerMap?.mappings.some(({ currency }) => currency !== void 0) || amountLabel && wholeUnits && values.some((value) => readMonetaryCell(value, "de").commaGrouped);
        const money2 = values.filter((v) => decimalMark.test(v) || options && readMonetaryCell(v, numberFormat).unit.kind === "valid").length / values.length;
        const codes = values.map((v) => /^[A-Za-z]{3}$/.test(v) ? currencyCode(v) : void 0);
        if (date2.share >= 0.9) {
          kind = "date";
          dateFormat3 = date2.format;
          ambiguous = date2.ambiguous;
        } else if (values.filter((v) => normalizeIban(v)).length / values.length >= 0.8) kind = "iban";
        else if (amounts >= 0.9 && (money2 >= 0.5 || labelledMoney)) kind = "amount";
        else if (withCurrencies && rolesMap?.labelColumns.has(j) && values.some((v) => decodeCurrencyCell(v).kind === "valid")) kind = "currency";
        else if (values.every((v) => SIGN_VALUE.test(v)) && new Set(values.map((v) => v.toLowerCase())).size <= 4) kind = "sign";
        else if ((!withCurrencies || rolesMap?.excludedColumns.has(j)) && codes.every(Boolean) && new Set(codes).size <= 3 && !(0, import_header_words3.wordScore)(names2[j], "text") && !(0, import_header_words3.wordScore)(names2[j], "counterparty") && !(0, import_header_words3.wordScore)(names2[j], "kind") && !(0, import_header_words3.wordScore)(names2[j], "status")) kind = "currency";
        else if (values.every((v) => /^[\d\s/-]+$/.test(v))) kind = "number";
      }
      if (options && rolesMap?.excludedColumns.has(j) && kind === "text" && (0, import_header_words3.wordScore)(names2[j], "currency") > 0) kind = "currency";
      columns.push({ index: j, header: names2[j], kind, samples: values.slice(0, 3), values: all, dateFormat: dateFormat3, ambiguous });
    }
    const roles = {};
    const unsure = /* @__PURE__ */ new Set();
    const taken = /* @__PURE__ */ new Set();
    const take = (role, j) => {
      roles[role] = j;
      taken.add(j);
    };
    const byWord = (role, kinds) => columns.filter((col) => !taken.has(col.index) && kinds.includes(col.kind) && score(col.header, role) > 0).sort((a, b) => score(b.header, role) - score(a.header, role))[0];
    const dates = columns.filter((col) => col.kind === "date");
    const booking = [...dates].sort((a, b) => (0, import_header_words3.wordScore)(b.header, "date") - (0, import_header_words3.wordScore)(b.header, "valueDate") - ((0, import_header_words3.wordScore)(a.header, "date") - (0, import_header_words3.wordScore)(a.header, "valueDate")) || a.index - b.index)[0];
    if (booking) {
      take("date", booking.index);
      if ((0, import_header_words3.wordScore)(booking.header, "date") === 0) unsure.add("date");
      const value = dates.find((col) => col !== booking && (0, import_header_words3.wordScore)(col.header, "valueDate") > 0) ?? dates.find((col) => col !== booking);
      if (value) take("valueDate", value.index);
    }
    const amountCols = columns.filter((col) => col.kind === "amount");
    const parsed = (j) => columns[j].values.map((v) => parse2(v));
    const balanceStatus = options ? byWord("status", ["text"]) : void 0;
    const hasBalanceStatus = balanceStatus && new Set(balanceStatus.values).size <= 6;
    const isPending = (row) => hasBalanceStatus && SKIP_STATUS.some((word) => row[balanceStatus.index]?.toLowerCase().includes(word));
    const fittingBalances = (balance, amount2, debit, credit) => {
      const date2 = roles.date;
      if (!options || date2 === void 0) return parsed(balance).map((amount3) => ({ amount: amount3 }));
      const columns2 = { date: date2, amount: amount2, debit, credit, balance };
      const resolvers = resolversFor(columns2).filter((candidate) => candidate.columns.amount === amount2);
      return data.map((row, i2) => {
        if (parseDate(row[date2] ?? "", booking.dateFormat) === null || isPending(row)) return { amount: null };
        const money2 = readRowMoney(row, columns2, numberFormat);
        if (!filledAmount(money2.payment.amount)) return { amount: null };
        const balances2 = resolvers.map(({ resolve }) => readInferenceBalance(money2, resolve(row, i2, money2, false)));
        return balances2.length && balances2.every(({ amount: amount3, currency }) => amount3 && currency === balances2[0].currency) ? balances2[0] : { amount: null };
      });
    };
    const balanceWord = byWord("balance", ["amount"]);
    if (balanceWord) take("balance", balanceWord.index);
    const splitKinds = options ? ["amount", "empty"] : ["amount"];
    const debitWord = byWord("debit", splitKinds), creditWord = byWord("credit", splitKinds);
    const amountWord = byWord("amount", ["amount"]);
    const labelled = options && labelledPair && booking ? clearMoneyPair({
      columns,
      read: parse2,
      hasDecimals: (cell2) => decimalMark.test(cell2),
      wholeUnits,
      booked: data.filter((row) => parseDate(row[booking.index] ?? "", booking.dateFormat) !== null && !isPending(row)),
      ordinary: (amountWord ?? amountCols.find((col) => !taken.has(col.index)))?.index
    }) : null;
    const numbers = labelled && !balanceWord ? byWord("balance", ["number", "text"]) : void 0;
    const wholeBalance = numbers?.values.every((v) => v === "" || parse2(v) !== null) ? numbers.index : void 0;
    if (labelled) {
      take("debit", labelled.debit);
      take("credit", labelled.credit);
      if (wholeUnits) {
        if (wholeBalance !== void 0) take("balance", wholeBalance);
        for (const j of [labelled.debit, labelled.credit, wholeBalance]) if (j !== void 0 && columns[j].kind !== "empty") columns[j].kind = "amount";
      }
    } else if (amountWord) take("amount", amountWord.index);
    else if (debitWord && creditWord && (debitWord.kind === "amount" || creditWord.kind === "amount")) {
      take("debit", debitWord.index);
      take("credit", creditWord.index);
    } else {
      let rest = amountCols.filter((col) => !taken.has(col.index));
      if (roles.balance === void 0) {
        const movesBy = (b) => rest.some((a) => a.index !== b && balanceFits(parsed(a.index), fittingBalances(b, a.index)) >= 0.8) || rest.some((x2) => rest.some((y) => x2 !== y && x2.index !== b && y.index !== b && complementary(parsed(x2.index), parsed(y.index)) && balanceFits(outAndIn(parsed(x2.index), parsed(y.index)), fittingBalances(b, void 0, x2.index, y.index)) >= 0.8));
        const moving = rest.find((col) => movesBy(col.index));
        if (moving) {
          take("balance", moving.index);
          rest = rest.filter((col) => col !== moving);
        }
      }
      const pair = rest.length === 2 ? debitCredit(rest[0].index, rest[1].index) : null;
      if (pair) {
        take("debit", pair.debit);
        take("credit", pair.credit);
        if (!pair.sure) unsure.add("amount");
      } else {
        const balanceCol = roles.balance;
        const fitting = balanceCol !== void 0 ? rest.find((col) => balanceFits(parsed(col.index), fittingBalances(balanceCol, col.index)) >= 0.8) : void 0;
        if (fitting) take("amount", fitting.index);
        else if (rest[0]) {
          take("amount", rest[0].index);
          unsure.add("amount");
        }
      }
    }
    if (roles.balance === void 0 && roles.amount !== void 0) {
      const fitting = amountCols.find((col) => !taken.has(col.index) && !rolesMap?.scopedColumns.has(col.index) && !rolesMap?.componentColumns.has(col.index) && balanceFits(parsed(roles.amount), fittingBalances(col.index, roles.amount)) >= 0.8);
      if (fitting) take("balance", fitting.index);
    }
    function debitCredit(a, b) {
      const pa = parsed(a), pb = parsed(b);
      if (!complementary(pa, pb)) return null;
      if (debitWord?.index === a || creditWord?.index === b) return { debit: a, credit: b, sure: true };
      if (debitWord?.index === b || creditWord?.index === a) return { debit: b, credit: a, sure: true };
      if (roles.balance !== void 0) {
        const balance = fittingBalances(roles.balance, void 0, a, b);
        if (balanceFits(outAndIn(pa, pb), balance) >= 0.8) return { debit: a, credit: b, sure: true };
        if (balanceFits(outAndIn(pb, pa), fittingBalances(roles.balance, void 0, b, a)) >= 0.8) return { debit: b, credit: a, sure: true };
      }
      if (pa.filter(filledAmount).every((v) => v.startsWith("-"))) return { debit: a, credit: b, sure: true };
      if (pb.filter(filledAmount).every((v) => v.startsWith("-"))) return { debit: b, credit: a, sure: true };
      return { debit: a, credit: b, sure: false };
    }
    const sign = columns.find((col) => col.kind === "sign");
    const anyNegative = roles.amount !== void 0 && parsed(roles.amount).some((a) => a?.startsWith("-"));
    if (sign && roles.amount !== void 0 && !anyNegative) taken.add(sign.index);
    else if (roles.amount !== void 0 && !anyNegative) unsure.add("sign");
    for (const col of columns.filter((c) => c.kind === "iban" && !taken.has(c.index))) {
      const distinct = new Set(col.values.map(normalizeIban));
      if (distinct.size === 1 && !distinct.has(null) && data.length > 1 || (0, import_header_words3.wordScore)(col.header, "accountIban") > 0) {
        if (roles.accountIban === void 0) take("accountIban", col.index);
      } else if (roles.iban === void 0) take("iban", col.index);
    }
    if (!options) {
      const currency = byWord("currency", ["currency", "text"]) ?? columns.find((col) => col.kind === "currency" && !taken.has(col.index));
      if (currency) take("currency", currency.index);
    }
    const status = byWord("status", ["text"]);
    if (status && new Set(status.values).size <= 6) take("status", status.index);
    const reference2 = byWord("reference", ["text", "number"]);
    if (reference2 && new Set(reference2.values.filter(Boolean)).size === reference2.values.filter(Boolean).length) take("reference", reference2.index);
    const bookingType = (col) => col.values.filter(Boolean).every((v) => /^(lastschrift|sepa.lastschrift|überweisung|sepa.überweisung|gutschrift|kartenzahlung|kartenverfügung|dauerauftrag|card payment|transfer)$/i.test(v.trim()));
    const purpose = columns.filter((col) => col.kind === "text" && !taken.has(col.index) && (0, import_header_words3.wordScore)(col.header, "text") > (0, import_header_words3.wordScore)(col.header, "kind") && (0, import_header_words3.wordScore)(col.header, "text") > 0).sort((a, b) => (0, import_header_words3.wordScore)(b.header, "text") - (0, import_header_words3.wordScore)(a.header, "text"))[0];
    if (purpose) take("text", purpose.index);
    const type = columns.filter((col) => col.kind === "text" && !taken.has(col.index) && (0, import_header_words3.wordScore)(col.header, "kind") > 0 && bookingType(col)).sort((a, b) => (0, import_header_words3.wordScore)(b.header, "kind") - (0, import_header_words3.wordScore)(a.header, "kind"))[0];
    if (type) take("kind", type.index);
    for (const role of ["kind", "counterparty", "text"]) {
      if (roles[role] !== void 0) continue;
      const col = byWord(role, ["text"]);
      if (col) take(role, col.index);
    }
    const freeText = columns.filter((col) => col.kind === "text" && !taken.has(col.index));
    const avg = (col) => col.values.reduce((n, v) => n + v.length, 0) / Math.max(col.values.length, 1);
    if (roles.text === void 0) {
      const longest = [...freeText].sort((a, b) => avg(b) - avg(a))[0];
      if (longest) {
        take("text", longest.index);
        unsure.add("text");
      }
    }
    if (roles.counterparty === void 0) unsure.add("counterparty");
    const missing = [];
    if (roles.date === void 0) missing.push("date");
    if (roles.amount === void 0 && (roles.debit === void 0 || roles.credit === void 0)) missing.push("amount");
    const info = columns.map(({ index, header: h, kind, samples, dateFormat: f }) => ({ index, header: h, kind, samples, ...f ? { dateFormat: f } : {} }));
    const dateCol = roles.date !== void 0 ? columns[roles.date] : void 0;
    const dateFormat2 = dateCol?.dateFormat ?? "DD.MM.YYYY";
    if (dateCol?.ambiguous) unsure.add("dateFormat");
    if (missing.length > 0) {
      return {
        guess: { layout: null, confidence: 0, unsure: [...unsure], missing, separator, header, headerRow, columns: info, preview: [] },
        columns,
        rows,
        payments: []
      };
    }
    let layout2 = {
      version: 1,
      separator,
      header,
      ...headerRow < 0 ? { columnCount: width } : {},
      dateFormat: dateFormat2,
      numberFormat,
      ...numberFormat !== idNumberFormat ? { idNumberFormat } : {},
      columns: {
        date: roles.date,
        ...roles.valueDate !== void 0 ? { valueDate: roles.valueDate } : {},
        ...roles.amount !== void 0 ? { amount: roles.amount } : { debit: roles.debit, credit: roles.credit },
        ...sign && roles.amount !== void 0 && !anyNegative ? { sign: sign.index } : {},
        ...roles.counterparty !== void 0 ? { counterparty: [roles.counterparty] } : {},
        ...roles.text !== void 0 ? { text: [roles.text] } : {},
        ...roles.kind !== void 0 ? { kind: roles.kind } : {},
        ...roles.iban !== void 0 ? { iban: roles.iban } : {},
        ...roles.accountIban !== void 0 ? { accountIban: roles.accountIban } : {},
        ...roles.balance !== void 0 ? { balance: roles.balance } : {},
        ...roles.currency !== void 0 ? { currency: roles.currency } : {},
        ...roles.reference !== void 0 ? { reference: roles.reference } : {},
        ...roles.status !== void 0 ? { status: roles.status } : {}
      },
      ...roles.status !== void 0 ? { skipStatus: SKIP_STATUS.slice() } : {}
    };
    const unbound = layout2;
    const bindings = options ? bind(layout2.columns) : void 0;
    let reading, labelsOnly = false;
    if (options && bindings) {
      if (bindings.unsure) unsure.add("currency");
      const readColumns = (columns2) => firstReadableBinding(
        currencyCandidates({ ...unbound, columns: columns2 }, bind(columns2)),
        (candidate) => readCandidate(() => readTableEvidence(rows, headerRow, candidate.layout, options, candidate.map), options)
      );
      try {
        ({ layout: layout2, reading } = readColumns(unbound.columns));
        if (labelled) {
          const withBalance = wholeBalance === void 0 || wholeUnits ? reading : readColumns({ ...unbound.columns, balance: wholeBalance }).reading;
          const direction = balanceDirection(withBalance.file.transactions);
          if (direction === "reversed") return analyseCsvTable({ separator, rows }, options, inBookingOrder, false);
          labelsOnly = direction === null;
        }
      } catch (error) {
        if (!labelled || !(error instanceof BankFileError)) throw error;
        return analyseCsvTable({ separator, rows }, options, inBookingOrder, false);
      }
      if (reading.numberAmbiguous) {
        unsure.add("numberFormat");
        layout2 = { ...layout2, commaGrouping: "currency" };
      }
    }
    const read2 = reading?.file ?? readTableEvidence(rows, headerRow, layout2).file;
    const rowsRead = read2.transactions.length / Math.max(data.length, 1);
    let confidence = Math.min(1, rowsRead);
    if (unsure.has("date")) confidence *= 0.85;
    if (unsure.has("dateFormat")) confidence *= 0.7;
    if (unsure.has("amount")) confidence *= 0.75;
    if (unsure.has("sign")) confidence *= 0.7;
    if (unsure.has("text")) confidence *= 0.9;
    if (unsure.has("counterparty")) confidence *= 0.9;
    return {
      guess: {
        layout: layout2,
        confidence: Math.round(confidence * 100) / 100,
        unsure: [...unsure],
        missing,
        separator,
        header,
        headerRow,
        columns: info,
        ...previewOf2(read2, inBookingOrder)
      },
      columns,
      rows,
      payments: read2.transactions,
      ...reading ? { reading, bindings, unbound, labelsOnly } : {}
    };
  }

  // src/engine/readers/table.ts
  function checkedCsvRows(text2, separator) {
    const result = inspectCsv(text2.replace(/^\uFEFF/, ""), separator);
    if (result.damaged) throw new BankFileError("unknown", "The file has a broken or unfinished quoted field. Download it again.");
    return result.rows;
  }
  function checkTable(text2, separator = detectSeparator(text2.trimStart())) {
    const { rows, damaged } = inspectCsv(text2, separator);
    if (damaged) throw new BankFileError("unknown", "The file has a broken or unfinished quoted field. Download it again.");
    return { separator, rows };
  }
  var withoutBom = (text2) => text2.replace(/^\uFEFF/, "");
  function trimRow(row) {
    let end = row.length;
    while (end > 0 && row[end - 1].trim() === "") end--;
    return row.slice(0, end).map((cell2) => cell2.trim());
  }
  function findHeaderRow(rows, keys) {
    for (let i2 = 0; i2 < Math.min(rows.length, 60); i2++) {
      const present = new Set(rows[i2].map(import_header_words.headerKey));
      if (keys.every((group) => group.some((k) => present.has(k)))) return i2;
    }
    return -1;
  }
  function findTable(rows, layout2, options) {
    if (layout2.header.length === 0) {
      const first = rows.find((r) => r.some((v) => v.trim() !== ""));
      const fits = first !== void 0 && (layout2.columnCount === void 0 || first.length === layout2.columnCount) && parseDate(cell(first, layout2.columns.date), layout2.dateFormat) !== null;
      if (fits) return -1;
      if (options && first && layout2.columnCount === first.length && first.some((value) => DATE_FORMATS.some((format) => parseDate(value, format) !== null)) && rows.some((row) => row.length === first.length && parseDate(cell(row, layout2.columns.date), layout2.dateFormat) !== null)) return -1;
      return null;
    }
    const want = trimRow(layout2.header).map(import_header_words.headerKey).join("");
    for (let i2 = 0; i2 < Math.min(rows.length, 60); i2++) {
      if (trimRow(rows[i2]).map(import_header_words.headerKey).join("") === want) return i2;
    }
    return null;
  }
  function uniqueHeader(header) {
    const seen = /* @__PURE__ */ new Map();
    return header.map((name, i2) => {
      const base = name.trim() || `Column ${i2 + 1}`;
      const n = (seen.get(base) ?? 0) + 1;
      seen.set(base, n);
      return n === 1 ? base : `${base} (${n})`;
    });
  }
  function findIban(text2) {
    for (const m of text2.toUpperCase().matchAll(/[A-Z]{2}\d{2}(?:\s?[A-Z0-9]){11,30}/g)) {
      const compact = m[0].replace(/\s/g, "");
      for (let len = compact.length; len >= 15; len--) {
        const iban = normalizeIban(compact.slice(0, len));
        if (iban) return iban;
      }
    }
    return void 0;
  }
  function labelledPart(text2, label, labels) {
    const escape = (l) => l.replace(/[.*+?^${}()|[\]\\/]/g, "\\$&");
    const start = label === "" ? { index: 0, 0: "" } : new RegExp(`(?:^|\\s)${escape(label)}\\s*[:.]`, "i").exec(text2);
    if (!start) return "";
    const rest = text2.slice(start.index + start[0].length);
    const next = new RegExp(`(?:^|\\s)(?:${labels.map(escape).join("|")})\\s*[:.]`, "i").exec(rest);
    return cleanText(next ? rest.slice(0, next.index) : rest);
  }
  var DEBIT_MARK = /^(s|soll|d|db|dbit|debit|belastung|lastschrift|-)$/i;
  var CREDIT_MARK = /^(h|haben|c|cr|crdt|credit|gutschrift|\+)$/i;
  function signMark(value) {
    const v = value.trim();
    return DEBIT_MARK.test(v) ? "debit" : CREDIT_MARK.test(v) ? "credit" : null;
  }
  function hasBothMarks(values) {
    const marks = values.filter((v) => v.trim() !== "").map(signMark);
    return marks.every(Boolean) && marks.includes("debit") && marks.includes("credit");
  }
  function accountName(bank, iban) {
    return iban ? `${bank} \u2022\u2022${iban.slice(-4)}` : bank;
  }
  function cell(row, index) {
    return index === void 0 ? "" : (row[index] ?? "").trim();
  }
  function bookingAmount(row, columns, parse2) {
    if (columns.amount !== void 0) return parse2(cell(row, columns.amount));
    const debit = parse2(cell(row, columns.debit));
    const credit = parse2(cell(row, columns.credit));
    if (debit && !/^0\.0+$/.test(debit)) return negate(absolute(debit));
    return credit ? absolute(credit) : debit;
  }
  function bookingIdKey(row, amount2) {
    return JSON.stringify([row.bookingDate, amount2, row.raw]);
  }
  function guessedProfileIds(rows, headerIndex, layout2, match) {
    if (!match || match.headerRow !== headerIndex || layout2.profile !== match.profile.id || profileLayout(match.profile, rows, headerIndex, layout2.separator)) return void 0;
    const nominated = profileLayout(match.profile, rows, headerIndex, layout2.separator, {});
    const idColumns = [
      "date",
      "amount",
      "debit",
      "credit",
      "sign",
      "payer",
      "payee",
      "counterparty",
      "text",
      "iban",
      "reference",
      "fees",
      "addAmounts"
    ];
    if (!nominated || layout2.invertSign !== nominated.invertSign || idColumns.some((role) => JSON.stringify(layout2.columns[role]) !== JSON.stringify(nominated.columns[role]))) return void 0;
    try {
      const { guess, payments } = analyseCsvTable({ rows, separator: layout2.separator });
      const guessedColumns = guess.layout?.columns;
      if (guess.headerRow !== headerIndex || !guessedColumns || ["amount", "debit", "credit"].some((role) => guessedColumns[role] !== layout2.columns[role])) return void 0;
      const ids = /* @__PURE__ */ new Map();
      for (const row of payments) {
        const key = bookingIdKey(row, row.amount);
        const group = ids.get(key);
        if (group) group.push(row.externalId);
        else ids.set(key, [row.externalId]);
      }
      return ids;
    } catch (error) {
      if (!(error instanceof BankFileError)) throw error;
      return void 0;
    }
  }
  function readCsv(text2, layout2, options) {
    const checked4 = readerOptions(options);
    const rows = checked4 ? checkTable(withoutBom(text2), layout2.separator).rows : checkedCsvRows(text2, layout2.separator);
    if (rows.length === 0) throw new BankFileError("empty", "The file is empty.");
    const headerIndex = findTable(rows, layout2, checked4);
    if (headerIndex === null) throw new BankFileError("headerMismatch", "The file's header row does not match the layout.");
    if (!checked4) return readTable(rows, headerIndex, layout2);
    const map = layoutCurrencyMap(rows, headerIndex, layout2, checked4);
    if (map.unsure) {
      return { format: "csv", transactions: [], needsLayout: dateConfirmation(rows, headerIndex, layout2, checked4, ["currency"], false, map) };
    }
    const [candidate] = currencyCandidates(layout2, map);
    const reading = readCandidate(() => readTableEvidence(rows, headerIndex, candidate.layout, checked4, candidate.map), checked4);
    if (reading.numberAmbiguous) {
      return { format: "csv", transactions: [], needsLayout: dateConfirmation(rows, headerIndex, layout2, checked4, ["numberFormat"], false, map, reading) };
    }
    return reading.file;
  }
  function readTable(rows, headerIndex, layout2) {
    return readTableEvidence(rows, headerIndex, layout2).file;
  }
  function layoutCurrencyMap(rows, headerIndex, layout2, options, confirmed = true) {
    const match = findProfile(rows, layout2.separator, options);
    return currencyMap(
      rows[headerIndex] ?? [],
      rows.slice(headerIndex + 1),
      layout2.columns,
      match?.headerRow === headerIndex ? match.profile.id : void 0,
      confirmed ? layout2 : void 0
    );
  }
  function readTableEvidence(rows, headerIndex, layout2, options, map) {
    const c = layout2.columns;
    const width = layout2.columnCount ?? Math.max(0, ...rows.slice(0, 50).map((r) => r.length));
    const names2 = uniqueHeader(headerIndex >= 0 ? rows[headerIndex].map((h) => h.trim()) : new Array(width).fill(""));
    const transactions = [];
    const idFields = [];
    const groupedIdFields = [];
    const references = [];
    let skipped = 0;
    let unreadable = 0;
    let ownIban2;
    let ownIbanRow;
    let ownIbanColumn;
    const accountColumn = layout2.header.findIndex((h) => /^(kontoname|accountname|bezeichnungauftragskonto|kontonummerauftragskonto)$/.test((0, import_header_words.headerKey)(h)));
    let ownAccount;
    const header = rows[headerIndex] ?? [];
    const firstAmountColumn = c.amount ?? c.debit ?? c.credit;
    const headerCurrencies = headerCodesWithoutOptions(cell(layout2.header, firstAmountColumn));
    if (!options && headerCurrencies.length > 1 && c.currency === void 0) {
      throw new BankFileError("unknown", "The amount column names several currencies without identifying each payment's currency.");
    }
    let currency = currencyCode(layout2.currency) ?? headerCurrencies[0] ?? "EUR";
    const balanceCodes = [];
    const components = [];
    const matched = options ? findProfile(rows, layout2.separator, options) : null;
    const guessedIds = guessedProfileIds(rows, headerIndex, layout2, matched);
    const priorIds = [];
    const profileCode = matched?.headerRow === headerIndex ? declaredProfileCurrency(matched.profile.id) : void 0;
    const resolve = map ? createRowResolver(header, c, map, profileCode) : void 0;
    const groupedAmounts = [];
    const stated = [];
    const commaGroups = [];
    let decimalComma = false;
    const vr = options && layout2.idStyle === "vrbank";
    const idFormat = options ? layout2.idNumberFormat ?? layout2.numberFormat : layout2.numberFormat;
    const parse2 = (value) => parseAmountStrict(value, idFormat);
    const skip = (layout2.skipStatus ?? []).map((s) => s.toLowerCase());
    const keep = (layout2.keepStatus ?? []).map((s) => s.toLowerCase());
    const dateHeader = headerIndex >= 0 ? (0, import_header_words.headerKey)(rows[headerIndex][c.date] ?? "") : "";
    const datedRows = rows.slice(headerIndex + 1).filter((row) => DATE_FORMATS.some((f) => parseDate(cell(row, c.date), f) !== null));
    const expectedWidth = Math.min(
      layout2.columnCount ?? layout2.header.length,
      datedRows.reduce((n, row) => Math.max(n, row.length), 0)
    );
    const excludedStatus = (status) => skip.some((s) => status.includes(s)) || keep.length > 0 && !keep.some((s) => status.includes(s));
    const groupingAllowed = options && (layout2.commaGrouping === void 0 || layout2.commaGrouping === "currency");
    const decimalCommaGroup = layout2.commaGrouping === "decimal";
    for (let r = headerIndex + 1; r < rows.length; r++) {
      const row = rows[r];
      if (row.every((v) => v.trim() === "")) continue;
      if (row.length < expectedWidth && DATE_FORMATS.some((f) => parseDate(cell(row, c.date), f) !== null)) {
        throw new BankFileError("unknown", "A payment row is cut off or has missing columns. Download the file again.");
      }
      if (dateHeader && (0, import_header_words.headerKey)(cell(row, c.date)) === dateHeader) {
        throw new BankFileError("unknown", "This file contains several payment tables or accounts. Export each account separately.");
      }
      const keys = row.map(import_header_words.headerKey);
      if (keys.some((k) => /^(date|bookingdate|buchungstag|buchungsdatum|buchung|umsatztag|belegdatum)$/.test(k)) && keys.some((k) => /^(amount|amounteur|betrag|betrageur|umsatzineur|debit|soll)$/.test(k))) {
        throw new BankFileError("unknown", "This file contains several payment tables or accounts. Export each account separately.");
      }
      const date2 = parseDate(cell(row, c.date), layout2.dateFormat);
      const status = cell(row, c.status).toLowerCase();
      if (c.status !== void 0 && excludedStatus(status)) {
        skipped++;
        continue;
      }
      if (!date2) {
        skipped++;
        const dateCell = cell(row, c.date);
        const notice = /^(offen|pending|vorgemerkt|--)$/.test(dateCell.toLowerCase()) || /^(summe|total|saldo|anfangssaldo|endsaldo|alter kontostand|neuer kontostand)\b/i.test(cleanText(...row));
        if (!notice && DATE_FORMATS.some((f) => parseDate(dateCell, f) !== null)) {
          throw new BankFileError("unknown", "The date column mixes incompatible formats. Check how its dates are written.");
        }
        if (!notice) unreadable++;
        continue;
      }
      const money2 = options ? readRowMoney(row, c, layout2.numberFormat, decimalCommaGroup) : void 0;
      let amount2 = money2 ? money2.payment.amount : bookingAmount(row, c, parse2);
      if (!amount2) {
        skipped++;
        unreadable++;
        continue;
      }
      const sign = cell(row, c.sign);
      const mark = signMark(sign);
      const signedBooking = (value) => {
        if (c.amount !== void 0) {
          if (vr ? /^(s|d|soll)/i.test(sign) : mark === "debit") value = negate(absolute(value));
          else if (!vr && mark === "credit") value = absolute(value);
        }
        return layout2.invertSign ? negate(value) : value;
      };
      const idMoney = options && idFormat !== layout2.numberFormat ? readRowMoney(row, c, idFormat) : money2;
      let idAmount = signedBooking(options ? bookingAmount(row, c, parse2) ?? idMoney?.payment.amount ?? amount2 : amount2);
      amount2 = signedBooking(amount2);
      const grouped = groupingAllowed && money2?.payment.commaGrouped ? signedBooking(money2.payment.commaGrouped) : void 0;
      let groupedIdAmount = groupingAllowed && idMoney?.payment.commaGrouped ? signedBooking(idMoney.payment.commaGrouped) : void 0;
      const pending = [];
      for (const [component, indexes] of [["fee", c.fees], ["addAmount", c.addAmounts]]) {
        for (const j of indexes ?? []) {
          const value = cell(row, j);
          const signed = (amount3) => component === "fee" ? negate(absolute(amount3)) : amount3;
          const idPart = parse2(value);
          const role = component === "fee" ? "fees" : "addAmounts";
          if (idPart && (!matched || layout2.profile !== matched.profile.id || matched.headerRow !== headerIndex || profileComponentHeading(matched.profile, role, header[j] ?? "") || headerCodes(header[j] ?? "").length === 0)) {
            const groupedPart = groupingAllowed ? readMonetaryCell(value, idFormat).commaGrouped : void 0;
            if (groupedIdAmount !== void 0 || groupedPart !== void 0) {
              groupedIdAmount = addAmounts(groupedIdAmount ?? idAmount, signed(groupedPart ?? idPart));
            }
            idAmount = addAmounts(idAmount, signed(idPart));
          }
          if (!options) {
            if (idPart) amount2 = addAmounts(amount2, signed(idPart));
            continue;
          }
          const parsed = readMonetaryCell(value, layout2.numberFormat, decimalCommaGroup);
          if (!parsed.amount) {
            if (value && !/^(?:-|–|—|--|n\/a)$/i.test(value)) throw new BankFileError(
              "unknown",
              "A payment component could not be read in this number format.",
              { reason: "componentAmount", column: header[j], row: r, component }
            );
            continue;
          }
          const owner = map?.owners.get(j);
          const unitColumn = owner?.column;
          const unitCell = decodeCurrencyCell(cell(row, unitColumn));
          const named = owner?.qualifier ?? [];
          const codes = /* @__PURE__ */ new Set([
            ...named,
            ...parsed.unit.kind === "valid" ? [parsed.unit.code] : [],
            ...unitCell.kind === "valid" ? [unitCell.code] : []
          ]);
          const column = unitCell.kind === "valid" ? header[unitColumn] : header[j];
          const valueAmount = signed(parsed.amount);
          const currency2 = parsed.unit.kind === "conflicting" || codes.size > 1 ? null : [...codes][0];
          pending.push({ amount: valueAmount, grouped: groupingAllowed && parsed.commaGrouped ? signed(parsed.commaGrouped) : void 0, currency: currency2, column, row: r, component });
        }
      }
      if (/^-?0\.0+$/.test(amount2) && !pending.some((part) => !/^0\.0+$/.test(part.amount))) {
        skipped++;
        continue;
      }
      const code = resolve && money2 ? resolve(row, r, money2, false, false).payment : void 0;
      const zeroWithComponents = pending.length > 0 && sameAmount(pending.reduce(
        (net, part) => addAmounts(net, amountInCurrency({ amount: part.amount, commaGrouped: part.grouped }, code)),
        amountInCurrency({ amount: amount2, commaGrouped: grouped }, code)
      ), "0.00");
      if (zeroWithComponents && code && pending.every((part) => part.currency === void 0 || part.currency === code)) {
        skipped++;
        continue;
      }
      const out = idAmount.startsWith("-");
      let counterparty = (out ? cell(row, c.payee) || cell(row, c.payer) : cell(row, c.payer) || cell(row, c.payee)) || (c.counterparty ?? []).map((i2) => cell(row, i2)).find(Boolean) || "";
      let paymentText = sepaPaymentText(cleanText(...(c.text ?? []).map((i2) => cell(row, i2))));
      if (layout2.labelledText) {
        const { labels, counterparty: names3, text: texts2 } = layout2.labelledText;
        const whole = paymentText;
        counterparty || (counterparty = names3.map((l) => labelledPart(whole, l, labels)).find(Boolean) ?? "");
        const labelled = texts2.map((l) => labelledPart(whole, l, labels)).find(Boolean);
        if (labelled !== void 0) paymentText = labelled;
        else if (counterparty) paymentText = "";
      }
      let description = paymentText || cleanText(cell(row, c.kind)) || cleanText(counterparty) || "(no description)";
      if (layout2.idStyle === "vrbank") {
        description = (c.text ?? []).map((i2) => cell(row, i2)).find(Boolean) || cell(row, c.kind) || "(no description)";
      }
      const valueDate = c.valueDate !== void 0 ? parseDate(cell(row, c.valueDate), layout2.dateFormat) : void 0;
      const balance = money2 ? money2.balance.amount : c.balance !== void 0 ? parse2(cell(row, c.balance)) : void 0;
      const codeCell = cell(row, c.currency);
      const rowCurrency = (/^[A-Za-z]{3}$/.test(codeCell) ? currencyCode(codeCell) : void 0) ?? currency;
      currency = rowCurrency;
      if (resolve && money2) {
        const resolved = resolve(row, r, money2, true, !zeroWithComponents);
        stated.push(resolved.payment);
        balanceCodes.push(resolved.balance);
        components.push(pending);
        groupedAmounts.push({ amount: grouped, balance: groupingAllowed ? money2.balance.commaGrouped : void 0 });
        const indexes = [...c.fees ?? [], ...c.addAmounts ?? []];
        commaGroups.push(money2.payment.commaGrouped !== void 0 || indexes.some((index) => readMonetaryCell(cell(row, index), layout2.numberFormat).commaGrouped !== void 0));
        decimalComma || (decimalComma = [money2.payment.column, ...indexes].some((index) => monetaryFormatVote(cell(row, index), void 0, false) === "de"));
      }
      const rowIban = c.accountIban !== void 0 ? normalizeIban(cell(row, c.accountIban)) ?? void 0 : void 0;
      const rowAccount = accountColumn >= 0 ? cell(row, accountColumn) : "";
      if (ownIban2 && rowIban && ownIban2 !== rowIban || ownAccount && rowAccount && ownAccount !== rowAccount) {
        const index = ownIban2 && rowIban && ownIban2 !== rowIban ? c.accountIban : accountColumn;
        throw new BankFileError(
          "unknown",
          "This file contains payments from several accounts. Export each account separately.",
          options ? { reason: "accountCurrency", column: header[index], row: r } : void 0
        );
      }
      if (!ownIban2 && rowIban) {
        ownIbanRow = r;
        ownIbanColumn = header[c.accountIban];
      }
      ownIban2 ?? (ownIban2 = rowIban);
      ownAccount ?? (ownAccount = rowAccount || void 0);
      const counterpartyIban = c.iban !== void 0 ? normalizeIban(cell(row, c.iban)) : null;
      const raw = {};
      names2.forEach((name2, i2) => {
        raw[name2] = (row[i2] ?? "").trim();
      });
      transactions.push({
        bookingDate: `${date2}T00:00:00.000Z`,
        ...c.valueDate !== void 0 || vr ? { valueDate: valueDate ? `${valueDate}T00:00:00.000Z` : null } : {},
        amount: amount2,
        ...c.balance !== void 0 || vr ? { balance: balance ?? null } : {},
        currency: rowCurrency,
        description,
        counterparty: (vr ? counterparty : cleanText(counterparty)) || null,
        ...counterpartyIban ? { counterpartyIban } : {},
        raw
      });
      if (guessedIds) priorIds.push(guessedIds.get(bookingIdKey(transactions[transactions.length - 1], idAmount))?.shift());
      if (layout2.idStyle === "vrbank") {
        let cellAmount = parseAmount(cell(row, c.amount));
        if (/^(s|d|soll)/i.test(cell(row, c.sign)) && !cellAmount.startsWith("-")) cellAmount = `-${cellAmount}`;
        idFields.push(`${date2}T00:00:00.000Z|${cellAmount}|${description}|${counterparty}`);
      } else {
        const tail = [
          ...[c.payer, c.payee, ...c.counterparty ?? [], ...c.text ?? []].map((i2) => cleanText(cell(row, i2))),
          cell(row, c.iban).replace(/\s/g, "")
        ];
        idFields.push([date2, idAmount, ...tail].join("|"));
        if (options) groupedIdFields.push([date2, groupedIdAmount ?? idAmount, ...tail].join("|"));
      }
      references.push(cell(row, c.reference).replace(/^'+|'+$/g, "") || void 0);
    }
    if (transactions.length === 0) throw new BankFileError("noTable", "No readable booked payments were found in this file.");
    if (unreadable > transactions.length) throw new BankFileError("unknown", "Most payment rows could not be read. Check the file's columns and formats.");
    let preamble = [];
    if (options || !ownIban2) for (let r = 0; r < headerIndex; r++) {
      const found = findIban(rows[r].join(" "));
      if (!found) continue;
      if (options) preamble = [{
        kind: "identity",
        value: accountIdentity(found),
        column: rows[r].find((value) => (0, import_header_words.headerKey)(value) === "iban") ?? "Preamble",
        row: r
      }];
      ownIban2 ?? (ownIban2 = found);
      break;
    }
    const hashed = bookingIds(idFields);
    const ids = withReferences(references, hashed);
    const name = layout2.name ?? "Bank";
    const account = { name: accountName(name, ownIban2), currency };
    if (ownIban2) account.iban = ownIban2;
    const file = {
      format: "csv",
      account,
      transactions: transactions.map((t, i2) => ({ externalId: priorIds[i2] ?? ids[i2], ...t })),
      skipped,
      layout: layout2
    };
    const evidence = evidenceOf(file, stated, { suggestion: statedCode(layout2.currency) });
    if (options) {
      evidence.declarations = ownIban2 && ownIbanRow !== void 0 ? [...preamble, { kind: "identity", value: accountIdentity(ownIban2), column: ownIbanColumn ?? "IBAN", row: ownIbanRow }] : preamble;
      if (!vr && groupedIdFields.some((fields2, i2) => fields2 !== idFields[i2])) {
        const groupedIds = withReferences(references, bookingIds(groupedIdFields));
        evidence.groupedIds = new Map(file.transactions.flatMap((row, i2) => priorIds[i2] !== void 0 || groupedIds[i2] === row.externalId ? [] : [[row, groupedIds[i2]]]));
      }
      if (layout2.commaGrouping === void 0) {
        evidence.commaGroups = new Set(file.transactions.filter((_, i2) => commaGroups[i2]));
        evidence.decimalComma = decimalComma;
      }
      evidence.groupedAmounts = new Map(file.transactions.flatMap((row, i2) => {
        const grouped = groupedAmounts[i2];
        return grouped.amount || grouped.balance ? [[row, grouped]] : [];
      }));
      evidence.balanceCodes = new Map(file.transactions.flatMap((row, i2) => {
        const code = balanceCodes[i2];
        return code === void 0 ? [] : [[row, code]];
      }));
    }
    if (components.some((parts) => parts.length > 0)) {
      evidence.components = new Map(file.transactions.flatMap((row, i2) => components[i2].length ? [[row, components[i2]]] : []));
    }
    return evidence;
  }
  function withReferences(references, hashed) {
    const counts = /* @__PURE__ */ new Map();
    for (const ref of references) if (ref) counts.set(ref, (counts.get(ref) ?? 0) + 1);
    return references.map((ref, i2) => ref && counts.get(ref) === 1 ? ref : hashed[i2]);
  }

  // node_modules/fflate/esm/browser.js
  var u8 = Uint8Array;
  var u16 = Uint16Array;
  var i32 = Int32Array;
  var fleb = new u8([
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    1,
    1,
    1,
    1,
    2,
    2,
    2,
    2,
    3,
    3,
    3,
    3,
    4,
    4,
    4,
    4,
    5,
    5,
    5,
    5,
    0,
    /* unused */
    0,
    0,
    /* impossible */
    0
  ]);
  var fdeb = new u8([
    0,
    0,
    0,
    0,
    1,
    1,
    2,
    2,
    3,
    3,
    4,
    4,
    5,
    5,
    6,
    6,
    7,
    7,
    8,
    8,
    9,
    9,
    10,
    10,
    11,
    11,
    12,
    12,
    13,
    13,
    /* unused */
    0,
    0
  ]);
  var clim = new u8([16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]);
  var freb = function(eb, start) {
    var b = new u16(31);
    for (var i2 = 0; i2 < 31; ++i2) {
      b[i2] = start += 1 << eb[i2 - 1];
    }
    var r = new i32(b[30]);
    for (var i2 = 1; i2 < 30; ++i2) {
      for (var j = b[i2]; j < b[i2 + 1]; ++j) {
        r[j] = j - b[i2] << 5 | i2;
      }
    }
    return { b, r };
  };
  var _a = freb(fleb, 2);
  var fl = _a.b;
  var revfl = _a.r;
  fl[28] = 258, revfl[258] = 28;
  var _b = freb(fdeb, 0);
  var fd = _b.b;
  var revfd = _b.r;
  var rev = new u16(32768);
  for (i = 0; i < 32768; ++i) {
    x = (i & 43690) >> 1 | (i & 21845) << 1;
    x = (x & 52428) >> 2 | (x & 13107) << 2;
    x = (x & 61680) >> 4 | (x & 3855) << 4;
    rev[i] = ((x & 65280) >> 8 | (x & 255) << 8) >> 1;
  }
  var x;
  var i;
  var hMap = (function(cd, mb, r) {
    var s = cd.length;
    var i2 = 0;
    var l = new u16(mb);
    for (; i2 < s; ++i2) {
      if (cd[i2])
        ++l[cd[i2] - 1];
    }
    var le = new u16(mb);
    for (i2 = 1; i2 < mb; ++i2) {
      le[i2] = le[i2 - 1] + l[i2 - 1] << 1;
    }
    var co;
    if (r) {
      co = new u16(1 << mb);
      var rvb = 15 - mb;
      for (i2 = 0; i2 < s; ++i2) {
        if (cd[i2]) {
          var sv = i2 << 4 | cd[i2];
          var r_1 = mb - cd[i2];
          var v = le[cd[i2] - 1]++ << r_1;
          for (var m = v | (1 << r_1) - 1; v <= m; ++v) {
            co[rev[v] >> rvb] = sv;
          }
        }
      }
    } else {
      co = new u16(s);
      for (i2 = 0; i2 < s; ++i2) {
        if (cd[i2]) {
          co[i2] = rev[le[cd[i2] - 1]++] >> 15 - cd[i2];
        }
      }
    }
    return co;
  });
  var flt = new u8(288);
  for (i = 0; i < 144; ++i)
    flt[i] = 8;
  var i;
  for (i = 144; i < 256; ++i)
    flt[i] = 9;
  var i;
  for (i = 256; i < 280; ++i)
    flt[i] = 7;
  var i;
  for (i = 280; i < 288; ++i)
    flt[i] = 8;
  var i;
  var fdt = new u8(32);
  for (i = 0; i < 32; ++i)
    fdt[i] = 5;
  var i;
  var flrm = /* @__PURE__ */ hMap(flt, 9, 1);
  var fdrm = /* @__PURE__ */ hMap(fdt, 5, 1);
  var max = function(a) {
    var m = a[0];
    for (var i2 = 1; i2 < a.length; ++i2) {
      if (a[i2] > m)
        m = a[i2];
    }
    return m;
  };
  var bits = function(d, p, m) {
    var o = p / 8 | 0;
    return (d[o] | d[o + 1] << 8) >> (p & 7) & m;
  };
  var bits16 = function(d, p) {
    var o = p / 8 | 0;
    return (d[o] | d[o + 1] << 8 | d[o + 2] << 16) >> (p & 7);
  };
  var shft = function(p) {
    return (p + 7) / 8 | 0;
  };
  var slc = function(v, s, e) {
    if (s == null || s < 0)
      s = 0;
    if (e == null || e > v.length)
      e = v.length;
    return new u8(v.subarray(s, e));
  };
  var ec = [
    "unexpected EOF",
    "invalid block type",
    "invalid length/literal",
    "invalid distance",
    "stream finished",
    "no stream handler",
    ,
    // determined by compression function
    "no callback",
    "invalid UTF-8 data",
    "invalid extra field",
    "date not in range 1980-2099",
    "filename too long",
    "stream finishing",
    "invalid zip data",
    // determined by unknown compression method
    "comment too long"
  ];
  var err = function(ind, msg, nt) {
    var e = new Error(msg || ec[ind]);
    e.code = ind;
    if (Error.captureStackTrace)
      Error.captureStackTrace(e, err);
    if (!nt)
      throw e;
    return e;
  };
  var inflt = function(dat, st, buf, dict) {
    var sl = dat.length, dl = dict ? dict.length : 0, tbts = sl * 8;
    var noBuf = !buf, fst = st.i;
    var resize = noBuf || fst != 2;
    var final = st.f || 0, pos = st.p || 0, bt = st.b || 0, lm = st.l, dm = st.d, lbt = st.m, dbt = st.n;
    if (!sl || final && !lm)
      return noBuf ? new u8(0) : buf.subarray(0, st.b || 0);
    if (noBuf)
      buf = new u8(sl * 3);
    var cbuf = function(l2) {
      var bl = buf.length;
      if (l2 > bl) {
        var nbuf = new u8(Math.max(bl * 2, l2));
        nbuf.set(buf);
        buf = nbuf;
      }
    };
    do {
      if (!lm) {
        final = bits(dat, pos, 1);
        var type = bits(dat, pos + 1, 3);
        pos += 3;
        if (!type) {
          var s = shft(pos) + 4, l = dat[s - 4] | dat[s - 3] << 8, t = s + l;
          if (t > sl) {
            if (fst)
              err(0);
            break;
          }
          if (resize)
            cbuf(bt + l);
          buf.set(dat.subarray(s, Math.min(t, s + buf.length - bt)), bt);
          st.b = bt += l, st.p = pos = t * 8, st.f = final;
          continue;
        } else if (type == 1)
          lm = flrm, dm = fdrm, lbt = 9, dbt = 5;
        else if (type == 2) {
          var hLit = bits(dat, pos, 31) + 257, hcLen = bits(dat, pos + 10, 15) + 4;
          var tl = hLit + bits(dat, pos + 5, 31) + 1;
          pos += 14;
          var ldt = new u8(tl);
          var clt = new u8(19);
          for (var i2 = 0; i2 < hcLen; ++i2) {
            clt[clim[i2]] = bits(dat, pos + i2 * 3, 7);
          }
          pos += hcLen * 3;
          var clb = max(clt), clbmsk = (1 << clb) - 1;
          var clm = hMap(clt, clb, 1);
          for (var i2 = 0; i2 < tl; ) {
            var r = clm[bits(dat, pos, clbmsk)];
            pos += r & 15;
            var s = r >> 4;
            if (s < 16) {
              ldt[i2++] = s;
            } else {
              var c = 0, n = 0;
              if (s == 16)
                n = 3 + bits(dat, pos, 3), pos += 2, c = ldt[i2 - 1];
              else if (s == 17)
                n = 3 + bits(dat, pos, 7), pos += 3;
              else if (s == 18)
                n = 11 + bits(dat, pos, 127), pos += 7;
              while (n--)
                ldt[i2++] = c;
            }
          }
          var lt = ldt.subarray(0, hLit), dt = ldt.subarray(hLit);
          lbt = max(lt);
          dbt = max(dt);
          lm = hMap(lt, lbt, 1);
          dm = hMap(dt, dbt, 1);
        } else
          err(1);
        if (pos > tbts) {
          if (fst)
            err(0);
          break;
        }
      }
      if (resize)
        cbuf(bt + 131072);
      var lms = (1 << lbt) - 1, dms = (1 << dbt) - 1;
      var lpos = pos;
      for (; ; lpos = pos) {
        var c = lm[bits16(dat, pos) & lms], sym = c >> 4;
        pos += c & 15;
        if (pos > tbts) {
          if (fst)
            err(0);
          break;
        }
        if (!c)
          err(2);
        if (sym < 256)
          buf[bt++] = sym;
        else if (sym == 256) {
          lpos = pos, lm = null;
          break;
        } else {
          var add = sym - 254;
          if (sym > 264) {
            var i2 = sym - 257, b = fleb[i2];
            add = bits(dat, pos, (1 << b) - 1) + fl[i2];
            pos += b;
          }
          var d = dm[bits16(dat, pos) & dms], dsym = d >> 4;
          if (!d)
            err(3);
          pos += d & 15;
          var dt = fd[dsym];
          if (dsym > 3) {
            var b = fdeb[dsym];
            dt += bits16(dat, pos) & (1 << b) - 1, pos += b;
          }
          if (pos > tbts) {
            if (fst)
              err(0);
            break;
          }
          if (resize)
            cbuf(bt + 131072);
          var end = bt + add;
          if (bt < dt) {
            var shift = dl - dt, dend = Math.min(dt, end);
            if (shift + bt < 0)
              err(3);
            for (; bt < dend; ++bt)
              buf[bt] = dict[shift + bt];
          }
          for (; bt < end; ++bt)
            buf[bt] = buf[bt - dt];
        }
      }
      st.l = lm, st.p = lpos, st.b = bt, st.f = final;
      if (lm)
        final = 1, st.m = lbt, st.d = dm, st.n = dbt;
    } while (!final && (resize || bt < buf.length));
    return bt != buf.length && noBuf ? slc(buf, 0, bt) : buf.subarray(0, bt);
  };
  var et = /* @__PURE__ */ new u8(0);
  var Inflate = /* @__PURE__ */ (function() {
    function Inflate2(opts, cb) {
      if (typeof opts == "function")
        cb = opts, opts = {};
      this.ondata = cb;
      var dict = opts && opts.dictionary && opts.dictionary.subarray(-32768);
      this.s = { i: 0, b: dict ? dict.length : 0 };
      this.o = new u8(32768);
      this.p = new u8(0);
      if (dict)
        this.o.set(dict);
    }
    Inflate2.prototype.e = function(c) {
      if (!this.ondata)
        err(5);
      if (this.d)
        err(4);
      if (!this.p.length)
        this.p = c;
      else if (c.length) {
        var n = new u8(this.p.length + c.length);
        n.set(this.p), n.set(c, this.p.length), this.p = n;
      }
    };
    Inflate2.prototype.c = function(final) {
      this.s.i = +(this.d = final || false);
      var bts = this.s.b;
      var dt = inflt(this.p, this.s, this.o);
      this.ondata(slc(dt, bts, this.s.b), this.d);
      this.o = new u8(dt.buffer, dt.byteOffset);
      if (this.s.b > 262144) {
        var w = this.o.subarray(this.s.b - 32768, this.s.b);
        if (this.o.length > 1048575)
          this.o = new u8(524288);
        this.o.set(w), this.s.b = 32768;
      }
      this.p = slc(this.p, this.s.p / 8 | 0), this.s.p &= 7;
    };
    Inflate2.prototype.push = function(chunk, final) {
      this.e(chunk), this.c(final);
    };
    return Inflate2;
  })();
  var td = typeof TextDecoder != "undefined" && /* @__PURE__ */ new TextDecoder();
  var tds = 0;
  try {
    td.decode(et, { stream: true });
    tds = 1;
  } catch (e) {
  }
  var dutf8 = function(d) {
    for (var r = "", i2 = 0; ; ) {
      var c = d[i2++];
      var eb = (c > 127) + (c > 223) + (c > 239);
      if (i2 + eb > d.length)
        return { s: r, r: slc(d, i2 - 1) };
      if (!eb)
        r += String.fromCharCode(c);
      else if (eb == 3) {
        c = ((c & 15) << 18 | (d[i2++] & 63) << 12 | (d[i2++] & 63) << 6 | d[i2++] & 63) - 65536, r += String.fromCharCode(55296 | c >> 10, 56320 | c & 1023);
      } else if (eb & 1)
        r += String.fromCharCode((c & 31) << 6 | d[i2++] & 63);
      else
        r += String.fromCharCode((c & 15) << 12 | (d[i2++] & 63) << 6 | d[i2++] & 63);
    }
  };
  function strFromU8(dat, latin1) {
    if (latin1) {
      var r = "";
      for (var i2 = 0; i2 < dat.length; i2 += 16384)
        r += String.fromCharCode.apply(null, dat.subarray(i2, i2 + 16384));
      return r;
    } else if (td) {
      return td.decode(dat);
    } else {
      var _a2 = dutf8(dat), s = _a2.s, r = _a2.r;
      if (r.length)
        err(8);
      return s;
    }
  }

  // src/engine/readers/zip.ts
  var ZIP_MAX_BYTES = 50 * 1024 * 1024;
  var ZIP_MAX_ENTRIES = 2e3;
  var isZip = (b) => b[0] === 80 && b[1] === 75 && (b[2] === 3 && b[3] === 4 || b[2] === 5 && b[3] === 6);
  var bad = () => {
    throw new BankFileError("zip", "This ZIP archive is damaged or uses an unsupported ZIP format.");
  };
  var limit = () => {
    throw new BankFileError("zipLimit", "The ZIP archive exceeds 50 MB unpacked or 2,000 entries.");
  };
  var encrypted = () => {
    throw new BankFileError("zipEncrypted", "Encrypted ZIP files cannot be read. Export an unencrypted bank file.");
  };
  var crcTable = Array.from({ length: 256 }, (_, i2) => {
    let c = i2;
    for (let k = 0; k < 8; k++) c = c >>> 1 ^ (c & 1 ? 3988292384 : 0);
    return c;
  });
  var crc32 = (b) => {
    let c = 4294967295;
    for (const v of b) c = c >>> 8 ^ crcTable[(c ^ v) & 255];
    return (c ^ 4294967295) >>> 0;
  };
  function unzipBankFile(input) {
    return new Map(unzipBankEntries(input).map(({ name, bytes }) => [name, bytes]));
  }
  function compareBytes(a, b) {
    const end = Math.min(a.length, b.length);
    for (let i2 = 0; i2 < end; i2++) if (a[i2] !== b[i2]) return a[i2] - b[i2];
    return a.length - b.length;
  }
  function unzipBankEntries(input, ordered = false) {
    const b = Uint8Array.from(input);
    const u162 = (p2) => {
      if (p2 < 0 || p2 + 2 > b.length) return bad();
      return b[p2] | b[p2 + 1] << 8;
    };
    const u32 = (p2) => u162(p2) + u162(p2 + 2) * 65536 >>> 0;
    const entryName = (start, length, flags) => {
      const bytes = b.subarray(start, start + length);
      if (!(flags & 2048)) return strFromU8(bytes, true).replace(/\\/g, "/");
      const decoded = decodeBankFileWithEncoding(bytes);
      if (decoded.encoding !== "utf-8") return bad();
      return decoded.text.replace(/\\/g, "/");
    };
    let end = b.length - 22;
    for (; end >= Math.max(0, b.length - 65557); end--) {
      if (u32(end) === 101010256 && end + 22 + u162(end + 20) === b.length) break;
    }
    if (end < 0 || u32(end) !== 101010256) return bad();
    if (u162(end + 4) || u162(end + 6) || u162(end + 8) !== u162(end + 10)) return bad();
    const count = u162(end + 10), directory = u32(end + 16);
    if (count > ZIP_MAX_ENTRIES) limit();
    if (directory + u32(end + 12) !== end) return bad();
    const entries = [];
    const names2 = /* @__PURE__ */ new Set();
    let p = directory, total = 0;
    for (let i2 = 0; i2 < count; i2++) {
      if (u32(p) !== 33639248) return bad();
      const flags = u162(p + 8), method = u162(p + 10), packed = u32(p + 20), size = u32(p + 24);
      const len = u162(p + 28), extra = u162(p + 30), comment = u162(p + 32), local = u32(p + 42);
      if (flags & 65) encrypted();
      total += size;
      if (total > ZIP_MAX_BYTES) limit();
      if (p + 46 + len + extra + comment > end || u162(p + 34) || local >= directory) return bad();
      const name = entryName(p + 46, len, flags);
      if (!name || name.startsWith("/") || name.split("/").includes("..") || !ordered && names2.has(name)) return bad();
      names2.add(name);
      if (u32(local) !== 67324752) return bad();
      const localFlags = u162(local + 6);
      if (localFlags & 65) encrypted();
      const start = local + 30 + u162(local + 26) + u162(local + 28);
      if (localFlags !== flags || u162(local + 8) !== method || start + packed > directory || entryName(local + 30, u162(local + 26), flags) !== name) return bad();
      if (!(flags & 8) && (u32(local + 18) !== packed || u32(local + 22) !== size || u32(local + 14) !== u32(p + 16))) return bad();
      if (method !== 0 && method !== 8) return bad();
      entries.push({ name, nameBytes: b.subarray(p + 46, p + 46 + len), size, packed, start, method, crc: u32(p + 16) });
      p += 46 + len + extra + comment;
    }
    if (p !== end) return bad();
    const result = [];
    let actual = 0;
    for (const e of entries) {
      const chunks = [];
      let length = 0;
      const take = (chunk) => {
        length += chunk.length;
        actual += chunk.length;
        if (actual > ZIP_MAX_BYTES) limit();
        if (length > e.size) return bad();
        chunks.push(chunk);
      };
      try {
        if (e.method === 0) take(b.subarray(e.start, e.start + e.packed));
        else {
          const inflater = new Inflate(take);
          for (let n = 0; n < e.packed; n += 256) inflater.push(b.subarray(e.start + n, e.start + Math.min(n + 256, e.packed)), n + 256 >= e.packed);
        }
      } catch (error) {
        if (error instanceof BankFileError) throw error;
        return bad();
      }
      if (length !== e.size) return bad();
      const out = new Uint8Array(length);
      let at = 0;
      for (const chunk of chunks) {
        out.set(chunk, at);
        at += chunk.length;
      }
      if (crc32(out) !== e.crc) return bad();
      if (!e.name.endsWith("/") && !e.name.split("/").some((part) => part.startsWith(".") || part === "__MACOSX")) result.push({ name: e.name, nameBytes: e.nameBytes, bytes: out });
    }
    return ordered ? result.sort((a, b2) => compareBytes(a.nameBytes, b2.nameBytes) || compareBytes(a.bytes, b2.bytes)) : result;
  }

  // src/engine/readers/archive.ts
  var noBank = () => {
    throw new BankFileError("zipNoBankFile", "The ZIP archive contains no CAMT, MT940 or CSV bank files.");
  };
  var accounts = (source) => {
    throw new BankFileError(
      "zipAccounts",
      "The ZIP archive contains different accounts or its files cannot be confirmed as one account. Export one account at a time.",
      source === void 0 ? void 0 : { reason: "accountCurrency", ...source }
    );
  };
  var layout = () => {
    throw new BankFileError("zipLayout", "A bank file inside this ZIP needs its columns confirmed. Import that file separately first.");
  };
  function archiveBankTexts(files, isBank) {
    return archiveBankMembers([...files].map(([name, bytes]) => ({ name, bytes })), isBank).map(({ text: text2 }) => text2);
  }
  function archiveBankMembers(entries, isBank) {
    const members2 = [];
    for (const { name, bytes } of entries) {
      if (isZip(bytes) || /\.(zip|xlsx|xls)$/i.test(name)) continue;
      const text2 = decodeBankFile(bytes);
      if (isBank(text2) || /\.(csv|sta|mta|mt940)$/i.test(name)) members2.push({ name, text: text2 });
    }
    return members2.length ? members2 : noBank();
  }
  function memberAccounts(text2) {
    if (text2.trimStart().startsWith("<")) {
      const parser4 = new XMLParser({
        ignoreAttributes: false,
        parseTagValue: false,
        removeNSPrefix: true,
        entityDecoder: xmlEntities
      });
      let root;
      try {
        root = parseXml2(parser4, text2).Document;
      } catch {
        throw new BankFileError("camt", "This XML file could not be read.");
      }
      const container = root?.BkToCstmrStmt ?? root?.BkToCstmrAcctRpt ?? root?.BkToCstmrDbtCdtNtfctn;
      const statements = container?.Stmt ?? container?.Rpt ?? container?.Ntfctn ?? [];
      return [statements].flat().map((s) => String(s.Acct?.Id?.IBAN ?? s.Acct?.Id?.Othr?.Id ?? "").replace(/\s/g, "").toUpperCase());
    }
    return [...text2.matchAll(/^:25:(.+)$/gm)].map((m) => m[1].trim().replace(/\s/g, "").toUpperCase());
  }
  function members(texts2, read2) {
    return texts2.map((text2) => {
      const ids = memberAccounts(text2);
      if (new Set(ids).size > 1) return accounts();
      return { read: read2(text2), own: ids[0] };
    });
  }
  function checkDuplicate(previous, txn, sameCurrency2, member) {
    const balances2 = member === void 0 ? previous.balance !== void 0 && txn.balance !== void 0 && previous.balance !== txn.balance : previous.balance != null && txn.balance != null && !sameAmount(previous.balance, txn.balance);
    const partiesDiffer = member !== void 0 && previous.counterpartyIban && txn.counterpartyIban && previous.counterpartyIban !== txn.counterpartyIban;
    if (previous.bookingDate !== txn.bookingDate || previous.amount !== txn.amount || !sameCurrency2 || previous.description !== txn.description || previous.counterparty !== txn.counterparty || partiesDiffer || balances2) {
      differentDuplicate(txn.externalId, member);
    }
  }
  function archiveFile(files, payments) {
    const statementProblems = files.flatMap((file) => file.statementProblems ?? []);
    const skippedBookedCount = files.reduce((n, file) => n + (file.skippedBookedCount ?? 0), 0);
    return {
      ...files[0],
      transactions: bookingOrder([...payments]),
      skipped: files.reduce((n, file) => n + (file.skipped ?? 0), 0),
      ...skippedBookedCount ? { skippedBookedCount } : {},
      ...statementProblems.length ? { statementProblems } : {}
    };
  }
  function readArchive(texts2, read2) {
    const files = members(texts2, read2).map(({ read: file, own }) => ({ file, own }));
    if (files.length === 1) return { ...files[0].file, transactions: bookingOrder(files[0].file.transactions) };
    if (files.some(({ file }) => file.needsLayout)) return layout();
    const identities = files.map(({ file, own }) => file.account?.iban?.replace(/\s/g, "").toUpperCase() || own);
    const currency = files[0]?.file.account?.currency;
    if (identities.some((id) => !id) || new Set(identities).size !== 1 || files.some(({ file }) => !sameCurrency(file.account?.currency, currency))) return accounts();
    const payments = /* @__PURE__ */ new Map();
    for (const { file } of files) for (const txn of file.transactions) {
      const previous = payments.get(txn.externalId);
      if (previous) checkDuplicate(previous, txn, sameCurrency(previous.currency, txn.currency));
      else payments.set(txn.externalId, txn);
    }
    return archiveFile(files.map(({ file }) => file), payments.values());
  }
  function readArchiveEvidence(members2, read2) {
    const files = [...members2].sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0).map(({ name, text: text2 }, position) => {
      try {
        return { name, position, read: read2(text2) };
      } catch (error) {
        if (error instanceof BankFileError && error.details) {
          throw new BankFileError(error.code, error.message, { ...error.details, member: name });
        }
        throw error;
      }
    });
    const declared = /* @__PURE__ */ new Map();
    for (const { read: read3, name } of files) for (const { kind, value, column, row } of read3.declarations ?? []) {
      if (files.length === 1 && kind === "currency") continue;
      const seen = declared.get(kind);
      if (seen !== void 0 && seen !== value) return accounts({ member: name, column, ...row === void 0 ? {} : { row } });
      declared.set(kind, value);
    }
    if (files.length === 1) {
      const only = files[0].read;
      return { ...only, members: new Map(only.file.transactions.map((row) => [row, { name: files[0].name, position: 0 }])), file: { ...only.file, transactions: bookingOrder(only.file.transactions) } };
    }
    if (files.some(({ read: read3 }) => read3.file.needsLayout)) return layout();
    if (!declared.has("identity")) {
      const first = files[0];
      const booking = first.read.file.transactions[0]?.externalId;
      return accounts({ member: first.name, ...booking === void 0 ? {} : { booking } });
    }
    const payments = /* @__PURE__ */ new Map();
    const alternatives2 = /* @__PURE__ */ new Map();
    for (const { read: read3, name, position } of files) for (const txn of read3.file.transactions) {
      const booking = {
        txn,
        code: read3.stated.get(txn),
        member: name,
        position,
        votes: read3.voters?.has(txn) ?? true,
        components: read3.components?.get(txn),
        grouped: read3.groupedAmounts?.get(txn),
        balanceCode: read3.balanceCodes?.get(txn)
      };
      const alternative = read3.groupedIds?.get(txn);
      if (alternative !== void 0) alternatives2.set(txn, alternative);
      const previous = payments.get(txn.externalId);
      if (previous) previous.push(booking);
      else payments.set(txn.externalId, [booking]);
    }
    const stated = /* @__PURE__ */ new Map();
    const voters = /* @__PURE__ */ new Set();
    const balanceCodes = /* @__PURE__ */ new Map();
    const components = /* @__PURE__ */ new Map();
    const groupedAmounts = /* @__PURE__ */ new Map();
    const groupedIds = /* @__PURE__ */ new Map();
    const duplicates = /* @__PURE__ */ new Map();
    const bookingMembers = /* @__PURE__ */ new Map();
    const transactions = [...payments.values()].map((variants) => {
      const booking = variants.find(({ code }) => code !== void 0) ?? variants[0];
      const { txn } = booking;
      bookingMembers.set(txn, { name: booking.member, position: booking.position });
      if (booking.code !== void 0) {
        stated.set(txn, booking.code);
        if (booking.votes) voters.add(txn);
      }
      if (booking.balanceCode !== void 0) balanceCodes.set(txn, booking.balanceCode);
      if (booking.grouped) groupedAmounts.set(txn, booking.grouped);
      const alternative = variants.map(({ txn: txn2 }) => alternatives2.get(txn2)).find((id) => id !== void 0);
      if (alternative !== void 0) groupedIds.set(txn, alternative);
      if (booking.components) components.set(txn, booking.components);
      if (variants.length > 1) duplicates.set(txn, variants.filter((variant) => variant !== booking));
      return txn;
    });
    const suggestions = new Set(files.flatMap(({ read: read3 }) => read3.suggestion ? [read3.suggestion] : []));
    const combined = archiveFile(files.map(({ read: read3 }) => read3.file), transactions);
    const declaringAccount = files.find(({ read: read3 }) => read3.declarations?.some(({ kind }) => kind === "identity"))?.read.file.account;
    return {
      file: { ...combined, ...declaringAccount ? { account: declaringAccount } : {} },
      members: bookingMembers,
      stated,
      voters,
      balanceCodes,
      components,
      groupedAmounts,
      groupedIds,
      duplicates,
      statements: new Map(files.flatMap(({ read: read3 }) => [...read3.statements])),
      suggestion: suggestions.size === 1 ? suggestions.values().next().value : void 0
    };
  }

  // src/engine/readers/xlsx.ts
  var fail = () => {
    throw new BankFileError("xlsx", "This Excel workbook could not be read. Export it as CSV or save a new .xlsx file.");
  };
  var XLSX_MAX_CELLS = 1e6;
  var XLSX_MAX_TEXT = 25 * 1024 * 1024;
  var textCost = (value) => value.length + 3 + (value.match(/"/g)?.length ?? 0);
  var parser2 = new XMLParser({
    ignoreAttributes: false,
    removeNSPrefix: true,
    parseTagValue: false,
    trimValues: false,
    processEntities: true,
    entityDecoder: xmlEntities
  });
  var arr2 = (x2) => x2 === void 0 ? [] : Array.isArray(x2) ? x2 : [x2];
  var text = (x2) => x2 == null ? "" : typeof x2 === "object" ? String(x2["#text"] ?? "") : String(x2);
  var rich = (x2) => x2 ? text(x2.t) + arr2(x2.r).map((r) => text(r.t)).join("") : "";
  function xml(files, path) {
    const bytes = files.get(path);
    if (!bytes) return fail();
    const source = decodeBankFile(bytes);
    if (/<!DOCTYPE|<!ENTITY/i.test(source) || XMLValidator.validate(source) !== true) return fail();
    try {
      return parser2.parse(source);
    } catch {
      return fail();
    }
  }
  var isXlsx = (files) => files.has("[Content_Types].xml") && files.has("xl/workbook.xml");
  var rowsText = (rows) => rows.map((r) => r.map((v) => `"${v.replace(/"/g, '""')}"`).join(";")).join("\n");
  function excelDecimal(value, money2 = false) {
    const m = /^([+-]?)(\d+)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$/.exec(value.trim());
    if (!m) return fail();
    const exponent = Number(m[4] ?? 0);
    if (!Number.isInteger(exponent) || Math.abs(exponent) > 1e3) return fail();
    const digits = m[2] + (m[3] ?? ""), point = m[2].length + exponent;
    const whole = (point <= 0 ? "0" : digits.slice(0, point).padEnd(point, "0")).replace(/^0+(?=\d)/, "");
    let fraction = point < 0 ? "0".repeat(-point) + digits : digits.slice(point);
    fraction = fraction.replace(/0+$/, "");
    if (money2) fraction = fraction.padEnd(2, "0");
    return (m[1] === "-" && /[1-9]/.test(whole + fraction) ? "-" : "") + whole + (fraction ? "." + fraction : "");
  }
  var builtinDates = /* @__PURE__ */ new Set([14, 15, 16, 17, 22, 27, 28, 29, 30, 31, 34, 35, 36, 50, 51, 52, 53, 54, 55, 56, 57, 58]);
  function dateFormat(id, code) {
    const bare = code.replace(/"[^"]*"|\\.|\[[^\]]*\]/g, "");
    return builtinDates.has(id) || /y|d/i.test(bare);
  }
  function serialDate(value, mac) {
    const n = Number(excelDecimal(value));
    if (!Number.isFinite(n) || n < 0 || n > 2958465 || !mac && Math.floor(n) === 60) return fail();
    const days = Math.floor(n);
    const ms = (mac ? Date.UTC(1904, 0, 1) : Date.UTC(1899, 11, 31)) + (days - (!mac && days > 60 ? 1 : 0)) * 864e5;
    return new Date(ms).toISOString().slice(0, 10);
  }
  function xlsxTableText(files, hasTable) {
    const workbook = xml(files, "xl/workbook.xml").workbook;
    if (!workbook) return fail();
    const rels = arr2(xml(files, "xl/_rels/workbook.xml.rels").Relationships?.Relationship);
    const strings = files.has("xl/sharedStrings.xml") ? arr2(xml(files, "xl/sharedStrings.xml").sst?.si).map(rich) : [];
    const stringCosts = strings.map(textCost);
    const style = files.has("xl/styles.xml") ? xml(files, "xl/styles.xml").styleSheet : {};
    const formats2 = new Map(arr2(style?.numFmts?.numFmt).map((f) => [Number(f["@_numFmtId"]), String(f["@_formatCode"])]));
    const styles = arr2(style?.cellXfs?.xf).map((f) => ({ id: Number(f["@_numFmtId"] ?? 0), code: formats2.get(Number(f["@_numFmtId"])) ?? "" }));
    const mac = ["1", "true"].includes(String(workbook.workbookPr?.["@_date1904"]));
    for (const sheet of arr2(workbook.sheets?.sheet)) {
      const rel = rels.find((r) => r["@_Id"] === sheet["@_id"]);
      if (!rel || rel["@_TargetMode"] === "External" || !String(rel["@_Type"]).endsWith("/worksheet")) return fail();
      const target = String(rel["@_Target"]);
      if (target.includes("..") || target.includes("\\")) return fail();
      const path = target.startsWith("/") ? target.slice(1) : `xl/${target.replace(/^\.\//, "")}`;
      const data = xml(files, path).worksheet?.sheetData;
      const rows = [];
      const numeric = [];
      let width = 0, cells = 0, grid = 0, chars = 0;
      const spend = (n) => {
        chars += n;
        if (chars > XLSX_MAX_TEXT) fail();
      };
      for (const row of arr2(data?.row)) {
        const values = [];
        for (const cell2 of arr2(row.c)) {
          if (++cells > 1e6) return fail();
          const ref = /^([A-Z]+)(\d+)$/.exec(String(cell2["@_r"] ?? ""));
          if (cell2["@_r"] !== void 0 && !ref) return fail();
          let col = values.length;
          if (ref) {
            col = 0;
            for (const c of ref[1]) col = col * 26 + c.charCodeAt(0) - 64;
            col--;
          }
          if (col >= 16384 || col < values.length) return fail();
          const padding = col + 1 - values.length;
          grid += padding;
          if (grid > XLSX_MAX_CELLS) return fail();
          spend(3 * padding);
          while (values.length <= col) values.push("");
          if (cell2.f !== void 0 || cell2["@_t"] === "e") return fail();
          const value = text(cell2.v), kind = cell2["@_t"];
          if (kind !== void 0 && !["s", "inlineStr", "b", "str", "d", "n"].includes(kind)) return fail();
          const styleIndex = Number(cell2["@_s"] ?? 0);
          if (!Number.isInteger(styleIndex) || styleIndex < 0 || styleIndex > 0 && !styles[styleIndex]) return fail();
          if (kind === "s") {
            if (!/^\d+$/.test(value) || strings[Number(value)] === void 0) return fail();
            values[col] = strings[Number(value)];
            spend(stringCosts[Number(value)] - 3);
          } else if (kind === "inlineStr") values[col] = rich(cell2.is);
          else if (kind === "b") {
            if (value !== "0" && value !== "1") return fail();
            values[col] = value === "1" ? "true" : "false";
          } else if (kind === "str" || kind === "d") values[col] = value;
          else if (value !== "") {
            const s = styles[styleIndex] ?? { id: 0, code: "" };
            if (dateFormat(s.id, s.code)) values[col] = serialDate(value, mac);
            else {
              const money2 = [2, 4, 7, 8, 39, 40, 43, 44].includes(s.id) || /[0#][.,]00|[$€£]/.test(s.code);
              values[col] = excelDecimal(value, money2);
              numeric.push({ row: rows.length, col, value, money: money2 });
            }
          }
          if (kind !== "s") spend(textCost(values[col]) - 3);
        }
        width = Math.max(width, values.length);
        rows.push(values);
      }
      if (rows.length * width > XLSX_MAX_CELLS) return fail();
      spend(3 * (rows.length * width - grid));
      rows.forEach((r) => {
        while (r.length < width) r.push("");
      });
      const known = findProfile(rows);
      const layout2 = known ? profileLayout(known.profile, rows, known.headerRow, ";") : void 0;
      const moneyColumns = layout2 ? /* @__PURE__ */ new Set([
        layout2.columns.amount,
        layout2.columns.debit,
        layout2.columns.credit,
        layout2.columns.balance,
        ...layout2.columns.fees ?? [],
        ...layout2.columns.addAmounts ?? []
      ]) : /* @__PURE__ */ new Set();
      for (const c of numeric) if (c.money || moneyColumns.has(c.col)) rows[c.row][c.col] = excelDecimal(c.value, true);
      const table = rowsText(rows);
      if (hasTable(table)) return table;
    }
    throw new BankFileError("zip", "No bank payment table was found in this Excel workbook. Export a bank statement as CSV or .xlsx.");
  }

  // src/engine/readers/camt.ts
  var parser3 = new XMLParser({
    ignoreAttributes: false,
    attributeNamePrefix: "@_",
    parseTagValue: false,
    // keep IBANs and amounts as strings
    removeNSPrefix: true,
    // <ns2:Document> and friends
    entityDecoder: xmlEntities
  });
  function arr3(x2) {
    if (x2 === void 0 || x2 === null) return [];
    return Array.isArray(x2) ? x2 : [x2];
  }
  function textOf2(node2) {
    if (node2 && typeof node2 === "object" && "#text" in node2) return String(node2["#text"]);
    return node2 == null || typeof node2 === "object" ? "" : String(node2);
  }
  var dayOf = (value) => {
    const v = textOf2(value).trim();
    if (!/^\d{4}-\d{2}-\d{2}/.test(v)) return null;
    const day2 = v.slice(0, 10);
    const date2 = /* @__PURE__ */ new Date(`${day2}T00:00:00.000Z`);
    return Number.isFinite(date2.getTime()) && date2.toISOString().startsWith(day2 + "T") && inReadableYears(day2) ? day2 : null;
  };
  var midnight = (day2) => `${day2}T00:00:00.000Z`;
  var nameOf = (party) => cleanText(textOf2(party?.Nm) || textOf2(party?.Pty?.Nm));
  var ibanOf = (account) => textOf2(account?.Id?.IBAN).replace(/\s/g, "");
  function entryCounterpartyIban(ntry) {
    if (!ntry || typeof ntry !== "object") return void 0;
    const node2 = ntry;
    const tx = arr3(node2.NtryDtls).flatMap((d) => arr3(d?.TxDtls))[0];
    const parties = tx?.RltdPties ?? {};
    return normalizeIban(ibanOf(node2.CdtDbtInd === "DBIT" ? parties.CdtrAcct : parties.DbtrAcct)) ?? void 0;
  }
  var remittance = (tx) => cleanText(...arr3(tx?.RmtInf?.Ustrd).map(textOf2)) || cleanText(...arr3(tx?.RmtInf?.Strd).map((s) => textOf2(s?.CdtrRefInf?.Ref))) || cleanText(textOf2(tx?.AddtlTxInf));
  function batchText(texts2) {
    const distinct = [...new Set(texts2.filter(Boolean))];
    return distinct.length > 3 ? `${distinct.slice(0, 3).join(" / ")} / \u2026` : distinct.join(" / ");
  }
  function signedAmount(node2) {
    const text2 = textOf2(node2.Amt).trim();
    const amount2 = /^\d+(?:\.\d+)?$/.test(text2) ? parseAmountStrict(text2, "en") : null;
    if (!amount2) return null;
    return node2.CdtDbtInd === "DBIT" ? negate(amount2) : amount2;
  }
  var amountCurrency = (node2) => currencyCode(node2.Amt?.["@_Ccy"]);
  function vrCamtId(ntry) {
    const isDebit = ntry.CdtDbtInd === "DBIT";
    const amount2 = `${isDebit ? "-" : ""}${parseAmount(textOf2(ntry.Amt))}`;
    const bookingDate = new Date(ntry.BookgDt?.Dt || ntry.BookgDt?.DtTm || ntry.ValDt?.Dt);
    const tx = arr3(ntry.NtryDtls?.TxDtls)[0];
    const remittance2 = arr3(tx?.RmtInf?.Ustrd).map(textOf2).join(" ").trim() || textOf2(ntry.AddtlNtryInf).trim() || "(no description)";
    const creditor = tx?.RltdPties?.Cdtr?.Nm;
    const debtor = tx?.RltdPties?.Dbtr?.Nm;
    const counterpartyRaw = (isDebit ? creditor : debtor) || creditor || debtor;
    const counterparty = counterpartyRaw ? String(counterpartyRaw) : null;
    const time = bookingDate.getTime();
    const fields2 = `${isNaN(time) ? "Invalid Date" : bookingDate.toISOString()}|${amount2}|${remittance2}|${counterparty ?? ""}`;
    const ref = ntry.AcctSvcrRef || tx?.Refs?.AcctSvcrRef || tx?.Refs?.EndToEndId || tx?.Refs?.TxId;
    return { id: ref && ref !== "NOTPROVIDED" ? String(ref) : hashId(fields2), fields: fields2 };
  }
  function isVrBank(iban, bic) {
    if (!iban && !bic) return true;
    if (bic.toUpperCase().startsWith("GENO")) return true;
    return /^DE\d{2}\d{3}[69]/.test(iban);
  }
  var PENDING = /* @__PURE__ */ new Set(["PDNG", "INFO", "FUTR"]);
  var statusOf = (ntry) => textOf2(ntry.Sts?.Cd ?? ntry.Sts).trim().toUpperCase();
  function balances(stmt, withCurrencies) {
    const out = {
      openingDay: null,
      closingDay: null,
      bookedCodes: /* @__PURE__ */ new Set(),
      accountCode: statedCode(textOf2(stmt.Acct?.Ccy))
    };
    for (const bal of arr3(stmt.Bal)) {
      const code = textOf2(bal?.Tp?.CdOrPrtry?.Cd).toUpperCase();
      if (code !== "OPBD" && code !== "PRCD" && code !== "CLBD") continue;
      const intermediate = textOf2(bal.Tp?.SubTp?.Cd).toUpperCase() === "INTM";
      if (withCurrencies && intermediate) continue;
      const sign = bal.CdtDbtInd;
      const balance = {
        amount: sign === "CRDT" || sign === "DBIT" ? signedAmount(bal) : null,
        currency: withCurrencies ? statedCode(bal.Amt?.["@_Ccy"]) : amountCurrency(bal)
      };
      if (balance.currency) out.bookedCodes.add(balance.currency);
      if (code === "CLBD") out.closing = balance;
      else out.opening ?? (out.opening = balance);
      if (intermediate) continue;
      const day2 = dayOf(bal.Dt?.Dt ?? bal.Dt?.DtTm);
      if (day2 === null) continue;
      if (code === "CLBD") {
        if (out.closingDay === null || day2 > out.closingDay) out.closingDay = day2;
      } else if (out.openingDay === null || day2 < out.openingDay) {
        out.openingDay = day2;
      }
    }
    return out;
  }
  function readCamt(xml2, options) {
    const checked4 = readerOptions(options);
    if (!checked4) return readCamtEvidence(xml2).file;
    return settle(readCamtEvidence(xml2, true), checked4);
  }
  function readCamtEvidence(xml2, withCurrencies = false) {
    let doc;
    try {
      doc = parseXml2(parser3, xml2);
    } catch {
      throw new BankFileError("camt", "This XML file could not be read.");
    }
    const root = doc.Document;
    const container = root?.BkToCstmrStmt ?? root?.BkToCstmrAcctRpt ?? root?.BkToCstmrDbtCdtNtfctn;
    if (!container) throw new BankFileError("camt", "This XML file is not a CAMT bank statement (camt.052, .053 or .054).");
    const statements = arr3(container.Stmt ?? container.Rpt ?? container.Ntfctn);
    const transactions = [];
    const candidates = [];
    const statementProblems = [];
    const stated = [];
    const problemStatements = [];
    let skippedBookedCount = 0;
    let iban = "", bic = "", bankName2 = "", currency = "EUR", skipped = 0;
    const accountIds = /* @__PURE__ */ new Set();
    const declarations = [];
    for (const stmt of statements) {
      const statementIban = ibanOf(stmt.Acct);
      iban || (iban = statementIban);
      const other = textOf2(stmt.Acct?.Id?.Othr?.Id).trim();
      const identity = statementIban || other;
      accountIds.add(withCurrencies ? accountIdentity(identity) : statementIban.toUpperCase() || other);
      bic || (bic = textOf2(stmt.Acct?.Svcr?.FinInstnId?.BIC ?? stmt.Acct?.Svcr?.FinInstnId?.BICFI));
      bankName2 || (bankName2 = cleanText(textOf2(stmt.Acct?.Svcr?.FinInstnId?.Nm)));
      const written = textOf2(stmt.Acct?.Ccy);
      const code = statedCode(written);
      if (withCurrencies && identity) declarations.push({
        kind: "identity",
        value: accountIdentity(identity),
        column: statementIban ? "Acct/Id" : "Acct/Id/Othr/Id"
      });
      if (withCurrencies && code) declarations.push({ kind: "currency", value: code, column: "Acct/Ccy" });
      currency = currencyCode(written) ?? currency;
    }
    const vr = isVrBank(iban, bic);
    const oneAccount = accountIds.size === 1 && (!accountIds.has("") || statements.length === 1);
    for (const stmt of statements) {
      const { opening, closing: closing2, openingDay, closingDay, bookedCodes, accountCode } = balances(stmt, withCurrencies);
      const from2 = dayOf(stmt.FrToDt?.FrDtTm ?? stmt.FrToDt?.FrDt);
      const to = dayOf(stmt.FrToDt?.ToDtTm ?? stmt.FrToDt?.ToDt);
      const firstDay = from2 && openingDay ? from2 < openingDay ? from2 : openingDay : from2 ?? openingDay;
      const lastDay = to && closingDay ? to > closingDay ? to : closingDay : to ?? closingDay;
      const bookingDays = [];
      const codes = new Set(bookedCodes);
      if (accountCode) codes.add(accountCode);
      const settled = codes.size === 1 ? codes.values().next().value : void 0;
      const bookedCurrency = opening && closing2 && opening.currency === closing2.currency ? opening.currency : void 0;
      const statementCurrency = withCurrencies ? bookedCurrency ?? settled : currencyCode(textOf2(stmt.Acct?.Ccy)) ?? currency;
      let skippedBooked = false;
      const start = transactions.length;
      const problem = (reason) => {
        statementProblems.push(statementProblem(reason, bookingDays, firstDay, lastDay));
        problemStatements.push({ settled, rows: Array.from({ length: transactions.length - start }, (_, i2) => start + i2) });
      };
      for (const ntry of arr3(stmt.Ntry)) {
        if (PENDING.has(statusOf(ntry))) {
          skipped++;
          continue;
        }
        const amount2 = ntry.CdtDbtInd !== "CRDT" && ntry.CdtDbtInd !== "DBIT" ? null : signedAmount(ntry);
        const valueDay = dayOf(ntry.ValDt?.Dt ?? ntry.ValDt?.DtTm);
        const bookedOn = ntry.BookgDt?.Dt ?? ntry.BookgDt?.DtTm;
        const bookingDay3 = textOf2(bookedOn).trim() ? dayOf(bookedOn) : valueDay;
        bookingDays.push(bookingDay3);
        if (!amount2 || !bookingDay3) {
          skipped++;
          skippedBookedCount++;
          skippedBooked = true;
          continue;
        }
        const bookingDate = midnight(bookingDay3);
        const out = amount2.startsWith("-");
        const details = arr3(ntry.NtryDtls).flatMap((d) => arr3(d?.TxDtls));
        const tx = details[0];
        const parties = tx?.RltdPties ?? {};
        const creditor = nameOf(parties.Cdtr) || nameOf(parties.UltmtCdtr);
        const debtor = nameOf(parties.Dbtr) || nameOf(parties.UltmtDbtr);
        const counterparty = (out ? creditor || debtor : debtor || creditor) || null;
        const counterpartyIban = ibanOf(out ? parties.CdtrAcct : parties.DbtrAcct);
        const checkedIban = entryCounterpartyIban(ntry);
        const description = batchText(details.map(remittance)) || cleanText(textOf2(ntry.AddtlNtryInf)) || "(no description)";
        const ccy = amountCurrency(ntry);
        const written = textOf2(ntry.Amt?.["@_Ccy"]).trim();
        const code = written ? statedCode(written) : settled;
        if (withCurrencies ? written !== "" && !code || statementCurrency && code !== statementCurrency : ccy !== statementCurrency) {
          skippedBooked = true;
        }
        transactions.push({
          bookingDate,
          valueDate: valueDay ? midnight(valueDay) : null,
          amount: amount2,
          currency: ccy ?? currency,
          description,
          counterparty,
          ...checkedIban ? { counterpartyIban: checkedIban } : {},
          raw: ntry
        });
        stated.push(code);
        if (vr) candidates.push(vrCamtId(ntry));
        else {
          const ref = textOf2(ntry.AcctSvcrRef) || textOf2(tx?.Refs?.AcctSvcrRef);
          const fields2 = [
            bookingDate.slice(0, 10),
            amount2,
            description,
            counterparty ?? "",
            counterpartyIban,
            textOf2(tx?.Refs?.EndToEndId)
          ].join("|");
          candidates.push({ id: ref && ref !== "NOTPROVIDED" ? ref : hashId(fields2), fields: fields2 });
        }
      }
      if (opening && (!opening.amount || !opening.currency) || closing2 && (!closing2.amount || !closing2.currency) || withCurrencies && bookedCodes.size > 1) {
        problem("mismatch");
        continue;
      }
      if (skippedBooked) {
        problem("skippedBooked");
        continue;
      }
      if (!opening?.amount || !closing2?.amount || opening.currency !== statementCurrency || closing2.currency !== statementCurrency) continue;
      const own = transactions.slice(start);
      let running = opening.amount;
      const after = own.map((t) => running = addAmounts(running, t.amount));
      if (!sameAmount(running, closing2.amount)) {
        problem("mismatch");
        continue;
      }
      if (!oneAccount || !withCurrencies && statementCurrency !== currency || !own.every((t, i2) => i2 === 0 || own[i2 - 1].bookingDate <= t.bookingDate)) continue;
      own.forEach((t, i2) => {
        t.balance = after[i2];
        t.balanceChecked = true;
      });
    }
    const ids = withOccurrences(candidates);
    const account = { name: accountName(bankName2 || "Bank", iban || void 0), currency };
    if (iban) account.iban = iban;
    const file = {
      format: "camt",
      account,
      transactions: transactions.map((t, i2) => ({ externalId: ids[i2], ...t })),
      skipped,
      ...skippedBookedCount ? { skippedBookedCount } : {},
      ...statementProblems.length ? { statementProblems } : {}
    };
    const evidence = evidenceOf(file, stated, { statements: problemStatements });
    const balanceCodes = new Map(file.transactions.flatMap((row, i2) => row.balanceChecked && stated[i2] ? [[row, stated[i2]]] : []));
    return { ...evidence, declarations, balanceCodes };
  }

  // src/engine/phone-ledger.ts
  var bookingDay = (row) => row.date.slice(0, 10);
  var homeCents = (amount2) => Math.round(amount2 * 100);

  // src/engine/paypal.ts
  var ENGLISH_FUNDING = /* @__PURE__ */ new Set([
    "bank deposit to pp account",
    "general card deposit",
    "general credit card deposit",
    "bank deposit to paypal account",
    "paypal balance manager funding of paypal account",
    "ach funding for funds recovery from account balance",
    "electronic funds transfer funding",
    "credit card deposit for negative paypal account balance"
  ]);
  var plain = (value) => typeof value === "string" ? value.trim().replace(/\s+/g, " ").toLowerCase() : "";
  function isPaypalBankFunding(t) {
    const hay = (t.description + " " + JSON.stringify(t.raw ?? "")).toLowerCase();
    if (hay.includes("bankgutschrift auf paypal")) return true;
    const values = t.raw && typeof t.raw === "object" ? Object.values(t.raw) : [];
    return [t.description, ...values].some((value) => ENGLISH_FUNDING.has(plain(value)));
  }
  var BANK_WITHDRAWALS = /* @__PURE__ */ new Set([
    "von nutzer eingeleitete abbuchung",
    "user initiated withdrawal",
    "manual withdrawal",
    "general withdrawal bank account"
  ]);
  function isPaypalBankWithdrawal(t) {
    return [t.description, field(t.raw, ["Typ", "Type", "Beschreibung"])].some((value) => BANK_WITHDRAWALS.has(plain(value).replace(/[–—]/gu, "-").replace(/\s*-\s*/gu, " ")));
  }
  var CONVERSION_TYPES = /* @__PURE__ */ new Set(["Allgemeine W\xE4hrungsumrechnung", "General Currency Conversion"]);
  var TYPE_KEYS = ["Typ", "Type"];
  var RELATED_KEYS = ["Zugeh\xF6riger Transaktionscode", "Reference Txn ID"];
  var FOLD_CURRENCY = "EUR";
  function field(raw, keys) {
    if (!raw || typeof raw !== "object") return void 0;
    for (const key of keys) {
      const value = raw[key];
      if (typeof value === "string" && value.trim()) return value.trim();
    }
    return void 0;
  }
  var isConversion = (row) => CONVERSION_TYPES.has(field(row.raw, TYPE_KEYS) ?? "");
  var conversionReference = (row) => isConversion(row) ? field(row.raw, RELATED_KEYS) : void 0;
  function conversionPlan(rows, scope = () => "") {
    const key = (row, id) => JSON.stringify([scope(row), id]);
    const eurLegByPurchase = /* @__PURE__ */ new Map();
    const conversionsByPurchase = /* @__PURE__ */ new Map();
    for (const row of rows) {
      if (!isConversion(row)) continue;
      const reference2 = field(row.raw, RELATED_KEYS);
      if (!reference2) continue;
      const purchase = key(row, reference2);
      conversionsByPurchase.set(purchase, [...conversionsByPurchase.get(purchase) ?? [], row]);
      if (isEuro(row.currency)) eurLegByPurchase.set(purchase, row);
    }
    const dropped = /* @__PURE__ */ new Set();
    const replaced = /* @__PURE__ */ new Map();
    const sets = /* @__PURE__ */ new Map();
    const unmatched = [];
    for (const row of rows) {
      if (isEuro(row.currency) || isConversion(row) || !row.externalId) continue;
      const purchase = key(row, row.externalId);
      const eurLeg = eurLegByPurchase.get(purchase);
      if (!eurLeg) {
        unmatched.push(row.externalId);
        continue;
      }
      replaced.set(row, { ...row, amount: eurLeg.amount, currency: FOLD_CURRENCY });
      const legs = conversionsByPurchase.get(purchase);
      sets.set(row, { eurLeg, legs });
      for (const conversion of legs) dropped.add(conversion);
    }
    return { dropped, replaced, unmatched, sets };
  }
  function paypalConversionRows(rows, scope) {
    return conversionPlan(rows, scope).dropped;
  }
  function foldPaypalConversions(rows) {
    const { dropped, replaced, unmatched } = conversionPlan(rows);
    return {
      rows: rows.filter((row) => !dropped.has(row)).map((row) => replaced.get(row) ?? row),
      unmatched
    };
  }
  function foldPhonePaypal(admitted, context, scope) {
    const booked = new Map(admitted.map((row) => [row.id, row]));
    const { dropped, sets } = conversionPlan(context, (row) => scope(row.id));
    const conversionIds = new Set([...dropped].map((row) => row.id));
    const byPurchase = new Map([...sets].map(([row, set]) => [row.id, set]));
    const timing = [];
    const rows = [];
    const splitPurchaseIds = [];
    for (const row of admitted) {
      if (conversionIds.has(row.id)) {
        if (isEuro(row.currency)) timing.push({ row, cents: homeCents(row.amount) });
        continue;
      }
      const set = byPurchase.get(row.id);
      const eur = set && booked.get(set.eurLeg.id);
      if (eur && set.legs.every((leg) => booked.has(leg.id))) {
        rows.push({ ...row, amount: eur.amount, currency: FOLD_CURRENCY });
        timing.push({ row, cents: -homeCents(eur.amount) });
      } else {
        rows.push(row);
        if (set) splitPurchaseIds.push(row.id);
      }
    }
    return { rows, timing, splitPurchaseIds };
  }

  // src/engine/readers/mt940.ts
  function fields(text2) {
    const out = [];
    for (const line of text2.replace(/\r\n?/g, "\n").split("\n")) {
      const m = /^:(\d{2}[A-Z]?):(.*)$/.exec(line);
      if (m) out.push({ tag: m[1], value: m[2] });
      else if (/^-}?\s*$/.test(line) || line.startsWith("{")) out.push({ tag: "end", value: "" });
      else if (out.length > 0 && out[out.length - 1].tag !== "end") out[out.length - 1].value += `
${line}`;
    }
    return out;
  }
  function date6(value) {
    return /^\d{6}$/.test(value) ? parseDate(`20${value}`, "YYYYMMDD") : null;
  }
  var amountOf = (value) => parseAmountStrict(value.endsWith(",") ? `${value}00` : value, "de");
  function balanceOf(value) {
    const m = /^([CD])(\d{6})([A-Za-z]{3})([\d,]+)$/.exec(value);
    const amount2 = m ? amountOf(m[4]) : null;
    if (!m || !amount2) return null;
    return { amount: m[1] === "D" ? negate(amount2) : amount2, currency: currencyCode(m[3]) };
  }
  var LINE_61 = /^(\d{6})(\d{4})?(RC|RD|C|D)([A-Z])?(\d+,\d*)([NFS][A-Z0-9]{3})(.*)$/;
  function bookingDay2(valueDate, entry) {
    if (!entry) return valueDate;
    let year = +valueDate.slice(0, 4);
    const valueMonth = +valueDate.slice(5, 7), month = +entry.slice(0, 2);
    if (month - valueMonth > 6) year--;
    if (valueMonth - month > 6) year++;
    return parseDate(`${year}-${entry.slice(0, 2)}-${entry.slice(2, 4)}`, "YYYY-MM-DD");
  }
  function joinSubfields(parts) {
    let text2 = "";
    parts.forEach((part, i2) => {
      text2 += (i2 > 0 && parts[i2 - 1].length < 27 ? " " : "") + part;
    });
    return text2.replace(/\s+/g, " ").trim();
  }
  function details86(value) {
    const joined = value.replace(/\n/g, "");
    const m = /^(\d{3})(\D)/.exec(joined);
    if (!m) return { kind: "", text: cleanText(joined), name: "", iban: null };
    const separator = m[2];
    const sub = /* @__PURE__ */ new Map();
    const parts = joined.slice(4).split(new RegExp(`\\${separator}(\\d{2})`));
    for (let i2 = 1; i2 < parts.length; i2 += 2) sub.set(parts[i2], (sub.get(parts[i2]) ?? "") + parts[i2 + 1]);
    const codes = (from2, to) => {
      const out = [];
      for (let n = from2; n <= to; n++) if (sub.has(String(n))) out.push(sub.get(String(n)));
      return out;
    };
    const purpose = joinSubfields([...codes(20, 29), ...codes(60, 63)]);
    return {
      kind: cleanText(sub.get("00")),
      text: sepaPaymentText(purpose),
      name: joinSubfields(codes(32, 33)),
      iban: normalizeIban(sub.get("31") ?? "")
      // ?31 holds an IBAN or an old account number; only an IBAN counts
    };
  }
  function readMt940(text2, options) {
    const checked4 = readerOptions(options);
    if (!checked4) return readMt940Evidence(text2).file;
    return settle(readMt940Evidence(text2, true), checked4);
  }
  function readMt940Evidence(text2, withCurrencies = false) {
    const list2 = fields(text2);
    if (!list2.some((f) => f.tag === "61") && !list2.some((f) => f.tag === "20")) {
      throw new BankFileError("mt940", "This file is not an MT940 statement.");
    }
    const transactions = [];
    const stated = [];
    let iban, accountNumber = "", currency = "EUR", skipped = 0;
    let statement = -1;
    const declarations = [];
    const openings = /* @__PURE__ */ new Map(), closings = /* @__PURE__ */ new Map();
    const accountIds = /* @__PURE__ */ new Set(), unreadableStatements = /* @__PURE__ */ new Map();
    const pageAccounts = /* @__PURE__ */ new Map();
    const bookings = /* @__PURE__ */ new Map();
    const dates = /* @__PURE__ */ new Map();
    const fundsCodes = /* @__PURE__ */ new Map();
    const bookingFunds = /* @__PURE__ */ new Map();
    const intradayStatements = /* @__PURE__ */ new Set();
    for (const { tag } of list2) {
      if (tag === "20") statement++;
      if (tag === "34F" || tag === "13D" || tag === "13") intradayStatements.add(statement);
    }
    statement = -1;
    let last2 = null;
    function noteDay(day2) {
      const days = dates.get(statement) ?? [];
      days.push(day2);
      dates.set(statement, days);
    }
    for (const field2 of list2) {
      if (field2.tag === "20") {
        statement++;
        last2 = null;
        continue;
      }
      if (field2.tag === "end") {
        last2 = null;
        continue;
      }
      if (field2.tag === "25") {
        const value = field2.value.trim();
        const accountID = value.replace(/\s/g, "").toUpperCase();
        accountIds.add(accountID);
        pageAccounts.set(statement, accountID);
        const writtenIban = findIban(value);
        if (withCurrencies && accountID) declarations.push({ kind: "identity", value: accountIdentity(writtenIban ?? value), column: ":25:" });
        iban ?? (iban = writtenIban);
        accountNumber || (accountNumber = value.split("/").pop().replace(/[^0-9]/g, ""));
      } else if (field2.tag === "60F" || field2.tag === "60M" || field2.tag === "62F" || field2.tag === "62M") {
        const value = field2.value.split("\n", 1)[0].trim();
        const balance = balanceOf(value);
        const code = withCurrencies ? currencyCode(/^[CD]\d{6}([A-Za-z]{3})/.exec(value)?.[1]) : void 0;
        const entry = { balance, code, day: date6(value.slice(1, 7)), intermediate: field2.tag.endsWith("M") };
        if (field2.tag.startsWith("60")) {
          openings.set(statement, entry);
          if (balance) currency = balance.currency;
          const declared = statedCode(code);
          if (declared) declarations.push({ kind: "currency", value: declared, column: `:${field2.tag}:` });
        } else {
          closings.set(statement, entry);
          last2 = null;
        }
      } else if (field2.tag === "61") {
        last2 = null;
        const [first] = field2.value.split("\n");
        if (intradayStatements.has(statement)) {
          skipped++;
          continue;
        }
        const line = first.trim();
        const m = LINE_61.exec(line);
        const dateFields = /^(\d{6})(\d{4})?/.exec(line);
        const valueDate = dateFields ? date6(dateFields[1]) : null;
        const day2 = valueDate ? bookingDay2(valueDate, dateFields?.[2]) : null;
        noteDay(day2);
        const amount2 = m ? amountOf(m[5]) : null;
        if (!m || !valueDate || !day2 || !amount2) {
          skipped++;
          unreadableStatements.set(statement, (unreadableStatements.get(statement) ?? 0) + 1);
          continue;
        }
        if (m[4] && withCurrencies) bookingFunds.set(transactions.length, m[4]);
        if (m[4] && !withCurrencies) {
          const codes = fundsCodes.get(statement) ?? /* @__PURE__ */ new Set();
          codes.add(m[4]);
          fundsCodes.set(statement, codes);
        }
        const debit = m[3] === "D" || m[3] === "RC";
        last2 = {
          bookingDate: `${day2}T00:00:00.000Z`,
          valueDate: `${valueDate}T00:00:00.000Z`,
          amount: debit ? negate(amount2) : amount2,
          currency,
          description: "(no description)",
          counterparty: null,
          raw: { ":61:": field2.value, ":86:": "" },
          idFields: field2.value.trim()
        };
        const own = bookings.get(statement) ?? [];
        own.push(transactions.length);
        bookings.set(statement, own);
        transactions.push(last2);
      } else if (field2.tag === "86" && last2) {
        const d = details86(field2.value);
        last2.description = d.text || d.kind || d.name || "(no description)";
        last2.counterparty = d.name || null;
        if (d.iban) last2.counterpartyIban = d.iban;
        last2.raw[":86:"] = field2.value;
        last2.idFields += `${field2.value.replace(/\s+/g, " ").trim()}`;
        last2 = null;
      }
    }
    const chains = /* @__PURE__ */ new Map();
    const pagesAfterGap = /* @__PURE__ */ new Set();
    let previous;
    for (let index = -1; index <= statement; index++) {
      if (intradayStatements.has(index)) continue;
      const opening = openings.get(index), closing2 = closings.get(index);
      const priorClosing = previous?.closing;
      const accountID = pageAccounts.get(index);
      let chain = {
        start: opening?.intermediate ? null : opening?.day ?? null,
        end: null,
        days: []
      };
      if (previous && accountID && previous.accountID === accountID && priorClosing?.intermediate && priorClosing.balance && opening?.intermediate && opening.balance) {
        chain = previous.chain;
        if (priorClosing.balance.currency !== opening.balance.currency || !sameAmount(priorClosing.balance.amount, opening.balance.amount)) pagesAfterGap.add(index);
      }
      chain.end = closing2?.intermediate ? null : closing2?.day ?? null;
      for (const day2 of dates.get(index) ?? []) chain.days.push(day2);
      chains.set(index, chain);
      previous = { accountID, closing: closing2, chain };
    }
    const statementProblems = [];
    const problemStatements = [];
    let skippedBookedCount = 0;
    for (let index = -1; index <= statement; index++) {
      if (intradayStatements.has(index)) continue;
      const openingField = openings.get(index), closingField = closings.get(index);
      const opening = openingField?.balance, closing2 = closingField?.balance;
      const rows = bookings.get(index) ?? [];
      const own = rows.map((row) => transactions[row]);
      const openingCode = openingField?.code, closingCode = closingField?.code;
      const currencyConflict = openingCode && closingCode && openingCode !== closingCode;
      const settled = currencyConflict ? void 0 : statedCode(openingCode);
      let incompatibleFunds = false;
      if (withCurrencies) for (const row of rows) {
        const funds = bookingFunds.get(row);
        if (settled && funds && funds !== settled.slice(-1)) incompatibleFunds = true;
        else stated[row] = settled;
      }
      const { start, end, days } = chains.get(index);
      const problem = (reason) => {
        statementProblems.push(statementProblem(reason, days, start, end));
        problemStatements.push({ settled: incompatibleFunds ? void 0 : settled, rows });
      };
      const statementCurrency = opening?.currency ?? closing2?.currency ?? own[0]?.currency;
      const unreadable = unreadableStatements.get(index) ?? 0;
      skippedBookedCount += unreadable;
      if (pagesAfterGap.has(index) || opening === null || closing2 === null || withCurrencies && currencyConflict) {
        problem("mismatch");
        continue;
      }
      const codes = fundsCodes.get(index);
      const otherCurrency = codes && (codes.size !== 1 || !codes.has(statementCurrency?.slice(-1) ?? ""));
      if (unreadable || (withCurrencies ? incompatibleFunds : otherCurrency || own.some((t) => t.currency !== statementCurrency))) {
        problem("skippedBooked");
        continue;
      }
      if (!opening || !closing2 || closing2.currency !== opening.currency) continue;
      let running = opening.amount;
      const after = own.map((t) => running = addAmounts(running, t.amount));
      if (!sameAmount(running, closing2.amount)) {
        problem("mismatch");
        continue;
      }
      if (closingField?.intermediate || accountIds.size > 1 || (withCurrencies ? settled === void 0 : opening.currency !== currency) || !own.every((t, i2) => i2 === 0 || own[i2 - 1].bookingDate <= t.bookingDate)) continue;
      own.forEach((t, i2) => {
        t.balance = after[i2];
        t.balanceChecked = true;
      });
    }
    const ids = bookingIds(transactions.map((t) => t.idFields));
    const account = { name: iban ? accountName("Bank", iban) : accountNumber ? `Bank \u2022\u2022${accountNumber.slice(-4)}` : "Bank", currency };
    if (iban) account.iban = iban;
    const file = {
      format: "mt940",
      account,
      transactions: transactions.map(({ idFields: _, ...t }, i2) => ({ externalId: ids[i2], ...t })),
      skipped,
      ...skippedBookedCount ? { skippedBookedCount } : {},
      ...statementProblems.length ? { statementProblems } : {}
    };
    const evidence = evidenceOf(file, stated, { statements: problemStatements });
    const balanceCodes = new Map(file.transactions.flatMap((row, i2) => row.balanceChecked && stated[i2] ? [[row, stated[i2]]] : []));
    return { ...evidence, declarations, balanceCodes };
  }

  // src/engine/readers/read.ts
  var isPaypalHeader = (row) => {
    const keys = new Set(row.map(import_header_words.headerKey));
    return (keys.has("transaktionscode") || keys.has("transactionid")) && ["netto", "net", "brutto", "gross"].some((k) => keys.has(k));
  };
  function savedLayoutFor(text2, saved) {
    const bySeparator = /* @__PURE__ */ new Map();
    const ordered = [...saved].sort((a, b) => Number(a.header.length === 0) - Number(b.header.length === 0));
    for (const layout2 of ordered) {
      if (!bySeparator.has(layout2.separator)) bySeparator.set(layout2.separator, splitCsv(text2.slice(0, 2e5), layout2.separator));
      const headerRow = findTable(bySeparator.get(layout2.separator), layout2);
      if (headerRow !== null) return { layout: layout2, headerRow };
    }
    return null;
  }
  function detectBankFile(text2, savedLayouts = []) {
    const head = text2.replace(/^\uFEFF/, "").trimStart();
    const nonTable = sniffBankText(head);
    if (nonTable) return nonTable;
    const separator = detectSeparator(head);
    const rows = splitCsv(head, separator);
    const paypalRow = rows.slice(0, 5).findIndex(isPaypalHeader);
    if (paypalRow >= 0) return { format: "paypal", separator, headerRow: paypalRow };
    const saved = savedLayoutFor(head, savedLayouts);
    if (saved) return { format: "csv", separator: saved.layout.separator, headerRow: saved.headerRow, layout: saved.layout };
    const known = findProfile(rows);
    const layout2 = known ? profileLayout(known.profile, rows, known.headerRow, separator) : null;
    if (known && layout2) {
      return {
        format: "csv",
        separator,
        headerRow: known.headerRow,
        layout: layout2,
        profile: { id: known.profile.id, bank: known.profile.bank },
        ...profileDateAmbiguous(known.profile, rows, known.headerRow, layout2) ? { dateAmbiguous: true } : {}
      };
    }
    const table = findTableStart(rows);
    return table ? { format: "csv", separator, headerRow: table.headerRow } : { format: "unknown", reason: "noTable" };
  }
  function sniffBankText(head) {
    if (head === "") return { format: "unknown", reason: "empty" };
    if (head.startsWith("PK")) return { format: "unknown", reason: "zip" };
    if (head.startsWith("<")) {
      if (!/<(\w+:)?Document[\s>]/.test(head) || !/BkToCstmr/.test(head)) return { format: "unknown", reason: "xml" };
      const message = /camt\.05[234]\.\d{3}\.\d{2}/.exec(head)?.[0];
      return message ? { format: "camt", message } : { format: "camt" };
    }
    if (/^:20:/m.test(head) && /^:(61|60F|60M):/m.test(head)) return { format: "mt940" };
  }
  function locateBankTable(text2, saved, options) {
    const clean2 = withoutBom(text2);
    const sniffed = sniffBankText(clean2.trimStart());
    if (sniffed && sniffed.format !== "csv" && sniffed.format !== "paypal") return { detected: sniffed };
    const separator = detectSeparator(clean2.trimStart());
    const inspected = /* @__PURE__ */ new Map();
    const rowsFor = (sep2) => {
      let result = inspected.get(sep2);
      if (!result) {
        result = inspectCsv(clean2, sep2);
        inspected.set(sep2, result);
      }
      return result;
    };
    const located = (detected) => {
      const { rows: rows2, damaged } = rowsFor(detected.separator);
      if (damaged) throw new BankFileError("unknown", "The file has a broken or unfinished quoted field. Download it again.");
      return { detected, table: { rows: rows2, separator: detected.separator } };
    };
    const rows = rowsFor(separator).rows;
    const paypalRow = rows.slice(0, 60).findIndex(isPaypalHeader);
    if (paypalRow >= 0) return located({ format: "paypal", separator, headerRow: paypalRow });
    for (const layout3 of [...saved].sort((a, b) => Number(a.header.length === 0) - Number(b.header.length === 0))) {
      const headerRow = findTable(rowsFor(layout3.separator).rows, layout3, options);
      if (headerRow !== null) return located({ format: "csv", separator: layout3.separator, headerRow, layout: layout3 });
    }
    const known = findProfile(rows, separator, options);
    const layout2 = known ? profileLayout(known.profile, rows, known.headerRow, separator, options) : null;
    if (known && layout2) {
      const bindings = profileCurrencyMap(known.profile, rows, known.headerRow, layout2);
      return {
        ...located({
          format: "csv",
          separator,
          headerRow: known.headerRow,
          layout: layout2,
          profile: { id: known.profile.id, bank: known.profile.bank },
          ...profileDateAmbiguous(known.profile, rows, known.headerRow, layout2) ? { dateAmbiguous: true } : {}
        }),
        bindings
      };
    }
    const table = findTableStart(rows, options);
    if (table) return located({ format: "csv", separator, headerRow: table.headerRow });
    if (rowsFor(separator).damaged) throw new BankFileError("unknown", "The file has a broken or unfinished quoted field. Download it again.");
    return { detected: { format: "unknown", reason: "noTable" } };
  }
  function isoTransactions(file) {
    return file.transactions.map(({ bookingDate, valueDate, ...txn }) => ({
      ...txn,
      bookingDate: bookingDate.toISOString(),
      ...valueDate === void 0 ? {} : { valueDate: valueDate?.toISOString() ?? null }
    }));
  }
  var findKnown = (id) => BANK_PROFILES.find((p) => p.id === id);
  var bankName = (profile) => profile.variant ? `${profile.bank} (${profile.variant})` : profile.bank;
  function dateConfirmation(rows, headerRow, layout2, options, unsure = ["dateFormat"], inBookingOrder = false, bindings, completed) {
    const checked4 = readerOptions(options);
    if (layout2.profile === "volksbank" && headerRow === 0) layout2 = { ...layout2, idStyle: "vrbank" };
    let file;
    if (checked4) {
      const map = bindings ?? layoutCurrencyMap(rows, headerRow, layout2, checked4);
      if (map.unsure && !unsure.includes("currency")) unsure = [...unsure, "currency"];
      const candidates = currencyCandidates(layout2, map);
      const chosen = completed ? { layout: candidates[0].layout, reading: completed } : firstReadableBinding(
        candidates,
        (candidate) => readCandidate(() => readTableEvidence(rows, headerRow, candidate.layout, checked4, candidate.map), checked4)
      );
      layout2 = chosen.layout;
      if (chosen.reading.numberAmbiguous) {
        if (!unsure.includes("numberFormat")) unsure = [...unsure, "numberFormat"];
        layout2 = { ...layout2, commaGrouping: "currency" };
      }
      file = chosen.reading.file;
    } else {
      file = readTable(rows, headerRow, layout2);
    }
    const data = rows.slice(headerRow + 1);
    const c = layout2.columns;
    const names2 = layout2.header.length ? layout2.header : Array.from({ length: layout2.columnCount ?? 0 }, (_, i2) => `Column ${i2 + 1}`);
    const columns = names2.map((header, index) => ({
      index,
      header,
      kind: index === c.date || index === c.valueDate ? "date" : [c.amount, c.debit, c.credit, c.balance, ...c.fees ?? [], ...c.addAmounts ?? []].includes(index) ? "amount" : [c.iban, c.accountIban].includes(index) ? "iban" : index === c.currency ? "currency" : index === c.sign ? "sign" : "text",
      samples: data.map((r) => r[index] ?? "").filter(Boolean).slice(0, 3),
      ...index === layout2.columns.date ? { dateFormat: layout2.dateFormat } : {}
    }));
    return {
      layout: layout2,
      confidence: 0.7,
      unsure,
      missing: [],
      separator: layout2.separator,
      header: layout2.header,
      headerRow,
      columns,
      ...previewOf2(file, inBookingOrder)
    };
  }
  function recordCounterpartyIban(record, profile) {
    if (!record || typeof record !== "object" || profile.columns.iban === void 0) return void 0;
    const names2 = [profile.columns.iban].flat().filter((name) => typeof name === "string");
    for (const name of names2) {
      const value = record[name];
      const iban = typeof value === "string" ? normalizeIban(value) : null;
      if (iban) return iban;
    }
    return void 0;
  }
  function readVrBank(text2, profile, bank, layout2) {
    const readDate = (cell2) => {
      const day2 = parseDate(cell2, layout2.dateFormat);
      return new Date(day2 ? `${day2}T00:00:00.000Z` : NaN);
    };
    const parsed = parseVrBankCsv(text2, readDate);
    const amountOf2 = (raw) => {
      const amount2 = parseAmountStrict(pick(raw, COLS.amount) ?? "", layout2.numberFormat);
      const debit = /^(s|d|soll)/i.test(pick(raw, COLS.sign) ?? "");
      return amount2 !== null && debit && !isNegative(amount2) ? negate(amount2) : amount2;
    };
    const balanceOf2 = (raw) => parseAmountStrict(pick(raw, COLS.balance) ?? "", layout2.numberFormat);
    const kept = parsed.transactions.filter((t) => amountOf2(t.raw) !== null);
    const ids = withOccurrences(kept.map((t) => ({
      id: t.externalId,
      fields: `${t.bookingDate.toISOString()}|${t.amount}|${t.description}|${t.counterparty ?? ""}`
    })));
    const transactions = isoTransactions({ ...parsed, transactions: kept }).map((t, i2) => {
      const raw = t.raw;
      const counterpartyIban = recordCounterpartyIban(raw, profile);
      return {
        ...t,
        externalId: ids[i2],
        amount: amountOf2(raw),
        ...t.balance ? { balance: balanceOf2(raw) } : {},
        ...counterpartyIban ? { counterpartyIban } : {}
      };
    });
    const name = bank === profile.bank ? parsed.account.name : accountName(bank, parsed.account.iban);
    const account = { name, currency: parsed.account.currency, ...parsed.account.iban ? { iban: parsed.account.iban } : {} };
    return {
      format: "csv",
      bank: { id: profile.id, name: bankName(profile) },
      account,
      transactions,
      skipped: parsed.transactions.length - kept.length
    };
  }
  function readPaypalTable(rows) {
    const data = rows.slice(1).filter((r) => r.some((v) => v.trim() !== ""));
    if (data.length === 0) throw new BankFileError("noTable", "No readable booked payments were found in this file.");
    const width = Math.min(rows[0].length, data.reduce((n, row) => Math.max(n, row.length), 0));
    if (data.some((r) => r.length < width)) throw new BankFileError("unknown", "A payment row is cut off or has missing columns. Download the file again.");
    const table = rows.map((row) => row.map((v) => `"${v.replace(/"/g, '""')}"`).join(",")).join("\n");
    const parsed = parsePaypalCsv2(table);
    return {
      format: "paypal",
      bank: { id: "paypal", name: "PayPal" },
      account: { name: parsed.account.name, currency: parsed.account.currency },
      transactions: isoTransactions(parsed)
    };
  }
  function paypalEvidence(file) {
    const payments = file.transactions;
    const stated = payments.map((row) => {
      const cell2 = decodeCurrencyCell(pick(row.raw, COLS2.currency));
      return cell2.kind === "valid" ? cell2.code : void 0;
    });
    const references = payments.map(conversionReference);
    const named = new Set(references.filter((id) => id !== void 0));
    const purchases = /* @__PURE__ */ new Map();
    payments.forEach((row, i2) => {
      if (references[i2] === void 0 && !purchases.has(row.externalId)) purchases.set(row.externalId, i2);
    });
    const voters = payments.map((row, i2) => {
      if (stated[i2] === void 0) return false;
      const reference2 = references[i2];
      if (reference2 === void 0) return !named.has(row.externalId);
      const purchase = purchases.get(reference2);
      return purchase === void 0 || stated[purchase] !== stated[i2];
    });
    return evidenceOf(file, stated, { voters });
  }
  function readBankFile(bytes, savedLayouts = [], options) {
    const checked4 = readerOptions(options);
    return checked4 ? readBankFileWithOptions(bytes, savedLayouts, checked4) : readBankFileWithoutOptions(bytes, savedLayouts);
  }
  function readBankFileWithoutOptions(bytes, savedLayouts) {
    if (bytes[0] === 208 && bytes[1] === 207 && bytes[2] === 17 && bytes[3] === 224) {
      throw new BankFileError("xls", "Old Excel (.xls) files cannot be read. Export as CSV or save as .xlsx.");
    }
    if (isZip(bytes)) {
      const files = unzipBankFile(bytes);
      if (isXlsx(files)) return readBankText(xlsxText(files, savedLayouts), savedLayouts);
      return readArchive(archiveBankTexts(files, isBankText), (text3) => readBankText(text3, savedLayouts));
    }
    const { text: text2, encoding } = decodeBankFileWithEncoding(bytes);
    return { ...readBankText(text2, savedLayouts), encoding };
  }
  function bankZipContents(bytes) {
    const entries = unzipBankEntries(bytes, true);
    const files = new Map(entries.map(({ name, bytes: bytes2 }) => [name, bytes2]));
    if (!isXlsx(files)) return { entries };
    if (files.size !== entries.length) {
      throw new BankFileError("zip", "This ZIP archive is damaged or uses an unsupported ZIP format.");
    }
    return { workbook: files };
  }
  function readBankFileWithOptions(bytes, savedLayouts, checked4) {
    if (bytes[0] === 208 && bytes[1] === 207 && bytes[2] === 17 && bytes[3] === 224) {
      throw new BankFileError("xls", "Old Excel (.xls) files cannot be read. Export as CSV or save as .xlsx.");
    }
    if (isZip(bytes)) {
      const { entries, workbook } = bankZipContents(bytes);
      if (workbook) {
        const text3 = xlsxText(workbook, savedLayouts, checked4);
        return readCandidate(() => readBankTextEvidence(text3, savedLayouts, checked4), checked4).file;
      }
      const located = /* @__PURE__ */ new Map();
      const members2 = archiveBankMembers(entries, (text3) => {
        try {
          const table = locateBankTable(text3, savedLayouts, checked4);
          if (table.detected.format === "unknown") return false;
          located.set(text3, table);
          return true;
        } catch (error) {
          if (!(error instanceof BankFileError)) throw error;
          located.set(text3, error);
          return isBankText(text3);
        }
      });
      return readCandidate(() => readArchiveEvidence(members2, (text3) => {
        const table = located.get(text3);
        if (table instanceof BankFileError) throw table;
        return readBankTextEvidence(text3, savedLayouts, checked4, table, members2.length === 1);
      }), checked4).file;
    }
    const { text: text2, encoding } = decodeBankFileWithEncoding(bytes);
    return { ...readBankText(text2, savedLayouts, checked4), encoding };
  }
  var isBankText = (text2) => detectBankFile(text2).format !== "unknown";
  function isBankTextWithOptions(text2, saved, options) {
    try {
      return locateBankTable(text2, saved, options).detected.format !== "unknown";
    } catch (error) {
      if (error instanceof BankFileError) return isBankText(text2);
      throw error;
    }
  }
  function xlsxText(files, saved, options) {
    const hasTable = (text2, layouts) => {
      const format = options ? locateBankTable(text2, layouts, options).detected.format : detectBankFile(text2, layouts).format;
      return format === "csv" || format === "paypal";
    };
    if (!options) return xlsxTableText(files, (text2) => hasTable(text2, saved));
    try {
      return xlsxTableText(files, (text2) => hasTable(text2, []));
    } catch (error) {
      if (!(error instanceof BankFileError) || error.code !== "zip" || !saved.length) throw error;
      return xlsxTableText(files, (text2) => hasTable(text2, saved));
    }
  }
  function bankTableInput(bytes, saved = [], options) {
    if (!isZip(bytes)) return { text: decodeBankFileWithEncoding(bytes).text, inBookingOrder: false };
    if (!options) {
      const files = unzipBankFile(bytes);
      if (isXlsx(files)) return { text: xlsxText(files, saved), inBookingOrder: false };
      const texts2 = archiveBankTexts(files, isBankText);
      if (texts2.length === 1) return { text: texts2[0], inBookingOrder: false };
    } else {
      const { entries, workbook } = bankZipContents(bytes);
      if (workbook) return { text: xlsxText(workbook, saved, options), inBookingOrder: false };
      const members2 = archiveBankMembers(entries, (text2) => isBankTextWithOptions(text2, saved, options));
      if (members2.length === 1) return { text: members2[0].text, inBookingOrder: true };
    }
    throw new BankFileError("zipLayout", "A bank file inside this ZIP needs its columns confirmed. Import that file separately first.");
  }
  function readBankTextWithoutOptions(text2, savedLayouts = []) {
    const detected = detectBankFile(text2, savedLayouts);
    switch (detected.format) {
      case "camt":
        return readCamt(text2);
      case "mt940":
        return readMt940(text2);
      case "paypal":
        return readPaypalTable(checkedCsvRows(text2, detected.separator).slice(detected.headerRow));
      case "csv": {
        const rows = checkedCsvRows(text2, detected.separator);
        const { layout: layout2, profile } = detected;
        const known = profile ? findKnown(profile.id) : void 0;
        if (layout2 && detected.dateAmbiguous) {
          return { format: "csv", transactions: [], needsLayout: dateConfirmation(rows, detected.headerRow, layout2) };
        }
        if (known?.reader === "vrbank" && detected.headerRow === 0 && layout2) {
          const checked4 = readTable(rows, detected.headerRow, layout2);
          const c = layout2.columns;
          const kept = rows.filter((r, i2) => i2 === 0 || parseDate(r[c.date] ?? "", layout2.dateFormat) !== null && parseAmountStrict(r[c.amount] ?? "", layout2.numberFormat) !== null);
          const compatible = kept.length !== rows.length || detected.separator === "	" || detected.separator === "|" ? kept.map((row) => row.map((v) => `"${v.replace(/"/g, '""')}"`).join(";")).join("\n") : text2;
          const file = readVrBank(compatible, known, layout2.name ?? known.bank, layout2);
          return { ...file, skipped: (checked4.skipped ?? 0) + Math.max(0, kept.length - 1 - file.transactions.length) };
        }
        if (layout2) {
          const file = readTable(rows, detected.headerRow, layout2);
          return known ? { ...file, bank: { id: known.id, name: bankName(known) } } : file;
        }
        return { format: "csv", transactions: [], needsLayout: guessCsvLayout(text2.replace(/^\uFEFF/, "")) };
      }
      case "unknown":
        return unknownFormat(detected.reason);
    }
  }
  function readBankText(text2, savedLayouts = [], options) {
    const checked4 = readerOptions(options);
    if (!checked4) return readBankTextWithoutOptions(text2, savedLayouts);
    return readCandidate(() => readBankTextEvidence(text2, savedLayouts, checked4), checked4).file;
  }
  function readBankTextEvidence(text2, savedLayouts, options, located = locateBankTable(text2, savedLayouts, options), inBookingOrder = false) {
    const { detected, table } = located;
    switch (detected.format) {
      case "camt":
        return readCamtEvidence(text2, true);
      case "mt940":
        return readMt940Evidence(text2, true);
      case "paypal": {
        const rows = table.rows.slice(detected.headerRow);
        if (rows.slice(1).some(isPaypalHeader)) {
          throw new BankFileError("unknown", "This file contains several payment tables or accounts. Export each account separately.");
        }
        return paypalEvidence(readPaypalTable(rows));
      }
      case "csv": {
        const rows = table.rows;
        const { layout: layout2, profile } = detected;
        const known = profile ? findKnown(profile.id) : void 0;
        if (layout2) {
          const { headerRow } = detected;
          const bindings = located.bindings ?? layoutCurrencyMap(rows, headerRow, layout2, options, !known);
          const unsure = [...detected.dateAmbiguous ? ["dateFormat"] : [], ...bindings.unsure ? ["currency"] : []];
          if (unsure.length) {
            return statesNothing({
              format: "csv",
              transactions: [],
              needsLayout: dateConfirmation(rows, headerRow, layout2, options, unsure, inBookingOrder, bindings)
            });
          }
          const vr = known?.reader === "vrbank" && headerRow === 0;
          const bound = vr ? { ...layout2, idStyle: "vrbank" } : layout2;
          const [candidate] = currencyCandidates(bound, bindings);
          const read2 = readTableEvidence(rows, headerRow, candidate.layout, options, candidate.map);
          if (read2.commaGroups?.size) {
            const reading = readCandidate(() => read2, options);
            if (reading.numberAmbiguous) {
              return statesNothing({
                format: "csv",
                transactions: [],
                needsLayout: dateConfirmation(rows, headerRow, bound, options, ["numberFormat"], inBookingOrder, bindings, reading)
              });
            }
          }
          if (!known) return read2;
          const bank = { id: known.id, name: bankName(known) };
          if (vr) {
            const { layout: _, ...file } = read2.file;
            return { ...read2, file: { ...file, bank } };
          }
          return { ...read2, file: { ...read2.file, bank } };
        }
        return statesNothing({ format: "csv", transactions: [], needsLayout: analyseCsvTable(table, options, inBookingOrder).guess });
      }
      case "unknown":
        return unknownFormat(detected.reason);
    }
  }
  function unknownFormat(reason) {
    const messages = {
      empty: "The file is empty.",
      zip: "This is a ZIP archive; open it and import the files inside.",
      xml: "This XML file is not a CAMT bank statement (camt.052, .053 or .054).",
      noTable: "No table with a header row and dates was found in this file."
    };
    const code = reason === "xml" ? "camt" : reason;
    throw new BankFileError(code, messages[reason]);
  }

  // src/engine/readers/readings.ts
  var MAX_READINGS = 4;
  var ORDER = [
    "dateFormat",
    "debitCredit",
    "amount",
    "sign",
    "invertSign",
    "counterpartyText",
    "counterparty",
    "valueDate"
  ];
  var OTHER_DAY_ORDER = { "DD/MM/YYYY": "MM/DD/YYYY", "MM/DD/YYYY": "DD/MM/YYYY" };
  function usedColumns(layout2) {
    return new Set(Object.values(layout2.columns).flat().filter((i2) => typeof i2 === "number"));
  }
  function withColumns(layout2, change) {
    const columns = { ...layout2.columns, ...change };
    for (const key of Object.keys(columns)) if (columns[key] === void 0) delete columns[key];
    return { ...layout2, columns };
  }
  function alternatives(guess, columns, guessed, options, labelsOnly = false) {
    const layout2 = guess.layout, c = layout2.columns;
    const unsure = new Set(guess.unsure);
    const used = usedColumns(layout2);
    const freeText = columns.filter((col) => col.kind === "text" && !used.has(col.index));
    const out = [];
    const offer = (reason, changed, doubted) => out.push({ layout: changed, reason, doubted });
    const otherOrder = OTHER_DAY_ORDER[layout2.dateFormat];
    if (otherOrder) offer("dateFormat", { ...layout2, dateFormat: otherOrder }, unsure.has("dateFormat"));
    if (c.debit !== void 0 && c.credit !== void 0 && (unsure.has("amount") || labelsOnly)) {
      offer("debitCredit", withColumns(layout2, { debit: c.credit, credit: c.debit }), true);
    }
    if (c.amount !== void 0 && unsure.has("amount")) {
      for (const col of columns.filter((col2) => col2.kind === "amount" && !used.has(col2.index))) {
        offer("amount", withColumns(layout2, { amount: col.index }), true);
      }
    }
    if (c.amount !== void 0 && c.sign === void 0) {
      const amounts = (j) => columns[j].values.map((v) => options ? readMonetaryCell(v, layout2.numberFormat).amount : parseAmountStrict(v, layout2.numberFormat));
      for (const col of columns.filter((col2) => col2.kind === "amount" && !used.has(col2.index))) {
        if (!complementary(amounts(c.amount), amounts(col.index))) continue;
        const [left, right] = [c.amount, col.index].sort((a, b) => a - b);
        const minus = (j) => amounts(j).filter((v) => v !== null && !/^-?0\.0+$/.test(v)).every((v) => v.startsWith("-"));
        const [debit, credit] = minus(right) && !minus(left) ? [right, left] : [left, right];
        const pair = { amount: void 0, debit, credit };
        offer("debitCredit", withColumns(layout2, pair), true);
        offer("debitCredit", withColumns(layout2, { ...pair, debit: credit, credit: debit }), true);
      }
    }
    if (c.amount !== void 0 && c.sign === void 0) {
      for (const col of columns.filter((col2) => col2.index !== c.date && col2.index !== c.amount)) {
        if (hasBothMarks(col.values)) offer("sign", withColumns(layout2, { sign: col.index }), unsure.has("sign"));
      }
      if (options || !balanceFitsDirection(layout2, guessed, guessed.map((t) => ({ amount: t.balance ?? null })))) {
        offer("invertSign", { ...layout2, invertSign: true }, unsure.has("sign"));
      }
    }
    const party = c.counterparty, text2 = c.text;
    const unsureText = unsure.has("text") || unsure.has("counterparty");
    if (party?.length && text2?.length) offer("counterpartyText", withColumns(layout2, { counterparty: text2, text: party }), unsureText);
    else if (text2?.length) {
      const longest = [...freeText].sort((a, b) => average(b) - average(a))[0];
      offer("counterpartyText", withColumns(layout2, { counterparty: text2, text: longest ? [longest.index] : void 0 }), unsureText);
      if (longest) offer("counterparty", withColumns(layout2, { counterparty: [longest.index] }), unsureText);
    } else if (party?.length) offer("counterpartyText", withColumns(layout2, { counterparty: void 0, text: party }), unsureText);
    if (c.valueDate !== void 0) offer("valueDate", withColumns(layout2, { date: c.valueDate, valueDate: c.date }), unsure.has("date"));
    const rank = (x2) => (x2.doubted ? 0 : ORDER.length) + ORDER.indexOf(x2.reason);
    return out.map((x2, i2) => ({ x: x2, i: i2 })).sort((a, b) => rank(a.x) - rank(b.x) || a.i - b.i).map(({ x: x2 }) => x2);
  }
  function balanceFitsDirection(layout2, payments, balances2) {
    return layout2.columns.balance !== void 0 && balanceFits(payments.map((t) => t.amount), balances2) >= 0.8;
  }
  var average = (col) => col.values.reduce((n, v) => n + v.length, 0) / Math.max(col.values.length, 1);
  var shown = (preview) => JSON.stringify(preview.map((t) => [t.bookingDate.slice(0, 10), t.counterparty ?? "", t.description, t.amount]));
  function offerReadings(candidates, options, inBookingOrder = false) {
    const most = Math.max(0, ...candidates.map(({ file }) => file.transactions.length));
    const offered2 = [];
    const seen = /* @__PURE__ */ new Set();
    for (const { layout: layout2, reason, file, currencyChoice } of candidates) {
      if (!file.transactions.length || !currencyChoice && reason !== "numberFormat" && (file.transactions.length < most || offered2.length >= MAX_READINGS)) continue;
      const presentation = previewOf2(file, inBookingOrder);
      const key = options ? JSON.stringify([layout2.columns.currency ?? null, layout2.currencyByAmount, currencyChoice ? layout2.columns.amount : null, file.transactions.map((t) => [t.bookingDate, t.counterparty, t.description, t.amount, t.currency, t.currencyEvidence])]) : shown(presentation.preview);
      if (seen.has(key)) continue;
      seen.add(key);
      offered2.push({ layout: layout2, reason, ...presentation });
    }
    return offered2;
  }
  function readingsWithoutOptions(text2, savedLayouts) {
    const clean2 = text2.replace(/^\uFEFF/, "");
    const detected = detectBankFile(clean2, savedLayouts);
    if (detected.format !== "csv") return [];
    if (detected.layout) {
      if (!detected.dateAmbiguous) return [];
      const rows2 = checkedCsvRows(clean2, detected.separator);
      const first = dateConfirmation(rows2, detected.headerRow, detected.layout).layout;
      return [first, { ...first, dateFormat: OTHER_DAY_ORDER[first.dateFormat] }].map((layout2, i2) => ({
        layout: layout2,
        reason: i2 === 0 ? null : "dateFormat",
        preview: readTable(rows2, detected.headerRow, layout2).transactions.slice(0, PREVIEW_PAYMENTS)
      }));
    }
    const { guess, columns, rows, payments } = analyseCsv(clean2);
    if (!guess.layout) return [];
    const candidates = [{ layout: guess.layout, reason: null, file: { format: "csv", transactions: payments } }];
    for (const { layout: layout2, reason } of alternatives({ ...guess, layout: guess.layout }, columns, payments)) {
      const start = findTable(rows, layout2);
      if (start === null) continue;
      try {
        candidates.push({ layout: layout2, reason, file: readTable(rows, start, layout2) });
      } catch (error) {
        if (!(error instanceof BankFileError)) throw error;
      }
    }
    return offerReadings(candidates);
  }
  function readingsWithOptions(text2, savedLayouts, options, inBookingOrder = false) {
    const { detected, table, bindings: profileBindings } = locateBankTable(text2, savedLayouts, options);
    if (detected.format !== "csv" || !table) return [];
    const { rows } = table;
    const evaluated = /* @__PURE__ */ new Map();
    const read2 = (layout2, map) => {
      const key = JSON.stringify(layout2);
      if (!evaluated.has(key)) {
        const start2 = findTable(rows, layout2, options);
        let reading2;
        if (start2 !== null) {
          try {
            reading2 = readCandidate(() => readTableEvidence(rows, start2, layout2, options, map), options);
          } catch (error) {
            if (!(error instanceof BankFileError)) throw error;
          }
        }
        evaluated.set(key, reading2);
      }
      return evaluated.get(key);
    };
    const start = detected.headerRow;
    const bind = (layout2, confirmed = false) => layoutCurrencyMap(rows, start, layout2, options, confirmed);
    const make = (layout2, reason, map) => currencyCandidates(layout2, map).flatMap((candidate, i2) => {
      const reading2 = read2(candidate.layout, candidate.map);
      if (!reading2) return [];
      if (reason === "invertSign") {
        const original = read2({ ...candidate.layout, invertSign: false }, candidate.map);
        if (original && balanceFitsDirection(candidate.layout, original.file.transactions, original.balancesForInference())) return [];
      }
      const main = {
        layout: candidate.layout,
        reason: i2 > 0 && reason === null ? "currency" : reason,
        file: reading2.file,
        currencyChoice: map.unsure
      };
      if (!reading2.numberAmbiguous) return [main];
      main.layout = { ...main.layout, commaGrouping: "currency" };
      if (reason !== null && reason !== "currency") return [main];
      const otherFormat = candidate.layout.numberFormat === "de" ? "en" : "de";
      for (const choice of [
        { numberFormat: otherFormat, commaGrouping: "format" },
        { numberFormat: candidate.layout.numberFormat, commaGrouping: "decimal" }
      ]) {
        const alternative = {
          ...candidate.layout,
          ...choice,
          idNumberFormat: candidate.layout.idNumberFormat ?? candidate.layout.numberFormat
        };
        const other = read2(alternative, candidate.map);
        if (other?.file.transactions.length !== reading2.file.transactions.length || other.file.transactions.every((row, i3) => row.amount === reading2.file.transactions[i3].amount)) continue;
        return [main, { layout: alternative, reason: "numberFormat", file: other.file, currencyChoice: map.unsure }];
      }
      return [main];
    });
    if (detected.layout) {
      const map = profileBindings ?? bind(detected.layout, !detected.profile);
      const layout2 = detected.profile && detected.layout.profile === "volksbank" && start === 0 ? { ...detected.layout, idStyle: "vrbank" } : detected.layout;
      const otherDate = detected.dateAmbiguous && OTHER_DAY_ORDER[layout2.dateFormat];
      const candidates = make(layout2, null, map);
      if (!map.unsure && !detected.dateAmbiguous && !candidates.some(({ layout: layout3 }) => layout3.commaGrouping !== detected.layout?.commaGrouping)) return [];
      if (otherDate) {
        const other = { ...layout2, dateFormat: otherDate };
        candidates.push(...make(other, "dateFormat", map));
      }
      return offerReadings(candidates, options, inBookingOrder);
    }
    const { guess, columns, payments, reading, bindings, unbound, labelsOnly } = analyseCsvTable(table, options);
    if (!guess.layout || !reading || !bindings || !unbound) return [];
    const primary = guess.layout;
    evaluated.set(JSON.stringify(primary), reading);
    const primaryReadings = make(unbound, null, bindings);
    const amountChanges = columns.filter((col) => col.kind === "amount" && !usedColumns(primary).has(col.index)).map((col) => withColumns(unbound, { amount: col.index, debit: void 0, credit: void 0 })).flatMap((layout2) => {
      const bound = bind(layout2);
      return bound.scopedColumns.has(layout2.columns.amount) ? make(layout2, "amount", bound) : [];
    });
    const extra = alternatives({ ...guess, layout: unbound }, columns, payments, options, labelsOnly).flatMap(({ layout: layout2, reason }) => make(layout2, reason, bind(layout2)));
    return offerReadings(
      [...primaryReadings, ...amountChanges, ...extra],
      options,
      inBookingOrder
    );
  }
  function readingsOfUnknownFile(bytes, savedLayouts = [], options) {
    const checked4 = readerOptions(options);
    let input;
    try {
      input = bankTableInput(bytes, savedLayouts, checked4);
    } catch (error) {
      if (error instanceof BankFileError) return [];
      throw error;
    }
    return checked4 ? readingsWithOptions(input.text, savedLayouts, checked4, input.inBookingOrder) : readingsWithoutOptions(input.text, savedLayouts);
  }

  // src/engine/sorting/shop-words.ts
  var umlauts = { \u00E4: "ae", \u00F6: "oe", \u00FC: "ue", \u00DF: "ss" };
  var bareVowels = { \u00E4: "a", \u00F6: "o", \u00FC: "u", \u00DF: "ss" };
  function words(text2, letters) {
    const plain2 = text2.normalize("NFC").toLowerCase().replace(/[äöüß]/gu, (c) => letters[c]).normalize("NFD").replace(/\p{M}+/gu, "").replace(/ø/gu, "o").replace(/['’‘`´]/gu, "");
    return plain2.match(/[\p{L}\p{N}]+|[&+]/gu) ?? [];
  }
  function shopWords(text2) {
    return words(text2, umlauts);
  }
  function withoutShopReferences(text2) {
    return text2.replace(/\b(?:eref|mref|cred|kref|iban|bic|mandatsreferenz|mandatsref|gläubiger-id|glaeubiger-id|kundenreferenz)\s*[:+]\s*\S+/giu, " ");
  }
  var foodEndings = ["backstube", "baeckerei", "cafe", "hofladen", "imbiss", "restaurant"];
  function foodBusinessWord(word) {
    return foodEndings.find((ending) => word.length >= ending.length + 2 && word.endsWith(ending)) ?? null;
  }
  function businessWord(word) {
    if (/^grill(?:huette|hutte|haus|stube|imbiss|restaurant)$/u.test(word)) return "grill";
    if (/^kaffee(?:kontor|contor|haus|stube|bar|roesterei|rosterei)$/u.test(word)) return "cafe";
    if (/^(?:haar(?:werkstatt|studio|atelier|design)|hair(?:design|studio|styling|style|stylist))$/u.test(word)) return "friseur";
    if (/^lebensmittel(?:markt|laden|handel|geschaeft)$/u.test(word)) return "lebensmittel";
    if (/^(?:baumkuchenhaus|pralinenhaus|tortenatelier|konditorstube)$/u.test(word)) return "konditorei";
    return foodBusinessWord(word);
  }
  var tradeCutoffs = /* @__PURE__ */ new Map([
    ["baeckere", "baeckerei"],
    ["blumenlad", "blumenladen"],
    ["blumenlade", "blumenladen"],
    ["buchhandl", "buchhandlung"],
    ["buchhandlu", "buchhandlung"],
    ["buchhandlun", "buchhandlung"],
    ["fahrschu", "fahrschule"],
    ["fahrschul", "fahrschule"],
    ["hairst", "hairstyle"],
    ["hairsty", "hairstyle"],
    ["hairstyl", "hairstyle"],
    ["konditore", "konditorei"],
    ["lebensmit", "lebensmittel"],
    ["lebensmitt", "lebensmittel"],
    ["lebensmitte", "lebensmittel"],
    ["physiotherap", "physiotherapie"],
    ["physiotherapi", "physiotherapie"]
  ]);
  function businessFieldWords(text2) {
    const cleaned2 = withoutShopReferences(text2.trimEnd());
    const words2 = shopWords(cleaned2);
    const tail = words2.at(-1);
    if (cleaned2.endsWith(" ") || !tail || !/[\p{L}.…]\s*$/u.test(text2)) return words2;
    const completed = tradeCutoffs.get(tail);
    if (completed) words2[words2.length - 1] = completed;
    return words2;
  }
  function shopSpellings(name, otherWords2 = /* @__PURE__ */ new Set()) {
    const spellings = [shopWords(name).join(" ")];
    if (/['’‘`´]/u.test(name)) spellings.push(shopWords(name.replace(/['’‘`´]/gu, " ")).join(" "));
    if (/[äöü]/iu.test(name)) {
      const plain2 = words(name, bareVowels).join(" ");
      if (!otherWords2.has(plain2)) spellings.push(plain2);
      const blanks = shopWords(name.replace(/[äöü]/giu, " ")).join(" ");
      if (!otherWords2.has(plain2) && blanks.replace(/[^a-z]/gu, "").length >= 5) spellings.push(blanks);
    }
    return [...new Set(spellings)].filter(Boolean);
  }

  // src/engine/categories.ts
  var groups = [
    ["Everyday", "spend", [
      ["groceries", "Groceries", "Lebensmittel"],
      ["drugstore", "Drugstore", "Drogerie"],
      ["eating-out", "Eating out", "Essen gehen"],
      ["coffee-snacks", "Coffee & snacks", "Kaffee & Snacks"]
    ]],
    ["Home", "spend", [
      ["rent", "Rent", "Miete"],
      ["utilities", "Utilities", "Nebenkosten"],
      ["internet-phone", "Internet & phone", "Internet & Handy"],
      ["household", "Household", "Haushalt"],
      ["pets", "Pets", "Haustiere"]
    ]],
    ["Getting around", "spend", [
      ["bus-train", "Bus & train", "Bus & Bahn"],
      ["car-fuel", "Car & fuel", "Auto & Tanken"],
      ["taxi-sharing", "Taxi & sharing", "Taxi & Sharing"],
      ["travel", "Travel", "Reisen"]
    ]],
    ["Health & care", "spend", [
      ["health", "Health", "Gesundheit"],
      ["sports-fitness", "Sports & fitness", "Sport & Fitness"],
      ["personal-care", "Personal care", "K\xF6rperpflege"]
    ]],
    ["Free time", "spend", [
      ["going-out", "Going out", "Ausgehen"],
      ["entertainment", "Entertainment", "Unterhaltung"],
      ["hobbies", "Hobbies", "Hobbys"],
      ["subscriptions", "Subscriptions", "Abos"]
    ]],
    ["Shopping", "spend", [
      ["clothes", "Clothes", "Kleidung"],
      ["electronics", "Electronics", "Elektronik"],
      ["shopping", "Shopping", "Shopping"],
      ["gifts", "Gifts", "Geschenke"]
    ]],
    ["Study & work", "spend", [["education", "Education", "Bildung"], ["work", "Work", "Arbeit"]]],
    // "cash" holds the withdrawals: "Cash withdrawals" / "Abhebungen".
    ["Money", "spend", [
      ["insurance", "Insurance", "Versicherungen"],
      ["taxes", "Taxes", "Steuern"],
      ["fees", "Fees", "Geb\xFChren"],
      ["memberships", "Memberships", "Mitgliedschaften"],
      ["donations", "Donations", "Spenden"],
      ["cash", "Cash withdrawals", "Abhebungen"],
      ["friends", "Friends", "Freunde"]
    ]],
    ["Money", "transfer", [["savings-investing", "Savings & investing", "Sparen & Anlegen"]]],
    ["Income", "income", [
      ["salary", "Salary & side jobs", "Gehalt & Nebenjob"],
      ["bafoeg-scholarships", "BAf\xF6G & scholarships", "BAf\xF6G & Stipendium"],
      ["parents-family", "Parents & family", "Eltern & Familie"],
      ["kindergeld", "Kindergeld", "Kindergeld"],
      ["selling-things", "Selling things", "Verk\xE4ufe"],
      ["interest-dividends", "Interest & dividends", "Zinsen & Dividenden"],
      ["other-income", "Other income", "Sonstige Einnahmen"]
    ]],
    ["Other", "spend", [["other", "Other", "Sonstiges"]]]
  ];
  var DEFAULT_CATEGORIES = groups.flatMap(([group, kind, entries]) => entries.map(([id, en, de]) => ({ id, name: { en, de }, group, kind })));
  var BUILT_IN_CATEGORIES = [
    { id: "own-transfers", name: { en: "Own transfers", de: "Eigene Umbuchungen" }, group: "Built in", kind: "transfer" },
    { id: "not-sorted", name: { en: "Not sorted", de: "Nicht sortiert" }, group: "Built in", kind: "spend" }
  ];
  var CATEGORY_LOOK = {
    "groceries": { icon: "ShoppingCart", color: "#349D62" },
    "drugstore": { icon: "SprayCan", color: "#9CB485" },
    "eating-out": { icon: "Utensils", color: "#F1B77E" },
    "coffee-snacks": { icon: "Coffee", color: "#CAAD71" },
    "rent": { icon: "House", color: "#A9C4FC" },
    "utilities": { icon: "Zap", color: "#B0B246" },
    "internet-phone": { icon: "Smartphone", color: "#2196A7" },
    "household": { icon: "Sofa", color: "#9D96D0" },
    "pets": { icon: "PawPrint", color: "#D6749C" },
    "bus-train": { icon: "TrainFront", color: "#9372C8" },
    "car-fuel": { icon: "Fuel", color: "#CA723C" },
    "taxi-sharing": { icon: "CarTaxiFront", color: "#40C5D9" },
    "travel": { icon: "Plane", color: "#37AAE3" },
    "health": { icon: "Pill", color: "#D5848A" },
    "sports-fitness": { icon: "Dumbbell", color: "#E9ADE3" },
    "personal-care": { icon: "Scissors", color: "#D99256" },
    "going-out": { icon: "Beer", color: "#C19D74" },
    "entertainment": { icon: "Ticket", color: "#A87DC7" },
    "hobbies": { icon: "Palette", color: "#74B3A2" },
    "subscriptions": { icon: "Tv", color: "#D07EBE" },
    "clothes": { icon: "Shirt", color: "#EB9DBB" },
    "electronics": { icon: "Laptop", color: "#D67069" },
    "shopping": { icon: "ShoppingBag", color: "#A37693" },
    "gifts": { icon: "Gift", color: "#B88FE6" },
    "education": { icon: "GraduationCap", color: "#9D9E42" },
    "work": { icon: "Briefcase", color: "#A86AB6" },
    "insurance": { icon: "Shield", color: "#6880D4" },
    "taxes": { icon: "Receipt", color: "#9283DC" },
    "fees": { icon: "Landmark", color: "#BFABE6" },
    "memberships": { icon: "Handshake", color: "#C46183" },
    "donations": { icon: "HandHeart", color: "#5ACA94" },
    "cash": { icon: "Banknote", color: "#9BD69C" },
    "friends": { icon: "Users", color: "#4EBDF7" },
    "savings-investing": { icon: "TrendingUp", color: "#04C5B5" },
    "salary": { icon: "Wallet", color: "#4DA399" },
    "bafoeg-scholarships": { icon: "BookOpen", color: "#F0A8A7" },
    "parents-family": { icon: "HeartHandshake", color: "#69CEE6" },
    "kindergeld": { icon: "Baby", color: "#99A9D8" },
    "selling-things": { icon: "Package", color: "#C0727E" },
    "interest-dividends": { icon: "Percent", color: "#3B93D5" },
    "other-income": { icon: "Coins", color: "#94C5A4" },
    "other": { icon: "Ellipsis", color: "#9A9FA6" },
    "own-transfers": { icon: "Repeat", color: "#B8BEC7" },
    "not-sorted": { icon: "CircleHelp", color: "#767B80" }
  };
  var CUSTOM_CATEGORY_LOOK = { icon: "Tag", color: "#9A9FA6" };
  var categoryLook = (id) => CATEGORY_LOOK[id] ?? CUSTOM_CATEGORY_LOOK;

  // src/engine/sorting/towns.ts
  var SHOP_TOWNS = [
    "augsburg",
    "berlin",
    "bonn",
    "bremen",
    "dortmund",
    "dresden",
    "d\xFCsseldorf",
    "essen",
    "frankfurt",
    "frankfurt am main",
    "hamburg",
    "hannover",
    "heidelberg",
    "karlsruhe",
    "k\xF6ln",
    "leipzig",
    "mannheim",
    "m\xFCnchen",
    "n\xFCrnberg",
    "stuttgart"
  ];
  function townMatches(printed, town, cutoff = false) {
    const actual = shopWords(printed).join(" ");
    const normal = shopWords(town).join(" ");
    if (!actual || !normal) return false;
    const variants = [
      normal,
      normal.replace(/ae|oe|ue/gu, (pair) => pair[0]),
      normal.replace(/ae|oe|ue/gu, " ").replace(/\s+/gu, " ").trim()
    ];
    return variants.some((variant) => actual === variant || cutoff && actual.replaceAll(" ", "").length >= 7 && variant.startsWith(actual) && variant.length - actual.length <= 2);
  }

  // src/engine/sorting/services.ts
  var SERVICES = [
    { prefixes: ["paypal"], receipt: ["paypal"] },
    // SPC is a SumUp descriptor.
    { prefixes: ["sumup", "spc"], receipt: ["sumup"] },
    { prefixes: ["sq"], receipt: ["sq"] },
    // Square
    { prefixes: ["iz", "izettle", "zettle"], receipt: ["zettle", "izettle"] },
    { prefixes: ["stripe"], receipt: ["stripe"] },
    { prefixes: ["adyen"], receipt: ["adyen"] },
    { prefixes: ["klarna"], receipt: ["klarna"] },
    { prefixes: ["nexi"], receipt: ["nexi"] },
    { prefixes: ["worldline"], receipt: ["worldline"] },
    ...[
      "concardis",
      "payone",
      "elavon",
      "telecash",
      "ingenico",
      "mollie",
      "ccv",
      "unzer",
      "computop",
      "fiserv",
      "vr payment",
      "global payments",
      "first data",
      "viva wallet",
      "apple pay",
      "google pay"
    ].map((name) => ({ receipt: [name] }))
  ];
  var SERVICE_PREFIXES = SERVICES.flatMap((service) => service.prefixes ?? []);
  var RECEIPT_SERVICE_WORDS = SERVICES.flatMap((service) => service.receipt ?? []).map((name) => name.split(" "));
  var SERVICE_NAMES = new Set(SERVICES.flatMap((service) => [...service.prefixes ?? [], ...service.receipt ?? []]));
  var SHORT_NAMES = /* @__PURE__ */ new Set(["sq", "iz", "spc"]);
  var SERVICE_FULL_NAMES = [...SERVICE_NAMES].filter((name) => !SHORT_NAMES.has(name));
  var SERVICE_COMPANY_WORDS = [
    "publ",
    "et",
    "cie",
    "s c a",
    "sca",
    "spa",
    "sa",
    "bv",
    "nv",
    "srl",
    // legal forms
    "bank",
    "payment",
    "payments",
    "financial",
    "services",
    "technology",
    "e com",
    "ecom",
    "by",
    "eu",
    "europe",
    "uk",
    "germany",
    "german",
    "deutschland",
    "branch",
    "niederlassung"
  ];
  function serviceAlternatives(names2) {
    return [...new Set(names2)].sort((a, b) => b.length - a.length || (a < b ? -1 : 1)).map((name) => name.split(" ").join(String.raw`\s+`)).join("|");
  }

  // src/engine/sorting/merchant.ts
  var townSpellings = new Set(SHOP_TOWNS.flatMap((town) => [town, shopWords(town).join(" ")]));
  var citySuffix = new RegExp(String.raw`[\s,/*-]+(?:${[...townSpellings].join("|")})(?:\s+(?:de|deu|deutschland))?\s*$`, "u");
  function payeeText(payment) {
    return (payment.counterparty?.trim() || payment.description || payment.bookingText || "").toLowerCase().normalize("NFC");
  }
  function cardMerchant(text2) {
    const head = text2.toLowerCase().normalize("NFC").trim().match(
      /^(.+?)\s+[a-z]{3}\s+(?:\d{1,3}(?:\.\d{3})+|\d+),\d{2}\s+(?:(?:kurs\s*:?\s*\d|\d{1,3},\d{2}\s*%\s*auslandsums)[^\r\n]*?)?umsatz vom\s+\d{2}\.\d{2}\.\d{4}(?:\s+.*)?$/u
    )?.[1];
    if (!head) return null;
    const parts = head.match(/^(.+?)\s{2,}[a-z]{3}\s+(.+)$/u) ?? head.match(/^(.+)\s+[a-z]{3}\s+(\S+)$/u);
    return parts ? { merchant: parts[1].trim(), town: parts[2].trim() } : null;
  }
  var BOOKING_TYPE = /^(?:(?:sepa[ -])?(?:basis[ -]?)?lastschrift|kartenzahlung|debitkartenzahlung|kaufumsatz|sepa überweisung)\s*[:/-]?\s*/u;
  var SHOP_PROCESSOR_PREFIX = new RegExp(String.raw`^(?:${serviceAlternatives(SERVICE_PREFIXES)})\s*[*_]\s*`, "iu");
  function sortingPayee(payment) {
    return payment.counterparty?.trim() || (payment.description || payment.bookingText || "").match(
      /^\s*empfänger:\s*(\S[^\r\n]*?)\s+kto\/iban:\s*[a-z]{2}\d{2}[a-z0-9]+\s+buchungstext:/iu
    )?.[1] || payeeText(payment);
  }
  function merchantKey(payment) {
    let text2 = payeeText(payment);
    text2 = cardMerchant(text2)?.merchant ?? text2;
    const processor = /^paypal(?:\s|$|\()/u;
    if (processor.test(text2)) {
      const details = (payment.description ?? payment.bookingText ?? "").toLowerCase().normalize("NFC");
      const seller = text2.match(/ihr einkauf bei\s+(.+?)(?:\.\s|$)/u)?.[1] ?? details.match(/ihr einkauf bei\s+(.+?)(?:\.\s|$)/u)?.[1] ?? text2.match(/^paypal\s*\*\s*(.+)/u)?.[1] ?? details.match(/^paypal\s*\*\s*(.+)/u)?.[1];
      if (!seller) return "";
      text2 = seller;
    }
    text2 = text2.replace(/^paypal\s*\*\s*/u, "");
    text2 = text2.replace(BOOKING_TYPE, "");
    text2 = text2.split(/\b(?:eref|mref|cred|iban|bic|mandatsreferenz|gläubiger-id|glaeubiger-id|kundenreferenz)\s*[:+]/u)[0];
    text2 = text2.replace(/\b(?:karte(?:nnr|nnummer)?|karten-nr|card(?: number)?|terminal|beleg|trace|folge-nr)\.?\s*[:#-]?\s*[\d*x.-]+/gu, " ");
    text2 = text2.replace(/\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}[./-]\d{1,2}[./-]\d{2,4}\b|\b\d{1,2}:\d{2}(?::\d{2})?\b/gu, " ");
    text2 = text2.replace(/\b(?:filiale|fil\.?|markt-nr\.?|branch)\s*[:#-]?\s*\d+\b/gu, " ");
    text2 = text2.replace(/\d{5,}|\b\d{3,}\b|\bx{2,}\d*\b|\*{2,}\d*/gu, " ");
    text2 = text2.replace(/^((?:rewe(?:\s+markt)?|dm(?:-drogerie\s*markt)?))\s+\d+\b/u, "$1 ");
    text2 = text2.replace(/\bsagt\s+danke\b|\bdankt\b/gu, " ");
    text2 = text2.replace(/\bgmbh\s*(?:&|\+|und)\s*co\.?\s*kg\b/gu, " ");
    text2 = text2.replace(/\b(?:gmbh|aktiengesellschaft|ag|se|kg|ohg)\b|\be\s*\.\s*k\b\s*\.?/gu, " ");
    text2 = text2.replace(/\b(?:und\s+)?co\b/gu, " ").replace(/&/gu, " ");
    text2 = text2.replace(/[\/;,|]+/gu, " ").replace(/\s+/gu, " ").replace(/[\s.*#-]+$/gu, "").trim();
    text2 = text2.replace(citySuffix, "").replace(/[\s.*#-]+$/gu, "").trim();
    return text2;
  }

  // src/engine/sorting/payment-purpose.ts
  function paymentPurpose(payment) {
    const words2 = shopWords(withoutShopReferences([payment.counterparty, payment.description, payment.bookingText].filter(Boolean).join(" ")));
    const has2 = (...names2) => names2.some((name) => words2.includes(name));
    const amount2 = payment.amount;
    if (typeof amount2 === "number" && Number.isFinite(amount2) && amount2 < 0) {
      if (has2("kantine", "betriebskantine", "mensa")) return "eating-out";
      const purpose = shopWords(withoutShopReferences(payment.description || payment.bookingText || "")).join(" ");
      if (has2("brot") && has2("einkauf") && !purpose.includes("ihr einkauf bei")) return "groceries";
      if ((has2("wolt") || ` ${words2.join(" ")} `.includes(" uber eats ")) && has2("apotheke")) return "health";
    }
    if (typeof amount2 === "number" && Number.isFinite(amount2) && amount2 > 0 && has2("vinted", "kleiderkreisel", "ebay", "kleinanzeigen", "momox", "wirkaufens", "zoxs", "rebuy") && has2("auszahlung", "verkauf", "verkaufserloes", "verkaufserloese") && !has2("erstattung", "rueckerstattung", "rueckzahlung", "rueckgabe", "rueckabwicklung", "retoure", "refund", "stornierung", "storniert")) {
      return "selling-things";
    }
    return null;
  }
  function associationPurpose(payment) {
    if (!(typeof payment.amount === "number" && Number.isFinite(payment.amount) && payment.amount < 0)) return null;
    const payee = withoutShopReferences(payment.counterparty?.trim() || payment.description || payment.bookingText || "");
    return /\be\s*\.\s*v\.?(?=[^.\p{L}\p{N}]|$)/iu.test(payee) || /(?:^| )eingetragener verein(?: |$)/u.test(shopWords(payee).join(" ")) ? "memberships" : null;
  }
  var nonVenueBarWords = new Set(`abhebung association auszahlung beauty beratung betrag bez bezahlen bezahlt brow brows cash chocolate
  code codes coffee consulting de deu druck einzahlung equipment erstattung espresso eur geld gezahlt juice
  kaffee lash lashes nail nails pressure protein rechnung riegel rueckzahlung saft salad salat schoko
  schokolade smoothie snack snacks sushi technik zahlen zahlung zubehoer`.split(/\s+/u));
  function cardVenuePurpose(payment) {
    if (!(typeof payment.amount === "number" && Number.isFinite(payment.amount) && payment.amount < 0)) return null;
    const raw = sortingPayee(payment).toLowerCase().normalize("NFC").replace(BOOKING_TYPE, "");
    const card = cardMerchant(raw);
    if (!card && !SHOP_PROCESSOR_PREFIX.test(raw)) return null;
    const merchant = (card?.merchant ?? raw).replace(SHOP_PROCESSOR_PREFIX, "");
    const words2 = shopWords(merchantKey({ counterparty: merchant }));
    if (!words2.includes("bar")) return null;
    if (words2.some((word) => nonVenueBarWords.has(word))) return null;
    return words2.some((word) => word !== "bar" && /^\p{L}{3,}$/u.test(word)) ? "going-out" : null;
  }

  // src/engine/sorting/scope.ts
  function inEnglishScope(payment) {
    return payment.homeAtImport === "GBP" || payment.homeAtImport === "USD";
  }

  // src/engine/sorting/shop-matcher.ts
  function byPriority([, names2, , priorities]) {
    if (!priorities) return names2;
    return names2.map((name, i2) => ({ name, rank: priorities[i2] })).sort((a, b) => a.rank - b.rank).map(({ name }) => name);
  }
  var NOT_A_SHOP = "not a shop";
  var moneyOf = (amount2) => typeof amount2 !== "number" || !Number.isFinite(amount2) || amount2 === 0 ? null : amount2 < 0 ? "out" : "in";
  var applies = (direction, money2) => money2 === null || direction === "both" || direction === money2;
  var branchNumberOf = (most) => new RegExp(String.raw`^(.+?[^\p{L}\p{N}])\d{2,${most}}(?![\p{L}\p{N}]|[.,:]\d)`, "u");
  var branchNumber = branchNumberOf(6);
  var firstNumber = /^.+?[^\p{L}\p{N}](\d+)(?![\p{L}\p{N}]|[.,:]\d)/u;
  function shopPayment(payment) {
    const clean2 = (text2) => text2.toLowerCase().trim().replace(BOOKING_TYPE, "").replace(SHOP_PROCESSOR_PREFIX, "");
    const recipient = sortingPayee(payment);
    return {
      ...payment,
      counterparty: recipient ? clean2(recipient) : payment.counterparty,
      description: payment.description ? clean2(payment.description) : payment.description,
      bookingText: payment.bookingText ? clean2(payment.bookingText) : payment.bookingText
    };
  }
  var METADATA = /\b(?:cd|card(?: number)?|karte)\s*[:#-]?\s*(?:(?:[*x]{4}[-\t ]+){3}\d{4}|[\d*x]{4,})\b|\b\d{4}-\d{2}-\d{2}\b|\b\d{1,2}[./-]\d{1,2}(?:[./-]\d{2,4})?\b|\b\d{1,2}:\d{2}(?::\d{2})?\b/gu;
  var RUN_NUMBER = String.raw`\d+|\d{1,2}[a-z]{3}\d{0,4}`;
  var escaped = (word) => word.replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
  var hasWords = (text2) => shopWords(withoutShopReferences(text2 ?? "")).length > 0;
  function phrases(names2) {
    const index = /* @__PURE__ */ new Map();
    for (const name of names2) {
      const words2 = shopWords(name);
      if (words2.length) index.set(words2[0], [...index.get(words2[0]) ?? [], words2]);
    }
    return index;
  }
  function phrasesIn(index, words2, from2 = 0) {
    const found = [];
    for (let i2 = from2; i2 < words2.length; i2++) for (const phrase of index.get(words2[i2]) ?? []) {
      if (phrase.every((word, j) => words2[i2 + j] === word)) found.push([i2, i2 + phrase.length]);
    }
    return found;
  }
  function compileShopList(list2, options = {}) {
    const branchPattern = options.branchDigits === void 0 ? branchNumber : branchNumberOf(options.branchDigits);
    const branchDigits = options.branchDigits ?? 6;
    const rules = [];
    const handWritten = /* @__PURE__ */ new Map(), brands = /* @__PURE__ */ new Map();
    const merchants = /* @__PURE__ */ new Map();
    const seen = /* @__PURE__ */ new Set();
    const otherWords2 = new Set(list2.plainVowelWords ?? []);
    const noBranches = new Set((list2.noBranches ?? []).flatMap((name) => shopSpellings(name, otherWords2)));
    const compactOwners = /* @__PURE__ */ new Map();
    for (const [categoryId, names2] of [...list2.rules, ...list2.merchants, ...list2.brands]) for (const name of names2) {
      for (const spelling of shopSpellings(name, otherWords2)) {
        const compact = spelling.replaceAll(" ", "");
        const owners = compactOwners.get(compact) ?? /* @__PURE__ */ new Set();
        owners.add(categoryId);
        compactOwners.set(compact, owners);
      }
    }
    const add = (index, name, categoryId, rank, direction, source) => {
      const spellings = shopSpellings(name, otherWords2);
      if (source === "brand") for (const spelling of [...spellings]) {
        const compact = spelling.replaceAll(" ", "");
        if (/^[a-z]+(?: [a-z]+)+$/u.test(spelling) && compact.length >= 6 && compactOwners.get(compact)?.size === 1) {
          spellings.push(compact);
        }
      }
      for (const spelling of spellings) {
        if (seen.has(spelling)) continue;
        seen.add(spelling);
        const words2 = spelling.split(" ");
        const bucket = index.get(words2[0]) ?? [];
        bucket.push({ words: words2, categoryId, rank, direction, source });
        index.set(words2[0], bucket);
      }
    };
    for (const block of list2.rules) for (const name of byPriority(block)) {
      const [categoryId, , direction = "both"] = block;
      add(handWritten, name, categoryId, rules.length, direction, "rule");
      rules.push({ pattern: name, categoryId, source: "rule", direction });
    }
    for (const block of list2.merchants) for (const name of byPriority(block)) {
      const [categoryId, , direction = "both"] = block;
      for (const spelling of shopSpellings(name, otherWords2)) {
        if (!merchants.has(spelling)) merchants.set(spelling, { categoryId, direction, name: spelling });
      }
      rules.push({ pattern: name, categoryId, source: "merchant", direction });
    }
    const specificity = (name) => [shopWords(name).length, shopWords(name).join("").length];
    const ranked = list2.brands.flatMap(([categoryId, names2]) => names2.map((name) => ({ name, categoryId, size: specificity(name) }))).sort((a, b) => b.size[0] - a.size[0] || b.size[1] - a.size[1] || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
    for (const { name, categoryId } of ranked) {
      add(brands, name, categoryId, rules.length, "both", "brand");
      rules.push({ pattern: name, categoryId, source: "brand", direction: "both" });
    }
    const reading = options.reading;
    const withheld = new Set(options.withheld ?? []);
    const bills = phrases(reading?.billPhrases ?? []), cards2 = phrases(reading?.cardWords ?? []);
    const people = phrases(reading?.personWords ?? []);
    const moves = Object.entries(reading?.moves ?? {}).map(([categoryId, words2]) => ({ categoryId, words: phrases(words2) }));
    const movesFrom = new Set(reading?.movesFrom ?? []), shops = new Set(reading?.shopCategories ?? []);
    const personCategories = new Set(reading?.personCategories ?? []);
    const qualifierStarts = new Set([bills, cards2, people, ...moves.map((move) => move.words)].flatMap((index) => [...index.keys()]));
    const qualifierAliases = new Map(Object.entries(reading?.qualifierAliases ?? {}));
    const qualifierIdentity = (name) => {
      const alias = qualifierAliases.get(name) ?? name;
      const compact = alias.replaceAll(" ", "");
      return compactOwners.get(compact)?.size === 1 ? compact : alias;
    };
    const prefixes = (reading?.purchasePrefixes ?? []).map((phrase) => shopWords(phrase).map(escaped).join("[^\\p{L}\\p{N}]+")).sort((a, b) => b.length - a.length);
    const runStep = new RegExp(String.raw`^(?:${[...prefixes, RUN_NUMBER].join("|")})(?![\p{L}\p{N}])[^\p{L}\p{N}*_&+]*`, "u");
    const processors = reading?.processors.length ? new RegExp(String.raw`^(?:${reading.processors.map(escaped).join("|")})\s*[*_]\s*`, "u") : null;
    function fromMerchant(text2) {
      let rest = text2.toLowerCase().normalize("NFC").trim().replace(BOOKING_TYPE, "");
      for (let step = rest.match(runStep); step; step = rest.match(runStep)) rest = rest.slice(step[0].length);
      const processor = rest.match(SHOP_PROCESSOR_PREFIX) ?? (processors && rest.match(processors));
      return processor ? rest.slice(processor[0].length) : rest;
    }
    function merchantStart(words2, text2) {
      const rest = shopWords(withoutShopReferences(fromMerchant(text2)));
      const start = words2.length - rest.length;
      return start >= 0 && rest.every((word, i2) => words2[start + i2] === word) ? start : 0;
    }
    function readField(text2) {
      if (!reading) return { words: businessFieldWords(text2), brandWords: shopWords(withoutShopReferences(text2)), start: 0 };
      const lower = text2.toLowerCase().normalize("NFC");
      const plain2 = lower.replace(METADATA, (found) => found.replace(/\*{4}(?=[-\t ])/gu, "").replace(/[\p{L}\p{N}]+/gu, "0"));
      const brandWords = shopWords(withoutShopReferences(plain2)), start = merchantStart(brandWords, plain2);
      if (plain2 === lower) return { words: businessFieldWords(plain2), brandWords, start };
      const written = shopWords(withoutShopReferences(lower));
      const asWritten = written.length === brandWords.length ? merchantStart(written, lower) : 0;
      return { words: businessFieldWords(plain2), brandWords, start: Math.max(asWritten, start) };
    }
    function readPayment(payment) {
      const read2 = (text2) => {
        const lower = text2.toLowerCase().normalize("NFC").trim();
        const card = cardMerchant(lower);
        const head = card?.merchant ?? lower, bare = head.replace(METADATA, " ");
        const withoutDetails = fromMerchant(bare), asWritten = bare === head ? null : fromMerchant(head).replace(METADATA, " ");
        const merchant = asWritten === null || shopWords(withoutDetails).length <= shopWords(asWritten).length ? withoutDetails : asWritten;
        return card ? `${merchant}${lower.slice(card.merchant.length)}` : merchant;
      };
      const recipient = sortingPayee({ ...payment, counterparty: hasWords(payment.counterparty) ? payment.counterparty : void 0 });
      return {
        ...payment,
        counterparty: recipient ? read2(recipient) : void 0,
        description: payment.description ? read2(payment.description) : payment.description,
        bookingText: payment.bookingText ? read2(payment.bookingText) : payment.bookingText
      };
    }
    function find(index, words2) {
      const found = [];
      for (let start = 0; start < words2.length; start++) {
        const compound = index === handWritten ? businessWord(words2[start]) : null;
        const entries = [...index.get(words2[start]) ?? [], ...compound ? index.get(compound) ?? [] : []];
        for (const entry of entries) {
          const end = start + entry.words.length;
          if (end > words2.length) continue;
          let same = true;
          for (let j = 1; j < entry.words.length && same; j++) same = words2[start + j] === entry.words[j];
          if (same) found.push({ start, end, entry });
        }
      }
      return found;
    }
    function findIn(index, first, second) {
      if (!options.fieldsApart) return find(index, [...first, ...second]);
      const shift = first.length;
      return [...find(index, first), ...find(index, second).map((m) => ({ ...m, start: m.start + shift, end: m.end + shift }))];
    }
    function contenders(found, covering, money2) {
      return found.filter((m) => applies(m.entry.direction, money2) && !covering.some((o) => o.start <= m.start && o.end >= m.end && o.end - o.start > m.end - m.start)).sort((a, b) => a.entry.rank - b.entry.rank);
    }
    const shopFound = ({ entry: { categoryId, words: words2, source, direction }, start, end }) => ({ categoryId, name: words2.join(" "), source, direction, at: [start, end] });
    function merchantOf(shop, towns) {
      if (options.longNumberNamesNoStore && longNumberFirst(shop)) return null;
      return merchants.get(shopWords(merchantKey(shop)).join(" ")) ?? branchMerchant(shop) ?? townMerchant(shop, towns);
    }
    function branchMerchant(payment) {
      const payee = payeeText(payment);
      const head = (cardMerchant(payee)?.merchant ?? payee).replace(BOOKING_TYPE, "").match(branchPattern)?.[1];
      const name = head === void 0 ? "" : shopWords(head).join(" ");
      return name && !noBranches.has(name) ? merchants.get(name) ?? null : null;
    }
    function longNumberFirst(payment) {
      const payee = payeeText(payment);
      const digits = (cardMerchant(payee)?.merchant ?? payee).replace(BOOKING_TYPE, "").match(firstNumber)?.[1];
      return digits !== void 0 && digits.length > branchDigits;
    }
    function townMerchant(payment, towns) {
      const card = cardMerchant(payeeText(payment)) ?? cardMerchant(payment.description ?? payment.bookingText ?? "");
      const name = shopWords(merchantKey(payment));
      const country = ["de", "deu", "deutschland"].includes(name.at(-1) ?? "");
      if (country) name.pop();
      const knownTowns = [...SHOP_TOWNS, ...towns, ...card ? [card.town] : []];
      const found = [];
      for (let cut = 1; cut < name.length; cut++) {
        const merchant = merchants.get(name.slice(0, cut).join(" "));
        if (!merchant) continue;
        const tail = name.slice(cut).join(" ");
        if (!knownTowns.some((town) => townMatches(tail, town, country || !!card))) continue;
        found.push(merchant);
      }
      return found.length && new Set(found.map((m) => m.categoryId)).size === 1 ? found[0] : null;
    }
    function qualified(found, name, payee, repeatedNames) {
      if (withheld.has(found.categoryId)) return null;
      const shop = shops.has(found.categoryId);
      if (!reading || !shop && !personCategories.has(found.categoryId)) return found;
      if (payee && phrasesIn(people, payee.words, payee.start).length) return null;
      const names2 = [name, ...repeatedNames()];
      const beside = (index, includePrefix = false) => names2.some(({ field: field2, span }) => phrasesIn(index, field2.words, includePrefix ? 0 : field2.start).some(([first, end]) => first < span[0] || end > span[1]));
      if (beside(people)) return null;
      if (!shop) return found;
      if (beside(bills, true) || beside(cards2)) return null;
      if (movesFrom.has(found.categoryId)) for (const move of moves) {
        if (beside(move.words)) return { ...found, categoryId: move.categoryId };
      }
      return found;
    }
    function decide(payment, towns = []) {
      const money2 = moneyOf(payment.amount);
      const details = payment.description ?? payment.bookingText ?? "";
      const payeeField = cardMerchant(payment.counterparty ?? "")?.merchant ?? payment.counterparty ?? "";
      const detailField = cardMerchant(details)?.merchant ?? details;
      const payee = readField(payeeField), detail = readField(detailField);
      const named = payee.words.length > 0;
      const otherText = reading && payment.description != null && payment.bookingText !== details ? payment.bookingText : void 0;
      const memoField = otherText ? cardMerchant(otherText)?.merchant ?? otherText : "";
      const memo = memoField ? readField(memoField) : null;
      let namesByField;
      const repeatedNames = (found, field2) => {
        const identity = qualifierIdentity(found.name);
        const repeats = [];
        for (const [other, text2] of [[payee, payeeField], [detail, detailField], [memo, memoField]]) {
          if (!other || other === field2 || !other.words.some((word) => qualifierStarts.has(word))) continue;
          namesByField ?? (namesByField = /* @__PURE__ */ new Map());
          let names2 = namesByField.get(other);
          if (!names2) {
            const matchesByName = /* @__PURE__ */ new Map();
            names2 = matchesByName;
            namesByField.set(other, matchesByName);
            const add2 = (name, span) => {
              const key = qualifierIdentity(name);
              const matches2 = matchesByName.get(key) ?? [];
              matches2.push({ field: other, span });
              matchesByName.set(key, matches2);
            };
            const rules2 = find(handWritten, other.words);
            const matches = find(brands, other.brandWords).filter((m) => m.entry.words.length > 1 || m.start === other.start);
            for (const m of [...contenders(rules2, rules2, money2), ...contenders(matches, [...rules2, ...matches], money2)]) {
              add2(m.entry.words.join(" "), [m.start, m.end]);
            }
            const merchant2 = merchantOf(readPayment({ description: text2 }), towns);
            if (merchant2 && applies(merchant2.direction, money2)) {
              add2(merchant2.name, [other.start, other.start + merchant2.name.split(" ").length]);
            }
          }
          repeats.push(...names2.get(identity) ?? []);
        }
        return repeats;
      };
      const qualify = (found, field2, span, personPayee) => {
        if (!reading) return withheld.has(found.categoryId) ? null : found;
        return qualified(found, { field: field2, span }, personPayee, () => repeatedNames(found, field2));
      };
      let setAside = false;
      const firstKept = (found) => {
        for (const m of found) {
          const inPayee = m.start < payee.words.length;
          const field2 = inPayee ? payee : detail, shift = inPayee ? 0 : payee.words.length;
          const kept = qualify(shopFound(m), field2, [m.start - shift, m.end - shift], !inPayee && named ? payee : null);
          if (kept) return kept;
          setAside = true;
        }
        return null;
      };
      const written = findIn(handWritten, payee.words, detail.words);
      const rule = firstKept(contenders(written, written, money2));
      if (rule) return rule;
      const merchant = merchantOf(reading ? readPayment(payment) : shopPayment(payment), towns);
      if (merchant) {
        const { categoryId, direction, name } = merchant;
        if (!applies(direction, money2)) return setAside ? NOT_A_SHOP : null;
        const who = named ? payee : detail, size = name.split(" ").length;
        const kept = qualify({ categoryId, name, source: "merchant", direction, at: null }, who, [who.start, who.start + size], null);
        if (kept) return kept;
        setAside = true;
      }
      const head = named ? payee.start : payee.words.length + detail.start;
      const branded = (options.fieldsApart ? findIn(brands, payee.brandWords, detail.brandWords) : find(brands, shopWords(withoutShopReferences(`${payeeField} ${detailField}`)))).filter((m) => !reading || m.entry.words.length > 1 || m.start === head);
      return firstKept(contenders(branded, [...written, ...branded], money2)) ?? (setAside ? NOT_A_SHOP : null);
    }
    const shopOnly = (decision) => decision === NOT_A_SHOP ? null : decision;
    return {
      rules,
      match: (payment, towns) => shopOnly(decide(payment, towns))?.categoryId ?? null,
      find: (payment, towns) => shopOnly(decide(payment, towns)),
      decide
    };
  }

  // src/engine/sorting/shops.de.json
  var shops_de_default = {
    about: "Aresium's built-in shop list for Germany. Generated by scripts/build-shop-list.ts from scripts/shop-list.de.ts and the name-suggestion-index (nsi); do not edit by hand. Brand data \xA9 name-suggestion-index contributors, BSD-3-Clause (licence below).",
    nsi: {
      name: "name-suggestion-index",
      version: "8.0.20260918",
      generated: "2026-09-18T19:50:18.997Z",
      url: "https://cdn.jsdelivr.net/npm/name-suggestion-index@8.0.20260918/dist/json/nsi.min.json",
      sha256: "85752fb28977082f6e631636f1e9b8f97513947f75aaf1338c47ffa87207f513",
      homepage: "https://github.com/osmlab/name-suggestion-index",
      licence: "BSD-3-Clause",
      licenceText: [
        "Copyright 2026, name-suggestion-index contributors",
        "Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:",
        "1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.",
        "2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.",
        "3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.",
        'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
      ]
    },
    rules: [
      [
        "kindergeld",
        [
          "familienkasse",
          "kindergeld"
        ],
        "in",
        [
          1,
          2
        ]
      ],
      [
        "taxes",
        [
          "finanzamt",
          "steuerverwaltung"
        ],
        "both",
        [
          1,
          2
        ]
      ],
      [
        "taxes",
        [
          "steuererstattung"
        ],
        "in",
        [
          1
        ]
      ],
      [
        "taxes",
        [
          "einkommensteuer",
          "gewerbesteuer",
          "grundsteuer",
          "hundesteuer",
          "kirchensteuer",
          "lohnsteuerhilfe",
          "lohnsteuerhilfeverein",
          "steuerberater",
          "steuerberatung",
          "steuernachzahlung",
          "steuervorauszahlung",
          "zweitwohnungssteuer",
          "zweitwohnungsteuer"
        ],
        "out",
        [
          1,
          5,
          3,
          4,
          2,
          12,
          13,
          10,
          11,
          8,
          9,
          7,
          6
        ]
      ],
      [
        "bafoeg-scholarships",
        [
          "ausbildungsf\xF6rderung",
          "bafoeg",
          "baf\xF6g",
          "begabtenf\xF6rderung",
          "daad",
          "deutschlandstipendium",
          "erasmus f\xF6rderung",
          "erasmus plus",
          "erasmus zuschuss",
          "erasmus+",
          "stipendien",
          "stipendium",
          "studienstiftung"
        ],
        "in",
        [
          5,
          2,
          1,
          8,
          9,
          6,
          13,
          11,
          12,
          10,
          4,
          3,
          7
        ]
      ],
      [
        "salary",
        [
          "arbeitsentgelt",
          "ausbildungsverg\xFCtung",
          "aushilfslohn",
          "besoldung",
          "bez\xFCge",
          "bez\xFCgestelle",
          "entgeltabrechnung",
          "gehalt",
          "gehaltsabrechnung",
          "gehaltszahlung",
          "honorar",
          "landesamt f\xFCr besoldung",
          "landesamt f\xFCr finanzen",
          "lohn",
          "lohnabrechnung",
          "lohnzahlung",
          "nettogehalt",
          "nettolohn",
          "verdienstabrechnung",
          "verg\xFCtung"
        ],
        "in",
        [
          17,
          14,
          12,
          16,
          6,
          20,
          11,
          1,
          10,
          2,
          5,
          19,
          18,
          3,
          9,
          4,
          8,
          7,
          15,
          13
        ]
      ],
      [
        "own-transfers",
        [
          "bank deposit to pp account",
          "bankgutschrift auf paypal",
          "eigenuebertrag",
          "eigen\xFCbertrag",
          "konto\xFCbertrag",
          "umbuchung",
          "von nutzer eingeleitete abbuchung"
        ],
        "both",
        [
          5,
          4,
          2,
          1,
          7,
          3,
          6
        ]
      ],
      [
        "savings-investing",
        [
          "bausparen",
          "bausparkasse",
          "bausparvertrag",
          "binance",
          "bitpanda",
          "coinbase",
          "deka investment",
          "etf",
          "festgeld",
          "finanzen.net zero",
          "flatex",
          "justtrade",
          "scalable capital",
          "smartbroker",
          "sparbuch",
          "sparkonto",
          "sparplan",
          "tagesgeld",
          "trade republic",
          "traderepublic",
          "union investment",
          "verm\xF6genswirksame leistungen",
          "wertpapierabrechnung",
          "wertpapierkauf"
        ],
        "both",
        [
          24,
          22,
          23,
          16,
          14,
          15,
          20,
          19,
          4,
          12,
          13,
          11,
          9,
          10,
          6,
          5,
          1,
          2,
          7,
          8,
          3,
          21,
          18,
          17
        ]
      ],
      [
        "interest-dividends",
        [
          "aussch\xFCttung",
          "dividende",
          "dividenden",
          "ertragsaussch\xFCttung",
          "habenzinsen",
          "zinsertrag",
          "zinsgutschrift"
        ],
        "in",
        [
          7,
          1,
          2,
          6,
          4,
          5,
          3
        ]
      ],
      [
        "selling-things",
        [
          "momox",
          "wirkaufens",
          "zoxs"
        ],
        "in",
        [
          1,
          2,
          3
        ],
        "provider"
      ],
      [
        "personal-care",
        [
          "haarschnitt"
        ],
        "out",
        [
          1
        ]
      ],
      [
        "household",
        [
          "m\xF6belkauf"
        ],
        "out",
        [
          1
        ]
      ],
      [
        "going-out",
        [
          "cocktails"
        ],
        "out",
        [
          1
        ]
      ],
      [
        "parents-family",
        [
          "taschengeld von eltern",
          "unterhalt von eltern",
          "unterst\xFCtzung von eltern",
          "unterst\xFCtzung von familie"
        ],
        "in",
        [
          3,
          2,
          1,
          4
        ]
      ],
      [
        "gifts",
        [
          "geburtstagsgeschenk",
          "geschenk",
          "hochzeitsgeschenk",
          "weihnachtsgeschenk"
        ],
        "both",
        [
          2,
          1,
          4,
          3
        ]
      ],
      [
        "other-income",
        [
          "mieteinnahme",
          "mieteinnahmen"
        ],
        "in",
        [
          1,
          2
        ]
      ],
      [
        "hobbies",
        [
          "erstattung buchkauf",
          "r\xFCckzahlung buchkauf"
        ],
        "in",
        [
          2,
          1
        ]
      ],
      [
        "work",
        [
          "arbeitsmittel",
          "b\xFCrobedarf",
          "b\xFCromaterial",
          "hosting beruflich"
        ],
        "out",
        [
          3,
          2,
          1,
          4
        ]
      ],
      [
        "subscriptions",
        [
          "film abo",
          "mail abo",
          "streaming abo"
        ],
        "both",
        [
          1,
          2,
          3
        ]
      ],
      [
        "other",
        [
          "beerdigungskosten",
          "bestattung",
          "bestattungshaus",
          "bestattungskosten"
        ],
        "out",
        [
          4,
          1,
          2,
          3
        ]
      ],
      [
        "friends",
        [
          "anteil abendessen zur\xFCck",
          "anteil gemeinsames abendessen"
        ],
        "both",
        [
          2,
          1
        ]
      ],
      [
        "subscriptions",
        [
          "1password",
          "adobe",
          "amazon prime",
          "apple music",
          "apple tv",
          "apple.com/bill",
          "audible",
          "babbel",
          "bild+",
          "bildplus",
          "blinkist",
          "bookbeat",
          "bumble",
          "crunchyroll",
          "dazn",
          "deezer",
          "disney plus",
          "disney+",
          "dropbox",
          "duolingo",
          "ea play",
          "elitepartner",
          "expressvpn",
          "faz.net",
          "game pass",
          "google one",
          "google storage",
          "handelsblatt",
          "icloud",
          "itunes",
          "joyn",
          "kindle unlimited",
          "linkedin premium",
          "magentatv",
          "microsoft 365",
          "netflix",
          "nintendo switch online",
          "nordvpn",
          "office 365",
          "paramount plus",
          "paramount+",
          "parship",
          "playstation plus",
          "prime video",
          "primevideo",
          "readly",
          "rtl plus",
          "rtl+",
          "sky deutschland",
          "sky ticket",
          "spiegel plus",
          "spiegel+",
          "spotify",
          "storytel",
          "surfshark",
          "s\xFCddeutsche zeitung",
          "the economist",
          "tidal music",
          "tinder",
          "waipu",
          "waipu.tv",
          "wow tv",
          "xbox game pass",
          "xing premium",
          "youtube",
          "youtube music",
          "youtube premium",
          "zattoo",
          "zeit abo",
          "zeit online"
        ],
        "both",
        [
          46,
          44,
          6,
          17,
          18,
          16,
          8,
          41,
          68,
          69,
          39,
          36,
          51,
          34,
          7,
          20,
          4,
          3,
          45,
          40,
          60,
          53,
          48,
          66,
          58,
          10,
          15,
          67,
          9,
          19,
          27,
          37,
          54,
          30,
          42,
          1,
          59,
          47,
          43,
          29,
          28,
          52,
          56,
          11,
          12,
          38,
          26,
          25,
          22,
          23,
          64,
          63,
          2,
          35,
          49,
          65,
          70,
          21,
          50,
          31,
          32,
          24,
          57,
          55,
          13,
          14,
          5,
          33,
          62,
          61
        ]
      ],
      [
        "eating-out",
        [
          "block house",
          "burger king",
          "burgerista",
          "cafe & bar celona",
          "cafe del sol",
          "celona",
          "dean & david",
          "five guys",
          "hans im gl\xFCck",
          "hard rock cafe",
          "kfc",
          "l osteria",
          "l'osteria",
          "losteria",
          "mc donald's",
          "mc donalds",
          "mcdonald",
          "mcdonald's",
          "mcdonalds",
          "nordsee filiale",
          "subway",
          "too good to go",
          "toogoodtogo",
          "vapiano"
        ],
        "both",
        [
          20,
          6,
          19,
          23,
          21,
          24,
          17,
          18,
          16,
          22,
          7,
          13,
          11,
          12,
          4,
          5,
          1,
          3,
          2,
          10,
          8,
          14,
          15,
          9
        ]
      ],
      [
        "eating-out",
        [
          "deliveroo",
          "foodora",
          "lieferando",
          "lieferheld",
          "pizza.de",
          "uber eats",
          "wolt"
        ],
        "out",
        [
          7,
          4,
          2,
          5,
          6,
          1,
          3
        ],
        "provider"
      ],
      [
        "eating-out",
        [
          "banh mi",
          "bistro",
          "bowl",
          "bowls",
          "brasserie",
          "burger",
          "burrito",
          "burritos",
          "cafeteria",
          "chicken",
          "doener",
          "d\xF6ner",
          "falafel",
          "gasthaus",
          "gasthof",
          "grill",
          "grillhaus",
          "grillrestaurant",
          "hot dog",
          "imbiss",
          "kantine",
          "kebab",
          "kebap",
          "kimchi",
          "kitchen & wine",
          "kitchen and wine",
          "mensa",
          "mezedes",
          "noodle",
          "noodles",
          "ocakbasi",
          "ocakba\u015F\u0131",
          "onigiri",
          "osteria",
          "pho",
          "pizza",
          "pizzeria",
          "plat du jour",
          "poke",
          "ramen",
          "ratskeller",
          "restaurant",
          "ristorante",
          "schnellrestaurant",
          "simit",
          "spanferkel",
          "steakhouse",
          "street food",
          "sushi",
          "taverna",
          "thai food",
          "trattoria",
          "vegan",
          "veggie",
          "wine & dine",
          "wine and dine",
          "wirtshaus"
        ],
        "out",
        [
          52,
          8,
          33,
          34,
          44,
          45,
          26,
          27,
          21,
          38,
          5,
          4,
          37,
          15,
          16,
          22,
          23,
          24,
          49,
          7,
          20,
          6,
          10,
          40,
          53,
          54,
          9,
          39,
          35,
          36,
          51,
          50,
          46,
          13,
          31,
          2,
          3,
          57,
          32,
          30,
          43,
          1,
          11,
          25,
          41,
          42,
          18,
          47,
          19,
          14,
          48,
          12,
          29,
          28,
          55,
          56,
          17
        ]
      ],
      [
        "taxi-sharing",
        [
          "bird rides",
          "blacklane",
          "book-n-drive",
          "call a bike",
          "cambio carsharing",
          "cambio mobilit\xE4tsservice",
          "clevershuttle",
          "db connect",
          "deezer nextbike",
          "deutsche bahn connect",
          "emmy sharing",
          "emmy-sharing",
          "flinkster",
          "greenwheels",
          "lime bike",
          "lime scooter",
          "limebike",
          "miles mobility",
          "moia",
          "mvg rad",
          "nextbike",
          "ridedott",
          "share now",
          "sharenow",
          "sixt share",
          "stadtmobil",
          "stadtrad",
          "swapfiets",
          "teilauto",
          "tier mobility",
          "tier operations",
          "voi scooters",
          "voi technology",
          "we share",
          "weshare",
          "zipcar"
        ],
        "both",
        [
          27,
          8,
          16,
          7,
          4,
          5,
          10,
          30,
          35,
          31,
          28,
          29,
          14,
          18,
          20,
          22,
          21,
          3,
          9,
          33,
          6,
          36,
          1,
          2,
          11,
          15,
          32,
          34,
          17,
          23,
          24,
          26,
          25,
          12,
          13,
          19
        ]
      ],
      [
        "taxi-sharing",
        [
          "blablacar",
          "bolt",
          "free now",
          "freenow",
          "getaround",
          "mytaxi",
          "uber bv",
          "uber technologies",
          "uber trip",
          "uber.com"
        ],
        "out",
        [
          9,
          7,
          5,
          6,
          10,
          8,
          2,
          3,
          1,
          4
        ],
        "provider"
      ],
      [
        "taxi-sharing",
        [
          "car-sharing",
          "carsharing",
          "funktaxi",
          "taxi",
          "taxi.eu",
          "taxizentrale"
        ],
        "out",
        [
          6,
          5,
          4,
          1,
          2,
          3
        ]
      ],
      [
        "coffee-snacks",
        [
          "back factory",
          "backwerk",
          "coffee fellows",
          "ditsch",
          "gloria jean's",
          "kamps",
          "le crobag",
          "starbucks"
        ],
        "both",
        [
          6,
          1,
          4,
          2,
          8,
          7,
          5,
          3
        ]
      ],
      [
        "coffee-snacks",
        [
          "backhaus",
          "backstube",
          "baeckerei",
          "bakery",
          "boulangerie",
          "brotmanufaktur",
          "b\xE4cker",
          "b\xE4ckerei",
          "cafe",
          "caff\xE8",
          "caf\xE9",
          "coffee",
          "confiserie",
          "croissant",
          "croissanterie",
          "croissants",
          "eiscaf\xE9",
          "eisdiele",
          "espresso",
          "fladenbrot",
          "gelateria",
          "gelato",
          "kaffeer\xF6sterei",
          "konditorei",
          "milchbar",
          "pasticceria",
          "patisserie",
          "waffeln",
          "waffle"
        ],
        "out",
        [
          20,
          6,
          2,
          13,
          14,
          19,
          5,
          1,
          4,
          22,
          3,
          8,
          27,
          16,
          18,
          17,
          10,
          11,
          9,
          29,
          12,
          23,
          21,
          7,
          28,
          24,
          15,
          26,
          25
        ]
      ],
      [
        "groceries",
        [
          "aldi",
          "alnatura",
          "basic bio",
          "bio company",
          "bringmeister",
          "dennree",
          "denns",
          "e center",
          "e-center",
          "edeka",
          "eurospar",
          "famila",
          "globus handelshof",
          "globus markthalle",
          "globus sb",
          "hellofresh",
          "hit fil",
          "hit handelsgruppe",
          "hit markt",
          "hit sb warenhaus",
          "interspar",
          "kaufland",
          "knuspr",
          "konsum dresden",
          "konsum leipzig",
          "lidl",
          "marktkauf",
          "marley spoon",
          "nahkauf",
          "nespresso",
          "netto city",
          "netto fil",
          "netto filiale",
          "netto marken-discount",
          "netto markendiscount",
          "netto sagt danke",
          "netto stiftung",
          "netto supermarkt",
          "norma fil",
          "norma filiale",
          "norma lebensmittelfilialbetrieb",
          "norma sagt danke",
          "penny fil",
          "penny filiale",
          "penny market",
          "penny markt",
          "penny sagt danke",
          "real markt",
          "real sb warenhaus",
          "rewe",
          "spar dankt",
          "spar express",
          "spar markt",
          "spar supermarkt",
          "tegut",
          "vollcorner"
        ],
        "both",
        [
          3,
          48,
          47,
          49,
          53,
          21,
          20,
          25,
          24,
          2,
          17,
          22,
          44,
          43,
          26,
          51,
          15,
          40,
          38,
          39,
          16,
          13,
          50,
          54,
          55,
          4,
          45,
          52,
          23,
          56,
          10,
          8,
          7,
          5,
          6,
          9,
          11,
          12,
          33,
          32,
          35,
          34,
          30,
          31,
          28,
          27,
          29,
          37,
          36,
          1,
          18,
          41,
          19,
          42,
          14,
          46
        ]
      ],
      [
        "groceries",
        [
          "getir",
          "goflink",
          "gorillas technologies"
        ],
        "out",
        [
          3,
          1,
          2
        ],
        "provider"
      ],
      [
        "groceries",
        [
          "asia markt",
          "asiamarkt",
          "bauernhof",
          "bioladen",
          "biomarkt",
          "feinkost",
          "fleischerei",
          "getr\xE4nkemarkt",
          "helal markt",
          "hofladen",
          "lebensmittel",
          "metzgerei",
          "supermarkt",
          "tee contor",
          "wochenmarkt"
        ],
        "out",
        [
          11,
          10,
          12,
          7,
          6,
          13,
          3,
          1,
          14,
          9,
          5,
          2,
          4,
          15,
          8
        ]
      ],
      [
        "drugstore",
        [
          "budni",
          "budnikowsky",
          "dm",
          "drogerie m\xFCller",
          "m\xFCller drogerie",
          "m\xFCller drogeriemarkt",
          "m\xFCller handels",
          "rossmann"
        ],
        "both",
        [
          3,
          8,
          1,
          6,
          4,
          7,
          5,
          2
        ]
      ],
      [
        "drugstore",
        [
          "drogerie",
          "drogeriemarkt",
          "naturdrogerie"
        ],
        "out",
        [
          2,
          1,
          3
        ]
      ],
      [
        "bus-train",
        [
          "abellio",
          "agilis",
          "arverio",
          "bahn.de",
          "bayerische oberlandbahn",
          "bayerische regiobahn",
          "blablacar bus",
          "bogestra",
          "bsag",
          "bvg",
          "db",
          "db fernverkehr",
          "db navigator",
          "db regio",
          "db vertrieb",
          "deutsche bahn",
          "dsw21",
          "dvb",
          "erixx",
          "fairtiq",
          "flixbus",
          "flixmobility",
          "flixtrain",
          "go-ahead verkehrsgesellschaft",
          "gvh",
          "havag",
          "hessische landesbahn",
          "hochbahn",
          "hvv",
          "kvb",
          "kvv",
          "k\xF6lner verkehrs-betriebe",
          "lvb",
          "l\xE4nderbahn",
          "mdv",
          "metronom eisenbahn",
          "mvg",
          "mvgo",
          "mvv",
          "nah.sh",
          "naldo",
          "national express rail",
          "nordwestbahn",
          "nvv",
          "odeg",
          "oebb",
          "rheinbahn",
          "rmv",
          "rnv",
          "ruhrbahn",
          "rvv",
          "sbb",
          "sncf",
          "ssb ag",
          "stuttgarter stra\xDFenbahnen",
          "sweg",
          "trainline",
          "transdev",
          "trenitalia",
          "vbb",
          "vbn",
          "vgf",
          "vgn",
          "vlexx",
          "vmt",
          "vrn",
          "vrr",
          "vrs",
          "vvo",
          "vvs",
          "westbahn",
          "\xF6bb",
          "\xFCstra"
        ],
        "both",
        [
          60,
          57,
          70,
          9,
          66,
          65,
          73,
          39,
          42,
          3,
          5,
          8,
          47,
          48,
          7,
          6,
          40,
          19,
          61,
          50,
          10,
          72,
          11,
          58,
          27,
          43,
          69,
          37,
          4,
          14,
          21,
          46,
          20,
          67,
          30,
          56,
          1,
          49,
          2,
          34,
          33,
          59,
          63,
          28,
          68,
          13,
          36,
          16,
          23,
          38,
          32,
          52,
          53,
          44,
          45,
          71,
          51,
          64,
          54,
          18,
          26,
          41,
          22,
          62,
          31,
          24,
          17,
          25,
          29,
          15,
          55,
          12,
          35
        ]
      ],
      [
        "bus-train",
        [
          "bahncard",
          "d-ticket",
          "deutschland-ticket",
          "deutschlandticket",
          "dticket",
          "fahrausweis",
          "fahrkarte",
          "fahrkarten",
          "fahrschein",
          "fernbus",
          "monatskarte",
          "nahverkehr",
          "regionalbus",
          "s-bahn",
          "semesterticket",
          "stadtbus",
          "stra\xDFenbahn",
          "u-bahn",
          "verkehrsbetrieb",
          "verkehrsbetriebe",
          "verkehrsgemeinschaft",
          "verkehrsgesellschaft",
          "verkehrsverbund"
        ],
        "out",
        [
          23,
          21,
          20,
          1,
          22,
          17,
          14,
          15,
          16,
          13,
          18,
          7,
          12,
          10,
          19,
          8,
          9,
          11,
          3,
          2,
          6,
          5,
          4
        ]
      ],
      [
        "car-fuel",
        [
          "autobahnen und schnellstra\xDFen finanzierungs ag",
          "autobahnen und schnellstra\xDFen finanzierungs aktiengesellschaft"
        ],
        "both",
        [
          2,
          1
        ]
      ],
      [
        "car-fuel",
        [
          "allego",
          "autostrom plus",
          "citywatt",
          "comfortcharge",
          "e-flux",
          "evbox",
          "ladeverbund+",
          "leap24",
          "qwello",
          "reev",
          "wirelane"
        ],
        "both",
        [
          2,
          11,
          5,
          6,
          9,
          3,
          10,
          4,
          7,
          8,
          1
        ]
      ],
      [
        "car-fuel",
        [
          "audi zentrum",
          "automobile",
          "autozentrum",
          "motors"
        ],
        "out",
        [
          4,
          2,
          3,
          1
        ]
      ],
      [
        "car-fuel",
        [
          "a.t.u",
          "agip",
          "apcoa",
          "aral",
          "asfinag",
          "atu",
          "avia",
          "bosch car service",
          "carglass",
          "contipark",
          "e.on drive",
          "easypark",
          "edeka tankstelle",
          "enbw mobility",
          "esso",
          "evopark",
          "famila tankstelle",
          "globus tankstelle",
          "hem tankstelle",
          "hit tankstelle",
          "jet station",
          "jet tankstelle",
          "kaufland tankstelle",
          "marktkauf tankstelle",
          "park now",
          "parknow",
          "parkster",
          "paybyphone",
          "q-park",
          "q1 tankstelle",
          "raiffeisen tankstelle",
          "real tankstelle",
          "shell",
          "star tankstelle",
          "tesla supercharger",
          "total service station",
          "total station",
          "total tankstelle",
          "totalenergies",
          "westfalen tankstelle"
        ],
        "both",
        [
          8,
          26,
          27,
          1,
          35,
          7,
          6,
          39,
          38,
          28,
          37,
          9,
          21,
          36,
          3,
          33,
          23,
          20,
          17,
          25,
          14,
          5,
          19,
          22,
          31,
          32,
          34,
          30,
          29,
          18,
          16,
          24,
          2,
          10,
          40,
          13,
          12,
          11,
          4,
          15
        ]
      ],
      [
        "car-fuel",
        [
          "autohaus",
          "autowaesche",
          "autowaschanlage",
          "autowerkstatt",
          "autow\xE4sche",
          "car wash",
          "carwash",
          "gastankstelle",
          "handyparken",
          "kfz meisterbetrieb",
          "kfz steuer",
          "kfz-steuer",
          "kfz-werkstatt",
          "ladestation",
          "maut",
          "parken",
          "parkgeb\xFChr",
          "parkgeb\xFChren",
          "parkhaus",
          "parkplatz",
          "parkschein",
          "parkticket",
          "reifen",
          "reifenservice",
          "reifenwechsel",
          "tanke",
          "tankstelle",
          "tiefgarage",
          "vignette",
          "waschanlage",
          "waschpark",
          "waschstra\xDFe"
        ],
        "out",
        [
          15,
          5,
          22,
          16,
          4,
          25,
          26,
          30,
          14,
          32,
          3,
          2,
          17,
          29,
          27,
          7,
          8,
          9,
          6,
          12,
          11,
          10,
          18,
          19,
          20,
          31,
          1,
          13,
          28,
          21,
          24,
          23
        ]
      ],
      [
        "travel",
        [
          "aegean airlines",
          "aer lingus",
          "air europa",
          "air france",
          "aldi reisen",
          "austrian airlines",
          "avis autovermietung",
          "avis budget",
          "british airways",
          "condor flug",
          "condor flugdienst",
          "condor.com",
          "corendon",
          "discover airlines",
          "djh",
          "easyjet",
          "ebookers",
          "emirates",
          "enterprise rent-a-car",
          "europcar",
          "eurowings",
          "expedia",
          "finnair",
          "flypgs",
          "getyourguide",
          "hertz autovermietung",
          "holidaycheck",
          "hostelworld",
          "hotels.com",
          "iberia",
          "ita airways",
          "kaufland reisen",
          "klm",
          "klook",
          "lastminute.com",
          "leonardo boutique",
          "lidl reisen",
          "lot polish airlines",
          "lufthansa",
          "musement",
          "netto reisen",
          "norwegian air",
          "omio",
          "opodo",
          "pegasus airlines",
          "penny reisen",
          "qatar airways",
          "rewe reisen",
          "ryanair",
          "scandinavian airlines",
          "sixt",
          "sunexpress",
          "swiss international air lines",
          "tap air portugal",
          "transavia",
          "trivago",
          "tui fly",
          "tuifly",
          "turkish airlines",
          "viator",
          "volotea",
          "vueling",
          "wizz air",
          "wizzair"
        ],
        "both",
        [
          28,
          36,
          35,
          15,
          61,
          18,
          55,
          56,
          16,
          7,
          6,
          8,
          34,
          25,
          57,
          4,
          41,
          23,
          53,
          52,
          2,
          39,
          37,
          22,
          48,
          54,
          45,
          44,
          43,
          30,
          29,
          63,
          14,
          50,
          42,
          64,
          60,
          32,
          3,
          49,
          62,
          19,
          47,
          40,
          21,
          59,
          24,
          58,
          1,
          38,
          5,
          33,
          17,
          31,
          26,
          46,
          10,
          9,
          20,
          51,
          27,
          13,
          11,
          12
        ]
      ],
      [
        "travel",
        [
          "airbnb",
          "booking.com",
          "fewo-direkt",
          "vrbo"
        ],
        "out",
        [
          2,
          1,
          3,
          4
        ],
        "provider"
      ],
      [
        "travel",
        [
          "airlines",
          "airport",
          "apartmenthotel",
          "bergbahn",
          "bergbahnen",
          "camping",
          "campingplatz",
          "familienferienst\xE4tte",
          "ferienhaus",
          "ferienwohnung",
          "ferries",
          "ferry",
          "flug umbuchung",
          "flughafen",
          "f\xE4hre",
          "hostel",
          "hotel",
          "jugendherberge",
          "kurtaxe",
          "reiseb\xFCro",
          "reisen",
          "seilbahn",
          "skilift",
          "skipass",
          "umbuchung flug"
        ],
        "out",
        [
          14,
          13,
          24,
          1,
          20,
          9,
          8,
          25,
          7,
          6,
          17,
          16,
          23,
          12,
          15,
          4,
          3,
          5,
          21,
          10,
          11,
          2,
          19,
          18,
          22
        ]
      ],
      [
        "rent",
        [
          "abg frankfurt holding",
          "adler group",
          "akelius",
          "degewo",
          "deutsche wohnen",
          "gesobau",
          "gewobag",
          "gewofag",
          "grand city property",
          "heimstaden",
          "howoge",
          "leg wohnen",
          "nassauische heimst\xE4tte",
          "saga unternehmensgruppe",
          "vivawest",
          "vonovia"
        ],
        "both",
        [
          15,
          12,
          14,
          5,
          2,
          8,
          6,
          10,
          11,
          13,
          7,
          3,
          16,
          9,
          4,
          1
        ]
      ],
      [
        "rent",
        [
          "baugenossenschaft",
          "hausverwaltung",
          "immobilienverwaltung",
          "kaltmiete",
          "miete",
          "mietkaution",
          "mietzahlung",
          "mietzins",
          "studentenwohnheim",
          "untermiete",
          "warmmiete",
          "wohnheim",
          "wohnheimmiete",
          "wohnungsbaugenossenschaft",
          "wohnungsbaugesellschaft",
          "wohnungsgenossenschaft",
          "wohnungsmiete",
          "wohnungsverwaltung",
          "zimmermiete"
        ],
        "out",
        [
          17,
          3,
          18,
          1,
          4,
          10,
          5,
          7,
          13,
          8,
          2,
          11,
          12,
          15,
          16,
          14,
          6,
          19,
          9
        ]
      ],
      [
        "utilities",
        [
          "ard zdf",
          "badenova",
          "beitragsservice",
          "brunata",
          "dew21",
          "drewag",
          "e wie einfach",
          "e.on",
          "enbw",
          "enercity",
          "energie s\xFCdbayern",
          "enso energie",
          "entega",
          "eon",
          "eon energie",
          "eprimo",
          "extraenergie",
          "gasag",
          "gr\xFCnwelt",
          "innogy",
          "ista deutschland",
          "lichtblick",
          "mainova",
          "maxenergy",
          "minol",
          "mvv energie",
          "n-ergie",
          "naturstrom",
          "octopus energy",
          "ostrom",
          "polarstern energie",
          "rheinenergie",
          "rwe",
          "sachsenenergie",
          "stromio",
          "swb vertrieb",
          "swm",
          "techem",
          "tibber",
          "vattenfall",
          "yello",
          "yello strom"
        ],
        "both",
        [
          8,
          22,
          9,
          42,
          18,
          19,
          25,
          1,
          3,
          13,
          37,
          24,
          21,
          10,
          2,
          6,
          33,
          23,
          32,
          36,
          40,
          26,
          14,
          35,
          41,
          38,
          16,
          27,
          31,
          30,
          28,
          15,
          5,
          20,
          34,
          17,
          12,
          39,
          29,
          4,
          11,
          7
        ]
      ],
      [
        "utilities",
        [
          "123energie",
          "allg\xE4uer \xFCberlandwerk",
          "avacon",
          "bayernwerk",
          "bigge energie",
          "bs energy",
          "e-regio",
          "e-werk mittelbaden",
          "eberwerk",
          "eins energie in sachsen",
          "emscher lippe energie",
          "energie calw",
          "energie saarlorlux",
          "energie und wasser potsdam",
          "energiedienst",
          "energis",
          "envia mitteldeutsche energie",
          "enviam",
          "fairenergie",
          "herzo werke",
          "inselwerke",
          "kreiswerke main-kinzig",
          "lechwerke",
          "lokalwerke",
          "lsw energie",
          "maingau",
          "mark-e",
          "naturenergie",
          "pfalzwerke",
          "regionalwerk bodensee",
          "rewag",
          "rh\xF6nenergie fulda",
          "stadtwerk am see",
          "stawag",
          "s\xFCwag",
          "teag th\xFCringer energie",
          "th\xFCringer energie",
          "wemag",
          "westenergie",
          "zeag energie"
        ],
        "both",
        [
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
          9,
          10,
          11,
          12,
          13,
          14,
          15,
          16,
          18,
          17,
          19,
          20,
          21,
          22,
          23,
          24,
          25,
          26,
          27,
          28,
          29,
          30,
          31,
          32,
          33,
          34,
          35,
          36,
          37,
          38,
          39,
          40
        ]
      ],
      [
        "utilities",
        [
          "abfallgeb\xFChr",
          "abfallgeb\xFChren",
          "abwasser",
          "betriebskosten",
          "energieversorgung",
          "fernw\xE4rme",
          "gemeindewerke",
          "heizkosten",
          "kreiswerke",
          "m\xFCllabfuhr",
          "m\xFCllgeb\xFChr",
          "m\xFCllgeb\xFChren",
          "nebenkosten",
          "nebenkostenabrechnung",
          "nebenkostennachzahlung",
          "regionalwerk",
          "rundfunkbeitrag",
          "stadtwerke",
          "strom",
          "stromabschlag",
          "stromversorgung",
          "wasserversorgung"
        ],
        "out",
        [
          15,
          16,
          13,
          19,
          7,
          11,
          2,
          20,
          4,
          14,
          17,
          18,
          6,
          21,
          22,
          3,
          5,
          1,
          9,
          10,
          8,
          12
        ]
      ],
      [
        "internet-phone",
        [
          "1&1",
          "1und1",
          "aldi talk",
          "ay yildiz",
          "ayyildiz",
          "blau mobilfunk",
          "blau.de",
          "congstar",
          "debitel",
          "deutsche glasfaser",
          "drillisch",
          "easybell",
          "edeka smart",
          "ewe tel",
          "fraenk",
          "freenet",
          "ja! mobil",
          "kabel deutschland",
          "kaufland mobil",
          "klarmobil",
          "lebara",
          "lidl connect",
          "lyca mobile",
          "lycamobile",
          "m-net",
          "mobilcom-debitel",
          "netcologne",
          "netzclub",
          "norma connect",
          "o2",
          "ortel mobile",
          "otelo",
          "penny mobil",
          "premiumsim",
          "pyur",
          "sim.de",
          "simplytel",
          "simyo",
          "sipgate",
          "smartmobil",
          "starlink",
          "t-mobile",
          "tchibo mobil",
          "tele columbus",
          "tele2",
          "telefonica",
          "telef\xF3nica",
          "telekom",
          "telenor",
          "unitymedia",
          "versatel",
          "vodafone",
          "wilhelm.tel",
          "winsim",
          "yourfone",
          "yourphone"
        ],
        "both",
        [
          5,
          6,
          28,
          22,
          23,
          11,
          52,
          7,
          20,
          44,
          13,
          48,
          31,
          45,
          34,
          8,
          35,
          43,
          32,
          18,
          25,
          29,
          27,
          26,
          39,
          19,
          38,
          33,
          36,
          3,
          24,
          21,
          30,
          15,
          40,
          9,
          10,
          51,
          49,
          16,
          50,
          53,
          37,
          41,
          54,
          4,
          12,
          1,
          55,
          42,
          47,
          2,
          46,
          14,
          17,
          56
        ]
      ],
      [
        "internet-phone",
        [
          "festnetzanschluss",
          "glasfaser",
          "handyvertrag",
          "internet festnetz",
          "mobilfunk"
        ],
        "out",
        [
          5,
          3,
          2,
          4,
          1
        ]
      ],
      [
        "insurance",
        [
          "adac versicherung",
          "allianz",
          "alte leipziger",
          "aok",
          "arag",
          "axa",
          "baloise",
          "barmenia",
          "barmer",
          "big direkt gesund",
          "continentale",
          "cosmosdirekt",
          "dak",
          "dak-gesundheit",
          "debeka",
          "devk",
          "die bayerische versicherung",
          "ergo direkt",
          "ergo group",
          "ergo versicherung",
          "generali",
          "getsafe",
          "gothaer allgemeine",
          "hansemerkur",
          "hdi",
          "helvetia",
          "hiscox",
          "hkk",
          "huk",
          "huk-coburg",
          "huk24",
          "kkh",
          "knappschaft",
          "lvm",
          "mecklenburgische versicherung",
          "n\xFCrnberger versicherung",
          "ottonova",
          "provinzial",
          "r+v",
          "roland rechtsschutz",
          "sbk",
          "shell bkk",
          "signal iduna",
          "sparkassenversicherung",
          "swiss life",
          "techniker krankenkasse",
          "universa",
          "versicherungskammer",
          "vhv",
          "viactiv",
          "wefox",
          "wgv",
          "w\xFCrttembergische versicherung",
          "zurich insurance",
          "zurich versicherung"
        ],
        "both",
        [
          51,
          1,
          35,
          11,
          27,
          4,
          50,
          40,
          9,
          55,
          21,
          39,
          13,
          14,
          6,
          22,
          32,
          52,
          53,
          5,
          38,
          45,
          33,
          20,
          26,
          49,
          48,
          16,
          12,
          2,
          3,
          15,
          18,
          23,
          42,
          34,
          47,
          29,
          8,
          28,
          17,
          54,
          7,
          30,
          44,
          10,
          41,
          31,
          24,
          19,
          46,
          25,
          43,
          37,
          36
        ]
      ],
      [
        "insurance",
        [
          "auslandskrankenversicherung",
          "autoversicherung",
          "berufsunf\xE4higkeitsversicherung",
          "bkk",
          "haftpflicht",
          "haftpflichtversicherung",
          "handyversicherung",
          "hausratversicherung",
          "ikk",
          "kfz-versicherung",
          "krankenkasse",
          "krankenversicherung",
          "lebensversicherung",
          "rechtsschutzversicherung",
          "reiseversicherung",
          "unfallversicherung",
          "versicherung",
          "versicherungen",
          "versicherungs",
          "zahnzusatzversicherung"
        ],
        "out",
        [
          16,
          14,
          12,
          20,
          6,
          7,
          18,
          8,
          19,
          13,
          4,
          5,
          10,
          9,
          15,
          11,
          1,
          2,
          3,
          17
        ]
      ],
      [
        "fees",
        [
          "abschlussentgelt",
          "auslandseinsatzentgelt",
          "bankgeb\xFChren",
          "dispozinsen",
          "fremdw\xE4hrungsentgelt",
          "jahresentgelt",
          "jahresgeb\xFChr",
          "kartenentgelt",
          "kartengeb\xFChr",
          "kontoentgelt",
          "kontofuehrung",
          "kontofuehrungsgebuehr",
          "kontof\xFChrung",
          "kontof\xFChrungsentgelt",
          "kontof\xFChrungsgeb\xFChr",
          "mahngeb\xFChr",
          "mahngeb\xFChren",
          "r\xFCcklastschriftgeb\xFChr",
          "sollzinsen",
          "verwahrentgelt",
          "\xFCberziehungszinsen"
        ],
        "out",
        [
          7,
          15,
          8,
          10,
          16,
          19,
          18,
          5,
          17,
          6,
          2,
          4,
          1,
          9,
          3,
          13,
          14,
          20,
          11,
          21,
          12
        ]
      ],
      [
        "cash",
        [
          "abhebung",
          "atm",
          "atm withdrawal",
          "bargeldabhebung",
          "bargeldauszahlung",
          "cash withdrawal",
          "geldautomat",
          "geldautomaten"
        ],
        "out",
        [
          8,
          7,
          4,
          2,
          1,
          5,
          3,
          6
        ]
      ],
      [
        "pets",
        [
          "bitiba",
          "das futterhaus",
          "fressnapf",
          "futterhaus",
          "k\xF6lle zoo",
          "petsdeli",
          "zoo & co",
          "zoo zajac",
          "zooplus",
          "zooroyal"
        ],
        "both",
        [
          8,
          3,
          1,
          4,
          7,
          10,
          5,
          6,
          2,
          9
        ]
      ],
      [
        "pets",
        [
          "hundefriseur",
          "hundeschule",
          "kleintierpraxis",
          "tierarzt",
          "tierarztpraxis",
          "tierbedarf",
          "tierklinik",
          "tiernahrung",
          "tier\xE4rztin",
          "zoohandlung"
        ],
        "out",
        [
          10,
          9,
          4,
          1,
          3,
          7,
          2,
          8,
          5,
          6
        ]
      ],
      [
        "household",
        [
          "bauhaus e-business gesellschaft",
          "bauhaus fachcentrum",
          "bauhaus fil",
          "bauhaus filiale",
          "bauhaus gesellschaft",
          "depot gries deco",
          "d\xE4nisches bettenlager",
          "gries deco",
          "h&m home",
          "hellweg baumarkt",
          "hellweg die profi-baum\xE4rkte",
          "hoeffner",
          "hornbach",
          "h\xF6ffner",
          "ikea",
          "jysk",
          "moemax",
          "m\xF6max",
          "obi",
          "poco dom\xE4ne",
          "poco einrichtungsmarkt",
          "poco einrichtungsm\xE4rkte",
          "porta m\xF6bel",
          "roller m\xF6bel",
          "toom",
          "wayfair",
          "westwing",
          "xxxlutz",
          "zara home"
        ],
        "both",
        [
          12,
          11,
          14,
          15,
          13,
          18,
          24,
          19,
          23,
          16,
          17,
          6,
          3,
          5,
          1,
          10,
          9,
          8,
          2,
          29,
          28,
          27,
          25,
          26,
          4,
          21,
          20,
          7,
          22
        ]
      ],
      [
        "household",
        [
          "baumarkt",
          "bettenhaus",
          "einrichtungshaus",
          "gartencenter",
          "k\xFCchen",
          "k\xFCchenstudio",
          "matratzen",
          "m\xF6bel",
          "m\xF6belhaus"
        ],
        "out",
        [
          1,
          8,
          4,
          9,
          6,
          5,
          7,
          3,
          2
        ]
      ],
      [
        "entertainment",
        [
          "adticket",
          "allianz arena",
          "astor film lounge",
          "blizzard entertainment",
          "cinemaxx",
          "cinestar",
          "dice.fm",
          "epic games",
          "europa-park",
          "eventbrite",
          "eventim",
          "gamestop",
          "gog.com",
          "heide park",
          "kinopolis",
          "movie park",
          "myticket",
          "nintendo",
          "o2 arena",
          "o2 world",
          "oeticket",
          "phantasialand",
          "playstation",
          "playstation network",
          "reservix",
          "riot games",
          "see tickets",
          "signal iduna park",
          "sony interactive",
          "steampowered",
          "telekom dome",
          "ticketmaster",
          "tixforgigs",
          "uber arena",
          "uber eats music hall",
          "uci kino",
          "vonovia ruhrstadion",
          "xbox",
          "yorck kino"
        ],
        "both",
        [
          11,
          32,
          8,
          29,
          1,
          2,
          13,
          27,
          17,
          9,
          5,
          31,
          30,
          19,
          4,
          20,
          14,
          24,
          39,
          38,
          15,
          18,
          21,
          22,
          10,
          28,
          16,
          33,
          23,
          26,
          37,
          6,
          12,
          34,
          35,
          3,
          36,
          25,
          7
        ]
      ],
      [
        "entertainment",
        [
          "fansale",
          "stubhub",
          "viagogo"
        ],
        "out",
        [
          1,
          3,
          2
        ],
        "provider"
      ],
      [
        "entertainment",
        [
          "bowling",
          "escape room",
          "filmpalast",
          "filmtheater",
          "freizeitpark",
          "kino",
          "kinos",
          "konzert",
          "konzerthaus",
          "laser tag",
          "lasertag",
          "lichtspiele",
          "minigolf",
          "museen",
          "museum",
          "oper",
          "philharmonie",
          "staatsoper",
          "theater",
          "theatre",
          "therme",
          "tierpark",
          "trampolinpark",
          "wildpark",
          "zoologischer garten"
        ],
        "out",
        [
          19,
          20,
          5,
          4,
          18,
          1,
          2,
          12,
          11,
          22,
          21,
          3,
          23,
          14,
          13,
          9,
          10,
          8,
          6,
          7,
          25,
          15,
          24,
          17,
          16
        ]
      ],
      [
        "hobbies",
        [
          "buecher.de",
          "gerstaecker",
          "idee creativmarkt",
          "just music",
          "medimops",
          "modulor",
          "thalia buchhandlung",
          "thalia b\xFCcher"
        ],
        "both",
        [
          8,
          6,
          4,
          3,
          7,
          5,
          2,
          1
        ]
      ],
      [
        "hobbies",
        [
          "books",
          "bookshop",
          "buchhandlung",
          "buchhaus",
          "b\xFCcherladen",
          "modellbau",
          "musikhaus"
        ],
        "out",
        [
          5,
          6,
          2,
          3,
          7,
          4,
          1
        ]
      ],
      [
        "health",
        [
          "aponeo",
          "apotal",
          "docmorris",
          "eurapon",
          "lensbest",
          "medpex",
          "misterspex",
          "mycare",
          "sanicare",
          "shop apotheke"
        ],
        "both",
        [
          6,
          8,
          1,
          7,
          10,
          3,
          9,
          5,
          4,
          2
        ]
      ],
      [
        "health",
        [
          "agaplesion",
          "ameos",
          "asklepios kliniken",
          "atos kliniken",
          "bg kliniken",
          "celenus kliniken",
          "gesundheitszentren rhein-neckar",
          "helios kliniken",
          "kmg kliniken",
          "median kliniken",
          "medical park",
          "mediclin",
          "paracelsus-kliniken",
          "rh\xF6n-klinikum",
          "sana kliniken",
          "sch\xF6n klinik",
          "vivantes"
        ],
        "out",
        [
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
          9,
          10,
          11,
          12,
          13,
          14,
          15,
          16,
          17
        ]
      ],
      [
        "health",
        [
          "apotheke",
          "arzt",
          "arztpraxis",
          "augenarzt",
          "augenoptik",
          "brillen",
          "dr med",
          "ergotherapie",
          "facharzt",
          "frauenarzt",
          "gemeinschaftspraxis",
          "hausarzt",
          "hausarztpraxis",
          "hautarzt",
          "hebamme",
          "heilpraktiker",
          "h\xF6rakustik",
          "h\xF6rger\xE4te",
          "kieferorthop\xE4de",
          "kieferorthop\xE4die",
          "kinderarzt",
          "klinik",
          "klinikum",
          "kontaktlinsen",
          "krankenhaus",
          "logop\xE4die",
          "medizinisches versorgungszentrum",
          "mvz",
          "optik",
          "optiker",
          "orthop\xE4de",
          "orthop\xE4die",
          "osteopath",
          "osteopathie",
          "physio",
          "physiotherapeut",
          "physiotherapie",
          "podolog",
          "praxis dr",
          "psychotherapeut",
          "psychotherapeutin",
          "psychotherapie",
          "rezeptgeb\xFChr",
          "salzgrotte",
          "sanit\xE4tshaus",
          "uniklinik",
          "universit\xE4tsklinikum",
          "zahnarzt",
          "zahnarztpraxis",
          "zahnklinik",
          "zahn\xE4rzte",
          "zahn\xE4rztin",
          "\xE4rzte",
          "\xE4rztehaus",
          "\xE4rztin"
        ],
        "out",
        [
          1,
          12,
          2,
          20,
          50,
          11,
          30,
          39,
          17,
          18,
          3,
          15,
          16,
          19,
          47,
          43,
          52,
          51,
          27,
          26,
          21,
          8,
          33,
          9,
          34,
          40,
          32,
          31,
          48,
          49,
          22,
          23,
          42,
          41,
          38,
          37,
          7,
          6,
          29,
          45,
          46,
          44,
          53,
          4,
          10,
          35,
          36,
          5,
          25,
          28,
          55,
          24,
          14,
          54,
          13
        ]
      ],
      [
        "sports-fitness",
        [
          "body & soul",
          "boulderwelt",
          "clever fit",
          "cleverfit",
          "egym",
          "eversports",
          "fitx",
          "freeletics",
          "gymondo",
          "hansefit",
          "john reed",
          "kieser training",
          "mcfit",
          "peloton",
          "urban sports",
          "wellpass",
          "zwift"
        ],
        "both",
        [
          6,
          13,
          1,
          2,
          9,
          12,
          4,
          14,
          15,
          11,
          7,
          8,
          3,
          16,
          5,
          10,
          17
        ]
      ],
      [
        "sports-fitness",
        [
          "boulder",
          "boulderhalle",
          "b\xE4derbetriebe",
          "eishalle",
          "eisstadion",
          "fitness",
          "fitnessstudio",
          "freibad",
          "gym",
          "hallenbad",
          "kletterhalle",
          "kletterwald",
          "kletterzentrum",
          "pilates",
          "schulsportplatz",
          "schwimmbad",
          "skihalle",
          "sporthalle",
          "sportplatz",
          "stadtbad",
          "tennis",
          "tennisclub",
          "yoga"
        ],
        "out",
        [
          3,
          8,
          14,
          16,
          17,
          4,
          1,
          13,
          5,
          12,
          2,
          10,
          9,
          7,
          22,
          11,
          18,
          20,
          21,
          15,
          19,
          23,
          6
        ]
      ],
      [
        "personal-care",
        [
          "douglas parf\xFCmerie",
          "parf\xFCmerie douglas"
        ],
        "both",
        [
          2,
          1
        ]
      ],
      [
        "personal-care",
        [
          "barber",
          "barbershop",
          "barbier",
          "beauty",
          "beautysalon",
          "friseur",
          "friseure",
          "friseurinnen",
          "friseursalon",
          "fris\xF6r",
          "fris\xF6rsalon",
          "fu\xDFpflege",
          "haarstudio",
          "hair design",
          "hairstyle",
          "hairstyling",
          "kosmetik",
          "kosmetikinstitut",
          "kosmetikstudio",
          "massage",
          "massagen",
          "nagelstudio",
          "naildesign",
          "nails",
          "piercing",
          "solarium",
          "sonnenstudio",
          "tattoo",
          "waxing",
          "wimpern"
        ],
        "out",
        [
          3,
          10,
          11,
          17,
          16,
          1,
          27,
          28,
          7,
          6,
          8,
          24,
          9,
          29,
          30,
          2,
          4,
          15,
          14,
          19,
          20,
          5,
          13,
          12,
          26,
          22,
          21,
          25,
          18,
          23
        ]
      ],
      [
        "going-out",
        [
          "berghain"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "going-out",
        [
          "biergarten",
          "bierhalle",
          "bierkeller",
          "brauhaus",
          "cocktail",
          "cocktailbar",
          "disco",
          "diskothek",
          "irish pub",
          "kneipe",
          "nachtclub",
          "pub",
          "shisha",
          "sports bar",
          "weinbar",
          "weinstube"
        ],
        "out",
        [
          3,
          14,
          15,
          2,
          1,
          8,
          12,
          11,
          5,
          4,
          10,
          9,
          13,
          7,
          6,
          16
        ]
      ],
      [
        "clothes",
        [
          "about you",
          "aboutyou",
          "adler mode",
          "adler modem\xE4rkte",
          "asos",
          "bonprix",
          "c&a",
          "caf\xE9 coton",
          "engelhorn",
          "globetrotter ausr\xFCstung",
          "h & m",
          "h&m",
          "hennes & mauritz",
          "humana",
          "jack wolfskin",
          "levi strauss",
          "levi's store",
          "m&s outlet",
          "mango store",
          "marks & spencer outlet",
          "mytheresa",
          "nkd",
          "only store",
          "primark",
          "puma store",
          "shein",
          "snipes",
          "takko",
          "tk maxx",
          "tkmaxx",
          "zalando",
          "zara deutschland",
          "zara store",
          "zara.com"
        ],
        "both",
        [
          12,
          13,
          23,
          24,
          18,
          16,
          7,
          25,
          20,
          30,
          3,
          2,
          26,
          15,
          14,
          31,
          32,
          33,
          28,
          34,
          19,
          22,
          29,
          8,
          27,
          17,
          11,
          21,
          9,
          10,
          1,
          4,
          6,
          5
        ]
      ],
      [
        "clothes",
        [
          "momox fashion"
        ],
        "out",
        [
          1
        ],
        "provider"
      ],
      [
        "clothes",
        [
          "kleiderkreisel",
          "vinted"
        ],
        "out",
        [
          2,
          1
        ],
        "provider"
      ],
      [
        "clothes",
        [
          "boutique",
          "dessous",
          "fashion",
          "jeans",
          "lingerie",
          "modehaus",
          "schmuck",
          "schuhcenter",
          "schuhe",
          "schuhhaus",
          "strumpfmoden",
          "trachten",
          "uhren"
        ],
        "out",
        [
          5,
          8,
          6,
          7,
          9,
          4,
          12,
          3,
          1,
          2,
          11,
          10,
          13
        ]
      ],
      [
        "shopping",
        [
          "action deutschland",
          "euroshop",
          "flying tiger",
          "kaufland e-commerce",
          "kaufland.de",
          "kik fil",
          "nanu nana",
          "nanu-nana",
          "pepco",
          "tedi",
          "tiger store",
          "woolworth"
        ],
        "both",
        [
          11,
          7,
          4,
          9,
          10,
          3,
          6,
          5,
          12,
          1,
          8,
          2
        ]
      ],
      [
        "shopping",
        [
          "duty free",
          "kaufhaus",
          "sonderposten"
        ],
        "out",
        [
          3,
          1,
          2
        ]
      ],
      [
        "gifts",
        [
          "fleurop",
          "jochen schweizer",
          "mydays",
          "smartbox",
          "wunschgutschein"
        ],
        "both",
        [
          1,
          3,
          4,
          5,
          2
        ]
      ],
      [
        "gifts",
        [
          "blumen",
          "blumenhaus",
          "blumenladen",
          "florist",
          "floristik",
          "geschenke",
          "geschenkeladen",
          "geschenkshop"
        ],
        "out",
        [
          4,
          5,
          3,
          2,
          1,
          6,
          7,
          8
        ]
      ],
      [
        "electronics",
        [
          "alternate",
          "anker innovations",
          "apple store",
          "back market",
          "backmarket",
          "berrybase",
          "caseking",
          "computeruniverse",
          "conrad electronic",
          "cyberport",
          "dell",
          "expert technomarkt",
          "gravis",
          "lautsprecher teufel",
          "lenovo",
          "logitech",
          "media markt",
          "mediamarkt",
          "mediamarktsaturn",
          "mindfactory",
          "notebooksbilliger",
          "nubert",
          "pollin electronic",
          "proshop",
          "refurbed",
          "reichelt elektronik",
          "saturn",
          "sonos"
        ],
        "both",
        [
          10,
          24,
          1,
          19,
          18,
          17,
          12,
          13,
          8,
          6,
          21,
          28,
          9,
          26,
          22,
          23,
          3,
          2,
          4,
          11,
          7,
          27,
          16,
          14,
          20,
          15,
          5,
          25
        ]
      ],
      [
        "electronics",
        [
          "computer",
          "elektromarkt"
        ],
        "out",
        [
          2,
          1
        ]
      ],
      [
        "education",
        [
          "coursera",
          "goethe-institut",
          "ielts",
          "inlingua",
          "linkedin learning",
          "toefl",
          "udemy"
        ],
        "both",
        [
          3,
          1,
          7,
          2,
          5,
          6,
          4
        ]
      ],
      [
        "education",
        [
          "bibliothek",
          "b\xFCcherei",
          "fahrschule",
          "fahrstunde",
          "fahrstunden",
          "fernstudium",
          "fernuni",
          "fernuniversit\xE4t",
          "f\xFChrerschein",
          "hochschule",
          "immatrikulation",
          "kursgeb\xFChr",
          "pr\xFCfungsgeb\xFChr",
          "pr\xFCfungsgeb\xFChren",
          "r\xFCckmeldegeb\xFChr",
          "schulgeld",
          "semesterbeitrag",
          "semesterbeitr\xE4ge",
          "semestergeb\xFChr",
          "sprachschule",
          "stadtbibliothek",
          "studienbeitrag",
          "studiengeb\xFChr",
          "studiengeb\xFChren",
          "technische universit\xE4t",
          "university",
          "universit\xE4t",
          "verwaltungskostenbeitrag",
          "vhs",
          "volkshochschule"
        ],
        "out",
        [
          28,
          30,
          1,
          25,
          26,
          20,
          19,
          18,
          24,
          4,
          15,
          27,
          22,
          23,
          12,
          21,
          2,
          9,
          8,
          5,
          29,
          13,
          10,
          11,
          3,
          7,
          6,
          14,
          17,
          16
        ]
      ],
      [
        "memberships",
        [
          "adac",
          "adfc",
          "alpenverein",
          "dav sektion",
          "dgb",
          "dlrg",
          "haus & grund",
          "ver.di"
        ],
        "both",
        [
          1,
          2,
          3,
          4,
          7,
          5,
          8,
          6
        ]
      ],
      [
        "memberships",
        [
          "clubbeitrag",
          "clubbeitr\xE4ge",
          "f\xF6rderverein",
          "gewerkschaft",
          "gewerkschaftsbeitrag",
          "gewerkschaftsbeitr\xE4ge",
          "klubbeitrag",
          "klubbeitr\xE4ge",
          "mieterverein",
          "mitgliedsbeitrag",
          "mitgliedsbeitr\xE4ge",
          "mitgliedschaft",
          "mitgliedsgeb\xFChr",
          "mitgliedsgeb\xFChren",
          "parteibeitrag",
          "parteibeitr\xE4ge",
          "sportverein",
          "turnverein",
          "vereinsbeitrag",
          "vereinsbeitr\xE4ge",
          "vereinsmitgliedschaft"
        ],
        "out",
        [
          18,
          19,
          9,
          2,
          16,
          17,
          20,
          21,
          6,
          1,
          3,
          4,
          12,
          13,
          14,
          15,
          7,
          8,
          5,
          10,
          11
        ]
      ],
      [
        "donations",
        [
          "aktion deutschland hilft",
          "amnesty",
          "betterplace",
          "brot f\xFCr die welt",
          "bund naturschutz",
          "campact",
          "care deutschland",
          "deutsche krebshilfe",
          "foodwatch",
          "greenpeace",
          "kindernothilfe",
          "misereor",
          "mission lifeline",
          "m\xE9decins sans fronti\xE8res",
          "nabu",
          "oxfam",
          "plan international",
          "save the children",
          "sea-watch",
          "sos-kinderdorf",
          "terre des hommes",
          "unicef",
          "welthungerhilfe",
          "wikimedia",
          "wwf",
          "\xE4rzte ohne grenzen"
        ],
        "both",
        [
          21,
          2,
          17,
          7,
          14,
          16,
          24,
          22,
          15,
          1,
          23,
          8,
          20,
          6,
          13,
          25,
          12,
          11,
          19,
          9,
          26,
          3,
          10,
          18,
          4,
          5
        ]
      ],
      [
        "donations",
        [
          "gofundme"
        ],
        "out",
        [
          1
        ],
        "provider"
      ],
      [
        "donations",
        [
          "kollekte",
          "spende",
          "spenden"
        ],
        "out",
        [
          3,
          1,
          2
        ]
      ],
      [
        "eating-out",
        [
          "studentenwerk",
          "studierendenwerk"
        ],
        "out",
        [
          2,
          1
        ]
      ]
    ],
    merchants: [
      [
        "groceries",
        [
          "globus",
          "hit",
          "konsum",
          "netto",
          "norma",
          "penny",
          "picnic",
          "real",
          "spar"
        ],
        "both",
        [
          7,
          6,
          8,
          3,
          2,
          1,
          9,
          5,
          4
        ]
      ],
      [
        "groceries",
        [
          "flink"
        ],
        "out",
        [
          1
        ]
      ],
      [
        "eating-out",
        [
          "nordsee"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "coffee-snacks",
        [
          "bahlsen",
          "eilles",
          "lindt",
          "l\xE4derach",
          "neuhaus",
          "storck"
        ],
        "both",
        [
          1,
          2,
          3,
          4,
          5,
          6
        ]
      ],
      [
        "utilities",
        [
          "avu",
          "eam",
          "eswe",
          "evo",
          "ewr",
          "ewv",
          "ggew",
          "ovag",
          "swb",
          "teag"
        ],
        "both",
        [
          5,
          2,
          6,
          4,
          3,
          1,
          7,
          8,
          10,
          9
        ]
      ],
      [
        "household",
        [
          "bauhaus",
          "depot",
          "hellweg",
          "poco",
          "porta",
          "roller"
        ],
        "both",
        [
          1,
          5,
          2,
          6,
          4,
          3
        ]
      ],
      [
        "car-fuel",
        [
          "jet",
          "star",
          "tesla",
          "total",
          "westfalen"
        ],
        "both",
        [
          1,
          3,
          5,
          2,
          4
        ]
      ],
      [
        "car-fuel",
        [
          "abarth",
          "acura",
          "aixam",
          "alfa romeo",
          "aston martin",
          "audi",
          "bentley",
          "bmw",
          "bp",
          "byd",
          "cadillac",
          "chevrolet",
          "chrysler",
          "citro\xEBn",
          "cupra",
          "dacia",
          "daihatsu",
          "dodge",
          "ferrari",
          "fiat",
          "ford",
          "honda",
          "hyundai",
          "infiniti",
          "isuzu",
          "jeep",
          "kia",
          "koenigsegg",
          "lamborghini",
          "lancia",
          "land rover",
          "maserati",
          "mazda",
          "mclaren",
          "mercedes-benz",
          "mitsubishi",
          "nissan",
          "oil!",
          "opel",
          "peugeot",
          "polestar",
          "porsche",
          "q1",
          "range rover",
          "renault",
          "rolls-royce",
          "skoda",
          "ssangyong",
          "subaru",
          "suzuki",
          "toyota",
          "vauxhall",
          "volkswagen",
          "volvo",
          "xpeng"
        ],
        "out",
        [
          1,
          2,
          3,
          4,
          5,
          6,
          7,
          8,
          53,
          9,
          10,
          11,
          12,
          13,
          14,
          15,
          16,
          17,
          18,
          19,
          20,
          21,
          22,
          23,
          24,
          25,
          26,
          27,
          28,
          29,
          30,
          31,
          32,
          33,
          34,
          35,
          36,
          55,
          37,
          38,
          39,
          40,
          54,
          41,
          42,
          43,
          44,
          45,
          46,
          47,
          48,
          49,
          50,
          51,
          52
        ]
      ],
      [
        "taxi-sharing",
        [
          "uber"
        ],
        "out",
        [
          1
        ]
      ],
      [
        "taxi-sharing",
        [
          "cambio"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "travel",
        [
          "adina",
          "alamo",
          "aloft",
          "avis",
          "budget",
          "campanile",
          "enterprise",
          "hertz",
          "thrifty"
        ],
        "both",
        [
          6,
          4,
          7,
          9,
          2,
          8,
          3,
          1,
          5
        ]
      ],
      [
        "personal-care",
        [
          "douglas",
          "kiko",
          "lush"
        ],
        "both",
        [
          3,
          2,
          1
        ]
      ],
      [
        "hobbies",
        [
          "thalia",
          "thomann"
        ],
        "both",
        [
          1,
          2
        ]
      ],
      [
        "subscriptions",
        [
          "sky"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "clothes",
        [
          "barbour",
          "bonita",
          "bulgari",
          "bvlgari",
          "cecil",
          "champion",
          "closed",
          "columbia",
          "converse",
          "ecco",
          "gabor",
          "globetrotter",
          "guess",
          "herm\xE8s",
          "mango",
          "mephisto",
          "next",
          "o'neill",
          "only",
          "outfit",
          "palmers",
          "parfois",
          "r.m.williams",
          "red wing",
          "reno",
          "reserved",
          "salamander",
          "stradivarius",
          "street shoes",
          "vans",
          "we fashion",
          "zara",
          "zero"
        ],
        "both",
        [
          21,
          14,
          33,
          32,
          15,
          11,
          18,
          10,
          9,
          20,
          12,
          2,
          6,
          31,
          3,
          23,
          5,
          22,
          4,
          26,
          13,
          24,
          28,
          29,
          25,
          8,
          16,
          19,
          27,
          7,
          30,
          1,
          17
        ]
      ],
      [
        "electronics",
        [
          "expert",
          "teufel"
        ],
        "both",
        [
          1,
          2
        ]
      ],
      [
        "shopping",
        [
          "action"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "insurance",
        [
          "die bayerische",
          "ergo",
          "gothaer",
          "hallesche",
          "mecklenburgische",
          "n\xFCrnberger",
          "w\xFCrttembergische"
        ],
        "both",
        [
          5,
          1,
          6,
          7,
          4,
          2,
          3
        ]
      ],
      [
        "memberships",
        [
          "afd",
          "alternative f\xFCr deutschland",
          "b\xFCndnis 90 die gr\xFCnen",
          "cdu",
          "christlich demokratische union",
          "christlich demokratische union deutschlands",
          "christlich soziale union",
          "christlich soziale union in bayern",
          "csu",
          "die linke",
          "evg",
          "fdp",
          "freie demokratische partei",
          "gdp",
          "gew",
          "ngg",
          "sozialdemokratische partei deutschlands",
          "spd"
        ],
        "out",
        [
          5,
          14,
          6,
          2,
          9,
          10,
          11,
          12,
          3,
          7,
          18,
          4,
          13,
          17,
          15,
          16,
          8,
          1
        ]
      ],
      [
        "memberships",
        [
          "verdi"
        ],
        "both",
        [
          1
        ]
      ]
    ],
    noBranches: [
      "cambio",
      "flink",
      "picnic",
      "uber"
    ],
    brands: [
      [
        "groceries",
        [
          "7-eleven",
          "7-eleven australia",
          "7-eleven canada",
          "7-eleven philippines",
          "alldrink",
          "ampm",
          "barrique",
          "bilgro",
          "caltex",
          "cap-markt",
          "carrefour",
          "carrefour express",
          "carrefour market",
          "circle k canada",
          "deutsche see",
          "dia market",
          "diska",
          "dornseifer",
          "dornseifers frischemarkt",
          "dursty",
          "e neukauf",
          "eataly",
          "ebl-naturkost",
          "elli-markt",
          "eni shop",
          "exxon",
          "exxon tiger mart",
          "fakta",
          "feneberg",
          "fristo",
          "georg jos kaes",
          "getr\xE4nke arena",
          "getr\xE4nke city",
          "getr\xE4nke hoffmann",
          "getr\xE4nke quelle",
          "getr\xE4nkeland",
          "getr\xE4nkewelt",
          "go asia",
          "gutkauf",
          "herkules ecenter",
          "hit ullrich",
          "hol'ab",
          "intermarch\xE9",
          "jacques' wein-depot",
          "k kiosk",
          "k+k",
          "kusmi tea",
          "logo getr\xE4nke-fachmarkt",
          "lukoil minimarket",
          "lukoil shop",
          "lukoil trgovina",
          "m&s simply food",
          "mac's convenience stores",
          "markgrafen getr\xE4nkevertrieb",
          "markgrafen getr\xE4nkevertrieb gmbh",
          "marks & spencer simply food",
          "mini mix",
          "mini mix markt",
          "mix markt",
          "mobil mart",
          "nah & frisch",
          "nah & gut",
          "nah und frisch",
          "nah und gut",
          "netto getr\xE4nke-discount",
          "netto polska",
          "np-markt",
          "oil & vinegar",
          "petit casino",
          "reformhaus bacher",
          "reformhaus engelhardt",
          "richter erzgebirge",
          "rindchen's weinkontor",
          "sagasser",
          "scheck-in center",
          "seven eleven",
          "sobi",
          "sonnentor",
          "star mart",
          "superbiomarkt",
          "tante enso",
          "teegschwendner",
          "tesco",
          "tesco express",
          "tesco metro",
          "tesco superstore",
          "tiger mart",
          "toot'n totum",
          "trink & spare",
          "trinkgut",
          "twg tea",
          "v-markt",
          "vinzenzmurr",
          "vitalia",
          "vitalia reformhaus",
          "vomfass",
          "wajos",
          "wasgau",
          "yorma's"
        ]
      ],
      [
        "drugstore",
        [
          "watsons"
        ]
      ],
      [
        "eating-out",
        [
          "60 seconds to napoli",
          "aposto",
          "applebee's",
          "asiahung",
          "auntie anne's",
          "auntie annes pretzels",
          "bageterie boulevard",
          "beets & roots",
          "belchicken",
          "bigchefs",
          "brezelk\xF6nig",
          "burgerheart",
          "burgerme",
          "burguer king",
          "carl's jr.",
          "checkers drive-in restaurants, inc",
          "chipotle",
          "dairy queen",
          "domino's",
          "domino's australia",
          "doughnut time",
          "dunkin doughnuts",
          "dunkin'",
          "es teler 77",
          "fireaway",
          "fogo de ch\xE3o",
          "freddy fresh",
          "frittenwerk",
          "fruitisimo",
          "gosch sylt",
          "haidilao hot pot",
          "hardee's",
          "haus des d\xF6ners",
          "hesburger",
          "hooters",
          "ihop",
          "international house of pancakes",
          "johnny rockets",
          "jollibee",
          "kbtr",
          "kochl\xF6ffel",
          "krispy kreme",
          "krispy kreme doughnuts",
          "la donuteria",
          "little caesars",
          "little ceasars",
          "long john silver's",
          "loving hut",
          "ma'loa",
          "maredo",
          "marrybrown",
          "mealtime malatang",
          "mission bbq",
          "mister donut",
          "mr. sub",
          "nobu",
          "o'tacos",
          "old chang kee",
          "olive garden",
          "olive garden italian kitchen",
          "panda express",
          "papa john",
          "papa john's",
          "papparich",
          "pelicana",
          "pepper lunch",
          "peter pane",
          "pita pit",
          "pollo campero",
          "pollo tropical",
          "pommesfreunde",
          "popeyes",
          "potato corner",
          "pret a manger",
          "quiznos",
          "quiznos sub",
          "quiznos subs",
          "red lobster",
          "royal donuts",
          "ruby tuesday",
          "saizeriya",
          "saravana bhavan",
          "saravanaa bhavan",
          "sausalitos",
          "sbarro",
          "schweinske",
          "shake shack",
          "shakey's",
          "shoo loong kan",
          "sticks'n'sushi",
          "swing kitchen",
          "taco bell",
          "telepizza",
          "tgi fridays",
          "tony roma",
          "tony roma's",
          "wagamama",
          "wahlburgers",
          "wayback burgers",
          "wilma wunder",
          "wimpy restaurants",
          "xiaolongkan",
          "\xE7i\u011Fk\xF6ftem"
        ]
      ],
      [
        "coffee-snacks",
        [
          "allw\xF6rden",
          "amorino",
          "arko",
          "bahlsen outlet",
          "barbarossa brotkultur",
          "baskin-robbins",
          "bears & friends",
          "ben & jerry's",
          "ben's cookies",
          "brioche dor\xE9e",
          "brothaus",
          "b\xE4ren-treff",
          "b\xE4renland",
          "cadera",
          "campus suite",
          "chatime",
          "cinnabon",
          "coco fresh tea & juice",
          "coffeeshop company",
          "cold stone",
          "cold stone creamery",
          "costa drive through",
          "costa drive thru",
          "dallmeyers backhus",
          "dat backhus",
          "debeukelaer",
          "debeukelaer factory outlet",
          "die lohner's",
          "ding tea",
          "d\xE9lifrance",
          "d\xF6bbe",
          "el&n london",
          "erster wiener",
          "espressolab",
          "familienb\xE4cker musswessels",
          "gilgen's",
          "goeken backen",
          "grimminger",
          "g\xF6ing",
          "haferkater",
          "happy lemon",
          "heberer",
          "helbing mein lieblingsb\xE4cker",
          "hinnerb\xE4cker",
          "hofpfisterei",
          "hosselmann",
          "hussel",
          "h\xE4agen-dazs",
          "ihle",
          "ihr landb\xE4cker",
          "janny's",
          "janny's eis",
          "jeff de bruges",
          "joe & the juice",
          "julius meinl",
          "kf tea",
          "kolls",
          "kung fu tea",
          "la romana",
          "lavazza",
          "le chocolat alain ducasse",
          "le pain quotidien",
          "leifert",
          "lieblingsb\xE4cker",
          "lohner's",
          "luckin",
          "l\xF6wenb\xE4cker schaper",
          "machi machi",
          "malzers",
          "marble slab creamery",
          "mein lieblingsb\xE4cker",
          "milkau",
          "millie's cookies",
          "musswessels",
          "m\xFCller & egerer",
          "m\xFCller egerer",
          "m\xFCller und egerer",
          "nahrstedt",
          "nuttea",
          "oebel",
          "onezo",
          "onezo tapioca",
          "onezo tea",
          "pappert",
          "papperts",
          "pekara",
          "pinkberry",
          "rischart",
          "rose bakeshop",
          "royaltea",
          "schw\xE4lmer brotladen",
          "second cup",
          "segafredo",
          "sipl",
          "steinecke",
          "steiskal",
          "sternenb\xE4ck",
          "stinges",
          "storck welt outlet",
          "tcby",
          "teeamo",
          "tiger sugar",
          "tim hortons",
          "uncle tetsu's cheesecake",
          "viba",
          "von allw\xF6rden",
          "wiener feinb\xE4cker",
          "wiener feinb\xE4cker heberer",
          "wonderwaffel",
          "xing fu tang",
          "yi fang fruit tea",
          "yi fang taiwan fruit tea",
          "yi fang tea",
          "yogen fr\xFCz",
          "yogorino",
          "zeit f\xFCr brot"
        ]
      ],
      [
        "household",
        [
          "ace hardware",
          "asian paints",
          "bauking",
          "bauspezi",
          "boconcept",
          "bolia",
          "brillux",
          "bulthaup",
          "butlers",
          "dehner",
          "dille & kamille",
          "dulux",
          "dulux paints",
          "emma sleep",
          "enza home",
          "espa\xE7o casa",
          "farrow & ball",
          "fissler",
          "hagebau",
          "hagebaumarkt",
          "hardeck",
          "herkules bau&garten",
          "home24",
          "iittala",
          "intratuin",
          "jotun",
          "kibek",
          "kodi",
          "k\xFCchentreff",
          "le creuset",
          "leroy merlin",
          "ligne roset",
          "maisons du monde",
          "meda k\xFCchenfachmarkt",
          "multipolster",
          "musterring",
          "natuzzi",
          "natuzzi italia",
          "plana k\xFCchenland",
          "poggenpohl",
          "poltrona frau",
          "porta k\xFCchenwelt",
          "pottery barn",
          "pottery barn kids",
          "raiffeisen-markt",
          "rhg bau & garten",
          "richter+frenzel",
          "roche bobois",
          "sconto sb",
          "screwfix",
          "seats and sofas",
          "segm\xFCller",
          "sherwin williams paint store",
          "sherwin williams paints",
          "sherwin-williams",
          "siematic",
          "s\xF8strene grene",
          "tedox",
          "tefal",
          "tempur",
          "tescoma",
          "villeroy & boch",
          "west elm",
          "wmf",
          "xenos",
          "yata\u015F",
          "yata\u015F bedding",
          "yves delorme",
          "zg raiffeisen",
          "zg raiffeisen baustoffe",
          "zg raiffeisen markt",
          "zurbr\xFCggen"
        ]
      ],
      [
        "pets",
        [
          "anicura",
          "megazoo"
        ]
      ],
      [
        "bus-train",
        [
          "arriva",
          "augsburger verkehrs- und tarifverbund",
          "barnimer busgesellschaft",
          "batik solo trans",
          "big bus tours",
          "blablabus",
          "braunschweiger verkehrs-gmbh",
          "busverkehr emsland-mitte/nord",
          "bv emsland-mitte/nord",
          "b\xFCrgerbus fredenbeck",
          "b\xFCrgerbus remscheid",
          "cebus",
          "ch-direct",
          "ch-integral",
          "chemins de fer luxembourgeois",
          "die \xF6ffies",
          "die \xF6ffis",
          "dingolfinger regionalbusnetz",
          "dlov",
          "donau-iller-nahverkehrsverbund",
          "eurobahn",
          "eurocity",
          "euronight",
          "european sleeper",
          "filsland mobilit\xE4tsverbund",
          "filsland mobilit\xE4tsverbund gmbh",
          "freiburger verkehrs ag",
          "gemeinschaftstarif mecklenburgische seenplatte",
          "gro\xDFraum-verkehr hannover",
          "h3nv",
          "heidenheimer tarfivverbund",
          "heidenheimer tarifverbund",
          "idbus",
          "inselbus norderney",
          "invg",
          "ivrpv",
          "kalb-linien",
          "keolis",
          "kissingen mobil",
          "koleje dolno\u015Bl\u0105skie",
          "kombus",
          "kooperationsgemeinschaft \u201Evorpommern\u201C",
          "kreisverkehr schw\xE4bisch hall",
          "landkreislinien schwandorf",
          "leo express",
          "luxemburgische eisenbahnen",
          "mad t\u0159eb\xED\u010D",
          "magdeburger regionalverkehrsverbund",
          "marego",
          "meininger busbetrieb",
          "mhd dpmml",
          "mhd jablonec nad nisou",
          "mhd jihlava",
          "mhd liberec",
          "mhd opava",
          "mhd prost\u011Bjov",
          "mhd p\xEDsek",
          "mhd uhersk\xE9 hradi\u0161t\u011B",
          "mhd v pardubic\xEDch",
          "mhd \u010Desk\xE1 l\xEDpa",
          "m\xFCnchner verkehrs- und tarifverbund",
          "nahbus nordwestmecklenburg gmbh",
          "nahverkehrsverbund schleswig-holstein",
          "nationale gesellschaft der luxemburgischen eisenbahnen",
          "ostalbmobil",
          "ouibus",
          "ovg sonneberg",
          "regiojet",
          "regionalverkehr allg\xE4u",
          "regionalverkehr oberbayern",
          "rgtr",
          "rhein-nahe nahverkehrsverbund",
          "rhein-neckar-verkehr",
          "rovg",
          "rvs regionalbusverkehr s\xFCdwest gmbh",
          "soci\xE9t\xE9 nationale des chemins de fer luxembourgeois",
          "stadt-bus-verkehr straubing",
          "stadtverkehr rosenheim",
          "stendalbus",
          "suburbano",
          "swisspass",
          "sylter linienverkehr",
          "s\xFCdwestbus",
          "tarifverbund ortenau",
          "tecl",
          "transporte urbano de linares",
          "tuticket",
          "t\xF3rshavn",
          "vag verkehrs-aktiengesellschaft n\xFCrnberg",
          "verbundtarif donauwald",
          "verbundtarif region braunschweig",
          "verkehrs- und tarifgemeinschaft ostharz",
          "verkehrs- und tarifverbund stuttgart",
          "verkehrs-gemeinschaft landkreis freudenstadt",
          "verkehrsbetriebsgesellschaft passau",
          "verkehrsunternehmen wartburgmobil",
          "verkehrsunternehmens-verbund mainfranken",
          "ver\xADkehrs\xADver\xADbund gro\xDF\xADraum n\xFCrn\xADberg",
          "vg rd-eck",
          "vge-s\xFCd",
          "vwg des \xF6pnv s\xF6mmerda",
          "waldshuter tarifverbund",
          "werrabus",
          "westfalentarif",
          "xe bu\xFDt h\u1EA3i ph\xF2ng",
          "zarz\u0105d transportu metropolitalnego",
          "zvon",
          "\xF6ffies",
          "\xF6ffis"
        ]
      ],
      [
        "car-fuel",
        [
          "1a autoservice",
          "afriquia",
          "alliance tire company",
          "ampup",
          "apollo tyres",
          "auto-teile-unger",
          "autofit",
          "bee charging solutions",
          "beyfin",
          "bft",
          "bike-energy",
          "bp america",
          "bp connect",
          "bp gas station",
          "bridgestone",
          "bridgestone india",
          "campsa",
          "chargeone",
          "chargepoint",
          "circle k",
          "citgo",
          "coles express",
          "e-wald",
          "e-wald gmbh",
          "eemobility",
          "eemobility gmbh",
          "ehrle",
          "engie vianeo",
          "eni",
          "eni station",
          "eni wash",
          "euromaster",
          "eurooil",
          "everfuel",
          "evgateway",
          "fastned",
          "gr\xF8nn kontakt",
          "intermarch\xE9 contact",
          "intermarch\xE9 super",
          "ionity",
          "ionity gmbh",
          "junited autoglas",
          "k\xE4rcher clean park",
          "lukoil",
          "mer germany gmbh",
          "milence",
          "milence charging hub",
          "motrio",
          "neste",
          "neste oil",
          "newmotion",
          "nio power",
          "nio power charger",
          "nio power destination",
          "nio power swap",
          "nordoel",
          "novacharge",
          "novus glass",
          "opconnect",
          "orlen",
          "orlen express",
          "oxxo",
          "oxxo gas",
          "petrol ofisi",
          "petrolimex",
          "petronas",
          "pitstop",
          "pneuhage",
          "pneumobil",
          "ptt station",
          "puma energy",
          "pv automotive",
          "quick reifendiscount",
          "quiktrip",
          "quiktrip corporation",
          "racetrac",
          "repsol",
          "rubis",
          "safeway fuel station",
          "sb tank",
          "superwash",
          "swtch",
          "tamoil",
          "tamoil italia spa.",
          "tankpool24",
          "tesla destination charger",
          "tesla france sarl",
          "tesla wall connector",
          "texaco",
          "texaco service station",
          "texaco with techron",
          "tinq",
          "totalerg",
          "ubitricity",
          "ubitricity gmbh",
          "ultramar",
          "valero",
          "verg\xF6lst",
          "vianor",
          "wintec autoglas",
          "wm fahrzeugteile",
          "zg raiffeisen energie"
        ]
      ],
      [
        "taxi-sharing",
        [
          "cambio autodelen",
          "deer gmbh",
          "donkey republic",
          "metropolradruhr",
          "mvgmeinrad",
          "regiorad stuttgart",
          "scouter",
          "sigo",
          "sigo e-lastenrad sharing",
          "sigo e-lastenrad standort",
          "sprottenflotte",
          "stattauto m\xFCnchen",
          "tink konstanz",
          "twsrad",
          "usedomrad",
          "velocity aachen",
          "youbike"
        ]
      ],
      [
        "travel",
        [
          "a&o",
          "adina hotels",
          "akzent hotels",
          "alila",
          "alltours",
          "alua",
          "alua hotels & resorts",
          "andaz",
          "art'otel",
          "autograph collection",
          "b&b hotels",
          "banyan tree",
          "barcel\xF3 hotels & resorts",
          "bed & breakfast hotels",
          "belmond",
          "best western",
          "best western hotels & resorts",
          "best western plus",
          "best western premier",
          "budget car rental",
          "bw premier collection",
          "bw signature collection",
          "catalonia hotels & resorts",
          "centro hotels",
          "clayton hotels",
          "club med",
          "club wyndham",
          "comfort suites",
          "courtyard marriott",
          "crowne plaza",
          "curio collection",
          "curio collection by hilton",
          "days inn",
          "delta hotels",
          "dertour",
          "design hotels",
          "destination by hyatt",
          "deutsches jugendherbergswerk",
          "diamond resorts",
          "dollar car rental",
          "dollar rent a car",
          "dorint",
          "doubletree",
          "easyhotel",
          "enterprise car rental",
          "eurostars",
          "eurostars hotels",
          "executive residency",
          "fairmont",
          "flair hotels",
          "flair hotels ev",
          "flight centre",
          "four points by sheraton",
          "four points flex by sheraton",
          "four seasons",
          "garner hotels",
          "golden tulip",
          "grand hyatt",
          "green motion car rental",
          "gut-gebucht",
          "h-hotels",
          "h10 hotels",
          "hertz car rental",
          "hertz rent a car",
          "hilton",
          "hilton garden inn",
          "hilton grand vacations",
          "hilton hotels & resorts",
          "holiday inn",
          "holiday inn express",
          "holiday inn express & suites",
          "hoteles meininger",
          "howard johnson",
          "hyatt",
          "hyatt centric",
          "hyatt house",
          "hyatt place",
          "hyatt regency",
          "ibis",
          "ibis budget",
          "ibis styles",
          "innside by meli\xE1",
          "intercityhotel",
          "intercontinental",
          "intercontinental hotels & resorts",
          "jdv by hyatt",
          "jo&joe",
          "jufa hotels",
          "jurys",
          "jurys inn",
          "jw marriott",
          "jw marriott hotels",
          "kempinski",
          "kimpton",
          "kuoni",
          "langham hotels & resorts",
          "le m\xE9ridien",
          "leonardo hotels",
          "localiza",
          "logis hotels",
          "ltur",
          "marriott",
          "marriott autograph collection",
          "marriott vacation club",
          "me by meli\xE1",
          "me melia",
          "meli\xE1",
          "meli\xE1 hotels & resorts",
          "mercure",
          "mercure hotels",
          "mgallery",
          "motel one",
          "moxy",
          "nh collection hotels",
          "nh hotels",
          "nhow",
          "novotel",
          "opel rent",
          "oyo",
          "oyo hotels",
          "oyo rooms",
          "pan pacific",
          "park hyatt",
          "park inn",
          "park inn by radisson",
          "park plaza hotels",
          "parkroyal",
          "premier inn",
          "premi\xE8re classe",
          "pullman",
          "radisson",
          "radisson blu",
          "radisson collection",
          "radisson hotels",
          "radisson hotels americas",
          "radisson red",
          "ramada",
          "reiseland",
          "relais & ch\xE2teaux",
          "renaissance hotels",
          "residence inn",
          "ringhotels",
          "ritz carlton",
          "riu",
          "romantik hotels",
          "romantik hotels & restaurants",
          "scandic",
          "scandic hotels",
          "sheraton",
          "six senses",
          "sofitel",
          "spark by hilton",
          "st christopher's inn",
          "st. regis",
          "sta travel",
          "starcar",
          "staycity",
          "staycity aparthotel",
          "staycity aparthotels",
          "super 8 by wyndham",
          "swiss-belhotel",
          "swiss-belinn",
          "swiss\xF4tel",
          "the hoxton",
          "the niu",
          "the ritz",
          "the ritz-carlton",
          "the unbound collection by hyatt",
          "the westin",
          "thrifty car rental",
          "toyoko inn",
          "trademark by wyndham",
          "trademark collection",
          "trademark wyndham",
          "tribute portfolio",
          "tryp",
          "tui",
          "tui reisecenter",
          "unbound collection",
          "unbound hyatt",
          "van der valk",
          "vienna house",
          "voco",
          "w hotels",
          "waldorf astoria",
          "waldorf astoria hotels & resorts",
          "westin",
          "westin hotels & resorts",
          "worldhotel",
          "worldhotels",
          "wyndham",
          "wyndham garden",
          "wyndham grand",
          "zleep hotels"
        ]
      ],
      [
        "health",
        [
          "ace & tate",
          "aktivoptik",
          "alphega pharmacy",
          "amplifon",
          "amplifon deutschland gmbh",
          "amplifon france",
          "audika",
          "becker + fl\xF6ge",
          "dentix",
          "distri club medical",
          "easyapotheke",
          "eyes + more",
          "eyes&more",
          "fielmann",
          "geers",
          "imd berlin",
          "meindentist",
          "mister spex",
          "neuroth",
          "opticalia",
          "specsavers",
          "specsavers opticians",
          "synlab",
          "unilabs",
          "vision express",
          "vitakustik"
        ]
      ],
      [
        "sports-fitness",
        [
          "9round",
          "a3 sport",
          "beat81",
          "bodystreet",
          "crossfit",
          "decathlon",
          "easyfitness",
          "equiva",
          "fitbox",
          "fitinn",
          "fitseveneleven",
          "fitshop",
          "hapik",
          "hervis",
          "hervis sport",
          "hervis sports",
          "hoka",
          "holmes place",
          "ifly",
          "injoy",
          "intersport",
          "kr\xE4mer pferdesport",
          "k\xF6rperformen",
          "mrs. sporty",
          "skiset",
          "sport 2000",
          "sport-tiedje",
          "sports direct",
          "sportscheck",
          "sportsdirect dot com",
          "sportsdirect.com",
          "stadium sports store",
          "the hapik group",
          "topgolf",
          "wellyou"
        ]
      ],
      [
        "personal-care",
        [
          "aesop",
          "avon",
          "bath & body works",
          "bobbi brown",
          "diptyque'",
          "equivalenza",
          "esanelle",
          "essanelle",
          "faberlic",
          "guinot",
          "hair express",
          "hairkiller",
          "house of hair",
          "inglot",
          "itstyle",
          "jo malone",
          "jurlique",
          "kiehl's",
          "kiehl's since 1851",
          "kiko milano",
          "klier",
          "l'occitane",
          "l'occitane en provence",
          "mac cosmetics",
          "malin+goetz",
          "morphe",
          "nature republic",
          "no+vello",
          "oldboy",
          "oriflame",
          "parf\xFCmerie becker",
          "parf\xFCmerie pieper",
          "pupa milano",
          "qb house",
          "rituals",
          "rituals cosmetics",
          "sabon",
          "saint algue",
          "sassoon salon",
          "schuback",
          "schuback parf\xFCmerien",
          "sephora",
          "shiseido",
          "stadtparf\xFCmerie pieper",
          "stylebox",
          "stylebox klier",
          "styleboxx",
          "styleboxx klier",
          "sunpoint",
          "super cut",
          "the body shop",
          "toni & guy",
          "top hair",
          "ziaja"
        ]
      ],
      [
        "going-out",
        [
          "belushi's",
          "brewdog",
          "coyote ugly",
          "coyote ugly saloon"
        ]
      ],
      [
        "entertainment",
        [
          "cinemark",
          "cinemotion",
          "cineplex",
          "cin\xE9polis",
          "fox in a box",
          "legoland",
          "legoland discovery centre",
          "uci kinowelt"
        ]
      ],
      [
        "hobbies",
        [
          "boesner",
          "b\xFCcher pustet",
          "fahrrad xxl",
          "games workshop",
          "hugendubel",
          "little john bikes",
          "lumas",
          "mayersche",
          "osiander",
          "readshop",
          "tokyobike",
          "trek bicycle",
          "tsutaya",
          "warhammer",
          "whsmith",
          "wolle r\xF6del",
          "yellowkorner",
          "zweirad-center stadler"
        ]
      ],
      [
        "clothes",
        [
          "& other stories",
          "5.11 tactical",
          "585 gold",
          "a. lange & s\xF6hne",
          "abc schuh-center",
          "abercrombie & fitch",
          "abercrombie kids",
          "adidas",
          "adidas original",
          "adidas originals",
          "aeropostale",
          "agent provocateur",
          "aldo shoes",
          "alexander mcqueen",
          "allbirds",
          "amo's style",
          "anson's",
          "apm monaco",
          "ara shoes",
          "aristocrazy",
          "arket",
          "armani exchange",
          "asics",
          "athletes world",
          "aubade",
          "audemars piguet",
          "awg-modecenter",
          "ba&sh",
          "balenciaga",
          "baleno",
          "bally",
          "banana republic",
          "banana republic factory",
          "bata",
          "baume & mercier",
          "ben sherman",
          "bershka",
          "betty barclay",
          "bijou brigitte",
          "billabong",
          "bimba & lola",
          "bimba y lola",
          "birkenstock",
          "bleufor\xEAt",
          "blue tomato",
          "body glove",
          "boggi milano",
          "bogner",
          "bonita men",
          "bottega veneta",
          "brandy melville",
          "brax",
          "breitling",
          "breuninger",
          "brooks brothers",
          "brunello cucinelli",
          "bruno banani",
          "bugatti",
          "burberry",
          "calida",
          "calvin klein",
          "calzedonia",
          "camel active",
          "camp david",
          "canada goose",
          "canali",
          "carhartt work in progress",
          "carters babies and kids",
          "catimini",
          "celio",
          "charles v\xF6gele",
          "chaumet",
          "claire's stores",
          "claires accessories",
          "claudie pierlot",
          "coach new york",
          "coach ny",
          "coccinelle",
          "coccodrillo",
          "cole haan",
          "cosmoparis",
          "cotton on body",
          "cotton on kids",
          "cot\xE9lac",
          "crocs",
          "defacto",
          "deichmann",
          "desigual",
          "dkny",
          "doc marten",
          "doc martens",
          "doctor marten",
          "doctor martens",
          "dolce & gabbana",
          "dolce and gabana",
          "dolce and gabanna",
          "dolce and gabbanna",
          "dolce y gabana",
          "dolce y gabanna",
          "dolce y gabbana",
          "dolce y gabbanna",
          "donna karan",
          "donna karan new york",
          "dr. martens",
          "dress barn",
          "du pareil au m\xEAme",
          "dune london",
          "dunhill",
          "ecco shoes",
          "elena mir\xF2",
          "elisabetta franchi",
          "emilio adani",
          "emporio armani",
          "engbers",
          "ermenegildo zegna",
          "ernsting's family",
          "escada",
          "esotiq",
          "essentiel antwerp",
          "etam",
          "eterna",
          "etro",
          "falconeri",
          "fendi",
          "fila",
          "foot locker",
          "foot locker europe",
          "foot solutions",
          "forever 21",
          "french connection",
          "fusalp",
          "fussl",
          "g-star",
          "g-star raw",
          "gap kids",
          "geox",
          "gerry weber",
          "giorgio armani",
          "givenchy",
          "golden goose",
          "gucci",
          "gudrun sj\xF6d\xE9n",
          "guess accessories",
          "g\xF6rtz",
          "g\xF6rtz 17",
          "hackett london",
          "halfprice",
          "hallhuber",
          "hanesbrands",
          "happy socks",
          "havaianas",
          "helly hansen",
          "herzog & br\xE4uer",
          "hollister",
          "house of hoops",
          "hugo boss",
          "humanic",
          "hunkem\xF6ller",
          "hush puppies",
          "iblues",
          "international watch co",
          "international watch company",
          "intimissimi",
          "intimissimi uomo",
          "intrend",
          "izod",
          "jacadi",
          "jack & jones",
          "jaeger-lecoultre",
          "jd sports",
          "jil sander",
          "jimmy choo",
          "juwelier kraemer",
          "k und k schuh-center",
          "k+k schuh-center",
          "kalyan jewellers",
          "karl lagerfeld",
          "kate spade new york",
          "kate spade ny",
          "kenzo",
          "kiabi",
          "kids foot locker",
          "kooka\xEF",
          "koton",
          "la martina",
          "lacoste",
          "lc waikiki",
          "le coq sportif",
          "le slip fran\xE7ais",
          "lee cooper",
          "leguano",
          "leiser comfort",
          "liebeskind berlin",
          "liu jo",
          "loding",
          "longchamp",
          "loro piana",
          "louis vuitton",
          "luisa spagnoli",
          "lululemon",
          "maison margiela",
          "maje",
          "manfield",
          "marc cain",
          "marc o'polo",
          "marella",
          "marina rinaldi",
          "massimo dutti",
          "mavi",
          "mayer's markenschuhe",
          "mcm",
          "mctrek",
          "merrell",
          "mexx",
          "michael kors",
          "mister*lady",
          "modepark r\xF6ther",
          "momoni",
          "moncler",
          "monki",
          "moser trachtenwelt",
          "mountain warehouse",
          "mulberry",
          "my jewellery",
          "myshoes",
          "naf naf",
          "napapijri",
          "nautica",
          "new balance",
          "new yorker",
          "nike",
          "nike clearance store",
          "nike factory store",
          "nike well collective",
          "north sails",
          "ochnik",
          "oka\xEFdi",
          "old navy",
          "olymp & hades",
          "omoda",
          "only & sons",
          "orovivo",
          "orsay",
          "oshkosh",
          "oshkosh b'gosh",
          "ovs",
          "ovs kids",
          "oysho",
          "payless shoesource",
          "peek & cloppenburg",
          "pennyblack",
          "penti",
          "petit bateau",
          "phase eight",
          "pierre cardin",
          "pimkie",
          "pinko",
          "polo ralph lauren",
          "pom d'api",
          "porsche design",
          "prada",
          "princesse tam.tam",
          "promod",
          "pull & bear",
          "puma outlet",
          "punt roma",
          "quick schuh",
          "quicksilver",
          "quiksilver",
          "rainbow shops",
          "red wing shoes",
          "reebok",
          "regatta great outdoors",
          "rieker",
          "rimowa",
          "riu paris",
          "roberto cavalli",
          "rockport",
          "rolex",
          "s.oliver",
          "saint laurent",
          "salvatore ferragamo",
          "samsoe&samsoe",
          "samsonite",
          "sams\xF8e sams\xF8e",
          "san antonio shoe",
          "sas shoes",
          "schiesser",
          "schuh-mann",
          "schuhkay",
          "schuhpark",
          "scotch & soda",
          "sebago",
          "seidensticker",
          "sergent major",
          "shoe4you",
          "sigikid",
          "sinnleffers",
          "sinsay",
          "sisley",
          "sizeer",
          "skechers",
          "skechers usa",
          "sketchers",
          "sportmax",
          "stefanel",
          "stella mccartney",
          "street one",
          "stuart weitzman",
          "suitsupply",
          "superdry",
          "swarovski",
          "swatch",
          "sweaty betty",
          "s\xE9zane",
          "tag heuer",
          "tally weijl",
          "tamaris",
          "tartine et chocolat",
          "ted baker",
          "terranova",
          "tezenis",
          "the athlete's foot",
          "the kooples",
          "the north face",
          "the walking company",
          "thom browne",
          "tiffany & company",
          "timberland",
          "tissot",
          "tom tailor",
          "tommy hilfiger",
          "tommy hilfiger kids",
          "topman",
          "topshop",
          "tory burch",
          "tredy",
          "trigema",
          "tumi",
          "u s polo",
          "u.s. polo assn.",
          "ugg",
          "ugg / ugg australia",
          "ulla popken",
          "under armor",
          "under armour",
          "under armour youth",
          "uniqlo",
          "united colors of benetton",
          "urban outfitters",
          "vacheron constantin",
          "van heusen",
          "van laack",
          "vaude",
          "vero moda",
          "versace",
          "vertbaudet",
          "victoria's secret",
          "vilebrequin",
          "volcom",
          "wacoal",
          "walbusch",
          "weekend max mara",
          "wellensteyn",
          "wempe",
          "witt weiden",
          "wolford",
          "women's secret",
          "women'secret",
          "w\xF6hrl",
          "yours clothing",
          "zadig & voltaire",
          "zeeman",
          "zegna",
          "zilli",
          "\xE9ric bompard"
        ]
      ],
      [
        "electronics",
        [
          "bang & olufsen",
          "beko",
          "bose",
          "capi electronics",
          "coolblue",
          "devialet",
          "digicel",
          "electronicpartner",
          "euronics",
          "harman kardon",
          "hifi klubben",
          "holzleitner",
          "huawei",
          "inmotion",
          "jbl",
          "k&m elektronik",
          "la curacao",
          "leica",
          "lg electronics",
          "medimax",
          "melectronics",
          "miele",
          "oppo",
          "radioshack",
          "samsung",
          "xiaomi"
        ]
      ],
      [
        "shopping",
        [
          "aktionshaus wreesmann",
          "centershop",
          "dufry",
          "galeria",
          "galeria kaufhof",
          "galeria kaufhof gmbh",
          "galeries lafayette",
          "hema",
          "hema b.v.",
          "karstadt",
          "karstadt kaufhof",
          "karstadt warenhaus",
          "karstadt warenhaus gmbh",
          "kr\xFCmet",
          "manufactum",
          "mcarthurglen",
          "mcarthurglen designer outlet",
          "miniso",
          "muji",
          "m\xE4c-geiz",
          "pfennigpfeiffer",
          "postenb\xF6rse",
          "rusta",
          "westfield",
          "wreesmann",
          "wreesmann sonderpostenmarkt"
        ]
      ],
      [
        "gifts",
        [
          "elbenwald",
          "intertoys",
          "lego",
          "lego store",
          "picwictoys",
          "rofu kinderland",
          "smyths",
          "smyths toys",
          "spiele max",
          "steiff"
        ]
      ],
      [
        "education",
        [
          "berlitz",
          "comcave",
          "comcave.college",
          "sae institute",
          "wall street english"
        ]
      ],
      [
        "insurance",
        [
          "big gesundheit",
          "bundesinnungskrankenkasse",
          "bundesinnungskrankenkasse gesundheit",
          "ergo direktversicherung",
          "gm\xFCnder ersatzkasse",
          "handelskrankenkasse",
          "innungskrankenkasse brandenburg und berlin",
          "innungskrankenkasse nord",
          "mapfre",
          "prudential",
          "ruv",
          "saint-gobain betriebskrankenkasse",
          "vgh"
        ]
      ],
      [
        "taxes",
        [
          "lohi",
          "lohi bw",
          "steuerring"
        ]
      ],
      [
        "memberships",
        [
          "ig bau",
          "ig bce",
          "ig metall"
        ]
      ]
    ],
    plainVowelWords: [
      "fahre",
      "going",
      "kuchen"
    ]
  };

  // src/engine/sorting/shops.en.json
  var shops_en_default = {
    about: "Aresium's built-in shop list for the UK and the US, tried after the German list for payments imported under a GBP or USD home. Generated by scripts/build-shop-list.ts from scripts/shop-list.en.ts and the name-suggestion-index (nsi); do not edit by hand. Brand data \xA9 name-suggestion-index contributors, BSD-3-Clause (licence below).",
    nsi: {
      name: "name-suggestion-index",
      version: "8.0.20260918",
      generated: "2026-09-18T19:50:18.997Z",
      url: "https://cdn.jsdelivr.net/npm/name-suggestion-index@8.0.20260918/dist/json/nsi.min.json",
      sha256: "85752fb28977082f6e631636f1e9b8f97513947f75aaf1338c47ffa87207f513",
      homepage: "https://github.com/osmlab/name-suggestion-index",
      licence: "BSD-3-Clause",
      licenceText: [
        "Copyright 2026, name-suggestion-index contributors",
        "Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:",
        "1. Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.",
        "2. Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.",
        "3. Neither the name of the copyright holder nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.",
        'THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.'
      ]
    },
    rules: [
      [
        "kindergeld",
        [
          "child benefit"
        ],
        "in",
        [
          1
        ]
      ],
      [
        "salary",
        [
          "adp wage pay",
          "gusto pay",
          "net pay",
          "paychex",
          "payroll",
          "salary",
          "wages"
        ],
        "in",
        [
          6,
          5,
          4,
          7,
          2,
          1,
          3
        ]
      ],
      [
        "taxes",
        [
          "hm revenue & customs",
          "hm revenue and customs",
          "hmrc",
          "internal revenue service",
          "irs",
          "usataxpymt"
        ],
        "both",
        [
          2,
          3,
          1,
          5,
          4,
          6
        ]
      ],
      [
        "taxes",
        [
          "tax refund"
        ],
        "in",
        [
          1
        ]
      ],
      [
        "taxes",
        [
          "income tax",
          "property tax",
          "self assessment"
        ],
        "out",
        [
          2,
          3,
          1
        ]
      ],
      [
        "travel",
        [
          "car hire",
          "car rental",
          "rent a car",
          "rent-a-car"
        ],
        "out",
        [
          4,
          3,
          1,
          2
        ]
      ],
      [
        "rent",
        [
          "avalonbay",
          "clarion housing",
          "equity residential",
          "greystar",
          "iq student accommodation",
          "peabody trust",
          "student roost",
          "unite students"
        ],
        "both",
        [
          7,
          4,
          8,
          6,
          2,
          5,
          3,
          1
        ]
      ],
      [
        "rent",
        [
          "halls of residence",
          "housing association",
          "letting agent",
          "letting agents",
          "lettings",
          "monthly rent",
          "rent payment",
          "rent pmt",
          "room rent",
          "student accommodation"
        ],
        "out",
        [
          8,
          10,
          6,
          7,
          5,
          2,
          1,
          4,
          3,
          9
        ]
      ],
      [
        "utilities",
        [
          "affinity water",
          "anglian water",
          "british gas",
          "comed",
          "con ed",
          "con edison",
          "consolidated edison",
          "consumers energy",
          "dominion energy",
          "dte energy",
          "duke energy",
          "dwr cymru",
          "ecotricity",
          "edf energy",
          "eversource",
          "georgia power",
          "national grid",
          "northumbrian water",
          "ovo energy",
          "pacific gas and electric",
          "pg&e",
          "pgande",
          "pseg",
          "scottish power",
          "scottish water",
          "scottishpower",
          "severn trent",
          "shell energy",
          "so energy",
          "south east water",
          "south west water",
          "southern california edison",
          "southern water",
          "thames water",
          "tv licensing",
          "united utilities",
          "utility warehouse",
          "welsh water",
          "wessex water",
          "xcel energy",
          "yorkshire water"
        ],
        "both",
        [
          10,
          4,
          15,
          34,
          27,
          26,
          25,
          38,
          32,
          37,
          31,
          12,
          23,
          16,
          40,
          35,
          33,
          9,
          17,
          30,
          28,
          29,
          36,
          18,
          14,
          19,
          2,
          20,
          21,
          11,
          7,
          39,
          6,
          1,
          24,
          3,
          22,
          13,
          8,
          41,
          5
        ]
      ],
      [
        "utilities",
        [
          "council tax",
          "ctax",
          "tv licence",
          "water bill",
          "water department",
          "water dept",
          "water rates",
          "water utility"
        ],
        "out",
        [
          1,
          2,
          3,
          4,
          8,
          7,
          5,
          6
        ]
      ],
      [
        "internet-phone",
        [
          "at&t",
          "at&t mobility",
          "at&t wireless",
          "att bill payment",
          "att mobile",
          "att mobility",
          "att wireless",
          "boost mobile",
          "bt group",
          "centurylink",
          "charter communications",
          "comcast",
          "community fibre",
          "cox communications",
          "cricket wireless",
          "ee limited",
          "ee ltd",
          "frontier communications",
          "giffgaff",
          "hutchison 3g",
          "hyperoptic",
          "metropcs",
          "mint mobile",
          "plusnet",
          "sky broadband",
          "sky mobile",
          "smarty mobile",
          "talktalk",
          "tesco mobile",
          "verizon",
          "virgin media",
          "virgin mobile",
          "voxi",
          "vzwrlss",
          "xfinity"
        ],
        "both",
        [
          19,
          32,
          33,
          34,
          35,
          30,
          31,
          27,
          1,
          25,
          22,
          17,
          7,
          23,
          26,
          14,
          15,
          24,
          10,
          16,
          6,
          29,
          28,
          5,
          8,
          9,
          12,
          4,
          11,
          20,
          2,
          3,
          13,
          21,
          18
        ]
      ],
      [
        "car-fuel",
        [
          "dvla",
          "exxon",
          "exxonmobil"
        ],
        "both",
        [
          1,
          2,
          3
        ]
      ],
      [
        "car-fuel",
        [
          "gas station",
          "vehicle tax"
        ],
        "out",
        [
          2,
          1
        ]
      ],
      [
        "groceries",
        [
          "albertsons",
          "asda",
          "bj's",
          "bj's wholesale",
          "co-op food",
          "co-op group food",
          "coop food",
          "costco",
          "giant eagle",
          "giant food",
          "h-e-b",
          "iceland foods",
          "kroger",
          "m&s food",
          "m&s simply food",
          "meijer",
          "morrisons",
          "publix",
          "safeway",
          "sainsbury's",
          "sam's club",
          "samsclub",
          "trader joe's",
          "waitrose",
          "wal-mart",
          "walmart",
          "wegmans",
          "whole foods",
          "wholefds",
          "wm supercenter"
        ],
        "both",
        [
          18,
          2,
          30,
          27,
          6,
          5,
          7,
          15,
          22,
          21,
          20,
          8,
          14,
          10,
          9,
          19,
          4,
          17,
          16,
          1,
          28,
          29,
          11,
          3,
          24,
          23,
          26,
          12,
          13,
          25
        ]
      ],
      [
        "drugstore",
        [
          "boots the chemist",
          "boots the chemists",
          "cvs pharmacy",
          "duane reade",
          "rite aid",
          "superdrug",
          "walgreen",
          "walgreens"
        ],
        "both",
        [
          1,
          2,
          4,
          8,
          7,
          3,
          6,
          5
        ]
      ],
      [
        "shopping",
        [
          "argos",
          "home bargains",
          "john lewis & partners",
          "johnlewis.com",
          "macy's",
          "target.com",
          "walmart.com"
        ],
        "both",
        [
          1,
          2,
          3,
          4,
          7,
          5,
          6
        ]
      ],
      [
        "household",
        [
          "b&q",
          "home depot",
          "screwfix"
        ],
        "both",
        [
          1,
          3,
          2
        ]
      ],
      [
        "electronics",
        [
          "currys pc world"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "clothes",
        [
          "next directory",
          "next retail",
          "tj maxx"
        ],
        "both",
        [
          2,
          1,
          3
        ]
      ],
      [
        "coffee-snacks",
        [
          "costa coffee"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "eating-out",
        [
          "bj's brewhouse",
          "bj's restaurant",
          "bj's restaurants",
          "greggs"
        ],
        "both",
        [
          2,
          3,
          4,
          1
        ]
      ],
      [
        "eating-out",
        [
          "doordash",
          "grubhub",
          "just eat"
        ],
        "out",
        [
          2,
          3,
          1
        ]
      ],
      [
        "taxi-sharing",
        [
          "lyft"
        ],
        "out",
        [
          1
        ]
      ],
      [
        "bus-train",
        [
          "amtrak",
          "avanti west coast",
          "first bus",
          "firstbus",
          "lner",
          "mbta",
          "national rail",
          "nj transit",
          "septa",
          "tfl",
          "transport for london",
          "wmata"
        ],
        "both",
        [
          6,
          5,
          11,
          12,
          4,
          8,
          3,
          7,
          9,
          1,
          2,
          10
        ]
      ],
      [
        "travel",
        [
          "alaska airlines",
          "american airlines",
          "delta air lines",
          "jet2",
          "jet2holidays",
          "jetblue",
          "southwest airlines",
          "united airlines",
          "virgin atlantic"
        ],
        "both",
        [
          6,
          1,
          2,
          8,
          9,
          5,
          4,
          3,
          7
        ]
      ],
      [
        "insurance",
        [
          "admiral insurance",
          "allstate",
          "aviva",
          "blue cross blue shield",
          "churchill insurance",
          "direct line",
          "geico",
          "hastings direct",
          "liberty mutual",
          "progressive insurance",
          "state farm"
        ],
        "both",
        [
          5,
          3,
          6,
          11,
          8,
          7,
          1,
          9,
          10,
          4,
          2
        ]
      ],
      [
        "subscriptions",
        [
          "hulu",
          "sky digital",
          "sling tv"
        ],
        "both",
        [
          2,
          1,
          3
        ]
      ],
      [
        "fees",
        [
          "foreign transaction fee",
          "monthly service fee",
          "non-sterling transaction fee",
          "overdraft fee"
        ],
        "out",
        [
          3,
          1,
          4,
          2
        ]
      ],
      [
        "donations",
        [
          "american red cross",
          "british red cross",
          "cancer research uk"
        ],
        "both",
        [
          3,
          2,
          1
        ]
      ]
    ],
    merchants: [
      [
        "groceries",
        [
          "co-op",
          "giant",
          "iceland",
          "ralphs"
        ],
        "both",
        [
          3,
          2,
          1,
          4
        ]
      ],
      [
        "drugstore",
        [
          "boots",
          "cvs"
        ],
        "both",
        [
          1,
          2
        ]
      ],
      [
        "coffee-snacks",
        [
          "costa"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "internet-phone",
        [
          "bt",
          "ee",
          "spectrum",
          "three"
        ],
        "both",
        [
          1,
          2,
          4,
          3
        ]
      ],
      [
        "household",
        [
          "lowes"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "bus-train",
        [
          "greyhound",
          "stagecoach"
        ],
        "both",
        [
          1,
          2
        ]
      ],
      [
        "car-fuel",
        [
          "chevron"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "entertainment",
        [
          "odeon"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "hobbies",
        [
          "michaels"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "clothes",
        [
          "marshalls",
          "matalan",
          "schuh"
        ],
        "both",
        [
          1,
          2,
          3
        ]
      ],
      [
        "electronics",
        [
          "currys"
        ],
        "both",
        [
          1
        ]
      ],
      [
        "shopping",
        [
          "kohls",
          "sears",
          "target"
        ],
        "both",
        [
          2,
          3,
          1
        ]
      ],
      [
        "shopping",
        [
          "john lewis"
        ],
        "out",
        [
          1
        ]
      ]
    ],
    noBranches: [],
    reading: {
      billPhrases: [
        "autopay",
        "card srvc",
        "cc payment",
        "credit card payment",
        "credit card pmt",
        "epayment",
        "mastercard payment",
        "visa payment"
      ],
      cardWords: [
        "amex",
        "asda money",
        "bank",
        "barclaycard",
        "capital one",
        "card",
        "cc pmt",
        "citi",
        "citibank",
        "citicard",
        "citicards",
        "comenity",
        "creditcard",
        "mastercard",
        "mc payment",
        "mc pmt",
        "newday",
        "synchrony",
        "visa"
      ],
      moves: {
        "car-fuel": [
          "filling station",
          "fuel",
          "gas",
          "gasoline",
          "petrol",
          "pfs"
        ],
        health: [
          "pharmacy",
          "rx"
        ]
      },
      movesFrom: [
        "groceries",
        "shopping"
      ],
      personCategories: [
        "bus-train",
        "taxi-sharing",
        "travel"
      ],
      personWords: [
        "cash app",
        "cashapp",
        "transfer",
        "venmo",
        "xfer",
        "zelle"
      ],
      processors: [
        "tst"
      ],
      purchasePrefixes: [
        "card payment to",
        "check card",
        "checkcard",
        "contactless",
        "debit card purchase",
        "pos",
        "purchase",
        "purchase authorized on",
        "visa purchase"
      ],
      qualifierAliases: {
        "wm supercenter": "walmart"
      },
      shopCategories: [
        "car-fuel",
        "clothes",
        "coffee-snacks",
        "drugstore",
        "eating-out",
        "electronics",
        "entertainment",
        "gifts",
        "going-out",
        "groceries",
        "health",
        "hobbies",
        "household",
        "personal-care",
        "pets",
        "shopping",
        "sports-fitness"
      ]
    },
    brands: [
      [
        "groceries",
        [
          "1st stop",
          "99 ranch",
          "99 ranch market",
          "abc store",
          "abc stores",
          "allsup's",
          "allsup's convenience store",
          "alltown fresh",
          "aloha island mart",
          "alta convenience",
          "ameristop",
          "amigo puerto rico",
          "amigo supermarket",
          "amigos united",
          "angelo caputo's fresh markets",
          "b&m express",
          "bargain booze",
          "bargain booze select convenience",
          "bashas'",
          "bel air",
          "bellstores",
          "berkot's super foods",
          "bevmo!",
          "bi-lo",
          "big red stores",
          "binny's beverage depot",
          "boar's head",
          "bp shop",
          "brookshire brothers",
          "brookshire's",
          "budgens",
          "butera market",
          "byrne dairy",
          "byrne dairy & deli",
          "c-town supermarkets",
          "cavavin",
          "centra",
          "central convenience store",
          "cermak fresh market",
          "clapton craft",
          "clark's pump-n-shop",
          "clydebank co-operative",
          "co-op daily",
          "coen markets inc",
          "convenient food mart",
          "costcutter",
          "costcutters",
          "cruizers",
          "cub foods",
          "d&w fresh market",
          "d'agostino",
          "dari mart",
          "dash in",
          "davidstea",
          "day-today express",
          "dg market",
          "dierbergs",
          "dillons",
          "dollar general market",
          "dream dinners",
          "dunnes stores",
          "east of england co-op",
          "east of england co-operative foodstore",
          "el super",
          "erewhon",
          "family express",
          "family express corporation",
          "family fare",
          "family shopper",
          "family shopper stores",
          "fareway",
          "farm stores",
          "farmfoods",
          "fas mart",
          "fiesta mart",
          "fiiz drinks",
          "fine wine & good spirits",
          "food 4 less",
          "food lion",
          "foodmaxx",
          "foods co",
          "fresh thyme",
          "fresh thyme farmers market",
          "fry's food and drug",
          "fry's marketplace",
          "gelson's",
          "gfs marketplace",
          "gfs store",
          "good 2 go",
          "gordon food service",
          "gordon food service marketplace",
          "gordon food service store",
          "grape tree",
          "grocery outlet",
          "gulf express",
          "h mart",
          "hannaford",
          "harris teeter",
          "heron foods",
          "holland & barrett",
          "hy-vee",
          "ideal food basket",
          "iga extra",
          "j&h family stores",
          "jewel-osco",
          "jiffy mart",
          "joe's kwik marts",
          "kent kwik",
          "key food",
          "keystore express",
          "keystore more",
          "kim's convenience store",
          "king kullen",
          "king soopers",
          "king soopers marketplace",
          "krogers",
          "kta super stores",
          "la michoacana meat market",
          "lifestyle express",
          "lincolnshire co-op",
          "londis",
          "longdan",
          "lowe's market",
          "lowes foods",
          "m&s foodhall",
          "maison nicolas",
          "majestic wine",
          "majestic wine warehouse",
          "mariano's fresh market",
          "market of choice",
          "marks & spencer",
          "marks & spencer food",
          "marks & spencer foodhall",
          "martin's super markets",
          "mcccoll's",
          "mccolls",
          "mi pueblo",
          "mi pueblo food center",
          "mini-mart",
          "minit mart",
          "mitsuwa marketplace",
          "natural grocers",
          "new hampshire liquor & wine outlet",
          "new hampshire liquor & wine outlets",
          "new seasons",
          "new seasons market",
          "nh liquor & wine outlet",
          "nisa express",
          "nisa extra",
          "nisa local",
          "nisa retail",
          "northgate gonzalez",
          "northgate gonzalez market",
          "northgate market",
          "omaha steaks",
          "one-o-one",
          "par mar stores",
          "patel brothers",
          "pcc community market",
          "pcc community markets",
          "pete's market",
          "pick 'n save",
          "piggly wiggly",
          "plaid pantry",
          "planet organic",
          "premier express",
          "premier stores",
          "price chopper",
          "price rite",
          "produce junction",
          "quality mart",
          "raley's",
          "ranch 99",
          "ray's food place",
          "red apple food mart",
          "redner's",
          "redners warehouse market",
          "rosauers",
          "ruler foods",
          "save mart",
          "save mart supermarkets",
          "save-a-lot",
          "schnucks",
          "scotmid",
          "scotmid co-operative",
          "seafood city",
          "sf supermarket",
          "shop 'n save",
          "shop'n drive",
          "shoppers food & pharmacy",
          "shoprite",
          "shun fat supermarket",
          "simplyfresh",
          "smart & final",
          "smart & final extra!",
          "sprouts farmer market",
          "sprouts farmers market",
          "stater bros.",
          "stater brothers",
          "stewart's shops",
          "stinker stores",
          "stop & shop",
          "strack & van til",
          "stuckey's",
          "super 1 foods",
          "super h mart",
          "super one foods",
          "super target",
          "superior grocers",
          "supermercado amigo",
          "supervalu",
          "the co-operative food",
          "the food warehouse",
          "the fresh market",
          "the midcounties co-operative food",
          "the source bulk foods",
          "times supermarkets",
          "tom thumb",
          "tony's fresh market",
          "total wine",
          "town pump",
          "twin liquors",
          "united dairy farmers",
          "united grocery outlet",
          "united supermarkets",
          "virginia abc",
          "vons",
          "whittard of chelsea",
          "winco foods",
          "wine rack",
          "winemark",
          "winn-dixie",
          "woodman's markets",
          "yesway"
        ]
      ],
      [
        "drugstore",
        [
          "bodycare",
          "longs drugs",
          "savers drugstores",
          "semichem"
        ]
      ],
      [
        "eating-out",
        [
          "100 montaditos",
          "54th street",
          "99 restaurants",
          "abokado",
          "afuri",
          "al's beef",
          "aladdin's eatery",
          "all'antico vinaio",
          "amato's",
          "american deli",
          "arby's",
          "arctic circle",
          "arepa & co",
          "arooga's",
          "ask italian",
          "au bon pain",
          "a\xE7a\xED concept",
          "b-bop's",
          "back yard burgers",
          "bafang dumpling",
          "bag o' crab",
          "bahama breeze",
          "baja fresh",
          "banana tree",
          "bar + block",
          "barberitos",
          "barburrito",
          "bartaco",
          "basilico",
          "bcd tofu house",
          "beef o'brady's",
          "bella italia",
          "benihana",
          "benihana of tokyo",
          "bennigan's",
          "bertucci's",
          "big apple bagels",
          "bill miller bar-b-q",
          "biscuitville",
          "black angus",
          "black bear diner",
          "blake's lotaburger",
          "blimpie",
          "blue star donuts",
          "blue star doughnuts",
          "board & brew",
          "bobablastic",
          "bobalastic",
          "bojangles'",
          "bojangles' restaurants",
          "bonchon",
          "bone daddies",
          "boston market",
          "braum's",
          "breuger's",
          "breugger's",
          "brewingz",
          "bronson's burgers",
          "bruegger's bagels",
          "bruger's",
          "brugger's",
          "bubba gump shrimp company",
          "bubba's 33",
          "buca di beppo",
          "buffalo wild wings",
          "buffalo wings & rings",
          "bumpers drive-in",
          "burgerfi",
          "burgerfuel",
          "burgerim",
          "burgerville",
          "busaba",
          "busaba eathai",
          "butchies",
          "california tortilla",
          "caprinos",
          "capriotti's",
          "capriotti's sandwich shop",
          "captain d's",
          "carinios",
          "carinos italian",
          "carluccio's",
          "carrabba's",
          "cb old country store",
          "charleys cheesesteaks",
          "charleys cheesesteaks and wings",
          "charleys philly steaks",
          "cheddar's",
          "cheeburger cheeburger",
          "chevys fresh mex",
          "chick-fil-a",
          "chilango",
          "chimcking",
          "chopped leaf",
          "chopstix",
          "chopt",
          "chuck e. cheese",
          "chuck e. cheese's",
          "chuy's",
          "cicis",
          "claim jumper",
          "clean juice",
          "club mexicana",
          "coco di mama",
          "coco ichibanya",
          "condado tacos",
          "cook out",
          "cooper's hawk",
          "cosechas",
          "costa vida",
          "cosy club",
          "country kitchen",
          "country pride",
          "country waffles",
          "cousins subs",
          "cracker barrel",
          "crosstown donuts",
          "crosstown doughnuts",
          "d'angelo grilled sandwiches",
          "d'angelos",
          "d.p. dough",
          "dallas bbq",
          "davanni's",
          "dave & buster's",
          "daylight donuts",
          "del friscos",
          "del taco",
          "dibella's",
          "dibella's old fashioned submarines",
          "dibella's subs",
          "dickey's barbecue pit",
          "dickeys barbecue",
          "din tai fung",
          "dishoom",
          "district taco",
          "dog haus",
          "donatos",
          "doppio malto",
          "doubledave's",
          "doubledave's pizzaworks",
          "dough zone",
          "drake & morgan",
          "duck donuts",
          "duck doughnuts",
          "eat'n park",
          "eegee's",
          "eggslut",
          "ego mediterranean",
          "einstein bros",
          "einstein bros. bagels",
          "einstein brothers",
          "el meson",
          "el pollo loco",
          "el rinconsito",
          "el taco tote",
          "elephant bar",
          "epic wings",
          "epic wings n' things",
          "erbert & gerbert's",
          "everbowl",
          "evergreens salad",
          "extreme pita",
          "famous dave's",
          "famous daves bbq",
          "farmer boys",
          "farmer j",
          "farmhouse inns",
          "fatburger",
          "fatto a mano",
          "fatz",
          "fazoli's",
          "firehouse subs",
          "first watch",
          "flame broiler",
          "flat iron",
          "ford's garage",
          "foster's grille",
          "fosters freeze",
          "franco manca",
          "frankie & benny's",
          "freebirds",
          "freshii",
          "frisch's big boy",
          "fuddruckers",
          "fuzzy's taco shop",
          "galito's",
          "gator's dockside",
          "gen korean bbq",
          "giggling squid",
          "gino's east",
          "gioninos",
          "giraffe stop",
          "gold star chili",
          "golden chick",
          "golden corral",
          "golden corral buffet",
          "golden krust",
          "grandy's",
          "great american cookies",
          "great wraps",
          "gringo's mexican kitchen",
          "gringo's tex-mex",
          "guzman y gomez",
          "gyu-kaku",
          "haldiram's",
          "hangry joe's",
          "happy joe's",
          "happy lamb hot pot",
          "harry ramsden's",
          "hawksmoor",
          "home run inn",
          "honest burgers",
          "honey baked ham",
          "honey baked ham company",
          "hopdoddy",
          "hoss's family steak and sea",
          "hoss's steak & sea house",
          "hot 'n tender",
          "houlihan's",
          "house of blues",
          "hubbox",
          "huddle house",
          "huhot",
          "hungry howie's",
          "ike's love and sandwiches",
          "il fornaio",
          "in-n-out burgers",
          "ippudo",
          "iron skillet",
          "islands fine burgers & drinks",
          "itsu",
          "j. alexander's",
          "jack astor's",
          "jack in the box",
          "jack stack barbecue",
          "jalapeno tree",
          "jamba",
          "japanese canteen",
          "jason's deli",
          "jersey mike's subs",
          "jim 'n nick's",
          "jimboy's tacos",
          "jimmy john's",
          "joe's crab shack",
          "johnny carino's",
          "juan pollo",
          "juice it up!",
          "juice press",
          "juiceland",
          "just salad",
          "kebhouze",
          "keva juice",
          "kineya mugimaru",
          "king taco",
          "l&l drive-in",
          "l&l drive-inn",
          "l&l hawaiian barbecue",
          "l&l hawaiian bbq",
          "la place",
          "la salsa",
          "laredo taco company",
          "larry's giant subs",
          "las iguanas",
          "laughing planet",
          "lazy dog",
          "lee's sandwiches",
          "leeann chin",
          "legal sea foods",
          "lina stores",
          "lion's choice",
          "logan's roadhouse",
          "luby's",
          "lucille's smokehouse bbq",
          "lucilles",
          "lucilles bbq",
          "lupe tortilla",
          "lwowskie croissanty",
          "maggiano's little italy",
          "maid-rite",
          "manchu wok",
          "manhattan bagel",
          "manhattan bagels",
          "maple street biscuit company",
          "marie calendar",
          "marie calendar's",
          "marie callendar's",
          "marie callender's",
          "martin's bbq",
          "marugame seimen",
          "marugame udon",
          "mazzio's",
          "mcalister's deli",
          "mccormick & schmick's",
          "mccormick and schmick",
          "meat liquor",
          "meet fresh",
          "meizhou dongpo",
          "mellow mushroom",
          "mendocino farms",
          "meson sandwiches",
          "metro diner",
          "mezeh",
          "mighty quinn's",
          "mighty taco",
          "milio's",
          "miller & carter",
          "miller's ale house",
          "milo's hamburgers",
          "miss millie's",
          "mo-mo paradise",
          "mochinut",
          "moe's italian sandwiches",
          "mooyah",
          "morton's grille",
          "mountain mike's",
          "mowgli",
          "moxie's",
          "mr. hero",
          "mr. pretzels",
          "muchas gracias mexican food",
          "myungrang hotdog",
          "nando's",
          "nathans famous",
          "nation's giant hamburgers",
          "nice 2 meet u",
          "nice to meet you hot pot",
          "nick the greek",
          "noah's bagels",
          "noahs ny bagels",
          "north italia",
          "num pang",
          "n\xE9kter juice bar",
          "o'charley's",
          "ocean basket",
          "old country buffet",
          "on the border",
          "ono hawaiian bbq",
          "orange julius",
          "original pancake house",
          "original tommy's",
          "original tommy's world famous hamburgers",
          "osmow's",
          "p. terry's",
          "p.f. chang's",
          "pancheros",
          "panera bread",
          "panku streetfood",
          "papa gino's",
          "papa murphy",
          "papa murphy's",
          "pastini",
          "patroni",
          "patty & bun",
          "pei wei",
          "pei wei asian diner",
          "penn station",
          "pepe's",
          "pepe's franchising limited",
          "pepe's piri piri",
          "pf chang",
          "philadelphia pretzel factory",
          "philadelphia soft pretzel factory",
          "philly pretzel factory",
          "philly soft pretzel factory",
          "pick up stix",
          "pie five",
          "pieminister",
          "pieology",
          "pizzaexpress",
          "planet smoothie",
          "port of subs",
          "portillo's",
          "potbelly sandwich shop",
          "pressed juicery",
          "pretzel time",
          "pretzelmaker",
          "prezzo",
          "prezzo trading limited",
          "primanti bros.",
          "primohoagies",
          "purezza",
          "qdoba",
          "quaker steak & lube",
          "raising cane's",
          "red robin",
          "red robin gourmet burgers",
          "ribcrib",
          "robeks",
          "roberto's taco shop",
          "rocky rococo",
          "rodeo doughnuts",
          "rosati's",
          "round table",
          "rubio's",
          "ruby's diner",
          "rudy's bar-b-q",
          "rudy's barbecue",
          "rudy's bbq",
          "rudy's country store and bar-b-q",
          "rudy's country store and barbecue",
          "rudy's country store and bbq",
          "runza",
          "ruth's chris steak house",
          "r\u014Dti modern mediterranean",
          "salad and go",
          "saladworks",
          "saltgrass",
          "saltgrass steak house",
          "sankalp",
          "sarku japan",
          "schlotzsky's",
          "schlotzskys deli",
          "seasons 52",
          "shah's halal food",
          "shakeaway",
          "shipley do-nuts",
          "shoney's",
          "shoryu",
          "showmars",
          "silver diner",
          "sizzle pie",
          "sizzler",
          "skyline chili",
          "slapfish",
          "slim chickens",
          "smashburger",
          "smokey bones",
          "smoothie king",
          "snarf's sandwiches",
          "sneaky pete's",
          "sneaky pete's hotdogs",
          "sonny's bbq",
          "sourdough & co.",
          "spizzico",
          "steak 'n shake",
          "steak escape",
          "stoney river",
          "suki hana",
          "super chix",
          "supermac's",
          "sushidog",
          "sweetgreen",
          "taco bueno",
          "taco cabana",
          "taco casa",
          "taco del mar",
          "taco john's",
          "taco mayo",
          "taco palenque",
          "taco time",
          "taco time nw",
          "tacombi",
          "tacotote",
          "taqueria el rinconsito",
          "tasty crousty",
          "ted's hot dogs",
          "teddy's bigger burgers",
          "temple of seitan",
          "tender greens",
          "teriyaki madness",
          "tex mex",
          "texas roadhouse",
          "tha\xEF express",
          "the breakfast club",
          "the cheesecake factory",
          "the chopped leaf",
          "the flame broiler",
          "the great greek",
          "the halal guys",
          "the ivy collection",
          "the jalapeno tree",
          "the japanese canteen",
          "the kickin' crab",
          "the melting pot",
          "the old spaghetti factory",
          "the original pancake house",
          "the real greek",
          "the yard milkshake bar",
          "tijuana flats",
          "tim ho wan",
          "toby carvery",
          "togo's",
          "togo's sandwiches",
          "tonkotsu",
          "torchy's tacos",
          "true food kitchen",
          "tudor's biscuit world",
          "turtle bay",
          "twin peaks",
          "two hands",
          "two hands corn dog",
          "two hands corn dogs",
          "two hands seoul fresh corn dogs",
          "upper crust",
          "urban plates",
          "valentino's",
          "velvet taco",
          "victorico's",
          "village inn",
          "voodoo doughnut",
          "wahaca",
          "wahoo's fish taco",
          "west cornwall pasty co.",
          "western sizzlin'",
          "western sizzling",
          "wetzel's pretzels",
          "whataburger",
          "which wich?",
          "white castle",
          "wienerschnitzel",
          "winchell's donut house",
          "winchells donuts",
          "winchells doughnut house",
          "winchells doughnuts",
          "wing zone",
          "wings n things",
          "wingstop",
          "wingstreet",
          "wok a holic",
          "wok to walk",
          "wrapchic",
          "wraps & wings",
          "xi'an famous foods",
          "yard house",
          "yayoiken",
          "yoshinoya",
          "yum yum donuts",
          "yum yum doughnuts",
          "z!eats",
          "zambrero",
          "zaxby's",
          "zero degrees",
          "zhangliang spicy hot pot",
          "zia lucia",
          "zip's drive-in",
          "zizzi",
          "zoup!",
          "zo\xEBs kitchen"
        ]
      ],
      [
        "coffee-snacks",
        [
          "7 brew",
          "85 degrees",
          "85 degrees c",
          "85 degrees celsius",
          "abbott's frozen custard",
          "afters original",
          "ambala foods",
          "amy's ice creams",
          "andy's frozen custard",
          "aroma joe's",
          "bacio di latte",
          "bakers + baristas",
          "bakers delight",
          "bengong's tea",
          "blank street",
          "bloomsyard",
          "bob & berts",
          "boba guys",
          "boost juice",
          "boston tea party",
          "braganza tea",
          "bread ahead",
          "bruster's ice cream",
          "brusters",
          "brusters real ice cream",
          "buns from home",
          "burns the bread",
          "cake box",
          "candy tyme",
          "chagee",
          "chaiiwala",
          "change please",
          "chicha san chen",
          "cinnaholic",
          "clean eatz",
          "cobs bread",
          "colicci",
          "cookies by design",
          "cooplands",
          "cooplands quality baker",
          "crumbl cookies",
          "dippin' dots",
          "dutch bros",
          "dutch brothers",
          "eggfree cake box",
          "emack & boilios",
          "emack & bolio's",
          "fannie may",
          "gentlemen baristas",
          "gertrude hawk chocolates",
          "gigi's cupcakes",
          "gong cha",
          "graeter's",
          "great harvest bread company",
          "grom",
          "grom gelaterie artigianali",
          "handel's homemade ice cream",
          "handel's ice cream",
          "harris & hoole",
          "harris + hoole",
          "heine brothers'",
          "heytea",
          "honey dew",
          "honey dew donuts",
          "hteao",
          "hui lau shan",
          "human bean",
          "insomnia cookies",
          "it's boba time",
          "it'sugar",
          "jamaica blue",
          "jazen tea",
          "jeni's splendid ice creams",
          "jeremiah's italian ice",
          "junbi",
          "kaspa's",
          "kilwins",
          "kitanda",
          "kreation organic",
          "la michoacana",
          "llaollao",
          "lola's cupcakes",
          "lolli and pops",
          "lollicup",
          "macu",
          "macu tea",
          "mango mango dessert",
          "menchie's",
          "menchie's frozen yoghurt",
          "menchie's frozen yogurt",
          "mixue",
          "mixue ice cream & tea",
          "mooboo",
          "mrs. fields",
          "muffin break",
          "nana's green tea",
          "nero express",
          "nothing bundt cakes",
          "ole & steen",
          "orange leaf frozen yogurt",
          "paleteria la michoacana",
          "paris baguette",
          "peachwave",
          "peachwave self serve frozen yogurt",
          "peets",
          "perky blenders",
          "petit pret",
          "poundbakery",
          "puccino's",
          "ralph's italian ices",
          "ralphs famous italian ices and ice cream",
          "ralphs italian ice",
          "ralphs italian ices and ice cream",
          "red mango",
          "red ribbon",
          "redemption roasters",
          "rita's italian ice",
          "rita's italian ice & frozen custard",
          "ritas water ice",
          "rocket fizz",
          "rocky mountain chocolate factory",
          "salt & straw",
          "see's candies",
          "sees candy",
          "sharetea",
          "smallcakes",
          "sm\xF6oy",
          "somerset bakehouse",
          "somisomi",
          "sosweet",
          "sub zero",
          "sunright tea studio",
          "sweetfrog",
          "sweetfrog frozen yogurt",
          "sweetfrog premium frozen yogurt",
          "sweethoney dessert",
          "swensen's",
          "tapioca express",
          "tastea",
          "teapresso bar",
          "the baked bear",
          "the gentlemen baristas",
          "the human bean",
          "tom n toms",
          "tous les jours",
          "tp tea",
          "twistee treat",
          "urban baristas",
          "valerio's tropical bakeshop",
          "van leeuwen ice cream",
          "yo-chi",
          "yogurt mountain",
          "yogurtland",
          "yumilicious"
        ]
      ],
      [
        "internet-phone",
        [
          "c spire"
        ]
      ],
      [
        "household",
        [
          "10 thousand villages",
          "10,000 villages",
          "aaron's inc",
          "alsford",
          "american signature furniture",
          "amerisleep",
          "arhaus",
          "ashley furniture homestore",
          "ashley homestore",
          "ashley store",
          "aubuchon hardware",
          "badcock home furniture &more",
          "bassett furniture",
          "beacon roofing supply, inc",
          "bedmart",
          "benchmarx",
          "benchmarx kitchens & joinery",
          "bensons for beds",
          "blue diamond garden centres",
          "bob's discount furniture",
          "british heart foundation",
          "british heart foundation furniture & electrical",
          "british heart foundation home store",
          "bss group",
          "buildbase",
          "builders firstsource",
          "cabinets to go",
          "california closets",
          "carpet one",
          "carpet one floor & home",
          "carpetright",
          "chateau d'ax",
          "cort furniture outlet",
          "cort furniture rental",
          "crate & barrel",
          "crown decorating centre",
          "crown decorating centres",
          "design within reach",
          "designer sofas",
          "dfs furniture",
          "do it best hardware",
          "do it center",
          "dobbies",
          "dobbies garden centres",
          "dream doors",
          "dreams ltd.",
          "dunelm",
          "dunelm mill",
          "dunn edwards",
          "dunn edwards paint store",
          "dunn-edwards paints",
          "easy bathrooms",
          "eh smith",
          "f.w. webb home",
          "fabb furniture",
          "farmers home furniture",
          "fired earth",
          "floor & decor",
          "fortunoff backyard store",
          "frank webb home",
          "frank webb's bath center",
          "furniture village",
          "garden ridge",
          "harbor freight",
          "harbor freight tools",
          "havertys",
          "homebase",
          "homegoods",
          "homesense",
          "howarth timber",
          "howdens joinery",
          "jerome's furniture",
          "johnstone's decorating centre",
          "johnstones paints",
          "kelly moore homeowner shop",
          "kelly moore paint company",
          "kelly-moore paint",
          "kelly-moore paints",
          "kirkland's",
          "kirklands home",
          "kitchen collection",
          "kutchenhaus",
          "la-z-boy",
          "la-z-boy furniture gallery",
          "lamps plus",
          "laura ashley home",
          "lazy boy",
          "leyland sdm",
          "ll flooring",
          "lovesac",
          "lowes home improvement",
          "lumber liquidators",
          "magnet kitchens",
          "martin auto color",
          "mattress depot usa",
          "mattress firm",
          "mattress firm clearance",
          "mattress warehouse",
          "mattress world northwest",
          "mccoy's",
          "menards",
          "metro mattress",
          "miller paint",
          "mobalpa",
          "mor furniture",
          "motion industries",
          "national plastics",
          "ncf living",
          "nitori",
          "northern tool",
          "northern tool & equipment",
          "northern tool & equipment company",
          "northern tool & supply",
          "northern tool + equipment",
          "northern tools",
          "northern tools & equipment",
          "northern tools + equipment",
          "oak furnitureland",
          "old time pottery",
          "original mattress factory",
          "otter garden centres",
          "outdoor supply hardware",
          "pbteen",
          "ppg paints",
          "procook",
          "raymour & flanigan",
          "rent-a-center",
          "restoration hardware",
          "rodda paint",
          "rooms to go",
          "rooms to go kids",
          "select comfort",
          "select comfort / sleep number",
          "sleep experts",
          "sleep number",
          "sleep outfitters",
          "sofology",
          "sur la table",
          "tapi carpets",
          "ten thousand villages",
          "the conran shop",
          "the container store",
          "the range home leisure  & garden",
          "toolstation",
          "toolstation uk",
          "true value hardware",
          "tuesday morning",
          "tuff shed",
          "tuft & needle",
          "united carpets",
          "united carpets and beds",
          "value city furniture",
          "wickes",
          "wickes home improvement centres",
          "william sonoma",
          "williams-sonoma",
          "world market",
          "wren kitchens",
          "z gallerie"
        ]
      ],
      [
        "pets",
        [
          "banfield",
          "banfield pet hospital",
          "blue cross",
          "blue cross pet clinic",
          "bluepearl",
          "earthwise pet",
          "goddard vet group",
          "goddard veterinary group",
          "jollyes",
          "jollyes petfood superstore",
          "kahoots",
          "kahoots feed and pet",
          "kahoots pet store",
          "maidenhead aquatics",
          "medivet",
          "medivet the vets",
          "mud bay",
          "pet food express",
          "pet planet",
          "pet supermarket",
          "pet supplies plus",
          "pet valu",
          "petco",
          "petland",
          "petpeople",
          "pets at home",
          "pets at home ltd",
          "pets corner",
          "petsmart",
          "the pet hut",
          "vca animal hospital",
          "vca animal hospitals",
          "veg er for pets",
          "vetiq",
          "vetiq petcare",
          "vets4pets",
          "wellhaven",
          "wellhaven pet health",
          "wild birds unlimited"
        ]
      ],
      [
        "bus-train",
        [
          "abq ride",
          "ac transit",
          "acc transit",
          "acc transit bus",
          "advance transit",
          "aircoach",
          "al_huntsville",
          "alexandria transit company",
          "altamont corridor express",
          "altoona metro transit",
          "amtrack",
          "anaheim resort transit",
          "antelope valley transit authority",
          "area regional transit",
          "arlington transit",
          "athens clarke county transit",
          "athens transit",
          "augusta public transit",
          "augusta transit",
          "baltco loop",
          "baltimore county loop",
          "baltimore light raillink",
          "baltimore metro subwaylink",
          "bay area transportation authority",
          "beaumont municipal transit",
          "beaumont zip",
          "bee network",
          "ben franklin transit",
          "benton area transit",
          "berrys coaches",
          "big blue bus",
          "blacksburg transit",
          "bloomington transit",
          "borders network",
          "bristol, bath & the west",
          "broome county department of public transportation",
          "broome county transit",
          "bus \xE9ireann",
          "bus \xE9ireann dublin commuter",
          "butte regional transit",
          "campus area bus service",
          "cape ann transportation authority",
          "capital area transit",
          "capital area transit authority",
          "capital area transit system",
          "capital area transportation authority",
          "capital district transportation authority",
          "capital metro",
          "capital metropolitan transportation authority",
          "cascades east transit",
          "central new york regional transportation authority",
          "central pennsylvania transportation authority",
          "centre area transportation agency",
          "centro auburn",
          "centro oswego",
          "centro rome",
          "centro syracuse",
          "centro utica",
          "charleston area regional transportation authority",
          "charlotte area transit system",
          "charm city circulator",
          "chattanooga area regional transportation authority",
          "citrus connection",
          "city of anderson transit system",
          "clallam transit",
          "clovis transit",
          "clovis transit stageline",
          "coast rta",
          "columbia county rider",
          "community connector",
          "community transit",
          "commute.org",
          "commuter express",
          "connect public transit",
          "connect transit",
          "cooperative alliance for seacoast transportation",
          "county connection",
          "culver citybus",
          "dales & district",
          "dallas area rapid transit",
          "danville mass transit",
          "delaware transit corporation",
          "denton county transportation authority",
          "des moines area regional transit authority",
          "docklands light railway",
          "dublin commuter",
          "duluth transit authority",
          "eastern sierra transit",
          "el dorado transit",
          "elizabeth line",
          "ensign bus",
          "eurostar",
          "everett transit",
          "fairfax connector",
          "first essex",
          "first in essex",
          "first kernow",
          "first south west",
          "first transit",
          "first west of england",
          "first york",
          "foothill transit",
          "gary transit, inc. & gary intercity lines, inc.",
          "georgia regional transportation authority",
          "glasgow underground",
          "gloversville transit system",
          "go north east",
          "go south coast",
          "go-op",
          "gold coast transit",
          "grant transit authority",
          "grays harbor transit",
          "greater cleveland regional transit authority",
          "greater dayton regional transit authority",
          "greater lynchburg transit company",
          "green mountain transit",
          "greensboro transit agency",
          "greyhound lines",
          "gwinnett county transit",
          "harford transit link",
          "hawai'i county mass transit agency",
          "hele-on bus",
          "hinkley point",
          "hood river county transportation district",
          "hudson\u2013bergen light rail",
          "huntsville transit",
          "imperial valley transit",
          "indian river transit",
          "intercity transit",
          "interurban transit partnership",
          "island transit",
          "jackson transit authority",
          "jackson transit system",
          "jacksonville transportation authority",
          "jefferson transit",
          "josephine community transit",
          "kansas city area transportation authority",
          "kayak public transit",
          "kenosha area transit",
          "kern transit",
          "king county metro",
          "kings area regional transit",
          "kitsap transit",
          "lancaster local bus",
          "lane transit district",
          "lebanon transit",
          "lincoln county transit",
          "link transit",
          "london buses",
          "london overground",
          "london underground",
          "long island rail road",
          "longview transit",
          "lothian buses",
          "lothian city buses",
          "macatawa area express",
          "manchester metrolink",
          "maple grove transit",
          "marin transit",
          "maryland area regional commuter",
          "maryland transit administration",
          "mason transit",
          "maui bus",
          "megabus",
          "merrimack valley transit",
          "merseyrail",
          "merseytravel",
          "metro rta",
          "metro subwaylink",
          "metro transit",
          "metro west yorkshire",
          "metropolitan area express",
          "metropolitan transit system",
          "metropolitan transportation authority",
          "miami trolley",
          "michigan city municipal coach",
          "michigan city transit",
          "modesto area express",
          "monterey salinas transit",
          "montgomery area transit system",
          "morebus (bournemouth)",
          "mount adams transportation service",
          "mountain metro",
          "mountain metropolitan transit",
          "mta baltimore",
          "mta commuter bus",
          "mta express buslink",
          "mta flint",
          "mta local bus",
          "mta maryland",
          "mta new york city transit",
          "nassau inter-county express",
          "national express",
          "national express group",
          "national express group plc",
          "national express holding",
          "network rail",
          "new jersey transit",
          "new orleans regional transit authority",
          "new york city transit",
          "newark light rail",
          "nfta metro",
          "niagara frontier transportation authority",
          "north county transit district",
          "northern trains",
          "northern trains limited",
          "norwalk transit",
          "nyc transit",
          "oc bus",
          "omaha rapid bus transit",
          "orange county transportation authority",
          "ozark regional transit",
          "pacific transit system",
          "palm tran",
          "pasadena transit",
          "pierce transit",
          "plymouth citybus",
          "portland streetcar",
          "potomac and rappahannock transportation commission",
          "prentice of haddington",
          "preston bus",
          "public oregon intercity transit",
          "pueblo buses",
          "pueblo transit",
          "reading buses",
          "red rose transit authority",
          "regional transit service",
          "regional transportation authority",
          "regional transportation commission of southern nevada",
          "regional transportation district",
          "rhode island public transit authority",
          "richland county transit",
          "river valley metro mass transit district",
          "rivercities transit",
          "riverside transit agency",
          "rochester public transit",
          "rochester-genesee regional transportation authority",
          "rock region metro",
          "rock region metropolitan transit authority",
          "rockford mass transit district",
          "rogue valley transportation district",
          "rts genesee",
          "rts livingston",
          "rts ontario",
          "rts orleans",
          "rts seneca",
          "rts wayne",
          "rts wyoming",
          "ryde racine",
          "sacramento regional transit district",
          "saint lucie county transit division",
          "salem area mass transit district",
          "samtrans",
          "san diego metropolitan transit system",
          "san joaquin regional rail commission",
          "san luis obispo regional transit authority",
          "san mateo county transit district",
          "sandy area metro",
          "sangamon mass transit district",
          "santa barbara mtd",
          "santa clarita transit",
          "santa cruz metropolitan transit district",
          "santa maria regional transit",
          "santa ynez valley transit",
          "sarasota county area transit",
          "sb mtd",
          "scotrail",
          "sd travel",
          "sherman county community transit",
          "shuttle-um",
          "simplibus hull",
          "skagit transit",
          "skamania county transit",
          "somerset passenger solutions",
          "sound transit",
          "sound transit express",
          "south bend transportation corporation",
          "south clackamas transportation district",
          "southeast area transit district",
          "southern california regional rail authority",
          "southern vectis",
          "spokane transit authority",
          "springfield city area transit",
          "st. charles area transit",
          "stagecoach basingstoke",
          "stagecoach blackwater valley",
          "stagecoach cumbria & north lancashire",
          "stagecoach group",
          "stagecoach in cumbria",
          "stagecoach in lancashire",
          "stagecoach in lancaster",
          "stagecoach in merseyside",
          "stagecoach merseyside & south lancashire",
          "stagecoach midlands",
          "stagecoach on teesside",
          "stagecoach south west",
          "stagecoach west",
          "stanford transportation",
          "stark area regional transit authority",
          "staten island railway",
          "stephensons of essex",
          "strathclyde partnership for transport",
          "suffolk county transit",
          "sun metro",
          "sun tran",
          "sunline transit agency",
          "sunset empire transportation district",
          "the buses of somerset",
          "the malverns",
          "tillamook county transportation district",
          "tompkins consolidated area transit",
          "topeka metro",
          "torrance transit",
          "towson loop",
          "transit authority of river city",
          "translink",
          "translink metro",
          "translink ulsterbus",
          "transpennine",
          "transpennine express",
          "transport for cornwall",
          "transport for greater manchester",
          "travel cornwall",
          "travel south yorkshire",
          "treasure coast connector",
          "tri delta transit",
          "trimet",
          "trinity metro",
          "tulare county regional transit agency",
          "tuolumne county transit",
          "ulsterbus town services",
          "umass lowell",
          "umpqua public transportation district",
          "union city transit",
          "us national transit database id is 90032",
          "ut shuttle",
          "uta frontrunner",
          "valley metro",
          "vctc intercity",
          "virgin islands transit",
          "visalia transit",
          "volusia county public transit system",
          "waco transit system",
          "warrington's own buses",
          "washington metro",
          "washington metropolitan area transit authority",
          "waukesha metro",
          "west somerset railway",
          "west somerset railway plc",
          "western reserve transit authority",
          "westside express service",
          "whatcom transportation authority",
          "wichita transit",
          "winston-salem transit authority",
          "worcester regional transit authority",
          "yamhill county transit area",
          "yosemite area regional transportation system",
          "yuba-sutter transit"
        ]
      ],
      [
        "car-fuel",
        [
          "aamco",
          "aamco transmissions",
          "aamco transmissions and total car care",
          "advance auto parts",
          "al prime energy",
          "alltown",
          "aloha petroleum",
          "alprime",
          "american tire depot",
          "amoco",
          "applegreen",
          "applegreen electric",
          "arco",
          "as 24",
          "autozone",
          "baxter auto parts",
          "be.ev",
          "belle tire",
          "big brand tire & service",
          "big d oil",
          "big o tire",
          "big o tires",
          "blue beacon",
          "blue beacon truck wash",
          "bp pulse",
          "brakes plus",
          "buc-ee's",
          "bumper to bumper auto parts",
          "caliber auto care",
          "caliber collision",
          "carquest",
          "carroll motor fuels",
          "carrollfuel",
          "carstar",
          "carstar auto body repair experts",
          "casey's general store",
          "cefco",
          "cenex",
          "char.gy",
          "christian brothers automotive",
          "classic collision",
          "commercial tire",
          "conoco",
          "cooper tire & rubber company",
          "crash champions",
          "cumberland farms",
          "delta sonic",
          "diamond shamrock",
          "discount tire",
          "duck thru",
          "dunn tire",
          "eg on the move",
          "electrify america",
          "enmarket",
          "esb ecars",
          "essar",
          "essar enegry",
          "essar oil",
          "essar petroleum",
          "etb autocentres",
          "etb tyres",
          "euro car parts",
          "ev connect",
          "evgo",
          "evyve",
          "express oil change & tire engineers",
          "f1 autocentre",
          "fast stop (growmark)",
          "fastrac",
          "fleetpride",
          "flyers energy",
          "flying j",
          "flying j dealer",
          "flying j travel plaza",
          "formula 1 autocentre",
          "formula one autocentres",
          "fpl evolution",
          "friendly express",
          "gate petroleum",
          "geniepoint",
          "gerber collision & glass",
          "golden nozzle",
          "goodyear auto service center",
          "goodyear commercial tire & service centers",
          "grease monkey",
          "gridserve",
          "gsf car parts",
          "hackney light and power",
          "haffner's",
          "halfords",
          "halfords autocentre",
          "halfords store",
          "harvest energy",
          "hiq tyre services",
          "hiq tyres & autocare",
          "holiday oil",
          "huck's food & fuel",
          "hy-vee gas",
          "ingles gas express",
          "interstate batteries",
          "ionna",
          "irving oil",
          "jiffy lube",
          "kangaroo express",
          "king soopers fuel",
          "king soopers gas",
          "koi auto parts",
          "kum & go",
          "kwik fill",
          "kwik fit",
          "kwik shop",
          "kwik star",
          "kwik trip",
          "les schwab tire center",
          "les schwab tire centers",
          "loaf 'n jug",
          "love's alternative energy",
          "maaco",
          "maaco collision repair & auto painting",
          "mapco",
          "maverik",
          "mavis discount tire",
          "mavis tires & brakes",
          "meineke",
          "meineke car care",
          "mobil 1",
          "mobil 1 lube express",
          "modwash",
          "monro muffler",
          "monro muffler brake",
          "motor parts direct",
          "mr. tire",
          "murco",
          "murco petroleum",
          "murphy express",
          "murphy usa",
          "napa auto parts",
          "napa autocare",
          "napa autocare center",
          "napa autocare collision center",
          "napa autocare mechanical center",
          "napa autocare truck center",
          "national tyres and autocare",
          "national windscreens",
          "nouria",
          "o'reilly auto",
          "o'reilly auto parts",
          "oil can henry's",
          "oil changers",
          "pacific pride",
          "parts alliance",
          "pep boys",
          "petro stopping center",
          "phillips 66",
          "phillips 66 gas",
          "pilot dealer",
          "pilot travel center",
          "pilot travel centers",
          "pod point",
          "precision tune auto care",
          "procolor collision",
          "protyre",
          "qik-n-ez",
          "quickchek",
          "quik stop",
          "rhodes 101",
          "rivian",
          "rivian adventure network",
          "rivian service center",
          "rivian waypoints",
          "road ranger",
          "rotten robbie",
          "royal farms",
          "safelight auto glass",
          "safelite",
          "safelite autoglass",
          "sanel auto parts",
          "sanel napa",
          "sears auto center",
          "service king",
          "service king collision repair",
          "sheetz",
          "sinclair oil",
          "soapy noble",
          "source london",
          "speedee",
          "speedee oil change & auto service",
          "speedy glass",
          "speedy wash",
          "spinx",
          "strickland brothers",
          "strickland brothers 10 minute oil change",
          "sullivan tire",
          "sun auto service",
          "sunoco",
          "super wash",
          "surecharge",
          "take 5",
          "take 5 oil change",
          "terrible's diesel",
          "terrible's herbst",
          "the napa network",
          "the parts alliance",
          "thorntons",
          "tidal wave auto spa",
          "tire choice",
          "tire choice auto service center",
          "tire choice auto service centers",
          "tire discounters",
          "tire kingdom",
          "tire pros",
          "tire warehouse",
          "tires plus",
          "tommy's express",
          "tomthumb",
          "tops friendly markets",
          "tops gas",
          "town fair tire",
          "trillium cng",
          "trillium usa, gain clean fuel cng",
          "trojan energy",
          "tuffy",
          "tuffy auto service",
          "tuffy auto service center",
          "tuffy auto service centers",
          "tuffy service",
          "tuffy service center",
          "tuffy service centers",
          "tuffy tire and auto service",
          "tuffy tire and auto service center",
          "tuffy tire and auto service centers",
          "turkey hill",
          "udf fuel",
          "udf fuels",
          "usa gasoline",
          "valvoline",
          "valvoline express care",
          "vip tires",
          "vip tires and service",
          "weigel's",
          "weis gas n' go",
          "welcome break",
          "wesco",
          "wheel works",
          "xl parts",
          "xtra fuels",
          "xtramart"
        ]
      ],
      [
        "taxi-sharing",
        [
          "bay wheels",
          "bcycle",
          "belfast bikes",
          "bike chattanooga",
          "bike share connect",
          "bikenhv",
          "biki",
          "bluebikes",
          "breeze bike share",
          "brompton bike hire",
          "bruin bike share",
          "btnbikeshare",
          "bublr bikes",
          "capital bikeshare",
          "capmetro bikeshare",
          "cdphp cycle",
          "citi bike",
          "citrix cycle",
          "city bike liverpool",
          "cogo bike share",
          "explore bike share",
          "greenbike slc bikeshare",
          "gsbikeshare",
          "heartland b-cycle",
          "hirebikelincoln",
          "indego",
          "indiana pacers bikeshare",
          "ovo bikes",
          "oxonbikes",
          "peacehealth rides",
          "pikeride",
          "pogoh",
          "relay bike share",
          "rtc bike share",
          "rva bike share",
          "santander cycles",
          "swell cycle",
          "tar heel bikes",
          "valleybike"
        ]
      ],
      [
        "travel",
        [
          "americas best value inn",
          "americas best value inns",
          "americinn",
          "americinn lodge and suites",
          "arnold clark",
          "arnold clark car & van rental",
          "barrhead travel",
          "baymont",
          "baymont inn",
          "baymont inn & suites",
          "boarders by cobblestone",
          "britannia hotels",
          "budget host inn",
          "budget truck rental",
          "candlewood suites",
          "centerstone",
          "citizenm",
          "clarion pointe",
          "cobblestone hotels",
          "cobblestone inn & suites",
          "comfort inn",
          "comfort inn & suites",
          "country inn & suites",
          "cruise planners",
          "cruiseshipcenters international",
          "drury inn & suites",
          "econo lodge",
          "embassy suites",
          "even hotels",
          "everhome suites",
          "extended stay america",
          "fairfield inn",
          "fairfield inn & suites",
          "grupo barcel\xF3",
          "hampton inn & suites",
          "hawthorn suites",
          "hays travel",
          "home2 suites",
          "hometowne studios",
          "homewood suites",
          "hostelling international",
          "hostelling scotland",
          "iberostar",
          "iberostar hotels & resorts",
          "innkeeper's collection",
          "kampgrounds of america",
          "keywest inn",
          "knights inn",
          "koa holiday",
          "koa journey",
          "koa kampground",
          "koa resort",
          "la quinta",
          "la quinta inn",
          "la quinta inn & suites",
          "la quinta inns and suites",
          "liberty travel",
          "lotte hotels & resorts",
          "love's rv hookup",
          "macdonald hotels",
          "mainstay suites",
          "mama shelter",
          "microtel",
          "microtel inn",
          "microtel inn & suites",
          "miles morgan travel",
          "motel 6",
          "my place hotels",
          "outrigger hotels and resorts",
          "palace inn",
          "parkdean resorts",
          "practical car & van rental",
          "quality inn",
          "quality inn & suites",
          "quality rv resorts",
          "red lion",
          "red lion hotels",
          "red lion inn & suites",
          "red roof",
          "red roof inn",
          "rodeway inn",
          "scottish youth hostels association",
          "shilo inns",
          "signia",
          "sleep inn",
          "sleep inn & suites",
          "sonesta",
          "sonesta es suites",
          "sonesta select",
          "sonesta simply suites",
          "springhill suites",
          "staybridge suites",
          "suburban studios",
          "super 8",
          "surestay",
          "surestay collection",
          "surestay collection hotels",
          "surestay hotels",
          "surestay plus",
          "surestay studio",
          "syha hostelling scotland",
          "tapestry collection",
          "the co-operative travel",
          "thousand trails",
          "towneplace suites",
          "travelodge",
          "vagabond inn",
          "village hotels",
          "virgin holidays",
          "virgin hotels",
          "wingate inn",
          "woodspring suites",
          "yogi bear's jellystone park",
          "yotel",
          "your coop travel",
          "youth hostels association"
        ]
      ],
      [
        "health",
        [
          "advocate health care",
          "allied pharmacies",
          "allied pharmacy",
          "america's best contacts & eyeglasses",
          "aspen dental",
          "athletico",
          "athletico physical therapy",
          "ati physical therapy",
          "avicenna pharmacy",
          "bartell drugs",
          "beltone",
          "beltone hearing",
          "beltone hearing aid center",
          "beltone hearing aid service",
          "beltone hearing care center",
          "boots apotek",
          "boots opticians",
          "boots pharmacy",
          "boots uk",
          "bright now! dental",
          "brookshire brothers pharmacy",
          "brookshire's pharmacy",
          "bupa",
          "bupa dental care",
          "bupa dental centre",
          "carbon health",
          "castle dental",
          "clarkson eyecare",
          "clinical pathology laboratories",
          "clockwork pharmacy",
          "cohen's optical",
          "cohens chemist",
          "comfort dental",
          "connect hearing",
          "damira dental studios",
          "day lewis",
          "day lewis pharmacy",
          "dentalworks",
          "discount drug mart",
          "doctors of physical therapy",
          "eyemart express",
          "fred meyer pharmacy",
          "gentle dental",
          "giant pharmacy",
          "gohealth urgent care",
          "good neighbor pharmacy",
          "gordons chemists",
          "hannaford pharmacy",
          "health mart",
          "health mart pharmacy",
          "healthcare clinic",
          "hearusa",
          "hidden hearing",
          "hy-vee pharmacy",
          "iq laser vision",
          "jcpenney optical",
          "jhl pharmacies",
          "jhoots",
          "jhoots pharmacy",
          "jimmy fairly",
          "kids dental kare",
          "kinney drugs",
          "kool smiles",
          "labcorp",
          "lasikplus",
          "lasikplus vision center",
          "lenscrafters",
          "little clinic",
          "lloyds pharmacy",
          "marc's pharmacy",
          "md now urgent care",
          "medicap pharmacy",
          "merit dental",
          "midwest dental",
          "minuteclinic",
          "miracle-ear",
          "monarch dental",
          "mondovi dental",
          "my dentist",
          "my eyelab",
          "mydentist",
          "myeyedr.",
          "national seating & mobility",
          "northwestern medicine",
          "northwestern memorial healthcare",
          "numark",
          "numark pharmacy",
          "nvision",
          "nvision eye centers",
          "oakley vault",
          "optical center",
          "optical express",
          "paydens",
          "paydens pharmacy",
          "peak pharmacy",
          "pearle vision",
          "pharmaca",
          "quest diagnostics",
          "ray-ban",
          "rediclinic",
          "rochester regional health laboratories",
          "rochester regional health urgent care",
          "rowlands pharmacy",
          "rrh laboratories",
          "rrh urgent care",
          "sentara",
          "sentara health",
          "sentara healthcare",
          "shopko optical",
          "site for sore eyes",
          "smilekeepers",
          "solstice sunglasses",
          "stanton optical",
          "sutter health",
          "sutter surgery center",
          "sutter walk-in care",
          "svs vision",
          "takecare clinic",
          "target optical",
          "the lasik vision institute",
          "the little clinic",
          "the medicine shoppe",
          "therapydia",
          "thermo fisher scientific",
          "times pharmacy",
          "tlc laser eye centers",
          "tops pharmacy",
          "touchstone imaging",
          "touchstone medical imaging",
          "ur medicine labs",
          "ur medicine urgent care",
          "vein clinics of america",
          "vision source",
          "visionworks",
          "warby parker",
          "weldricks",
          "weldricks pharmacy",
          "well pharmacy",
          "wellnow urgent care",
          "western dental",
          "western dental kids",
          "willamette dental group"
        ]
      ],
      [
        "sports-fitness",
        [
          "[solidcore]",
          "academy sports + outdoors",
          "academy sports and outdoors",
          "american golf",
          "aqua-tots swim schools",
          "bannatyne health club",
          "barre3",
          "bear paddle swim school",
          "better leisure centres",
          "big 5",
          "big 5 sporting goods",
          "big blue swim school",
          "burn boot camp",
          "champs sports",
          "club champion",
          "corepower",
          "corporate hibbett sports",
          "cyclebar",
          "david lloyd clubs",
          "dick's house of sport",
          "dick's sporting goods",
          "dunham's sports",
          "emler swim school",
          "everlast gyms",
          "everyone active",
          "f45 training",
          "finish line",
          "fit4less",
          "foss swim school",
          "goldfish swim school",
          "golf galaxy",
          "hibbett sporting goods",
          "hibbett sports",
          "hotworx",
          "ilovekickboxing",
          "jazzercise",
          "jd gyms",
          "k1 speed",
          "kids first swim school",
          "kids first swim schools",
          "kidstrong",
          "laser quest",
          "le five",
          "life time athletic",
          "marathon sports",
          "modell's sporting goods",
          "modells",
          "nuffield health",
          "orangetheory",
          "peleton",
          "pga tour superstore",
          "places leisure",
          "play it again sports",
          "premier martial arts",
          "pro image sports",
          "psycle",
          "psycle london",
          "pure barre",
          "puregym",
          "rapha",
          "rock up",
          "runners need",
          "running room",
          "safesplash swim school",
          "soulcycle",
          "sports and leisure management ltd",
          "starting strength",
          "starting strength gyms",
          "stretch zone",
          "swimlabs swim school",
          "teamsport go karting",
          "teamsport karting",
          "the bar method",
          "the exercise coach",
          "the picklr",
          "title boxing club",
          "united taekwondo center",
          "villasport",
          "virgin active",
          "workout anytime",
          "x golf",
          "xercise4less",
          "youfit"
        ]
      ],
      [
        "personal-care",
        [
          "amazing lash studio",
          "amiri salon",
          "anthony vinc\xE9 nail spa",
          "aveda",
          "bareminerals",
          "benefit brow bar",
          "blue tit",
          "bluemercury",
          "body details",
          "brow art 23",
          "brow studio 7",
          "charlotte tilbury",
          "cost cutters",
          "deka lash",
          "drybar",
          "european wax center",
          "eyebrow plus",
          "fantastic sams",
          "fresh start laser clinic",
          "great clips",
          "hair cuttery",
          "holiday hair",
          "image studios",
          "indigo sun",
          "inkoff.me",
          "instyle",
          "jcpenny salon",
          "just cuts",
          "laser clinics",
          "laseraway",
          "madison reed",
          "mastercuts",
          "me spa",
          "merle norman cosmetics",
          "milan laser",
          "milan laser hair removal",
          "molton brown",
          "my salon suite",
          "o botic\xE1rio",
          "palm beach tan",
          "perfect brows",
          "perfect brows nyc",
          "perfect look hair salon",
          "perfect look salons",
          "perfumania",
          "regis salons",
          "removery",
          "restore hyper wellness",
          "rg salons",
          "rush hair",
          "rush hairdressers",
          "saje",
          "saloncentric",
          "skin laundry",
          "smartstyle",
          "smartstyle family hair salon",
          "smartstyle hair salons",
          "sola salon studios",
          "sola salons",
          "space nk",
          "space nk apothecary",
          "sport clips",
          "sport clips haircuts",
          "sports clips",
          "sun tan city",
          "supercuts",
          "tan republic",
          "tanning shop",
          "the fragrance shop",
          "the lash lounge",
          "the perfume shop",
          "the salon by instyle",
          "the ten spot",
          "th\xE9rapie clinic",
          "ulta",
          "ulta brow bar"
        ]
      ],
      [
        "going-out",
        [
          "adnams",
          "all bar one",
          "amber taverns",
          "bar louie",
          "bar louie restaurants",
          "belhaven pubs",
          "brewers fayre",
          "brewhouse & kitchen",
          "castle rock",
          "castle rock brewery",
          "chef & brewer",
          "craft union",
          "ember inns",
          "everards brewery",
          "everards of leicestershire",
          "flight club",
          "greene king",
          "greene king local pubs",
          "hall & woodhouse",
          "harveys brewery",
          "hive pubs",
          "hungry horse",
          "j.w. lees",
          "jd wetherspoon",
          "jd wetherspoons",
          "marston's",
          "marston's inns & taverns",
          "marston's pubs",
          "mcmenamins",
          "m\xE1sqmenos",
          "ojos locos",
          "ojos locos sports cantina",
          "palmers brewery",
          "pitcher & piano",
          "premium country pubs",
          "revoluci\xF3n de cuba",
          "robinsons brewery",
          "samuel smith's brewery",
          "schmizza public house",
          "shepherd neame",
          "simmons bar",
          "simmons bars",
          "sizzling pubs",
          "slug and lettuce",
          "st austell brewery",
          "st austell brewery pubs",
          "the blues kitchen",
          "the brass tap",
          "the craft beer co.",
          "thwaites pubs",
          "vino volo",
          "vintage inns",
          "wetherspoon",
          "wetherspoons"
        ]
      ],
      [
        "entertainment",
        [
          "alamo drafthouse cinema",
          "amc cinema",
          "amc cinemas",
          "amc theaters",
          "amc theatres",
          "b&b theaters",
          "b&b theatres",
          "bowlero",
          "caribbean cinemas",
          "century theaters",
          "century theatres",
          "cineworld",
          "drafthouse cinema",
          "escapology",
          "everyman cinemas",
          "harkins theaters",
          "harkins theatres",
          "ipic theaters",
          "landmark theaters",
          "landmark theatres",
          "marcus cinema",
          "marcus cinemas",
          "marcus theaters",
          "marcus theatres",
          "merlin cinemas",
          "movie tavern",
          "odeon cinema",
          "odeon cinemas",
          "picturehouse cinemas",
          "reading cinemas",
          "reel cinema",
          "reel cinemas",
          "regal cinema",
          "regal cinemas",
          "round1",
          "scott cinemas",
          "showcase cinema",
          "showcase cinemas",
          "six flags",
          "vue cinema",
          "vue cinemas"
        ]
      ],
      [
        "hobbies",
        [
          "a.c. moore",
          "balfe's bikes",
          "barnes & noble",
          "barnes & noble college",
          "castle fine art",
          "christian science reading room",
          "evans cycles",
          "foyles",
          "guitar center",
          "hobby lobby",
          "hobbycraft",
          "hobbytown",
          "hudson booksellers",
          "jo-ann stores",
          "joann fabric and craft stores",
          "joann fabric and crafts",
          "joann fabrics and crafts",
          "kinokuniya",
          "michaels stores",
          "music & arts",
          "rad power bikes",
          "seagull book",
          "sunrise records",
          "tgjones",
          "walther k\xF6nig",
          "waterstones"
        ]
      ],
      [
        "clothes",
        [
          "7 for all mankind",
          "accessorize",
          "alex and ani",
          "alice + olivia",
          "allen edmonds",
          "allsaints",
          "altar'd state",
          "american eagle outfitters",
          "american eagle outfitters / aeo canada co",
          "anatomie",
          "ann taylor loft",
          "anthropologie",
          "arc'teryx",
          "ardene",
          "aritzia",
          "as colour",
          "athleta",
          "babygap",
          "badrhino",
          "bass pro shops",
          "beaverbrooks",
          "ben bridge",
          "blue inc",
          "blue nile",
          "bob's stores",
          "bonmarch\xE9",
          "bonobos",
          "bonworth",
          "boot barn",
          "boux avenue",
          "brantano",
          "bras n things",
          "brighton collectibles",
          "buck mason",
          "buffalo exchange",
          "cabela's",
          "carhartt",
          "casual male xl",
          "charles tyrwhitt",
          "charlotte russe",
          "chemmanur international jewellers",
          "chico's off the rack",
          "chilli beans",
          "chisholm hunter",
          "chow tai fook",
          "christian louboutin",
          "christopher & banks",
          "citi trends",
          "city gear",
          "club monaco",
          "cotswold outdoor",
          "cotton traders",
          "crew clothing co.",
          "crew clothing company",
          "cycle gear",
          "daniel's jewelers",
          "david's bridal",
          "de fursac",
          "derimod",
          "designer shoe warehouse",
          "destination maternity",
          "discovery clothing company",
          "don roberto jewelers",
          "dooney & bourke",
          "dsw designer shoe warehouse",
          "dsw shoes",
          "dtlr",
          "duluth trading company",
          "dxl men's apparel",
          "earthbound trading company",
          "eastern mountain sports",
          "evereve",
          "everything but water",
          "express men",
          "f.hinds",
          "fabletics",
          "famous footwear",
          "fat face",
          "fj\xE4llr\xE4ven",
          "fleet feet",
          "footaction",
          "footasylum",
          "forever new",
          "francesca's",
          "fraser hart",
          "fred meyer jewelers",
          "free people",
          "g.h. bass & co.",
          "gabriel brothers",
          "gander mountain",
          "gander outdoors",
          "gap factory",
          "gap factory store",
          "go outdoors",
          "go outdoors express",
          "gorjana",
          "gymboree",
          "h. stern",
          "haggar clothing",
          "hannoush jewelers",
          "harry ritchie's",
          "helzberg diamonds",
          "hot topic",
          "indochino",
          "j. mclaughlin",
          "j.crew",
          "james avery jewelry",
          "janie & jack",
          "john fluevog shoes",
          "johnny was",
          "johnston & murphy",
          "jojo maman b\xE9b\xE9",
          "jones bootmaker",
          "jos bank",
          "jos. a. bank",
          "joseph a bank",
          "journeys kidz",
          "joyalukkas",
          "just sports",
          "kay jewelers",
          "kay jewelers outlet",
          "kujten",
          "l.l.bean",
          "la senza",
          "lane bryant",
          "lao feng xiang",
          "lilly pulitzer",
          "loft / ann taylor loft",
          "loft outlet",
          "lucky brand",
          "lukfook jewellery",
          "mackage",
          "madewell",
          "maidenform",
          "malabar gold and diamonds",
          "mandee",
          "marine layer",
          "men's wearhouse",
          "mens warehouse",
          "mint velvet",
          "monsoon accessorize",
          "morgan jewelers",
          "moshulu",
          "motherhood maternity",
          "na hoku",
          "naot",
          "new look",
          "new york & company",
          "nordstrom rack",
          "once upon a child",
          "pacsun",
          "pavers ltd",
          "pavers shoes",
          "pep&co",
          "plato's closet",
          "psycho bunny",
          "rack room shoes",
          "radley london",
          "raging bull",
          "rip curl",
          "river island",
          "road runner sports",
          "rodd & gunn",
          "roman originals",
          "rue21",
          "saltrock",
          "scrubs & beyond",
          "select fashions",
          "shane co.",
          "shiekh",
          "shoe carnival",
          "shoe department",
          "shoe department encore",
          "shoe dept.",
          "shoe dept. encore",
          "shoe palace",
          "shoe sensation",
          "shoe show",
          "shoe show mega",
          "shoe zone",
          "simply southern",
          "snow & rock",
          "snow+rock",
          "soft surroundings",
          "spanx",
          "sperry top sider",
          "sportsman's warehouse",
          "st. john outlet",
          "state & liberty",
          "stride rite",
          "sundance catalog",
          "t.m.lewin",
          "the buckle",
          "the children's place",
          "the edinburgh woollen mill",
          "the edinburgh woollen mill / ewm",
          "the shoe dept",
          "the vintage store",
          "the webster",
          "tog24",
          "tourneau",
          "tradehome",
          "tradehome shoes",
          "travismathew",
          "true religion",
          "uniform destination",
          "untuckit",
          "upwest",
          "van cleef & arpels",
          "van cleef & arples",
          "vineyard vines",
          "vuori",
          "warehouse shoe sale",
          "weird fish",
          "white house black market",
          "white stuff",
          "wilsons leather",
          "wynsors",
          "wynsors world of shoes",
          "xios",
          "xxi forever",
          "zales",
          "zumiez"
        ]
      ],
      [
        "electronics",
        [
          "3 store",
          "abc warehouse",
          "appliance repair by asurion",
          "b8ta",
          "batteries plus",
          "batteries plus bulbs",
          "best buy",
          "brookstone",
          "carphone warehouse",
          "disc replay",
          "disc traders",
          "jessops",
          "london camera exchange",
          "mega replay",
          "metro pcs / mpcs",
          "micro center",
          "p. c. richard & son",
          "pc richard",
          "pc world",
          "richer sounds",
          "simply mac",
          "the carphone warehouse",
          "three store",
          "total wireless",
          "u.s. cellular",
          "zagg"
        ]
      ],
      [
        "shopping",
        [
          "99 cent only stores",
          "99 cents only",
          "99 cents only stores",
          "american freight",
          "b&m bargains",
          "b&m bargains store",
          "b&m home store",
          "b&m home store with garden centre",
          "b&m stores",
          "bargain buys",
          "barneys new york",
          "beales",
          "bealls",
          "bealls outlet",
          "bealls outlets",
          "belk",
          "bi-mart",
          "big lots",
          "bloomingdale's",
          "boscov's",
          "burlington stores",
          "christmas tree shops",
          "daiso",
          "daiso japan",
          "daiso japan value store",
          "dd's discounts",
          "debenhams",
          "dillard's",
          "dirt cheap",
          "dollar general",
          "dollar general express",
          "dollar tree",
          "don don donki",
          "family dollar",
          "five below",
          "forman mills",
          "gordmans",
          "harvey norman",
          "house of fraser",
          "jcpenney",
          "jcpenny",
          "kmart",
          "kohl's department store",
          "marden's",
          "navy exchange",
          "neiman marcus",
          "nordstrom",
          "ocean state job lot",
          "ollie's bargain outlet",
          "onebelow",
          "onebeyond",
          "popshelf",
          "poundland",
          "poundstretcher",
          "qd stores",
          "r. p. home & harvest",
          "saks fifth avenue",
          "saks off 5th",
          "sears hometown",
          "sears hometown store",
          "sears hometown stores",
          "sears outlet",
          "sears outlet store",
          "sears outlet stores",
          "shopko",
          "stein mart",
          "stock+field",
          "tanger outlets",
          "teso life",
          "the 99 store",
          "the original factory shop",
          "wilko",
          "wilko / wilko retail limited",
          "wilko retail limited"
        ]
      ],
      [
        "gifts",
        [
          "american girl",
          "american greetings",
          "attic salt",
          "boxlunch",
          "bricks & minifigs",
          "build a bear",
          "build-a-bear workshop",
          "card centre",
          "card factory",
          "cards direct",
          "cardzone",
          "clinton cards",
          "disney store",
          "early learning center",
          "early learning centre",
          "edible arrangements",
          "go! games & toys",
          "hallmark gold crown",
          "hamleys",
          "harry & david",
          "hawkin's bazaar",
          "hickory farms",
          "paper kisses",
          "pop mart",
          "spencer gifts",
          "the disney store",
          "the entertainer",
          "the paper store",
          "toymaster",
          "toys r us"
        ]
      ],
      [
        "education",
        [
          "bach 2 rock",
          "bach to rock",
          "school of rock",
          "shane english school"
        ]
      ],
      [
        "insurance",
        [
          "a-max auto insurance",
          "a-plan insurance",
          "aaa insurance",
          "aflac",
          "american family",
          "american family insurance",
          "amfam",
          "assuredpartners",
          "bankers life",
          "comparion insurance agency",
          "country financial",
          "direct auto insurance",
          "erie insurance",
          "erie insurance agent",
          "estrella insurance",
          "farm bureau financial services",
          "farm bureau insurance",
          "farm bureau insurance of michigan",
          "farm bureau insurance of tennessee",
          "farmers insurance",
          "fred loya insurance",
          "freeway insurance",
          "goosehead insurance",
          "grange insurance",
          "insurance navy brokers",
          "missouri farm bureau insurance",
          "mutual of omaha",
          "nationwide insurance",
          "new york life",
          "nfu mutual",
          "northwestern mutual",
          "ocaso",
          "ocaso seguros",
          "primerica",
          "seguros ocaso",
          "shelter insurance",
          "texas farm bureau insurance",
          "texas farm bureau insurance company",
          "the hartford",
          "united healthcare",
          "wfg national title company",
          "wfg national title insurance company"
        ]
      ],
      [
        "taxes",
        [
          "block advisors",
          "h&r block",
          "h&r block canada",
          "hr block",
          "jackson hewitt",
          "jackson hewitt, inc.",
          "liberty tax",
          "liberty tax services",
          "taxassist accountants"
        ]
      ]
    ],
    plainVowelWords: []
  };

  // src/engine/sorting/starter-rules.ts
  var german = shops_de_default;
  var english = shops_en_default;
  var matcher = compileShopList(german);
  var STARTER_RULES = matcher.rules;
  function withEnglishList(first, second) {
    return {
      rules: [...first.rules, ...second.rules],
      merchants: [...first.merchants, ...second.merchants],
      noBranches: [...first.noBranches ?? [], ...second.noBranches ?? []],
      brands: [...first.brands, ...second.brands],
      plainVowelWords: [...first.plainVowelWords ?? [], ...second.plainVowelWords ?? []]
    };
  }
  var LEAVES_TOTALS = [...DEFAULT_CATEGORIES, ...BUILT_IN_CATEGORIES].filter((c) => c.kind === "transfer").map((c) => c.id);
  var SCOPED_READING = {
    branchDigits: 8,
    longNumberNamesNoStore: true,
    fieldsApart: true,
    reading: english.reading,
    withheld: LEAVES_TOTALS
  };
  var englishMatcher = null;
  function shopMatcherFor(payment) {
    if (!inEnglishScope(payment)) return matcher;
    englishMatcher ?? (englishMatcher = compileShopList(withEnglishList(german, english), SCOPED_READING));
    return englishMatcher;
  }
  var contains = (words2, part) => words2.some((_, i2) => part.length > 0 && part.every((word, j) => words2[i2 + j] === word));
  var personWords = english.reading.personWords.map(shopWords);
  var otherWords = new Set(german.plainVowelWords ?? []);
  var leavingFirstWords = new Set([...german.rules, ...german.merchants, ...german.brands].filter(([categoryId]) => LEAVES_TOTALS.includes(categoryId)).flatMap(([, names2]) => names2.flatMap((name) => shopSpellings(name, otherWords))).flatMap((spelling) => [spelling.split(" ")[0], spelling.replaceAll(" ", "")]));
  function payeeWords(payment) {
    const counterparty = businessFieldWords(payment.counterparty ?? "");
    return counterparty.length ? counterparty : businessFieldWords((payment.description ?? payment.bookingText ?? "").split("	")[0]);
  }
  var namedAsPayee = (words2, name) => contains(words2, name.split(" ")) && !personWords.some((person) => contains(words2, person));
  function starterDecision(payment, towns) {
    const purpose = paymentPurpose(payment);
    if (purpose !== null || !inEnglishScope(payment)) {
      return {
        categoryId: purpose ?? matcher.match(payment, towns) ?? cardVenuePurpose(payment) ?? associationPurpose(payment),
        notAShop: false
      };
    }
    const payee = payeeWords(payment);
    const germanFound = payee.some((word) => leavingFirstWords.has(word)) ? matcher.find(payment, towns) : null;
    if (germanFound && LEAVES_TOTALS.includes(germanFound.categoryId) && namedAsPayee(payee, germanFound.name)) {
      return { categoryId: germanFound.categoryId, notAShop: false };
    }
    const decision = shopMatcherFor(payment).decide(payment, towns);
    if (decision === NOT_A_SHOP) return { categoryId: null, notAShop: true };
    return { categoryId: decision?.categoryId ?? cardVenuePurpose(payment) ?? associationPurpose(payment), notAShop: false };
  }
  function starterCategory(payment, categories, towns) {
    const { categoryId } = starterDecision(payment, towns);
    return categoryId !== null && categories.some((c) => c.id === categoryId) ? categoryId : null;
  }
  var findShop = (payment, towns) => matcher.find(payment, towns);

  // src/engine/receipts/words.ts
  var RECEIPT_WORDS = {
    de: {
      due: ["zu zahlen", "zahlbetrag", "zu zahlender betrag"],
      total: ["summe", "gesamt", "gesamtbetrag", "gesamtsumme", "endsumme", "endbetrag", "bonsumme", "rechnungsbetrag", "summe eur"],
      amount: ["betrag"],
      subtotal: ["zwischensumme", "zw summe", "zwsumme"],
      tax: ["mwst", "ust", "steuer", "netto", "brutto", "nettobetrag", "steuerbetrag", "mehrwertsteuer", "umsatzsteuer", "mwst satz", "steuersatz"],
      deposit: ["pfand", "leergut", "pfandr\xFCckgabe", "pfandbon", "leergutbon", "pfandgutschrift", "flaschenpfand"],
      tip: ["trinkgeld"],
      other: ["rabatt", "ersparnis", "gespart", "sie sparen", "nachlass", "payback", "punkte", "gutschein"],
      card: ["karte", "kartenzahlung", "girocard", "ec karte", "ec cash", "ec", "kreditkarte", "debitkarte", "kontaktlos", "bankkarte", "electronic cash", "elv"],
      cash: ["bar", "barzahlung", "bargeld", "in bar"],
      given: ["gegeben", "geg", "erhalten"],
      change: ["r\xFCckgeld", "zur\xFCck", "wechselgeld"],
      register: ["kasse", "kassierer", "kassiererin", "bediener", "bon", "bon nr", "bonnr", "beleg", "beleg nr", "belegnr", "filiale", "tse", "transaktion", "seriennummer", "signatur", "signaturz\xE4hler", "terminal", "trace", "kassenbon", "quittung", "rechnung", "kundenbeleg", "h\xE4ndlerbeleg", "ust id", "ust idnr", "st nr", "steuernummer", "steuer nr", "uid", "uid nr", "inh", "inhaber"],
      greeting: ["willkommen", "danke", "vielen dank", "auf wiedersehen", "bis bald", "ihr einkauf"],
      street: ["stra\xDFe", "str", "weg", "platz", "allee", "gasse", "ring", "damm", "chaussee", "ufer"],
      phone: ["tel", "telefon", "fon", "fax"],
      date: ["datum"],
      validity: ["g\xFCltig", "g\xFCltig bis", "bis", "mhd", "haltbar", "ablauf", "einl\xF6sbar"]
    },
    en: {
      due: ["amount due", "balance due", "total due", "to pay", "total to pay", "amount to pay"],
      total: ["total", "grand total", "total gbp", "total usd"],
      amount: ["amount", "purchase", "sale"],
      subtotal: ["subtotal", "sub total"],
      tax: ["vat", "tax", "sales tax", "net", "excl vat", "incl vat", "vat rate", "gst", "hst"],
      deposit: ["deposit", "bottle deposit", "bottle return"],
      tip: ["tip", "gratuity", "service charge"],
      other: ["savings", "you saved", "saved", "discount", "points", "clubcard", "nectar"],
      card: ["card", "debit", "credit", "chip", "debit card", "credit card", "card payment"],
      cash: ["cash"],
      given: ["tendered", "cash tendered", "tender", "given"],
      change: ["change", "change due"],
      register: ["till", "cashier", "operator", "receipt", "receipt no", "terminal", "transaction", "trans", "auth code", "vat no", "vat reg", "store no"],
      greeting: ["welcome", "thank you", "thanks", "see you"],
      street: ["street", "st", "road", "rd", "avenue", "ave", "lane", "way", "square", "blvd", "boulevard", "drive"],
      phone: ["tel", "phone", "telephone"],
      date: ["date"],
      validity: ["valid", "valid until", "until", "expires", "exp"]
    },
    fr: {
      due: ["net \xE0 payer", "\xE0 payer", "total \xE0 payer", "montant d\xFB"],
      total: ["total", "total ttc", "montant ttc", "total eur"],
      amount: ["montant"],
      subtotal: ["sous total"],
      tax: ["tva", "ht", "total ht", "total tva", "montant ht", "taux", "montant tva"],
      deposit: ["consigne"],
      tip: ["pourboire"],
      other: ["remise", "\xE9conomie", "\xE9conomies", "r\xE9duction", "points", "fid\xE9lit\xE9"],
      card: ["carte", "cb", "carte bancaire", "carte bleue", "sans contact", "paiement carte", "carte cr\xE9dit"],
      cash: ["esp\xE8ces", "en esp\xE8ces", "liquide"],
      given: ["re\xE7u", "esp\xE8ces re\xE7ues", "donn\xE9", "montant re\xE7u"],
      change: ["rendu", "monnaie rendue", "\xE0 rendre", "rendu monnaie", "monnaie"],
      register: ["caisse", "caissier", "caissi\xE8re", "ticket", "facture", "terminal", "transaction", "siret", "siren", "n tva"],
      greeting: ["bienvenue", "merci", "\xE0 bient\xF4t", "au revoir"],
      street: ["rue", "avenue", "av", "boulevard", "bd", "place", "chemin", "all\xE9e", "quai", "impasse", "route"],
      phone: ["t\xE9l", "tel", "t\xE9l\xE9phone"],
      date: ["date"],
      validity: ["valable", "jusqu", "expire"]
    },
    it: {
      due: ["da pagare", "totale da pagare", "importo pagato"],
      total: ["totale", "totale complessivo", "totale euro"],
      amount: ["importo"],
      subtotal: ["subtotale", "sub totale"],
      tax: ["iva", "imponibile", "di cui iva", "imposta", "aliquota"],
      deposit: ["vuoto", "cauzione"],
      tip: ["mancia"],
      other: ["sconto", "risparmio", "punti"],
      card: ["carta", "bancomat", "pagobancomat", "carta di credito", "carta di debito", "pagamento elettronico", "elettronico"],
      cash: ["contanti", "contante", "pagamento contante"],
      given: ["ricevuto", "contante ricevuto", "pagato"],
      change: ["resto"],
      register: ["cassa", "cassiere", "scontrino", "documento commerciale", "ricevuta", "doc n", "partita iva", "p iva", "matricola", "terminale"],
      greeting: ["benvenuti", "grazie", "arrivederci"],
      street: ["via", "viale", "piazza", "corso", "largo", "vicolo", "strada"],
      phone: ["tel", "telefono"],
      date: ["data"],
      validity: ["valido", "scadenza", "fino"]
    },
    es: {
      due: ["a pagar", "total a pagar"],
      total: ["total", "importe total", "total eur"],
      amount: ["importe"],
      subtotal: ["subtotal", "sub total"],
      tax: ["iva", "base imponible", "base", "cuota", "impuestos", "igic"],
      deposit: ["envase"],
      tip: ["propina"],
      other: ["descuento", "ahorro", "puntos"],
      card: ["tarjeta", "tarjeta cr\xE9dito", "tarjeta d\xE9bito", "pago con tarjeta", "sin contacto", "dat\xE1fono"],
      cash: ["efectivo", "met\xE1lico", "en efectivo", "contado"],
      given: ["entregado", "recibido", "efectivo entregado", "entrega"],
      change: ["cambio", "vuelto", "su cambio", "a devolver"],
      register: ["caja", "cajero", "cajera", "ticket", "factura", "factura simplificada", "nif", "cif", "terminal", "operaci\xF3n"],
      greeting: ["bienvenido", "gracias", "hasta pronto"],
      street: ["calle", "c", "avenida", "avda", "plaza", "paseo", "carretera", "camino"],
      phone: ["tel", "tel\xE9fono", "tfno"],
      date: ["fecha"],
      validity: ["v\xE1lido", "hasta", "caduca"]
    },
    nl: {
      due: ["te betalen", "totaal te betalen"],
      total: ["totaal", "totaal bedrag", "eindtotaal"],
      amount: ["bedrag"],
      subtotal: ["subtotaal"],
      tax: ["btw", "excl btw", "incl btw", "netto", "grondslag"],
      deposit: ["statiegeld", "emballage", "leeggoed"],
      tip: ["fooi"],
      other: ["korting", "voordeel", "bespaard", "punten"],
      card: ["pin", "pinnen", "gepind", "pinbetaling", "betaalkaart", "bankpas", "contactloos", "creditcard"],
      cash: ["contant", "contanten", "contant betaald"],
      given: ["ontvangen", "betaald"],
      change: ["wisselgeld", "terug", "retour"],
      register: ["kassa", "kassabon", "bon", "bon nr", "caissi\xE8re", "medewerker", "terminal", "transactie", "kvk", "btw nr"],
      greeting: ["welkom", "bedankt", "dank u", "tot ziens"],
      street: ["straat", "laan", "weg", "plein", "gracht", "kade", "singel", "dijk"],
      phone: ["tel", "telefoon"],
      date: ["datum"],
      validity: ["geldig", "tot"]
    },
    pt: {
      due: ["a pagar", "total a pagar"],
      total: ["total", "valor total", "total eur"],
      amount: ["valor"],
      subtotal: ["subtotal"],
      tax: ["iva", "taxa", "base tribut\xE1vel", "incid\xEAncia", "valor iva"],
      deposit: ["tara", "vasilhame"],
      tip: ["gorjeta"],
      other: ["desconto", "poupan\xE7a", "pontos"],
      card: ["cart\xE3o", "multibanco", "mb", "cart\xE3o cr\xE9dito", "cart\xE3o d\xE9bito", "d\xE9bito", "cr\xE9dito", "mb way", "tpa"],
      cash: ["dinheiro", "numer\xE1rio", "em dinheiro"],
      given: ["entregue", "recebido", "valor entregue", "valor recebido"],
      change: ["troco"],
      register: ["caixa", "operador", "fatura", "fatura simplificada", "fatura recibo", "nif", "contribuinte", "atcud", "tal\xE3o", "terminal"],
      greeting: ["bem vindo", "obrigado", "obrigada", "volte sempre"],
      street: ["rua", "avenida", "av", "pra\xE7a", "largo", "travessa", "estrada", "alameda"],
      phone: ["tel", "telefone"],
      date: ["data"],
      validity: ["v\xE1lido", "at\xE9", "validade"]
    }
  };
  var SHARED_WORDS = {
    card: [
      "visa",
      "mastercard",
      "master card",
      "maestro",
      "v pay",
      "vpay",
      "amex",
      "american express",
      "apple pay",
      "google pay",
      "jcb",
      "unionpay",
      "diners",
      "visa debit",
      "debit mastercard",
      "contactless"
    ],
    other: ["coupon"]
  };
  var STREET_ENDINGS = ["strasse", "str", "weg", "platz", "allee", "gasse", "ring", "damm", "straat", "laan", "plein", "gracht", "kade", "dijk", "singel"];
  var FUZZY_KINDS = ["due", "total"];
  var FUZZY_MIN_LENGTH = 5;
  var ISO_CURRENCIES = [
    "EUR",
    "GBP",
    "USD",
    "CHF",
    "SEK",
    "NOK",
    "DKK",
    "PLN",
    "CZK",
    "HUF",
    "RON",
    "BGN",
    "JPY",
    "CAD",
    "AUD",
    "BRL",
    "ISK"
  ];
  var CURRENCY_SIGNS = [
    ["US$", "USD"],
    ["CA$", "CAD"],
    ["C$", "CAD"],
    ["AU$", "AUD"],
    ["A$", "AUD"],
    ["R$", "BRL"],
    ["\u20AC", "EUR"],
    ["\xA3", "GBP"],
    ["$", "USD"],
    ["SFr.", "CHF"],
    ["Fr.", "CHF"],
    ["Fr", "CHF"],
    ["z\u0142", "PLN"],
    ["K\u010D", "CZK"],
    ["Ft", "HUF"],
    ["lei", "RON"],
    ["\u043B\u0432", "BGN"],
    ["\u20BA", "TRY"],
    ["TL", "TRY"],
    ["\xA5", "JPY"],
    ["\u20B9", "INR"],
    ["kr", "kr"]
  ];
  var KRONE_BY_PHONE = { "+45": "DKK", "+46": "SEK", "+47": "NOK", "+354": "ISK" };

  // src/engine/receipts/prices.ts
  var unitCodes = (price) => new Set(price.units.flatMap((unit) => unit.codes));
  var signPattern = (sign) => sign.replace(/[.$]/g, "\\$&");
  var symbolPattern = CURRENCY_SIGNS.filter(([sign]) => !/^\p{L}/u.test(sign)).map(([sign]) => signPattern(sign)).join("|");
  var namedPattern = CURRENCY_SIGNS.filter(([sign]) => /^\p{L}/u.test(sign)).map(([sign]) => signPattern(sign)).join("|");
  var NAMED_UNIT = `(?:${namedPattern}|[A-Z]{3})`;
  var UNIT = new RegExp(`(?<!\\p{L})(?:[A-Z]{3}(?:\\s*\\/\\s*[A-Z]{3})+|${NAMED_UNIT})(?!\\p{L})|${symbolPattern}`, "gu");
  var FRANC_CODES = /* @__PURE__ */ new Set(["CHF", "BIF", "CDF", "DJF", "GNF", "KMF", "RWF", "XAF", "XOF", "XPF"]);
  var SHARED_SIGNS = {
    $: /* @__PURE__ */ new Set([
      "USD",
      "AUD",
      "BBD",
      "BMD",
      "BND",
      "BSD",
      "BZD",
      "CAD",
      "FJD",
      "GYD",
      "HKD",
      "JMD",
      "KYD",
      "LRD",
      "NAD",
      "NZD",
      "SBD",
      "SGD",
      "SRD",
      "TTD",
      "TWD",
      "XCD"
    ]),
    "C$": /* @__PURE__ */ new Set(["CAD", "NIO"]),
    "\xA5": /* @__PURE__ */ new Set(["JPY", "CNY"]),
    "Fr.": FRANC_CODES,
    Fr: FRANC_CODES,
    lei: /* @__PURE__ */ new Set(["RON", "MDL"]),
    kr: new Set(Object.values(KRONE_BY_PHONE))
  };
  var signs = new Map(CURRENCY_SIGNS);
  var NUMBER = /(\d{1,3}(?:[.,']\d{3})+|\d+)([.,])(\d{2})(?![\p{N}]|[.,]\d)(\s?[-−])?/u.source;
  var SPACED_NUMBER = /(\d{1,3}(?:[ .,'\u00a0\u202f]\d{3})+|\d+)([.,])(\d{2})(?![\p{N}]|[.,]\d)(\s?[-−])?/u.source;
  var WHOLE = /(\d{1,3}(?:[ .,'\u00a0\u202f]\d{3})+|\d+)()()(?![\d.,'])(\s?[-−])?/u.source;
  var amountPattern = (prefix, number = NUMBER) => new RegExp(
    `(?<![\\p{L}\\p{N}.,'])([-\u2212\u2013]\\s?)?(?:${prefix})?\\s?${number}`,
    "gu"
  );
  var AMOUNT = amountPattern(String.raw`(US\$|CA\$|AU\$|R\$|[€£$]|EUR|CHF|GBP|USD)`);
  var PREFIX = `(${NAMED_UNIT}|${symbolPattern})(?!\\p{L})`;
  var AMOUNT_WITH_UNIT = amountPattern(PREFIX, SPACED_NUMBER);
  var WHOLE_WITH_UNIT = amountPattern(PREFIX, WHOLE);
  var PRICE_WITH_OS = /^([-−]?[€£$]?)([\dOo]+(?:[.,'][\dOo]{3})*[.,][\dOo]{2})([-−]?[A-Z€£$]?)$/;
  var zeroes = (text2) => text2.split(/(\s+)/).map((piece) => {
    const m = PRICE_WITH_OS.exec(piece);
    return m && /\d/.test(m[2]) ? m[1] + m[2].replace(/[Oo]/g, "0") + m[3] : piece;
  }).join("");
  function codeOf(token) {
    return SHARED_SIGNS[token] ? token : signs.get(token) ?? (isReadableCurrency(token) ? token : void 0);
  }
  function currencyTokens(text2) {
    return [...text2.matchAll(UNIT)].flatMap((m) => {
      const codes = m[0].split(/\s*\/\s*/).map(codeOf);
      return codes.every((code) => code !== void 0) ? [{ codes, start: m.index, end: m.index + m[0].length }] : [];
    });
  }
  function bindUnits(text2, prices) {
    let shared = [];
    for (const token of currencyTokens(text2)) {
      const { start, end } = token;
      const left = prices.find((price) => price.end <= start && /^\s*\(?\s*$/.test(text2.slice(price.end, start)));
      const right = prices.find((price) => price.start >= end && /^\s*\)?\s*:?\s*[-−–]?\s*$/.test(text2.slice(end, price.start)));
      if (left?.end === start && right?.start !== end) left.units.push(token);
      else if (right?.start === end && left?.end !== start) right.units.push(token);
      else if (left && right) shared.push({ token, left, right });
      else (left ?? right)?.units.push(token);
    }
    while (shared.length) {
      const assigned = shared.filter(({ left, right }) => !!left.units.length !== !!right.units.length);
      if (!assigned.length) break;
      const owners = assigned.map(({ token, left, right }) => ({ token, price: left.units.length ? right : left }));
      for (const { token, price } of owners) price.units.push(token);
      shared = shared.filter((token) => !assigned.includes(token));
    }
    for (const { token, left, right } of shared) {
      const leftCodes = unitCodes(left), rightCodes = unitCodes(right);
      if (token.codes.every((code) => leftCodes.has(code)) || token.codes.every((code) => rightCodes.has(code))) continue;
      left.uncertain = right.uncertain = true;
    }
  }
  var priceText = (raw) => zeroes(raw).replace(/’/g, "'").replace(/(\d)\s*[xX*]\s*(\d)/g, "$1 x $2");
  function amountsIn(text2, withCurrency = false) {
    return pricesIn(priceText(text2), withCurrency ? AMOUNT_WITH_UNIT : AMOUNT, withCurrency);
  }
  function wholeAmountsIn(text2) {
    return pricesIn(priceText(text2), WHOLE_WITH_UNIT, true).filter((price) => [...unitCodes(price)].some(hasWholeCurrencyUnits));
  }
  function pricesIn(text2, pattern, withCurrency) {
    const prices = [];
    for (const m of text2.matchAll(pattern)) {
      const [, sign, unit, whole, separator, fraction, trailing] = m;
      const end = m.index + m[0].length;
      if (/^\s?(?:%|uhr\b|h\b)/iu.test(text2.slice(end))) continue;
      if (withCurrency && unit && codeOf(unit) === void 0 && m[0].includes(unit + whole)) continue;
      const digits = withCurrency ? whole.replace(/\s/g, "") : whole;
      const value = parseAmountStrict(
        `${(sign ?? "").trim()}${digits}${separator}${fraction}${(trailing ?? "").trim()}`,
        separator === "," || !separator && whole.includes(".") ? "de" : "en"
      );
      if (value === null) continue;
      const start = end - (trailing?.length ?? 0) - fraction.length - separator.length - whole.length;
      prices.push({ amount: Number(value), start, end, units: [] });
    }
    if (withCurrency) bindUnits(text2, prices);
    return prices;
  }
  function currencyField(text2) {
    const token = currencyFieldToken(text2);
    return token?.codes.length === 1 ? token.codes[0] : void 0;
  }
  function currencyFieldToken(text2) {
    const field2 = text2.trim().replace(/^\(\s*(.*?)\s*\)$/, "$1");
    const [unit] = currencyTokens(field2);
    return unit?.start === 0 && unit.end === field2.length ? unit : void 0;
  }
  var BARE_PRICE = new RegExp(`^\\s*[-\u2212\u2013]?\\s*${SPACED_NUMBER}\\s*$`, "u");
  var BARE_WHOLE = new RegExp(`^\\s*[-\u2212\u2013]?\\s*${WHOLE}\\s*$`, "u");
  function withoutUnits(text2) {
    return text2.replace(UNIT, (token) => currencyFieldToken(token) ? "" : token).replace(/’/g, "'").replace(/\(\s*\)/g, "").replace(/^\s*:/, "");
  }
  function barePrice(text2, whole = false) {
    const field2 = zeroes(withoutUnits(text2));
    return BARE_PRICE.test(field2) || whole && BARE_WHOLE.test(field2);
  }

  // src/engine/receipts/register-code.ts
  var amount = (text2) => /^-?\d+\.\d{2}$/.test(text2) ? parseAmountStrict(text2, "en") : null;
  function readRegisterCode(code) {
    if (typeof code !== "string") return null;
    const fields2 = code.trim().split(";");
    if (fields2.length < 8 || fields2[0] !== "V0" || fields2[2] !== "Kassenbeleg-V1") return null;
    const [kind, gross, payments = ""] = fields2[3].split("^");
    if (kind !== "Beleg") return null;
    const perRate = (gross ?? "").split("_").map(amount);
    if (perRate.length !== 5) return null;
    let total = "0.00";
    for (const a of perRate) {
      if (a === null) return null;
      total = addAmounts(total, a);
    }
    let cash = false, card = false;
    for (const payment of payments ? payments.split("_") : []) {
      const [value, how] = payment.split(":");
      const paid = amount(value ?? "");
      if (paid === null || how !== "Bar" && how !== "Unbar") return null;
      if (Number(paid) <= 0) continue;
      if (how === "Bar") cash = true;
      else card = true;
    }
    const when = germanTime(fields2[7]) ?? germanTime(fields2[6]);
    return { total: Number(total), method: cash === card ? null : cash ? "cash" : "card", date: when?.date ?? null, time: when?.time ?? null };
  }
  var pad = (n) => String(n).padStart(2, "0");
  var lastSunday = (year, month) => {
    const last2 = new Date(Date.UTC(year, month, 0));
    return last2.getUTCDate() - last2.getUTCDay();
  };
  function germanTime(value) {
    const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?(Z)?$/.exec(value?.trim() ?? "");
    if (!m) return null;
    const [y, mo, d, h, mi] = [1, 2, 3, 4, 5].map((i2) => Number(m[i2]));
    let utc = Date.UTC(y, mo - 1, d, h, mi);
    if (Number.isNaN(utc) || mo < 1 || mo > 12 || d < 1 || d > new Date(Date.UTC(y, mo, 0)).getUTCDate() || h > 23 || mi > 59) return null;
    if (m[7]) {
      const summerStart = Date.UTC(y, 2, lastSunday(y, 3), 1);
      const summerEnd = Date.UTC(y, 9, lastSunday(y, 10), 1);
      utc += (utc >= summerStart && utc < summerEnd ? 2 : 1) * 36e5;
    }
    const t = new Date(utc);
    const date2 = `${t.getUTCFullYear()}-${pad(t.getUTCMonth() + 1)}-${pad(t.getUTCDate())}`;
    if (!inReadableYears(date2)) return null;
    return { date: date2, time: `${pad(t.getUTCHours())}:${pad(t.getUTCMinutes())}` };
  }

  // src/engine/receipts/rows.ts
  var LOOK_ALIKES = {
    // Cyrillic
    \u0410: "A",
    \u0412: "B",
    \u0415: "E",
    \u041A: "K",
    \u041C: "M",
    \u041D: "H",
    \u041E: "O",
    \u0420: "P",
    \u0421: "C",
    \u0422: "T",
    \u0425: "X",
    \u0423: "Y",
    \u0406: "I",
    \u0408: "J",
    \u0405: "S",
    "\u051A": "Q",
    "\u051C": "W",
    \u0430: "a",
    \u0435: "e",
    \u043E: "o",
    \u0440: "p",
    \u0441: "c",
    \u0443: "y",
    \u0445: "x",
    \u0456: "i",
    \u0458: "j",
    \u0455: "s",
    "\u051B": "q",
    "\u051D": "w",
    \u0432: "B",
    \u043A: "K",
    \u043C: "M",
    \u043D: "H",
    \u0442: "T",
    // Greek
    \u0391: "A",
    \u0392: "B",
    \u0395: "E",
    \u0396: "Z",
    \u0397: "H",
    \u0399: "I",
    \u039A: "K",
    \u039C: "M",
    \u039D: "N",
    \u039F: "O",
    \u03A1: "P",
    \u03A4: "T",
    \u03A5: "Y",
    \u03A7: "X",
    \u03B1: "a",
    \u03B9: "i",
    \u03BA: "k",
    \u03BD: "v",
    \u03BF: "o",
    \u03C1: "p",
    \u03C5: "u",
    \u03C7: "x"
  };
  var OTHER_SCRIPT = /[\p{Script=Cyrillic}\p{Script=Greek}]/gu;
  var LATIN_OR_DIGIT = /[\p{Script=Latin}\p{N}]/gu;
  function latinLookAlikes(text2) {
    const other = text2.match(OTHER_SCRIPT)?.length ?? 0;
    if (other === 0) return text2;
    const latin = text2.match(LATIN_OR_DIGIT)?.length ?? 0;
    return text2.replace(/[\p{L}\p{N}]+/gu, (word) => {
      const mixed = /[\p{Script=Latin}\p{N}]/u.test(word);
      const single = [...word].length === 1 && latin > other;
      return mixed || single ? [...word].map((c) => LOOK_ALIKES[c] ?? c).join("") : word;
    });
  }
  var finite = (n) => typeof n === "number" && Number.isFinite(n);
  var median = (values) => {
    if (!values.length) return 0;
    const sorted = [...values].sort((a, b) => a - b);
    const mid = sorted.length >> 1;
    return sorted.length % 2 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2;
  };
  function slopeOf(pieces, height) {
    const slopes = [];
    for (const a of pieces) for (const b of pieces) {
      if (b.left < a.right || b.cx - a.cx < 0.05) continue;
      const dy = b.cy - a.cy;
      if (Math.abs(dy) < 0.6 * height) slopes.push(dy / (b.cx - a.cx));
    }
    return median(slopes);
  }
  function receiptRows(observations) {
    const pieces = [];
    for (const o of observations ?? []) {
      const text2 = typeof o?.text === "string" ? o.text.replace(/\s+/g, " ").trim() : "";
      if (!text2 || ![o.x, o.y, o.width, o.height].every(finite)) continue;
      pieces.push({ text: text2, left: o.x, right: o.x + o.width, cx: o.x + o.width / 2, cy: o.y + o.height / 2, height: Math.abs(o.height) });
    }
    const pages = /* @__PURE__ */ new Map();
    for (const p of pieces) {
      const page = Math.floor(p.cy);
      pages.set(page, [...pages.get(page) ?? [], p]);
    }
    const rows = [];
    for (const page of [...pages.keys()].sort((a, b) => a - b)) {
      const onPage = pages.get(page);
      const height = median(onPage.map((p) => p.height)) || 0.01;
      const slope = slopeOf(onPage, height);
      const level = (p) => p.cy - slope * p.cx;
      const ordered = [...onPage].sort((a, b) => level(a) - level(b) || a.left - b.left);
      const lines = [];
      for (const p of ordered) {
        const line = lines.at(-1);
        const overlaps = line?.pieces.some((q) => Math.min(q.right, p.right) - Math.max(q.left, p.left) > 0.3 * Math.min(q.right - q.left, p.right - p.left));
        if (line && Math.abs(level(p) - line.y) <= 0.5 * height && !overlaps) {
          line.pieces.push(p);
          line.y = line.pieces.reduce((sum, q) => sum + level(q), 0) / line.pieces.length;
        } else {
          lines.push({ y: level(p), pieces: [p] });
        }
      }
      for (const line of lines) rows.push(latinLookAlikes(line.pieces.sort((a, b) => a.left - b.left).map((p) => p.text).join(" ")));
    }
    return rows;
  }

  // src/engine/receipts/read.ts
  var phrasesOf = (table, language) => Object.entries(table).flatMap(([kind, list2]) => (list2 ?? []).map((text2) => ({ words: shopWords(text2), kind, language })));
  var PHRASES = [
    ...Object.entries(RECEIPT_WORDS).flatMap(([language, table]) => phrasesOf(table, language)),
    ...phrasesOf(SHARED_WORDS, null)
  ].filter((p) => p.words.length > 0);
  var BY_FIRST_WORD = /* @__PURE__ */ new Map();
  for (const p of PHRASES) BY_FIRST_WORD.set(p.words[0], [...BY_FIRST_WORD.get(p.words[0]) ?? [], p]);
  var FUZZY = PHRASES.filter((p) => p.words.length === 1 && FUZZY_KINDS.includes(p.kind) && p.words[0].length >= FUZZY_MIN_LENGTH);
  var LANGUAGES = Object.keys(RECEIPT_WORDS);
  function nearlySame(a, b) {
    if (Math.abs(a.length - b.length) > 1) return false;
    let i2 = 0, j = 0, edits = 0;
    while (i2 < a.length && j < b.length) {
      if (a[i2] === b[j]) {
        i2++;
        j++;
        continue;
      }
      if (++edits > 1) return false;
      if (a.length > b.length) i2++;
      else if (b.length > a.length) j++;
      else {
        i2++;
        j++;
      }
    }
    return edits + (a.length - i2) + (b.length - j) <= 1;
  }
  function hitsIn(words2) {
    const hits = [];
    for (let start = 0; start < words2.length; start++) {
      for (const p of BY_FIRST_WORD.get(words2[start]) ?? []) {
        const end = start + p.words.length;
        if (end <= words2.length && p.words.every((w, k) => words2[start + k] === w)) {
          hits.push({ start, end, kind: p.kind, language: p.language, fuzzy: false, phrase: p.words.join(" ") });
        }
      }
    }
    words2.forEach((word, i2) => {
      if (word.length < FUZZY_MIN_LENGTH - 1 || !/\p{L}/u.test(word) || hits.some((h) => h.start <= i2 && i2 < h.end)) return;
      for (const p of FUZZY) {
        if (nearlySame(word, p.words[0])) hits.push({ start: i2, end: i2 + 1, kind: p.kind, language: p.language, fuzzy: true, phrase: p.words[0] });
      }
    });
    return hits.filter((h) => !hits.some((o) => o.start <= h.start && o.end >= h.end && o.end - o.start > h.end - h.start));
  }
  var MONTH_NAMES = [
    ["january", "januar", "janvier", "gennaio", "enero", "januari", "janeiro", "jaenner"],
    ["february", "februar", "fevrier", "febbraio", "febrero", "februari", "fevereiro"],
    ["march", "maerz", "mars", "marzo", "maart", "marco", "mrt"],
    ["april", "avril", "aprile", "abril"],
    ["may", "mai", "maggio", "mayo", "mei", "maio"],
    ["june", "juni", "juin", "giugno", "junio", "junho"],
    ["july", "juli", "juillet", "luglio", "julio", "julho"],
    ["august", "aout", "agosto", "augustus"],
    ["september", "septembre", "settembre", "septiembre", "setembro"],
    ["october", "oktober", "octobre", "ottobre", "octubre", "outubro"],
    ["november", "novembre", "noviembre", "novembro"],
    ["december", "dezember", "decembre", "dicembre", "diciembre", "dezembro"]
  ];
  var monthOf = (word) => {
    const w = shopWords(word)[0] ?? "";
    if (w.length < 3) return null;
    const index = MONTH_NAMES.findIndex((names2) => names2.some((name) => name.startsWith(w)));
    return index < 0 ? null : index + 1;
  };
  var fullYear2 = (y) => y.length === 2 ? `20${y}` : y;
  function datesIn(text2, monthFirst) {
    const found = [];
    for (const m of text2.matchAll(/(?<!\d)(\d{4})-(\d{1,2})-(\d{1,2})(T\d)?(?!\d)/g)) {
      const day2 = parseDate(`${m[1]}-${m[2]}-${m[3]}`, "YYYY-MM-DD");
      if (day2) found.push({ day: day2, ambiguous: false, utc: !!m[4] });
    }
    for (const m of text2.matchAll(/(?<![\d./-])(\d{1,2})([./-])(\d{1,2})\2(\d{4}|\d{2})(?![\d.]\d|\d)/g)) {
      const year = fullYear2(m[4]);
      const dayFirst = parseDate(`${m[1]}.${m[3]}.${year}`, "DD.MM.YYYY");
      if (m[2] === ".") {
        if (dayFirst) found.push({ day: dayFirst, ambiguous: false, utc: false });
        continue;
      }
      const monthFirstDay = parseDate(`${m[1]}/${m[3]}/${year}`, "MM/DD/YYYY");
      const day2 = monthFirst ? monthFirstDay ?? dayFirst : dayFirst ?? monthFirstDay;
      if (day2) found.push({ day: day2, ambiguous: !!dayFirst && !!monthFirstDay && dayFirst !== monthFirstDay, utc: false });
    }
    const named = [
      { re: /(?<!\d)(\d{1,2})\.?\s*(?:de\s+)?(\p{L}{3,})\.?,?\s*(?:de\s+)?(\d{4})(?!\d)/gu, d: 1, mo: 2, y: 3 },
      { re: /(?<!\p{L})(\p{L}{3,})\.?\s+(\d{1,2}),?\s+(\d{4})(?!\d)/gu, d: 2, mo: 1, y: 3 }
    ];
    for (const { re, d, mo, y } of named) {
      for (const m of text2.matchAll(re)) {
        const month = monthOf(m[mo]);
        const day2 = month && parseDate(`${m[d]}.${month}.${m[y]}`, "DD.MM.YYYY");
        if (day2) found.push({ day: day2, ambiguous: false, utc: false });
      }
    }
    return found;
  }
  var pad2 = (n) => String(n).padStart(2, "0");
  function timesIn(text2) {
    const times = [];
    for (const m of text2.matchAll(/(?<![\d:.])(\d{1,2})(?::|h)(\d{2})(?::\d{2})?(?![\d])(?:\s*([ap])\.?\s?m\b\.?)?/giu)) {
      let hour = Number(m[1]);
      const minute = Number(m[2]);
      if (minute > 59) continue;
      if (m[3]) {
        if (hour < 1 || hour > 12) continue;
        hour = hour % 12 + (m[3].toLowerCase() === "p" ? 12 : 0);
      } else if (hour > 23) continue;
      times.push(`${pad2(hour)}:${pad2(minute)}`);
    }
    return times;
  }
  var has = (line, ...kinds) => kinds.some((k) => line.kinds.has(k));
  var last = (line) => line.amounts.at(-1)?.amount ?? null;
  var cents = (n) => Math.round(n * 100);
  var RATE_LABEL = /^\s*(?:rate|kurs)\b|\b(?:(?:exchange|conversion|exch\.?|fx)\s+rate|wechselkurs|umrechnungskurs|taux de change|tipo de cambio|tasso di cambio|taxa de câmbio|wisselkoers)\b/i;
  var CHARGED = /^(?:cardholder charged|amount charged)\b/i;
  var TRANSACTION_AMOUNT = /^transaction amount\b/i;
  var PAYMENT = /^(?:cardholder charged|amount charged|transaction amount|billing amount|you pay|(?:card|payment|purchase|sale) amount|amount paid|payment|charged|charge|paid|visa|mastercard|amex)\b\s*:?\s*/i;
  function isRate(text2) {
    if (RATE_LABEL.test(text2)) return true;
    const [left, right] = text2.split("=", 2);
    if (!right) return false;
    const [unit] = currencyTokens(left);
    if (!unit) return false;
    const number = (left.slice(0, unit.start) + left.slice(unit.end)).trim();
    return /^\d+(?:[ .,'’]\d+)*$/.test(number) && /\d/.test(right) && currencyTokens(right).length > 0;
  }
  function readLine(text2, index, monthFirst, withCurrency = false) {
    if (withCurrency) text2 = priceText(text2);
    const words2 = shopWords(text2);
    const hits = hitsIn(words2);
    const dates = datesIn(text2, monthFirst);
    const times = timesIn(text2);
    const rate = withCurrency && isRate(text2);
    const amounts = dates.length || rate ? [] : amountsIn(text2, withCurrency);
    return { index, text: text2, words: words2, hits, kinds: new Set(hits.map((h) => h.kind)), amounts, dates, times, rate };
  }
  var SIGNS = CURRENCY_SIGNS.map(([sign, code]) => {
    const escaped2 = sign.replace(/[.$]/g, "\\$&");
    return { code, re: new RegExp(/^\p{L}/u.test(sign) ? `(?<![\\p{L}])${escaped2}(?![\\p{L}])` : escaped2, "gu") };
  });
  function currencyWithoutOptions(lines, totalLine) {
    const votes = /* @__PURE__ */ new Map();
    const vote = (code, weight) => votes.set(code, (votes.get(code) ?? 0) + weight);
    for (const line of lines) {
      const weight = line === totalLine ? 3 : 1;
      for (const code of line.text.match(/(?<![\p{L}])[A-Z]{3}(?![\p{L}])/gu) ?? []) if (ISO_CURRENCIES.includes(code)) vote(code, weight);
      if (!line.amounts.length) continue;
      let rest = line.text;
      for (const { code, re } of SIGNS) {
        const without = rest.replace(re, " ");
        if (without !== rest) {
          vote(code, weight);
          rest = without;
        }
      }
    }
    if (votes.size === 0) return void 0;
    const [best] = [...votes].sort((a, b) => b[1] - a[1]);
    if (best[0] !== "kr") return best[0];
    const iso = ["SEK", "NOK", "DKK", "ISK"].find((code) => votes.has(code));
    if (iso) return iso;
    const all = lines.map((l) => l.text).join(" ");
    const phone = Object.keys(KRONE_BY_PHONE).find((prefix) => all.includes(prefix));
    return phone ? KRONE_BY_PHONE[phone] : null;
  }
  function languageOf(lines, currency) {
    const score = /* @__PURE__ */ new Map();
    for (const line of lines) for (const h of line.hits) {
      if (h.language) score.set(h.language, (score.get(h.language) ?? /* @__PURE__ */ new Set()).add(h.phrase));
    }
    let best = null, bestScore = 0;
    const englishCurrency = sameCurrency(currency, "GBP") || sameCurrency(currency, "USD");
    for (const language of LANGUAGES) {
      const s = (score.get(language)?.size ?? 0) + (language === "en" && englishCurrency ? 0.5 : 0);
      if (s > bestScore) {
        best = language;
        bestScore = s;
      }
    }
    return score.size ? best : null;
  }
  var STRENGTH = { due: 3, total: 2, amount: 1 };
  var TOTAL_KINDS = ["due", "total", "amount"];
  var NEVER_TOTAL = ["subtotal", "tax", "deposit", "tip", "other", "given", "change"];
  function totalWithoutOptions(lines) {
    const candidates = [];
    for (const line of lines) {
      const price = line.amounts.at(-1);
      if (!price || price.amount <= 0 || has(line, ...NEVER_TOTAL)) continue;
      const totalHits = line.hits.filter((h) => STRENGTH[h.kind]);
      if (!totalHits.length) continue;
      const strength = Math.max(...totalHits.map((h) => STRENGTH[h.kind]));
      candidates.push({ line, price, strength, fuzzy: totalHits.every((h) => h.fuzzy) });
    }
    const paying = candidates.length ? lines.slice(candidates[0].line.index) : lines;
    const given = paying.find((l) => has(l, "given") && !has(l, "change", "card") && (last(l) ?? 0) > 0) ?? paying.find((l) => has(l, "cash") && !has(l, "card", "change", ...TOTAL_KINDS) && (last(l) ?? 0) > 0);
    const change = paying.find((l) => has(l, "change") && !has(l, "deposit") && last(l) !== null && last(l) >= 0);
    const tender = given?.amounts.at(-1), returned = change?.amounts.at(-1);
    const byChange = tender && returned ? (cents(tender.amount) - cents(returned.amount)) / 100 : null;
    const tips = lines.filter((l) => has(l, "tip") && (last(l) ?? 0) > 0).map((l) => last(l));
    if (candidates.length) {
      const top = Math.max(...candidates.map((c) => c.strength));
      const best = candidates.filter((c) => c.strength === top);
      const amounts = [...new Set(best.map((c) => cents(c.price.amount)))];
      const confirmed = (c) => byChange !== null && cents(c.price.amount) === cents(byChange);
      let pick2, sure;
      if (amounts.length === 1) {
        pick2 = best.find((c) => !c.fuzzy) ?? best[0];
        sure = !pick2.fuzzy || confirmed(pick2);
      } else {
        const byTip = best.find((b) => best.some((a) => tips.some((t) => cents(a.price.amount) + cents(t) === cents(b.price.amount))));
        const explained = byTip ?? best.find(confirmed);
        pick2 = explained ?? best.at(-1);
        sure = !!explained && (!pick2.fuzzy || confirmed(pick2));
      }
      if (byChange !== null && !confirmed(pick2)) sure = false;
      return { price: pick2.price, sure, line: pick2.line, first: candidates[0].line };
    }
    const plain2 = lines.filter((l) => !has(l, "given", "change", "tax", "other", "deposit", "tip") && (last(l) ?? 0) > 0);
    if (byChange !== null && byChange > 0) {
      const settled = cents(byChange);
      for (const line of plain2) {
        const price = line.amounts.find((p) => cents(p.amount) === settled);
        if (price) return { price: { ...price, amount: byChange }, sure: false, line, first: null };
      }
    }
    let largest = null;
    for (const l of plain2) if (!largest || last(l) > last(largest)) largest = l;
    return { price: largest?.amounts.at(-1) ?? null, sure: false, line: largest, first: null };
  }
  var CURRENCY_LABEL = /^(?:currency(?: code)?|ccy|währung|waehrung|devise|moneda|valuta)(?:\s*:\s*|\s+)/iu;
  var KRONE_CODES = SHARED_SIGNS.kr;
  var TOTAL_FOR_ALL = /^total for all items\b/i;
  function singleUnit(units) {
    const all = [...new Set(units)];
    return all.length < 2 ? all[0] : all.find((code) => all.every((unit) => unit === code || SHARED_SIGNS[unit]?.has(code) || !!SHARED_SIGNS[unit] && SHARED_SIGNS[unit] === SHARED_SIGNS[code])) ?? null;
  }
  function differentUnit(a, b) {
    return !!a && singleUnit([a, b]) === null;
  }
  function oneCurrency(prices, label) {
    return prices.every((price) => !price.uncertain) && singleUnit([...prices.flatMap((price) => [...unitCodes(price)]), ...label ? [label] : []]) !== null;
  }
  function totalWords(text2) {
    return hitsIn(shopWords(text2)).filter((hit) => TOTAL_KINDS.includes(hit.kind));
  }
  function totalTrailer(text2) {
    if (/[^\p{L}\p{M}\s.,():]/u.test(text2)) return false;
    const words2 = shopWords(text2.replace(/(?:^|\s)[A-Z][\s.,():]*$/, ""));
    const hits = hitsIn(words2).filter((hit) => !hit.fuzzy && [...TOTAL_KINDS, "tax"].includes(hit.kind));
    return words2.every((word, i2) => hits.some((hit) => i2 >= hit.start && i2 < hit.end) || ["incl", "inkl", "excl"].includes(word) && hits.some((hit) => hit.kind === "tax" && hit.start === i2 + 1));
  }
  function lastFieldEnd(price) {
    return Math.max(price.end, ...price.units.map((unit) => unit.end));
  }
  function hasSeparateDigits(line, price) {
    const start = Math.min(price.start, ...price.units.map((unit) => unit.start));
    const separate = /(?:^|[^\p{L}\p{N}.,'])\d{1,3}\s+$/u;
    return separate.test(line.text.slice(0, start)) || separate.test(line.text.slice(0, price.start));
  }
  function amountWithSeparateDigits(line, price) {
    if (!hasSeparateDigits(line, price) && !/\d[ \u00a0\u202f]\d/u.test(line.text.slice(price.start, price.end))) return void 0;
    const decimal = amountsIn(line.text).filter((other) => other.start >= price.start && other.end <= price.end).at(-1);
    return { amount: decimal?.amount ?? null };
  }
  function totalBeforeComponent(candidate) {
    if (!candidate || candidate.line.amounts.length < 2) return void 0;
    const { line, price } = candidate;
    const first = line.amounts.find((amount2) => totalWords(line.text.slice(0, amount2.start)).length);
    if (!first || first === price) return void 0;
    const between = hitsIn(shopWords(line.text.slice(first.end, price.start)));
    if (between.some(({ kind }) => NEVER_TOTAL.includes(kind))) return first;
  }
  function priceByLastTotalWord(line) {
    if (line.amounts.length < 2) return void 0;
    const lastTotal = Math.max(0, ...line.hits.filter(({ kind }) => TOTAL_KINDS.includes(kind)).map(({ end }) => end));
    if (!lastTotal) return void 0;
    const wordEnd = printedWords(line.text)?.[lastTotal - 1]?.end;
    const after = wordEnd === void 0 ? void 0 : line.amounts.find(({ start }) => line.text.slice(0, start).normalize("NFC").length >= wordEnd);
    return after ?? line.amounts.at(-1);
  }
  function totalUnitPrefix(line, price) {
    const prefix = price.units.find((unit) => unit.end <= price.start);
    if (!prefix) return true;
    const previous = line.amounts.filter((other) => other.end <= prefix.start).at(-1);
    if (previous) return totalTrailer(line.text.slice(lastFieldEnd(previous), prefix.start));
    const text2 = line.text.slice(0, prefix.start);
    if (TOTAL_FOR_ALL.test(text2) && shopWords(text2).length === 4) return true;
    const words2 = printedWords(text2);
    const end = Math.max(0, ...totalWords(text2).map((hit) => words2?.[hit.end - 1]?.end ?? 0));
    return totalTrailer(text2.slice(end));
  }
  function totalCandidate(line) {
    const price = line.amounts.at(-1);
    if (!price || price.amount <= 0) return void 0;
    const prefix = line.text.slice(0, Math.min(price.start, ...price.units.map((unit) => unit.start)));
    const firstPrice = line.amounts[0];
    const heading = line.text.slice(0, Math.min(firstPrice.start, ...firstPrice.units.map((unit) => unit.start)));
    const headingHits = hitsIn(shopWords(heading));
    if (headingHits.some((hit) => NEVER_TOTAL.includes(hit.kind) && hit.kind !== "tax")) return void 0;
    const hits = [...totalWords(prefix), ...totalWords(line.text.slice(lastFieldEnd(price)))];
    if (!hits.length || headingHits.some((hit) => hit.kind === "tax" && hit.phrase !== "net")) return void 0;
    const strength = Math.max(...hits.map((hit) => STRENGTH[hit.kind]));
    return { line, price, strength, fuzzy: hits.every((hit) => hit.fuzzy) };
  }
  function withWholePrice(line) {
    if (line.amounts.length || line.dates.length || line.rate) return line;
    const amounts = wholeAmountsIn(line.text);
    return amounts.length ? { ...line, amounts } : line;
  }
  function splitFields(lines) {
    const fields2 = /* @__PURE__ */ new Map();
    for (const [index, heading] of lines.entries()) {
      const next = lines[index + 1];
      if (!next || heading.amounts.length || next.dates.length || heading.rate || next.rate || fields2.has(index - 1)) continue;
      const text2 = heading.text.replace(/:\s*$/, "");
      const payment = PAYMENT.exec(text2);
      const unit = currencyTokens(text2).at(-1);
      const unitStart = unit ? text2.slice(0, unit.start).replace(/[\s(:]+$/, "").length : text2.length;
      const label = text2.slice(0, unitStart);
      const field2 = text2.slice(unitStart).replace(/^\s*:\s*/, "").trim();
      const labelLength = shopWords(label).length;
      const isHeading = payment ? !text2.slice(payment[0].length).trim() || !!currencyFieldToken(text2.slice(payment[0].length)) : (!field2 || !!currencyFieldToken(field2)) && totalWords(label).some((hit) => !hit.fuzzy && hit.start === 0 && hit.end === labelLength);
      if (!isHeading) continue;
      const joined = withWholePrice(readLine(`${text2} ${next.text}`, next.index, false, true));
      const [price] = joined.amounts;
      if (joined.amounts.length !== 1) continue;
      const start = Math.min(price.start, ...price.units.filter((unit2) => unit2.start >= text2.length).map((unit2) => unit2.start));
      if (/^[\s():]*$/.test(joined.text.slice(text2.length, start))) fields2.set(index, joined);
    }
    return fields2;
  }
  function decideReceiptTotal(lines, assumed, code) {
    const split = splitFields(lines);
    const rates = lines.some((line) => line.rate);
    const fields2 = lines.flatMap((line, i2) => split.has(i2 - 1) || line.rate ? [] : [split.get(i2) ?? withWholePrice(line)]);
    const standaloneUnits = fields2.flatMap((line) => currencyField(line.text) ?? []);
    const labelledUnit = singleUnit(fields2.flatMap((line) => CURRENCY_LABEL.test(line.text) ? currencyFieldToken(line.text.replace(CURRENCY_LABEL, ""))?.codes ?? [] : []));
    const label = labelledUnit ?? void 0;
    const tokensOn = new Map(fields2.map((line) => [line, currencyTokens(line.text.replace(TOTAL_FOR_ALL, "total")).flatMap((token) => token.codes)]));
    const lineUnits = (line) => tokensOn.get(line) ?? [];
    const payments = fields2.flatMap((line, index) => {
      const match = PAYMENT.exec(line.text);
      const card = line.hits.some((hit) => hit.kind === "card" && hit.start === 0) && !has(line, ...TOTAL_KINDS);
      if (!match && !card) return [];
      const field2 = match ? line.text.slice(match[0].length) : line.text;
      const price2 = line.amounts.at(-1);
      const charged = CHARGED.test(line.text);
      const next = fields2[index + 1];
      const trailingUnit = price2 && next?.index === line.index + 1 && currencyFieldToken(next.text);
      if (!price2 && !charged && !lineUnits(line).length) return [];
      const printed = lineUnits(line);
      const units = [...printed, ...trailingUnit ? trailingUnit.codes : []];
      const unit2 = singleUnit(units);
      return [{
        line,
        price: price2,
        units,
        unit: unit2,
        charged,
        complete: charged && !split.has(line.index - 1) && !!price2 && line.amounts.length === 1 && barePrice(field2, true) && price2.amount > 0 && !price2.uncertain && !!unit2 && singleUnit(printed) === unit2 && !SHARED_SIGNS[unit2]
      }];
    });
    const paymentRows = new Set(payments.map(({ line }) => line));
    const merchantCandidates = fields2.flatMap((line) => {
      if (paymentRows.has(line)) return [];
      const candidate2 = totalCandidate(line);
      return candidate2 ? [candidate2] : [];
    });
    const candidates = merchantCandidates.length ? merchantCandidates : payments.flatMap(({ line }) => {
      if (rates || !TRANSACTION_AMOUNT.test(line.text)) return [];
      const candidate2 = totalCandidate(line);
      return candidate2 ? [candidate2] : [];
    });
    const first = candidates[0]?.line ?? null;
    const top = Math.max(...candidates.map((candidate2) => candidate2.strength));
    const best = candidates.filter((candidate2) => candidate2.strength === top);
    const tips = fields2.filter((line) => has(line, "tip") && !paymentRows.has(line)).flatMap((line) => line.amounts.slice(-1)).filter((price2) => price2.amount > 0);
    const hasTip = (base, paid) => tips.some((tip) => oneCurrency([base, tip, paid], label) && cents(base.amount) + cents(tip.amount) === cents(paid.amount));
    const paying = fields2.filter((line) => (!first || line.index >= first.index) && !paymentRows.has(line));
    const tender = (paying.find((line) => has(line, "given") && !has(line, "change", "card") && (last(line) ?? 0) > 0) ?? paying.find((line) => has(line, "cash") && !has(line, "card", "change", ...TOTAL_KINDS) && (last(line) ?? 0) > 0))?.amounts.at(-1);
    const returned = paying.find((line) => has(line, "change") && !has(line, "deposit") && (last(line) ?? -1) >= 0)?.amounts.at(-1);
    const changeApplies = (price2) => !!tender && !!returned && oneCurrency([tender, returned, price2], label);
    const confirmsByChange = (price2) => changeApplies(price2) && cents(tender.amount) - cents(returned.amount) === cents(price2.amount);
    const oneTotal = best.length > 0 && best.every(({ price: price2 }) => cents(price2.amount) === cents(best[0].price.amount)) && (best.length === 1 || oneCurrency(best.map(({ price: price2 }) => price2)));
    const explained = oneTotal ? void 0 : best.find((paid) => best.some((base) => hasTip(base.price, paid.price))) ?? best.find(({ price: price2 }) => confirmsByChange(price2));
    const selected = oneTotal ? best.find((candidate2) => !candidate2.fuzzy) ?? best[0] : explained ?? best.at(-1);
    const plain2 = fields2.filter((line) => !has(line, "given", "change", "tax", "other", "deposit", "tip") && (last(line) ?? 0) > 0);
    const fallback = plain2.find((line) => line.amounts.some(confirmsByChange)) ?? plain2.reduce((largest, line) => !largest || last(line) > last(largest) ? line : largest, null);
    const totalLine = selected?.line ?? fallback;
    if (code) return { amount: code.total, currency: "EUR", source: "stated", sure: true, line: totalLine, first, monthFirst: false };
    const namedUnit = (candidate2) => {
      if (!candidate2) return void 0;
      const { line, price: price2 } = candidate2;
      const attached2 = singleUnit(unitCodes(price2));
      const trailer = line.text.slice(lastFieldEnd(price2));
      const repeated = /^\s*\(\s*([^()]+)\s*\)/.exec(trailer);
      const symbol = repeated && currencyField(repeated[1]);
      const tail = attached2 && symbol && SHARED_SIGNS[symbol]?.has(attached2) ? trailer.slice(repeated[0].length) : trailer;
      return totalUnitPrefix(line, price2) && totalTrailer(tail) ? attached2 : void 0;
    };
    const totalLineUnit = (line, price2) => {
      return singleUnit(line.amounts.length === 1 ? lineUnits(line) : unitCodes(price2));
    };
    const firstPrice = first?.amounts[0];
    const merchantUnit = first && firstPrice ? totalLineUnit(first, firstPrice) : void 0;
    const merchantCode = merchantUnit && label ? singleUnit([merchantUnit, label]) ?? merchantUnit : merchantUnit ?? label;
    const laterRows = first ? fields2.filter((line) => line.index > first.index && !CURRENCY_LABEL.test(line.text)) : [];
    const otherOnTotal = !!firstPrice && first.amounts.length > 1 && lineUnits(first).some((unit2) => merchantCode ? differentUnit(merchantCode, unit2) : !unitCodes(firstPrice).has(unit2));
    const foreignRows = laterRows.filter((line) => lineUnits(line).some((unit2) => differentUnit(merchantCode ?? assumed, unit2)));
    const foreignPayment = first && payments.some(({ units, line }) => line.index < first.index && units.some((unit2) => differentUnit(merchantCode, unit2)));
    const conversion = rates || otherOnTotal || foreignRows.length > 0 || foreignPayment;
    const candidate = conversion ? candidates[0] : selected;
    const price = (conversion ? firstPrice : selected?.price) ?? fallback?.amounts.find(confirmsByChange) ?? fallback?.amounts.at(-1);
    const ownUnit = candidate && price ? totalLineUnit(candidate.line, price) : void 0;
    const attached = conversion ? ownUnit : namedUnit(selected);
    const conflict = ownUnit === null || labelledUnit === null || !!label && differentUnit(ownUnit, label);
    const unit = conflict ? null : singleUnit([attached, label].filter((value) => !!value));
    let amount2 = price?.amount ?? null;
    let currency = assumed;
    let source = "assumed";
    let sure = !!selected && !selected.price.uncertain && !hasSeparateDigits(selected.line, selected.price) && (oneTotal || !!explained) && (!selected.fuzzy || confirmsByChange(selected.price)) && (!changeApplies(selected.price) || confirmsByChange(selected.price));
    const symbolProposal = (symbol) => {
      if (SHARED_SIGNS[symbol].has(assumed)) return assumed;
      if (symbol !== "kr") return SHARED_SIGNS[symbol].values().next().value ?? null;
      const printed = new Set([...standaloneUnits, ...fields2.flatMap((line) => line.amounts.flatMap((price2) => [...unitCodes(price2)]))].filter((code2) => KRONE_CODES.has(code2)));
      if (printed.size) return printed.size === 1 ? [...printed][0] : null;
      const phones = fields2.flatMap((line) => line.text.match(has(line, "phone") ? /\+\d+/g : /\+\d[\d ()-]{5,}/g) ?? []);
      const prefixes = Object.keys(KRONE_BY_PHONE).filter((prefix) => phones.some((phone) => phone.startsWith(prefix)));
      return prefixes.length === 1 ? KRONE_BY_PHONE[prefixes[0]] : null;
    };
    if (!otherOnTotal && price?.uncertain || unit === null) {
      currency = null;
      source = "ambiguous";
    } else if (unit) {
      currency = SHARED_SIGNS[unit] ? symbolProposal(unit) : unit;
      source = currency === null ? "ambiguous" : SHARED_SIGNS[unit] ? "symbol" : "stated";
    } else {
      const evidence = fields2.flatMap((line) => conversion && (paymentRows.has(line) || first && line.index >= first.index) ? [] : line.amounts);
      const inferred = evidence.some((other) => other.uncertain) ? null : singleUnit(evidence.flatMap((other) => [...unitCodes(other)]));
      if (inferred !== void 0) {
        currency = inferred && SHARED_SIGNS[inferred] ? symbolProposal(inferred) : inferred;
        source = currency === null ? "ambiguous" : "inferred";
      }
    }
    const monthFirst = currency === "USD" && source === "stated" || source === "symbol" && attached === "$";
    const conflictingPayment = payments.some(({ unit: unit2, price: price2 }) => unit2 === null || price2?.uncertain);
    const equivalent = laterRows.filter((line) => line.amounts.length === 1 && barePrice(line.text, true) && line.amounts[0].units.length);
    if (conversion) {
      const beforeComponent = totalBeforeComponent(candidate);
      const multiPriceTotal = !!candidate && candidate.line.amounts.length > 1;
      const charged = payments.filter((payment) => payment.charged);
      const [paid] = charged;
      const agrees = (base, other, unit2) => oneCurrency([base, other], unit2) && (cents(base.amount) === cents(other.amount) || hasTip(base, other));
      if (!beforeComponent && !conflict && !conflictingPayment && charged.length === 1 && paid.complete && paid.price && paid.unit) {
        const paidPrice = paid.price, paidCode = paid.unit;
        const agreesWithMerchant = (other) => !!firstPrice && (merchantCode || !unitCodes(other).has(paidCode)) && agrees(firstPrice, other, merchantCode);
        const agreesWithPair = (other) => agrees(paidPrice, other, paidCode) || agreesWithMerchant(other);
        const contradicts = (line) => line !== paid.line && (lineUnits(line).some((unit2) => differentUnit(paidCode, unit2) && differentUnit(merchantCode, unit2)) || line.amounts.some((other) => other !== firstPrice && !has(line, "tip", "given", "change", "subtotal") && !agreesWithPair(other)));
        const otherPayments = merchantCode ? foreignRows : laterRows.filter((line) => lineUnits(line).length);
        if ((!firstPrice || !merchantCode || differentUnit(merchantCode, paidCode) || agreesWithMerchant(paidPrice)) && (!first || !otherOnTotal || !contradicts(first)) && !otherPayments.some(contradicts) && payments.every((other) => other === paid || !!other.price && agreesWithPair(other.price)) && candidates.every(({ price: price2 }) => price2 === firstPrice || agreesWithPair(price2))) {
          const check3 = amountWithSeparateDigits(paid.line, paidPrice);
          return {
            amount: check3 ? check3.amount : paidPrice.amount,
            currency: paidCode,
            source: check3 ? "ambiguous" : "stated",
            sure: !check3 && !multiPriceTotal,
            line: paid.line,
            first,
            monthFirst
          };
        }
      }
      const equalNamedTotals = candidates.length > 1 && foreignRows.every((line) => candidates.some((total) => total.line === line)) && !payments.length && candidates.every((total) => total.line.amounts.length === 1 && !total.fuzzy && !hasSeparateDigits(total.line, total.price) && total.price.amount === amount2);
      const conflictingUnitsOnly = payments.length === 1 && conflictingPayment && payments[0].unit === null && payments[0].line.amounts.length === 1 && payments[0].price?.amount === amount2 && candidates.length === 1 && first?.amounts.length === 1 && !candidates[0].fuzzy && !hasSeparateDigits(first, firstPrice) && !hasSeparateDigits(payments[0].line, payments[0].price) && foreignRows.every((line) => line === payments[0].line);
      const proposal = beforeComponent ?? (otherOnTotal ? firstPrice : candidate?.price) ?? price;
      const proposalLine = first ?? totalLine;
      const check2 = proposal && proposalLine && amountWithSeparateDigits(proposalLine, proposal);
      return {
        amount: check2 ? check2.amount : proposal?.amount ?? null,
        currency,
        source: "ambiguous",
        sure: !multiPriceTotal && !check2 && !rates && (equalNamedTotals || conflictingUnitsOnly),
        line: first ?? totalLine,
        first,
        monthFirst
      };
    }
    if (conflictingPayment) source = "ambiguous";
    const totalRows = selected ? [selected.line] : fields2.filter((line) => !paymentRows.has(line));
    for (const line of totalRows) {
      const proposal = priceByLastTotalWord(line);
      if (!proposal) continue;
      const check2 = amountWithSeparateDigits(line, proposal);
      return { amount: check2 ? check2.amount : proposal.amount, currency, source, sure: false, line, first, monthFirst };
    }
    let check = price && totalLine ? amountWithSeparateDigits(totalLine, price) : void 0;
    if (price) {
      const different = payments.filter((payment) => payment.line !== totalLine && payment.price && cents(payment.price.amount) !== cents(price.amount));
      const unexplained = different.some((payment) => !hasTip(price, payment.price) && !(TRANSACTION_AMOUNT.test(payment.line.text) && hasTip(payment.price, price)));
      if (unexplained || payments.some((payment) => payment.charged && !payment.price)) sure = false;
      else if (different.length) {
        amount2 = Math.max(price.amount, ...different.map((payment) => payment.price.amount));
        const higher = amount2 > price.amount && different.find((payment) => payment.price.amount === amount2);
        if (higher) check ?? (check = amountWithSeparateDigits(higher.line, higher.price));
      }
      if (equivalent.length === 1 && hasTip(price, equivalent[0].amounts[0])) {
        const other = equivalent[0].amounts[0];
        if (other.amount > (amount2 ?? price.amount)) check ?? (check = amountWithSeparateDigits(equivalent[0], other));
        amount2 = Math.max(amount2 ?? price.amount, other.amount);
      }
    }
    if (check) {
      amount2 = check.amount;
      sure = false;
    }
    return { amount: amount2, currency, source, sure, line: totalLine, first, monthFirst };
  }
  function methodOf(lines) {
    const card = lines.some((l) => has(l, "card") && !has(l, "other", "deposit"));
    const cash = lines.some((l) => !has(l, "card", "deposit") && (last(l) ?? 0) > 0 && has(l, "cash", "given", "change"));
    return card === cash ? null : card ? "card" : "cash";
  }
  function dateOf(lines) {
    let best = null;
    const all = [];
    for (const line2 of lines) for (const hit2 of line2.dates) {
      const utc = hit2.utc || line2.words.includes("tse");
      const score = (line2.times.length ? 2 : 0) + (has(line2, "date") ? 1 : 0) - (has(line2, "validity") ? 3 : 0) - (utc ? 1 : 0);
      all.push({ hit: hit2, score, utc });
      if (!best || score > best.score) best = { line: line2, hit: hit2, score };
    }
    if (!best) return { date: null, time: null, sure: false };
    const { line, hit } = best;
    const near = [line, lines[line.index + 1], lines[line.index - 1]].filter(Boolean);
    const time = near.find((l) => l.times.length)?.times[0] ?? null;
    const others = all.filter((d) => d.score >= 0 && !d.utc && d.hit.day !== hit.day);
    return { date: hit.day, time, sure: !hit.ambiguous && others.length === 0 };
  }
  var WEB = /https?:|www\.|@|\.(?:de|com|fr|it|es|nl|pt|ch|at|be|uk)\b/i;
  function isAddress(line) {
    const t = line.text;
    if (/\d/.test(t) && (has(line, "street") || line.words.some((w) => STREET_ENDINGS.some((e) => w.length > e.length + 2 && w.endsWith(e))))) return true;
    return /\b\d{4,5}\s+\p{L}{2,}/u.test(t) || /\b\d{4}-\d{3}\b/.test(t) || /\b\d{4}\s?[A-Z]{2}\b/.test(t) || /\b[A-Z]{1,2}\d[A-Z\d]?\s\d[A-Z]{2}\b/.test(t) || /\b[A-Z]{2}\s\d{5}(?:-\d{4})?\b/.test(t);
  }
  function isNameLine(line) {
    const letters = (line.text.match(/\p{L}/gu) ?? []).length;
    const digits = (line.text.match(/\p{N}/gu) ?? []).length;
    if (letters < 2 || digits > letters || line.amounts.length || line.dates.length || line.times.length) return false;
    if (has(line, "due", "total", "amount", "subtotal", "tax", "card", "cash", "given", "change", "register", "greeting", "phone", "date", "validity")) return false;
    return !isAddress(line) && !WEB.test(line.text) && !/\b[A-Z]{2}\s?\d{8,12}\b/.test(line.text) && !/\d[\d\s/-]{5,}\d/.test(line.text);
  }
  function printedWords(text2) {
    const tokens = [...text2.normalize("NFC").matchAll(/[\p{L}\p{M}\p{N}'’‘`´]+|[&+]/gu)].filter((m) => shopWords(m[0]).length === 1);
    return tokens.length === shopWords(text2).length ? tokens.map((m) => ({ index: m.index, end: m.index + m[0].length })) : null;
  }
  var chainLike = (found) => found.source !== "rule" || found.direction === "both";
  var clean = (text2) => text2.replace(/\s+/g, " ").replace(/^[\s*#.,:;|-]+|[\s*#,:;|-]+$/g, "");
  function shopIn(text2, found, whole) {
    if (whole && !chainLike(found)) return clean(text2);
    const spans = found.at && printedWords(text2);
    if (!spans || !found.at) return clean(text2);
    return clean(text2.slice(spans[found.at[0]].index, spans[found.at[1] - 1].end));
  }
  function shopOf(lines, itemsFrom, itemsTo) {
    const find = (text2) => findShop({ counterparty: text2, amount: -1 });
    const top = lines.slice(0, Math.min(itemsFrom, 10)).filter((l) => !l.amounts.length && !l.dates.length && !l.times.length && !isAddress(l) && !WEB.test(l.text));
    for (const line of top) {
      const found = find(line.text);
      if (found && (chainLike(found) || isNameLine(line))) return { shop: shopIn(line.text, found, true), categoryId: found.categoryId, sure: true };
    }
    const header = top.filter(isNameLine);
    if (header.length) {
      const first = header[0].text.split(/\s+/)[0];
      const found = first ? find(first) : null;
      if (found && chainLike(found)) return { shop: clean(first), categoryId: found.categoryId, sure: true };
    }
    for (const line of lines) {
      if (line.index >= itemsFrom && line.index < itemsTo || has(line, "due", "total", "amount", "card", "cash", "given", "change")) continue;
      const found = find(line.text);
      if (found && chainLike(found)) return { shop: shopIn(line.text, found, false), categoryId: found.categoryId, sure: true };
    }
    return header.length ? { shop: clean(header[0].text), categoryId: null, sure: false } : { shop: null, categoryId: null, sure: false };
  }
  function readReceipt(input) {
    const assumed = readerCurrency(input?.assumedCurrency, "assumedCurrency");
    if (assumed === void 0) return readWithoutOptions(input);
    const rows = receiptRows(input?.observations ?? []);
    const lines = rows.map((text2, i2) => readLine(text2, i2, false, true));
    const code = registerCode(input);
    const total = decideReceiptTotal(lines, assumed, code);
    if (total.monthFirst) {
      for (const line of lines) line.dates = datesIn(line.text, true);
    }
    const languageCurrency = total.source === "assumed" ? "EUR" : total.currency;
    return presentReceipt(rows, lines, total, total.currency, languageCurrency, code, total.source);
  }
  function readWithoutOptions(input) {
    const rows = receiptRows(input?.observations ?? []);
    const firstPass = rows.map((text2, i2) => readLine(text2, i2, false));
    const dollars = sameCurrency(currencyWithoutOptions(firstPass, null), "USD");
    const lines = dollars ? rows.map((text2, i2) => readLine(text2, i2, true)) : firstPass;
    const total = totalWithoutOptions(lines);
    const named = currencyWithoutOptions(lines, total.line);
    const code = registerCode(input);
    return presentReceipt(
      rows,
      lines,
      { ...total, amount: code?.total ?? total.price?.amount ?? null, sure: !!code || total.sure },
      code ? "EUR" : named === void 0 ? "EUR" : named,
      named ?? "EUR",
      code
    );
  }
  var registerCode = (input) => (input?.codes ?? []).map(readRegisterCode).find((c) => c !== null);
  function presentReceipt(rows, lines, total, currency, languageCurrency, code, currencySource) {
    const firstAmount = lines.findIndex((l) => l.amounts.length > 0);
    const itemsFrom = firstAmount < 0 ? lines.length : firstAmount;
    const itemsTo = total.first?.index ?? total.line?.index ?? lines.length;
    const payment = lines.slice(total.first?.index ?? 0);
    const method = methodOf(payment);
    const date2 = dateOf(lines);
    const shop = shopOf(lines, itemsFrom, itemsTo);
    const reading = {
      shop: shop.shop,
      categoryId: shop.categoryId,
      date: date2.date,
      time: date2.time,
      total: total.amount,
      currency,
      method,
      language: languageOf(lines, languageCurrency),
      from: "text",
      rows,
      sure: { shop: shop.sure, date: date2.sure, total: total.sure, method: method !== null }
    };
    if (currencySource !== void 0) reading.currencySource = currencySource;
    if (!code) return reading;
    return {
      ...reading,
      from: "code",
      method: code.method ?? reading.method,
      date: code.date ?? reading.date,
      time: code.date ? code.time : reading.time,
      sure: { shop: shop.sure, date: code.date ? true : date2.sure, total: total.sure, method: code.method !== null }
    };
  }
  function finishedReceipt(reading) {
    const countable = reading.total === null || numberProblem(reading.total) === null;
    return {
      ...reading,
      shop: displayName(reading.shop) || null,
      rows: reading.rows.map(displayName),
      ...countable ? {} : { total: null, sure: { ...reading.sure, total: false } }
    };
  }

  // src/engine/counting.ts
  var unaccountedCash = (months) => Object.values(months).reduce((cents7, month) => cents7 + Math.round(month.unaccounted * 100), 0) / 100;
  var money = (n) => Math.round(n * 100) / 100;
  var UNSORTED = "Uncategorised";
  var isUnsorted = (categoryName) => !categoryName || categoryName === UNSORTED;
  var UNSORTED_META = { name: UNSORTED, icon: "CircleHelp", color: "#767b80", kind: "spend" };
  function resultSides(t, isTransfer) {
    const covered = t.coveredBy !== void 0;
    return { spending: !isTransfer && (t.amount < 0 || covered), incoming: !isTransfer && t.amount > 0 && !covered };
  }
  function buildDashboard(source, integerCents = false) {
    const euros = integerCents ? (cents7) => cents7 / 100 : money;
    const { months, categories, balanceByDay } = source;
    const catByName = new Map(categories.map((c) => [c.name, c]));
    const incomeKeep = /* @__PURE__ */ new Set(["Tax", ...categories.filter((c) => c.kind !== "spend").map((c) => c.name)]);
    const monthIndex = new Map(months.map((m, i2) => [m.key, i2]));
    const makeSeries = () => ({
      months: months.map(() => 0),
      days: Object.fromEntries(months.map((m) => [m.key, new Array(m.days).fill(0)]))
    });
    const spend = new Map(categories.map((c) => [c.name, makeSeries()]));
    const income2 = /* @__PURE__ */ new Map();
    const categoryAll = new Map(categories.map((c) => [c.name, 0]));
    const categoryMonths = months.map(() => new Map(categories.map((c) => [c.name, 0])));
    const incomeAll = /* @__PURE__ */ new Map();
    const incomeMonths = months.map(() => /* @__PURE__ */ new Map());
    const total = { expense: 0, income: 0, categories: [], incomeBuckets: [] };
    const byMonth = Object.fromEntries(months.map((mo) => {
      const dayBalance = Array.from({ length: mo.days }, (_, i2) => balanceByDay[`${mo.key}-${String(i2 + 1).padStart(2, "0")}`] ?? null);
      return [mo.key, {
        expense: 0,
        income: 0,
        categories: [],
        incomeBuckets: [],
        endBalance: balanceByDay[`${mo.key}-${String(mo.days).padStart(2, "0")}`] ?? null,
        dayExpense: new Array(mo.days).fill(0),
        dayExpenseRunning: [],
        dayIncome: new Array(mo.days).fill(0),
        dayBalance
      }];
    }));
    const add = (map, name, amount2) => map.set(name, (map.get(name) || 0) + amount2);
    const transactions = [];
    for (const t of source.transactions) {
      const month = t.date.slice(0, 7);
      const day2 = parseInt(t.date.slice(8), 10);
      const index = monthIndex.get(month);
      const mo = index === void 0 ? void 0 : byMonth[month];
      const validDay = !!mo && day2 >= 1 && day2 <= mo.dayExpense.length;
      const tags = t.tags || [];
      const covered = t.coveredBy !== void 0;
      const isTransfer = catByName.get(t.categoryName)?.kind === "transfer";
      const names2 = [.../* @__PURE__ */ new Set([t.categoryName, ...tags])].filter((name) => catByName.get(name)?.kind !== "transfer");
      const { spending, incoming } = resultSides(t, isTransfer);
      const effectiveAmount = t.counted ?? t.amount;
      const amount2 = integerCents ? Math.round(effectiveAmount * 100) : effectiveAmount;
      const categoriesIn = spending ? names2 : [];
      const buckets = incoming ? [...new Set(names2.map((name) => isUnsorted(name) ? UNSORTED : name))] : [];
      const txn = {
        id: t.id,
        date: t.date,
        day: day2,
        month,
        amount: t.amount,
        categoryName: t.categoryName,
        tags: [...tags],
        place: t.place,
        city: t.city,
        categoriesIn,
        incomeBuckets: buckets
      };
      if (t.receiptId !== void 0) txn.receiptId = t.receiptId;
      if (t.provisional) txn.provisional = true;
      if (covered) txn.coveredBy = [...t.coveredBy];
      if (t.cashWithdrawal) txn.cashWithdrawal = true;
      if (t.counted !== void 0 && t.counted !== t.amount) txn.counted = t.counted;
      if (t.paidBack !== void 0) txn.paidBack = t.paidBack;
      if (t.paidBackBy) txn.paidBackBy = t.paidBackBy.map((link) => ({ ...link }));
      if (t.paysBack) txn.paysBack = t.paysBack.map((link) => ({ ...link }));
      transactions.push(txn);
      if (spending) {
        total.expense += -amount2;
        if (mo) {
          mo.expense += -amount2;
          if (validDay) mo.dayExpense[day2 - 1] += -amount2;
        }
      }
      for (const name of categoriesIn) {
        const series = spend.get(name);
        if (!series) continue;
        add(categoryAll, name, -amount2);
        if (index !== void 0) {
          add(categoryMonths[index], name, -amount2);
          series.months[index] += -amount2;
          if (validDay) series.days[month][day2 - 1] += -amount2;
        }
      }
      if (incoming) {
        total.income += amount2;
        if (mo) {
          mo.income += amount2;
          if (validDay) mo.dayIncome[day2 - 1] += amount2;
        }
      }
      for (const bucket of buckets) {
        if (!income2.has(bucket)) income2.set(bucket, makeSeries());
        add(incomeAll, bucket, amount2);
        if (index !== void 0) {
          add(incomeMonths[index], bucket, amount2);
          const series = income2.get(bucket);
          series.months[index] += amount2;
          if (validDay) series.days[month][day2 - 1] += amount2;
        }
      }
    }
    const categoryRows = (totals) => categories.filter((c) => c.kind !== "transfer").map((c) => ({ name: c.name, total: euros(totals.get(c.name) ?? 0) })).filter((c) => c.total > 0).sort((a, b) => b.total - a.total);
    const incomeRows = (totals) => [...totals].map(([name, n]) => ({ name, total: euros(n) })).filter((c) => c.total > 0).sort((a, b) => b.total - a.total);
    total.expense = euros(total.expense);
    total.income = euros(total.income);
    total.categories = categoryRows(categoryAll);
    total.incomeBuckets = incomeRows(incomeAll);
    months.forEach((m, i2) => {
      const mo = byMonth[m.key];
      mo.expense = euros(mo.expense);
      mo.income = euros(mo.income);
      let running = 0;
      mo.dayExpenseRunning = mo.dayExpense.map((v) => euros(running += v));
      mo.dayExpense = mo.dayExpense.map(euros);
      mo.dayIncome = mo.dayIncome.map(euros);
      mo.categories = categoryRows(categoryMonths[i2]);
      mo.incomeBuckets = incomeRows(incomeMonths[i2]);
    });
    const roundSeries = (n) => euros(Math.max(0, n));
    for (const map of [spend, income2]) {
      for (const series of map.values()) {
        series.months = series.months.map(roundSeries);
        for (const m of months) series.days[m.key] = series.days[m.key].map(roundSeries);
      }
    }
    const ordered = (names2, order) => names2.slice().sort((a, b) => {
      const ia = order.indexOf(a), ib = order.indexOf(b);
      if (ia !== -1 && ib !== -1) return ia - ib;
      if (ia !== -1) return -1;
      if (ib !== -1) return 1;
      return a.localeCompare(b);
    });
    const databaseNames = new Set(source.databaseCategoryNames);
    const choices = categories.filter((c, i2) => databaseNames.has(c.name) && categories.findIndex((other) => other.name === c.name) === i2);
    const spendOrder = total.categories.map((r) => r.name);
    const incomeOrder = total.incomeBuckets.map((r) => r.name);
    const pick2 = {
      spend: [
        ...ordered(choices.filter((c) => c.kind === "spend").map((c) => c.name), spendOrder),
        ...ordered(choices.filter((c) => c.kind === "transfer").map((c) => c.name), incomeOrder),
        ...ordered(choices.filter((c) => c.kind === "income" && c.otherSide).map((c) => c.name), incomeOrder)
      ],
      income: [
        ...ordered(choices.filter((c) => incomeKeep.has(c.name)).map((c) => c.name), incomeOrder),
        ...ordered(choices.filter((c) => c.kind === "spend" && c.otherSide && !incomeKeep.has(c.name)).map((c) => c.name), spendOrder)
      ]
    };
    return {
      version: 2,
      months,
      categories,
      pick: pick2,
      incomeBuckets: [...income2.keys()].map((name) => catByName.get(name) ?? (name === UNSORTED ? UNSORTED_META : void 0) ?? { name, icon: "Tag", color: "#34E27A", kind: "income" }),
      transactions,
      total,
      byMonth,
      spend: Object.fromEntries(spend),
      income: Object.fromEntries(income2),
      overview: {
        expense: months.map((m) => byMonth[m.key].expense),
        income: months.map((m) => byMonth[m.key].income),
        balance: months.map((m) => byMonth[m.key].endBalance)
      },
      ...source.balanceUncertainDays?.length ? { balanceUncertainDays: source.balanceUncertainDays.map((day2) => ({ ...day2 })) } : {},
      ...source.cash ? { cash: { ...source.cash, unaccounted: source.cash.unaccounted ?? unaccountedCash(source.cash.months) } } : {},
      ...source.paybacksIgnored?.length ? { paybacksIgnored: source.paybacksIgnored.map((link) => ({ ...link })) } : {}
    };
  }

  // src/engine/balances.ts
  var cents2 = (amount2) => Math.round(amount2 * 100);
  function chainClosing(rows) {
    const degree = /* @__PURE__ */ new Map();
    const neighbours = /* @__PURE__ */ new Map();
    for (const row of rows) {
      const after = cents2(row.balance);
      const before = after - cents2(row.amount);
      degree.set(before, (degree.get(before) ?? 0) + 1);
      degree.set(after, (degree.get(after) ?? 0) - 1);
      const outgoing = neighbours.get(before) ?? [];
      outgoing.push(after);
      neighbours.set(before, outgoing);
      const incoming = neighbours.get(after) ?? [];
      incoming.push(before);
      neighbours.set(after, incoming);
    }
    const pending = [cents2(rows[0].balance)];
    const visited = /* @__PURE__ */ new Set();
    while (pending.length) {
      const value = pending.pop();
      if (visited.has(value)) continue;
      visited.add(value);
      for (const next of neighbours.get(value) ?? []) {
        if (!visited.has(next)) pending.push(next);
      }
    }
    if (visited.size !== degree.size) return null;
    const starts = [...degree].filter(([, value]) => value === 1);
    const ends = [...degree].filter(([, value]) => value === -1);
    if ([...degree.values()].some((value) => Math.abs(value) > 1)) return null;
    if (starts.length === 1 && ends.length === 1) return ends[0][0] / 100;
    if (degree.size === 1) return rows[0].balance;
    return null;
  }
  function closing(rows) {
    const hasOrder = rows.every((row) => Number.isSafeInteger(row.statementOrder)) && new Set(rows.map((row) => row.statementOrder)).size === rows.length;
    if (hasOrder) {
      const ordered = rows.slice().sort((a, b) => a.statementOrder - b.statementOrder);
      const uncertain = ordered.some((row, i2) => i2 > 0 && cents2(row.balance) - cents2(row.amount) !== cents2(ordered[i2 - 1].balance));
      return { balance: ordered[ordered.length - 1].balance, uncertain };
    }
    const derived = chainClosing(rows);
    return {
      balance: derived ?? rows[rows.length - 1].balance,
      uncertain: derived === null
    };
  }
  function accountDayClosings(payments) {
    const accounts2 = /* @__PURE__ */ new Map();
    for (const payment of payments) {
      if (payment.balance == null) continue;
      if (!Number.isFinite(payment.balance)) throw new Error(`Payment ${payment.id}: the balance is not a number`);
      const accountId = payment.accountId ?? null;
      const days = accounts2.get(accountId) ?? /* @__PURE__ */ new Map();
      const day2 = payment.date.slice(0, 10);
      const rows = days.get(day2) ?? [];
      rows.push(payment);
      days.set(day2, rows);
      accounts2.set(accountId, days);
    }
    const result = [];
    for (const [accountId, days] of accounts2) {
      for (const [date2, rows] of days) result.push({ accountId, date: date2, ...closing(rows) });
    }
    return result.sort((a, b) => a.date.localeCompare(b.date) || (a.accountId ?? "").localeCompare(b.accountId ?? ""));
  }
  function accountBalanceSeries(payments, months, home) {
    const accountOf = (payment) => payment.accountId ?? null;
    const foreignAccounts = home === void 0 ? void 0 : new Set(payments.filter((payment) => !isHome(payment.currency, home)).map(accountOf));
    const closings = accountDayClosings(foreignAccounts ? payments.filter((payment) => !foreignAccounts.has(accountOf(payment))) : payments);
    const known = /* @__PURE__ */ new Map();
    const sum = () => known.size ? [...known.values()].reduce((total, value) => total + value, 0) / 100 : null;
    const balanceByDay = {};
    let index = 0;
    const firstDay = months.length ? `${months[0].key}-01` : "";
    while (index < closings.length && closings[index].date < firstDay) {
      const row = closings[index++];
      known.set(row.accountId, cents2(row.balance));
    }
    const openingBalance = sum();
    for (const month of months) {
      for (let d = 1; d <= month.days; d++) {
        const day2 = `${month.key}-${String(d).padStart(2, "0")}`;
        while (index < closings.length && closings[index].date <= day2) {
          const row = closings[index++];
          known.set(row.accountId, cents2(row.balance));
        }
        balanceByDay[day2] = sum();
      }
    }
    const uncertain = closings.filter((row) => row.uncertain).map(({ date: date2, accountId }) => ({ date: date2, accountId }));
    return { balanceByDay, openingBalance, ...uncertain.length ? { balanceUncertainDays: uncertain } : {} };
  }
  function reliableDayClosing(rows, observations) {
    const values = rows.map((row) => [...new Set(observations.get(row.id))]);
    if (values.every((value) => !value.length) || values.some((value) => value.length > 1)) return null;
    if (rows.every((row) => Number.isSafeInteger(row.statementOrder)) && new Set(rows.map((row) => row.statementOrder)).size === rows.length) {
      const ordered = rows.map((row, i2) => ({ row, observed: values[i2][0] })).sort((a, b) => a.row.statementOrder - b.row.statementOrder);
      let balance;
      for (const { row, observed } of ordered) {
        if (balance !== void 0) balance += cents2(row.amount);
        if (observed === void 0) continue;
        if (balance !== void 0 && balance !== observed) return null;
        balance = observed;
      }
      return balance ?? null;
    }
    if (values.some((value) => !value.length)) return null;
    const derived = chainClosing(rows.map((row, i2) => ({ ...row, balance: values[i2][0] / 100 })));
    return derived === null ? null : cents2(derived);
  }

  // src/engine/accounts.ts
  var DAY_MS = 864e5;
  var ordinal = (day2) => dayNumber(parseDay(day2));
  var dayAt = (number) => new Date(number * DAY_MS).toISOString().slice(0, 10);
  var monthEnd = (month) => `${month.key}-${String(month.days).padStart(2, "0")}`;
  var rowWithoutBalance = { balanceCents: null, source: null, sourceDay: null };
  function accountsTimeline(bookings, ledger, dashboardMonths, today, home = DEFAULT_HOME_CURRENCY) {
    const firstBooking = /* @__PURE__ */ new Map();
    for (const row of bookings) {
      const day2 = bookingDay(row);
      if (row.accountId && day2 <= today && isHome(row.currency, home) && !firstBooking.has(row.accountId)) {
        firstBooking.set(row.accountId, day2);
      }
    }
    const typedDays = ledger.accounts.flatMap(({ id, typedBalance }) => {
      const first2 = firstBooking.get(id);
      return first2 && typedBalance && parseDay(typedBalance.day) && typedBalance.day >= first2 && typedBalance.day <= today ? [typedBalance.day] : [];
    });
    const breaks = (ledger.balanceBreaks ?? []).filter(({ firstDay, lastDay }) => firstDay <= today && lastDay >= firstDay && parseDay(firstDay) && parseDay(lastDay));
    const breakDays = breaks.flatMap(({ accountId, firstDay, lastDay }) => {
      const first2 = firstBooking.get(accountId);
      if (!first2 || lastDay < first2) return [];
      return [firstDay >= first2 ? firstDay : first2, lastDay <= today ? lastDay : today];
    });
    const evidenceDays = [...typedDays, ...breakDays];
    const firstResultDay = dashboardMonths.length ? `${dashboardMonths[0].key}-01` : today;
    const first = [firstResultDay, ...firstBooking.values(), ...typedDays].reduce((a, b) => a < b ? a : b, today);
    const { y, m } = parseDay(first);
    const currentMonth = today.slice(0, 7);
    const months = [];
    for (let year = y, month = m; ; month++) {
      if (month > 12) {
        month = 1;
        year++;
      }
      const key = `${String(year).padStart(4, "0")}-${String(month).padStart(2, "0")}`;
      const asOf = `${key}-${daysInMonth(year, month)}`;
      months.push({ key, asOf: asOf < today ? asOf : today });
      if (key >= currentMonth) break;
    }
    return { months, evidenceDays, breaks };
  }
  function accountsError(asOf, error) {
    return {
      error,
      latest: { asOf, knownCount: 0, accountCount: 0, totalCents: null, rows: [] },
      months: {},
      absolutePoints: [],
      changePoints: [],
      transfersByMonth: {}
    };
  }
  function accountHistory(id, rows, observations, breaks, typed, today, uncertain, home) {
    const openingDay = ordinal(bookingDay(rows[0]));
    const lastDay = ordinal(today);
    const typedDate = typed?.currency === home && Number.isSafeInteger(typed.cents) ? parseDay(typed.day) : null;
    const typedDay = typedDate ? dayNumber(typedDate) : null;
    const earlierAnchor = typed && typedDay !== null && typedDay < openingDay && !breaks.some((gap2) => gap2.lastDay > typed.day && gap2.firstDay < bookingDay(rows[0])) ? { balanceCents: typed.cents, offset: typed.cents, source: "typed", sourceDay: typed.day, segment: 0 } : void 0;
    const knownBreaks = /* @__PURE__ */ new Map();
    for (const gap2 of breaks) {
      const first = Math.max(ordinal(gap2.firstDay), openingDay);
      const last2 = Math.min(ordinal(gap2.lastDay), lastDay);
      if (first > last2) continue;
      knownBreaks.set(first, (knownBreaks.get(first) ?? 0) + 1);
      knownBreaks.set(last2 + 1, (knownBreaks.get(last2 + 1) ?? 0) - 1);
    }
    const byDay2 = /* @__PURE__ */ new Map();
    const byMonth = /* @__PURE__ */ new Map();
    for (const row of rows) {
      const day2 = ordinal(bookingDay(row));
      const month = row.date.slice(0, 7);
      const group = byDay2.get(day2) ?? [];
      group.push(row);
      byDay2.set(day2, group);
      byMonth.set(month, (byMonth.get(month) ?? 0) + homeCents(row.amount));
    }
    const days = [];
    let running = 0, segment = 0, blocked = 0;
    let previous = earlierAnchor;
    for (let day2 = openingDay; day2 <= lastDay; day2++) {
      blocked += knownBreaks.get(day2) ?? 0;
      const group = byDay2.get(day2) ?? [];
      running += group.reduce((sum, row) => sum + homeCents(row.amount), 0);
      const hasObservation = group.some((row) => observations.has(row.id));
      const bank = hasObservation ? reliableDayClosing(group, observations) : null;
      const date2 = dayAt(day2);
      const typedCents = typed && typedDay === day2 ? typed.cents : null;
      const conflict = hasObservation && bank === null || bank !== null && typedCents !== null && bank !== typedCents;
      if (conflict) uncertain.push({ accountId: id, date: date2 });
      if (blocked || conflict) {
        segment++;
        previous = void 0;
        if (typedCents === null || bank !== null && bank !== typedCents) {
          days.push({ offset: running, segment: -1 });
          continue;
        }
      }
      const balanceCents = blocked ? typedCents : bank ?? typedCents;
      const anchor = balanceCents === null ? void 0 : {
        balanceCents,
        offset: balanceCents - running,
        source: blocked || bank === null ? "typed" : "bank",
        sourceDay: date2,
        segment
      };
      if (anchor && previous && anchor.offset !== previous.offset) uncertain.push({ accountId: id, date: date2 });
      if (anchor) previous = anchor;
      days.push({ offset: running, segment, anchor });
    }
    const closings = new Array(days.length);
    const prior = [];
    previous = earlierAnchor;
    for (const day2 of days) {
      if (day2.anchor) previous = day2.anchor;
      prior.push(previous?.segment === day2.segment ? previous : void 0);
    }
    let next;
    for (let i2 = days.length - 1; i2 >= 0; i2--) {
      const day2 = days[i2];
      if (day2.anchor) next = day2.anchor;
      const after = next?.segment === day2.segment ? next : void 0;
      const before = prior[i2];
      const anchor = day2.anchor ?? (before && after && before.offset !== after.offset ? void 0 : before ?? after);
      closings[i2] = anchor ? { balanceCents: day2.offset + anchor.offset, source: anchor.source, sourceDay: anchor.sourceDay } : null;
    }
    return {
      id,
      byMonth,
      closingAt: (day2) => {
        const index = ordinal(day2);
        return index < openingDay ? null : closings[index - openingDay] ?? null;
      }
    };
  }
  function projectAccounts(bookings, ledger, months, timeline, today, reconciliation, transfersByMonth, home) {
    const byAccount = /* @__PURE__ */ new Map();
    const homeBookings = /* @__PURE__ */ new Map();
    for (const row of bookings) {
      if (!isHome(row.currency, home)) continue;
      if (!row.accountId) return {
        accounts: accountsError(today, { code: "missingAccountId", paymentId: row.id }),
        balanceByDay: {},
        openingBalance: null
      };
      const rows = byAccount.get(row.accountId) ?? [];
      rows.push(row);
      byAccount.set(row.accountId, rows);
      homeBookings.set(row.id, row);
    }
    const observations = /* @__PURE__ */ new Map();
    for (const row of ledger.balanceObservations ?? []) {
      const booking = homeBookings.get(row.paymentId);
      if (row.accountId !== booking?.accountId || row.day !== bookingDay(booking) || !Number.isSafeInteger(row.cents)) continue;
      const values = observations.get(row.paymentId) ?? [];
      values.push(row.cents);
      observations.set(row.paymentId, values);
    }
    const typed = new Map(ledger.accounts.map((account) => [account.id, account.typedBalance]));
    const balanceUncertainDays = [];
    const histories = [...byAccount].sort(([a], [b]) => a.localeCompare(b)).map(([id, rows]) => accountHistory(
      id,
      rows,
      observations,
      timeline.breaks.filter((gap2) => gap2.accountId === id),
      typed.get(id),
      today,
      balanceUncertainDays,
      home
    ));
    const balanceAt = (day2) => {
      const values = histories.map((account) => account.closingAt(day2));
      return values.length && values.every((closing2) => closing2 !== null) ? values.reduce((sum, closing2) => sum + closing2.balanceCents, 0) : null;
    };
    const point = (day2) => {
      const month = day2.slice(0, 7);
      const rows = histories.map((account) => ({
        accountId: account.id,
        changeCents: account.byMonth.get(month) ?? 0,
        ...account.closingAt(day2) ?? rowWithoutBalance
      }));
      return {
        asOf: day2,
        rows,
        accountCount: rows.length,
        knownCount: rows.filter((row) => row.balanceCents !== null).length,
        totalCents: balanceAt(day2)
      };
    };
    const balanceByDay = {};
    const from2 = months.length ? ordinal(`${months[0].key}-01`) : ordinal(today);
    const before = (day2) => balanceAt(dayAt(ordinal(day2) - 1));
    const openingBalance = months.length ? before(`${months[0].key}-01`) : null;
    const monthly = {};
    let changeSinceStartCents = 0;
    for (const month of timeline.months) {
      const end = month.asOf;
      const entry = reconciliation.get(month.key);
      changeSinceStartCents += entry.bookedChangeCents;
      monthly[month.key] = {
        ...point(end),
        ...entry,
        openingCents: before(`${month.key}-01`),
        changeSinceStartCents
      };
    }
    if (months.length) for (let day2 = from2; day2 <= ordinal(monthEnd(months.at(-1))); day2++) {
      const date2 = dayAt(day2);
      const balance = balanceAt(date2);
      balanceByDay[date2] = balance === null ? null : balance / 100;
    }
    const latest = point(today);
    const chartDays = [.../* @__PURE__ */ new Set([...timeline.months.map((month) => month.asOf), ...timeline.evidenceDays])].sort();
    const absolutePoints = chartDays.map((asOf) => ({ asOf, totalCents: balanceAt(asOf) }));
    let bookingIndex = 0, running = 0;
    const changePoints = chartDays.map((asOf) => {
      while (bookingIndex < bookings.length && bookingDay(bookings[bookingIndex]) <= asOf) {
        const row = bookings[bookingIndex++];
        if (isHome(row.currency, home)) running += homeCents(row.amount);
      }
      return { asOf, changeSinceStartCents: running };
    });
    const accounts2 = { latest, months: monthly, transfersByMonth, absolutePoints, changePoints };
    balanceUncertainDays.sort((a, b) => a.date.localeCompare(b.date) || (a.accountId ?? "").localeCompare(b.accountId ?? ""));
    return {
      accounts: accounts2,
      balanceByDay,
      openingBalance: openingBalance === null ? null : openingBalance / 100,
      ...balanceUncertainDays.length ? { balanceUncertainDays } : {}
    };
  }
  function reconciliationError(accounts2, months) {
    if (accounts2.error) return accounts2.error;
    for (const [key, row] of Object.entries(accounts2.months)) {
      const { income: income2, expense } = months[key] ?? { income: 0, expense: 0 };
      const result = homeCents(income2) - homeCents(expense);
      if (result !== row.resultCents || row.bookedChangeCents !== result + row.savingsAndInvestingCents + row.ownTransfersCents + row.paybackAdjustmentCents + row.receiptAndCashEntriesCents + row.coveredCashCents + row.paypalFoldingTimingCents) return { code: "reconciliationMismatch", monthKey: key };
    }
  }

  // src/engine/dashboard.ts
  function buildDashboard2(source) {
    const foreign = source.transactions.some((row) => row.uncountedCurrency !== void 0);
    const dashboard = buildDashboard(foreign ? {
      ...source,
      transactions: source.transactions.map((row) => row.uncountedCurrency === void 0 ? row : { ...row, amount: 0 })
    } : source, source.accounts !== void 0);
    if (!foreign && !source.accounts) return dashboard;
    const error = source.accounts && reconciliationError(source.accounts, dashboard.byMonth);
    const accounts2 = source.accounts && error && !source.accounts.error ? accountsError(source.accounts.latest.asOf, error) : source.accounts;
    return {
      ...dashboard,
      transactions: dashboard.transactions.map((row, i2) => {
        const { amount: amount2, uncountedCurrency, paypalTopUp } = source.transactions[i2];
        return {
          ...row,
          ...uncountedCurrency === void 0 ? {} : { amount: amount2, uncountedCurrency },
          ...paypalTopUp ? { paypalTopUp } : {}
        };
      }),
      ...accounts2 ? {
        accounts: accounts2,
        categoryChangedPaymentIds: source.categoryChangedPaymentIds,
        suspendedPaybacks: source.suspendedPaybacks,
        overview: { ...dashboard.overview, barMonthKeys: source.barMonthKeys }
      } : {}
    };
  }

  // src/engine/sorting/shop-identity.ts
  var genericSavings = /* @__PURE__ */ new Set([
    "bausparen",
    "bausparkasse",
    "bausparvertrag",
    "etf",
    "festgeld",
    "sparbuch",
    "sparkonto",
    "sparplan",
    "tagesgeld",
    "verm\xF6genswirksame leistungen",
    "wertpapierabrechnung",
    "wertpapierkauf"
  ]);
  var list = shops_de_default;
  var matcher2 = compileShopList({
    ...list,
    rules: list.rules.filter(([category, , direction, , identity]) => direction === "both" && category !== "own-transfers" || identity === "provider").map((block) => {
      const [category, , direction] = block;
      const names2 = byPriority(block);
      return [category, category === "savings-investing" ? names2.filter((name) => !genericSavings.has(name)) : names2, direction];
    })
  });
  var aliases = /* @__PURE__ */ new Map([
    ["apple", "apple"],
    ["apple com bill", "apple"],
    ["apple distribution international", "apple"],
    ["apple music", "apple"],
    ["apple services", "apple"],
    ["apple store", "apple"],
    ["apple tv", "apple"],
    ["kleiderkreisel", "vinted"]
  ]);
  var LEGAL_FORMS = "ug haftungsbeschraenkt|gmbh (?:und )?co kg|pte ltd|sp z o o|s a r l|s r l|s p a|s l|s a|b v|n v|e v|e k|uab|aps|ltd|limited|sas|sarl|ab|as|oy|inc|llc|corp|plc|pty|ohg|mbh|ug|ggmbh|kgaa|aktiengesellschaft|gmbh|ag|se|kg";
  var legalSuffix = new RegExp(`(?:^| )(?:${LEGAL_FORMS})$`, "u");
  function cleaned(key) {
    let text2 = shopWords(key.replace(/['’‘`´]/gu, " ")).filter((word) => word !== "&" && word !== "+").join(" ").replace(/\bsagt danke\b|\bdankt\b/gu, " ").replace(/\s+/gu, " ").trim();
    let previous;
    do {
      previous = text2;
      text2 = text2.replace(legalSuffix, "").trim();
    } while (text2 !== previous);
    return text2;
  }
  var SERVICE_COMPANY = (() => {
    const names2 = serviceAlternatives(SERVICE_FULL_NAMES), words2 = `${LEGAL_FORMS}|${serviceAlternatives(SERVICE_COMPANY_WORDS)}`;
    return new RegExp(`^(?:(?:${words2}) )*(?:${names2})(?: (?:${names2}|${words2}))*$`, "u");
  })();
  function namesOnlyAService(text2) {
    const name = text2.split(" ").filter((word) => /\p{L}/u.test(word)).join(" ");
    return SERVICE_NAMES.has(name) || SERVICE_COMPANY.test(name);
  }
  var STARTS_WITH_SERVICE = new RegExp(`^(?:${serviceAlternatives(SERVICE_NAMES)}) `, "u");
  function afterService(key) {
    const text2 = key.trim().toLowerCase(), separator = text2.search(/[*_]/u);
    return separator > 0 && namesOnlyAService(cleaned(text2.slice(0, separator))) ? text2.slice(separator + 1).trim() : null;
  }
  function serviceOnly(key) {
    const text2 = cleaned(key);
    if (!text2) return false;
    if (namesOnlyAService(text2)) return true;
    const rest = afterService(key);
    if (rest === null) return false;
    const seller = cleaned(rest);
    return !/\p{L}/u.test(rest) || !seller || namesOnlyAService(seller);
  }
  function serviceOnlyKeys(keys) {
    return keys.map(serviceOnly);
  }
  function descriptorHead(key) {
    const star = key.indexOf("*");
    if (star < 0) return null;
    const head = cleaned(key.slice(0, star));
    return head && cleaned(key.slice(star + 1)) ? head : null;
  }
  var SELLER_PLATFORM_HEAD = new RegExp(`^(?:${[
    "2co(?: com)?|2checkout(?: com)?|verifone",
    // 2Checkout and Verifone, the same ("2CO.COM*<seller>")
    "amzn(?: mktp)?(?: [a-z]{2})?|amazon(?: mktp| marketplace)?(?: co)?(?: [a-z]{2,3})?",
    // Amazon ("AMZN Mktp DE*<order>")
    "apple(?: com)?|apl|itunes(?: com)?",
    // App Store: other developers' apps ("APL*ITUNES.COM")
    "dri|digital ?river",
    // Digital River, the same ("DRI*<seller>")
    "ebay(?: o)?",
    // eBay: other sellers' goods ("EBAY O*<order>")
    "fs|fsprg|fastspring",
    // FastSpring, the same ("FS *<seller>", "FSPRG*<seller>")
    "google",
    // Google Play: other developers' apps and games ("GOOGLE *<app>")
    "microsoft|msft",
    // Microsoft Store and Xbox: other makers' apps and games ("MICROSOFT*STORE")
    "paddle(?: net| com)?",
    // Paddle, merchant of record for software makers ("PADDLE.NET* <seller>")
    "xsolla"
    // Xsolla: other publishers' games ("XSOLLA *<game>")
  ].join("|")})$`, "u");
  function knownShop(key, text2) {
    const alias = aliases.get(text2);
    if (alias) return alias;
    const found = matcher2.find({ counterparty: key }) ?? matcher2.find({ counterparty: text2 });
    return found ? aliases.get(found.name) ?? found.name : null;
  }
  function longer(a, b) {
    return a.length > b.length || a.length === b.length && a < b ? a : b;
  }
  var node = () => ({ children: /* @__PURE__ */ new Map(), best: "", lastWord: "" });
  function shopIdentities(keys) {
    const identities = /* @__PURE__ */ new Map();
    const forms = /* @__PURE__ */ new Map(), known = /* @__PURE__ */ new Map();
    const plain2 = /* @__PURE__ */ new Set(), descriptors = [];
    const services = [];
    for (const key of new Set(keys)) {
      const text2 = cleaned(key);
      if (!text2) {
        identities.set(key, "");
        continue;
      }
      if (serviceOnly(key)) {
        identities.set(key, text2);
        continue;
      }
      const rest = afterService(key);
      if (rest !== null) {
        const seller = cleaned(rest);
        services.push({ key, name: text2, seller, shop: knownShop(rest, seller) });
        continue;
      }
      forms.set(key, text2);
      remember(known, text2, knownShop(key, text2));
      const head = descriptorHead(key);
      if (head === null) plain2.add(text2);
      else if (head !== text2 && !SELLER_PLATFORM_HEAD.test(head)) descriptors.push([text2, head]);
    }
    const names2 = [...new Set(forms.values())].sort();
    const plainIdentities = joinDescriptors(nameIdentities(names2, known), descriptors, plain2);
    for (const [key, text2] of forms) identities.set(key, plainIdentities.get(text2));
    for (const [key, identity] of serviceDescriptors(services, names2, known, plainIdentities)) identities.set(key, identity);
    return keys.map((key) => identities.get(key));
  }
  function remember(known, name, shop) {
    if (shop && (!known.has(name) || shop < known.get(name))) known.set(name, shop);
  }
  function serviceDescriptors(services, plainNames, plainKnown, plainIdentities) {
    const result = /* @__PURE__ */ new Map();
    if (!services.length) return result;
    const sellerShops = /* @__PURE__ */ new Map();
    for (const { seller, shop } of services) remember(sellerShops, seller, shop);
    const known = new Map(plainKnown);
    for (const [seller, shop] of sellerShops) remember(known, seller, shop);
    const combined = nameIdentities([.../* @__PURE__ */ new Set([...plainNames, ...sellerShops.keys(), ...services.map((s) => s.seller)])].sort(), known);
    const plainOf = /* @__PURE__ */ new Map();
    for (const name of plainNames) {
      const group = combined.get(name).identity;
      plainOf.set(group, (plainOf.get(group) ?? /* @__PURE__ */ new Set()).add(plainIdentities.get(name)));
    }
    const apart = [];
    for (const service of services) {
      if (service.shop) {
        apart.push(service);
        continue;
      }
      const exact = plainIdentities.get(service.seller), found = plainOf.get(combined.get(service.seller).identity);
      if (exact !== void 0) result.set(service.key, exact);
      else if (found?.size === 1) result.set(service.key, [...found][0]);
      else apart.push(service);
    }
    const sellers = nameIdentities([...new Set(apart.map((s) => s.seller))].sort(), sellerShops);
    const groups2 = /* @__PURE__ */ new Map();
    for (const service of apart) {
      const group = sellers.get(service.seller).identity;
      groups2.set(group, [...groups2.get(group) ?? [], service]);
    }
    for (const [group, members2] of groups2) {
      const identity = sellers.get(members2[0].seller).shop ? group : members2.map((m) => m.name).reduce(fewerWords);
      for (const { key } of members2) result.set(key, identity);
    }
    return result;
  }
  function fewerWords(a, b) {
    const aWords = a.split(" ").length, bWords = b.split(" ").length;
    return aWords < bWords || aWords === bWords && a < b ? a : b;
  }
  function nameIdentities(names2, known) {
    const parent = new Map(names2.map((name) => [name, name]));
    const anchors = new Map(known);
    const root = (name) => {
      let current = name;
      while (parent.get(current) !== current) current = parent.get(current);
      while (name !== current) {
        const next = parent.get(name);
        parent.set(name, current);
        name = next;
      }
      return current;
    };
    const join = (a, b) => {
      const left = root(a), right = root(b);
      if (left === right) return;
      const leftShop = anchors.get(left), rightShop = anchors.get(right);
      if (leftShop && rightShop && leftShop !== rightShop) return;
      parent.set(right, left);
      anchors.delete(right);
      if (rightShop) anchors.set(left, rightShop);
    };
    const permutations = /* @__PURE__ */ new Map(), endpoints = /* @__PURE__ */ new Map();
    for (const name of names2) {
      const words2 = name.split(" ");
      if (words2.length < 2 || words2.length > 4 || /\p{N}/u.test(name)) continue;
      for (const [index, signature] of [
        [permutations, [...words2].sort().join(" ")],
        [endpoints, `${words2[0]} ${words2.at(-1)}`]
      ]) {
        if (index === endpoints && STARTS_WITH_SERVICE.test(name)) continue;
        const previous = index.get(signature);
        if (previous) join(name, previous);
        else index.set(signature, name);
      }
    }
    const trie = node(), ends = /* @__PURE__ */ new Map();
    for (const name of names2) {
      let current = trie, position = 0;
      const lastSpace = name.lastIndexOf(" ");
      for (const letter of name) {
        let child = current.children.get(letter);
        if (!child) {
          child = node();
          current.children.set(letter, child);
        }
        current = child;
        position += letter.length;
        current.best = longer(current.best, name);
        if (position > lastSpace) current.lastWord = longer(current.lastWord, name);
      }
      ends.set(name, current);
    }
    const representatives = /* @__PURE__ */ new Map(), extensions = /* @__PURE__ */ new Map();
    for (const name of names2) {
      const group = root(name), previous = representatives.get(group);
      if (!previous || name.split(" ").length < previous.split(" ").length || name.split(" ").length === previous.split(" ").length && name < previous) representatives.set(group, name);
      if (anchors.has(group) || name.length < 12) continue;
      const end = ends.get(name);
      const target = longer(end.children.get(" ")?.best ?? "", end.lastWord);
      if (target.length <= name.length || root(target) === group) continue;
      extensions.set(group, longer(extensions.get(group) ?? "", target));
    }
    const identities = /* @__PURE__ */ new Map();
    for (const name of names2) {
      let group = root(name);
      const path = [], positions = /* @__PURE__ */ new Map();
      let identity;
      while (true) {
        const saved = identities.get(group);
        if (saved !== void 0) {
          identity = saved;
          break;
        }
        const repeated = positions.get(group);
        if (repeated !== void 0) {
          identity = { identity: path.slice(repeated).map((item) => representatives.get(item)).sort()[0], shop: false };
          break;
        }
        positions.set(group, path.length);
        path.push(group);
        const representative = representatives.get(group);
        const shop = anchors.get(group);
        if (shop) {
          identity = { identity: shop, shop: true };
          break;
        }
        const target = extensions.get(group);
        if (!target) {
          identity = { identity: representative, shop: false };
          break;
        }
        group = root(target);
      }
      for (const item of path) identities.set(item, identity);
    }
    return new Map(names2.map((name) => [name, identities.get(root(name))]));
  }
  function joinDescriptors(base, descriptors, plain2) {
    const heads = /* @__PURE__ */ new Map();
    for (const [name, head] of descriptors) {
      if (plain2.has(head) && !base.get(name).shop) heads.set(name, longer(heads.get(name) ?? "", head));
    }
    const identities = /* @__PURE__ */ new Map();
    const follow = (name) => {
      const path = /* @__PURE__ */ new Set();
      let current = name;
      while (!identities.has(current) && heads.has(current) && !path.has(current)) {
        path.add(current);
        current = heads.get(current);
      }
      const identity = identities.get(current) ?? base.get(current).identity;
      for (const item of path) identities.set(item, identity);
      return identity;
    };
    for (const [name, { identity }] of base) identities.set(name, heads.has(name) ? follow(name) : identity);
    return identities;
  }

  // src/engine/sorting/transfers.ts
  var OWN_TRANSFERS = "own-transfers";
  var TRANSFER_DAYS = 3;
  var PAYPAL_NAME = /^paypal(?:$|[\s(*.,])/iu;
  var PAYPAL_IN_TEXT = /(?:^|[^\p{L}\p{N}])paypal\s*(?:\(\s*europe|europe\b|\*)/iu;
  var MONZO_COLUMNS = [
    "Transaction ID",
    "Date",
    "Time",
    "Type",
    "Name",
    "Emoji",
    "Category",
    "Amount",
    "Currency",
    "Local amount",
    "Local currency",
    "Notes and #tags",
    "Address",
    "Receipt",
    "Description",
    "Category split",
    "Money Out",
    "Money In"
  ];
  function isPotTransfer(payment) {
    const raw = payment.raw;
    if (!inEnglishScope(payment) || typeof raw !== "object" || raw === null || Array.isArray(raw)) return false;
    const names2 = Object.keys(raw);
    return names2.length === MONZO_COLUMNS.length && MONZO_COLUMNS.every((name) => names2.includes(name)) && raw.Type === "Pot transfer";
  }
  function isPaypalBankLine(payment) {
    if (payment.source === "paypal" || isPotTransfer(payment)) return false;
    const who = (payment.counterparty?.trim() || payment.description || payment.bookingText || "").trim();
    if (PAYPAL_NAME.test(who)) return true;
    return [payment.counterparty, payment.description, payment.bookingText].some((text2) => typeof text2 === "string" && PAYPAL_IN_TEXT.test(text2));
  }
  var dayOf2 = (payment) => {
    const date2 = parseDay(payment.date);
    return date2 ? dayNumber(date2) : NaN;
  };
  function paypalCoverage(payments, days, phone) {
    if (phone) {
      const cutoff = dayOf2({ date: phone.today });
      const included = phone.importSpans.flatMap((span) => {
        if (!span.isIncluded || span.source !== "paypal") return [];
        const start2 = dayOf2({ date: span.firstDay }), end2 = dayOf2({ date: span.lastDay });
        return start2 <= end2 && start2 <= cutoff ? [{ start: start2 - TRANSFER_DAYS, end: Math.min(end2, cutoff) + TRANSFER_DAYS }] : [];
      });
      return (day2) => day2 <= cutoff && included.some(({ start: start2, end: end2 }) => day2 >= start2 && day2 <= end2);
    }
    let start = Infinity, end = -Infinity;
    payments.forEach((p, index) => {
      if (p.source === "paypal" && Number.isFinite(days[index])) {
        start = Math.min(start, days[index]);
        end = Math.max(end, days[index]);
      }
    });
    return (day2) => day2 >= start - TRANSFER_DAYS && day2 <= end + TRANSFER_DAYS;
  }
  var coveredPaypalBankLine = (payment, covered) => covered && isPaypalBankLine(payment);
  function paypalTopUps(payments, phoneCoverage) {
    const days = payments.map(dayOf2);
    const covered = paypalCoverage(payments, days, phoneCoverage);
    return payments.map((p, index) => typeof p.amount === "number" && p.amount < 0 && coveredPaypalBankLine(p, covered(days[index])));
  }
  function isPaypalFundingRow(payment) {
    return payment.source === "paypal" && isPaypalBankFunding({ description: payment.description ?? "", raw: payment.raw });
  }
  function isPaypalWithdrawalRow(payment) {
    return payment.source === "paypal" && isPaypalBankWithdrawal({ description: payment.description ?? "", raw: payment.raw });
  }
  var OWN_TRANSFER_WORDS = /(?<![\p{L}\p{N}])(?:umbuchung|(?:eigen|konto)?(?:übertrag|uebertrag)|eigene[ns]?\s+konto|own\s+account)(?![\p{L}\p{N}])/iu;
  function saysOwnTransfer(payment) {
    return [payment.counterparty, payment.description, payment.bookingText].some((text2) => typeof text2 === "string" && OWN_TRANSFER_WORDS.test(text2.normalize("NFC")));
  }
  var ibanKey = (value) => (value ?? "").replace(/\s/g, "").toUpperCase();
  var IBAN_SHAPE = /^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$/;
  function ownIban(payment) {
    const given = ibanKey(payment.accountIban);
    if (given) return given;
    const account = ibanKey(payment.account);
    return IBAN_SHAPE.test(account) ? account : "";
  }
  function ownTransfers(payments, phoneCoverage) {
    const result = payments.map(() => null);
    const accountsByIban = /* @__PURE__ */ new Map();
    const days = payments.map(dayOf2);
    payments.forEach((p) => {
      if (p.account) {
        const iban = ownIban(p);
        if (iban) {
          const accounts2 = accountsByIban.get(iban) ?? /* @__PURE__ */ new Set();
          accounts2.add(p.account);
          accountsByIban.set(iban, accounts2);
        }
      }
    });
    const covered = paypalCoverage(payments, days, phoneCoverage);
    const conversions = paypalConversionRows(
      payments.filter((p) => !isPaypalBankFunding({ description: p.description ?? "", raw: p.raw })),
      phoneCoverage ? (p) => p.account ?? "" : void 0
    );
    payments.forEach((p, i2) => {
      const bankLine = coveredPaypalBankLine(p, covered(days[i2]));
      if (isPaypalFundingRow(p) || isPaypalWithdrawalRow(p) || bankLine) result[i2] = { rule: "paypal" };
      if (conversions.has(p)) result[i2] = { rule: "paypal-conversion" };
    });
    const groups2 = /* @__PURE__ */ new Map();
    payments.forEach((p, index) => {
      if (result[index]?.rule === "paypal-conversion" || isPaypalWithdrawalRow(p)) return;
      const day2 = days[index];
      const amount2 = p.amount;
      if (!p.account || !Number.isFinite(day2) || typeof amount2 !== "number" || !Number.isFinite(amount2)) return;
      const other = ibanKey(p.counterpartyIban);
      const cents7 = Math.round(Math.abs(amount2) * 100);
      if (cents7 === 0) return;
      const group = groups2.get(cents7) ?? { out: [], in: [] };
      (amount2 < 0 ? group.out : group.in).push({
        index,
        account: p.account,
        day: day2,
        currency: p.currency || null,
        iban: ownIban(p),
        other: accountsByIban.get(other)?.has(p.account) ? "" : other,
        says: saysOwnTransfer(p)
      });
      groups2.set(cents7, group);
    });
    const paypalAccounts = new Set(phoneCoverage?.importSpans.filter((span) => span.source === "paypal").map((span) => span.accountId));
    const uncoveredBankDebits = new Set(phoneCoverage ? payments.flatMap((p, index) => (p.amount ?? 0) < 0 && !covered(days[index]) && isPaypalBankLine(p) ? [index] : []) : []);
    const candidates = [];
    for (const { out, in: incoming } of groups2.values()) {
      for (const o of out) {
        for (const i2 of incoming) {
          const distance2 = Math.abs(o.day - i2.day);
          if (distance2 > TRANSFER_DAYS || o.account === i2.account) continue;
          if (!sameCurrency(o.currency, i2.currency)) continue;
          if (uncoveredBankDebits.has(o.index) && (payments[i2.index].source === "paypal" || paypalAccounts.has(i2.account))) continue;
          const outNamesIn = o.other !== "" && o.other === i2.iban;
          const inNamesOut = i2.other !== "" && i2.other === o.iban;
          if (!outNamesIn && !inNamesOut && !(o.says && i2.says)) continue;
          const rank = outNamesIn && inNamesOut ? 0 : 1;
          candidates.push({ a: Math.min(o.index, i2.index), b: Math.max(o.index, i2.index), distance: distance2, rank });
        }
      }
    }
    candidates.sort((x2, y) => x2.rank - y.rank || x2.distance - y.distance || x2.a - y.a || x2.b - y.b);
    const paired = /* @__PURE__ */ new Set();
    for (const { a, b } of candidates) {
      if (paired.has(a) || paired.has(b)) continue;
      paired.add(a).add(b);
      result[a] = { rule: "accounts", pairedWith: b };
      result[b] = { rule: "accounts", pairedWith: a };
    }
    if (accountsByIban.size) payments.forEach((p, index) => {
      const amount2 = p.amount;
      if (result[index] || !p.account || !p.counterpartyIban || typeof amount2 !== "number" || !Number.isFinite(amount2) || amount2 <= 0) return;
      const accounts2 = accountsByIban.get(ibanKey(p.counterpartyIban));
      if (accounts2 && !accounts2.has(p.account)) result[index] = { rule: "account-iban" };
    });
    return result;
  }

  // src/engine/sorting/local-places-packed.ts
  var PLACES_MAGIC = 1347179073;
  var PLACES_VERSION = 1;
  var PLACES_HEADER_BYTES = 128;
  var NO_LOCAL_CATEGORY = 65535;
  var fail2 = (reason) => {
    throw new Error(`Invalid packed local places: ${reason}`);
  };
  var aligned = (size) => Math.ceil(size / 4) * 4;
  function placesChecksum(bytes) {
    let hash = 2166136261;
    for (let i2 = 0; i2 < bytes.length; i2++) hash = Math.imul(hash ^ (i2 >= 88 && i2 < 92 ? 0 : bytes[i2]), 16777619);
    return hash >>> 0;
  }
  function localUtf8(text2) {
    const bytes = [];
    for (const char of text2) {
      let cp = char.codePointAt(0);
      if (cp >= 55296 && cp <= 57343) cp = 65533;
      if (cp < 128) bytes.push(cp);
      else if (cp < 2048) bytes.push(192 | cp >> 6, 128 | cp & 63);
      else if (cp < 65536) bytes.push(224 | cp >> 12, 128 | cp >> 6 & 63, 128 | cp & 63);
      else bytes.push(240 | cp >> 18, 128 | cp >> 12 & 63, 128 | cp >> 6 & 63, 128 | cp & 63);
    }
    return new Uint8Array(bytes);
  }
  function textAt(bytes, offsets, row) {
    let text2 = "";
    for (let i2 = offsets[row]; i2 < offsets[row + 1]; ) {
      const b = bytes[i2++];
      let cp = b;
      if (b >= 192) {
        const need = b < 224 ? 1 : b < 240 ? 2 : 3;
        cp = b & (need === 1 ? 31 : need === 2 ? 15 : 7);
        for (let n = 0; n < need; n++) cp = cp << 6 | bytes[i2++] & 63;
      }
      text2 += String.fromCodePoint(cp);
    }
    return text2;
  }
  function compare3(bytes, start, end, other, from2 = 0, to = other.length) {
    while (start < end && from2 < to) {
      const difference = bytes[start++] - other[from2++];
      if (difference) return difference;
    }
    return end - start - (to - from2);
  }
  function checkStrings(bytes, offsets, sorted) {
    if (offsets[0] !== 0 || offsets[offsets.length - 1] !== bytes.length) fail2("string offsets");
    for (let row = 0; row + 1 < offsets.length; row++) {
      const start = offsets[row], end = offsets[row + 1];
      if (end < start || end > bytes.length || sorted && end === start) fail2("string range");
      if (sorted && row && compare3(bytes, offsets[row - 1], start, bytes, start, end) >= 0) fail2("name ordering");
      for (let i2 = start; i2 < end; ) {
        const b = bytes[i2++];
        if (b < 128) continue;
        const need = b >= 194 && b <= 223 ? 1 : b >= 224 && b <= 239 ? 2 : b >= 240 && b <= 244 ? 3 : 0;
        if (!need || i2 + need > end) fail2("UTF-8");
        let cp = b & (need === 1 ? 31 : need === 2 ? 15 : 7);
        for (let n = 0; n < need; n++) {
          const next = bytes[i2++];
          if ((next & 192) !== 128) fail2("UTF-8");
          cp = cp << 6 | next & 63;
        }
        if (cp < (need === 1 ? 128 : need === 2 ? 2048 : 65536) || cp > 1114111 || cp >= 55296 && cp <= 57343) fail2("UTF-8");
      }
    }
  }
  var PackedLocalPlaces = class {
    constructor(input) {
      __publicField(this, "bytes");
      __publicField(this, "header");
      __publicField(this, "nameOffsets");
      __publicField(this, "names");
      __publicField(this, "nationalCategories");
      __publicField(this, "matchOffsets");
      __publicField(this, "matchTowns");
      __publicField(this, "matchCategories");
      __publicField(this, "townOffsets");
      __publicField(this, "towns");
      __publicField(this, "categoryOffsets");
      __publicField(this, "categories");
      __publicField(this, "metadataOffsets");
      __publicField(this, "metadata");
      this.bytes = ArrayBuffer.isView(input) ? new Uint8Array(input.buffer, input.byteOffset, input.byteLength) : new Uint8Array(input);
      const bytes = this.bytes, base = bytes.byteOffset, buffer = bytes.buffer;
      if (base % 4) fail2("buffer byteOffset must be aligned to 4 bytes");
      if (bytes.length < PLACES_HEADER_BYTES) fail2("truncated header");
      if (new Uint8Array(new Uint32Array([16909060]).buffer)[0] !== 4) fail2("little-endian host required");
      const h = this.header = new Uint32Array(buffer, base, PLACES_HEADER_BYTES / 4);
      if (h[0] !== PLACES_MAGIC) fail2("magic");
      if (h[1] !== PLACES_VERSION) fail2(`unsupported version ${h[1]}`);
      if (h[2] !== 16909060 || h[8] !== PLACES_HEADER_BYTES || h[3] !== bytes.length) fail2("header or file length");
      if (h[6] >= NO_LOCAL_CATEGORY || Array.from(h.subarray(23)).some(Boolean)) fail2("header counts or reserved words");
      if (placesChecksum(bytes) !== h[22]) fail2("checksum");
      let next = PLACES_HEADER_BYTES;
      const numeric = (word, count, width) => {
        if (h[word] !== next || next + count * width > bytes.length) fail2("section bounds or alignment");
        const start = next;
        next += aligned(count * width);
        for (let i2 = start + count * width; i2 < next; i2++) if (bytes[i2]) fail2("section padding");
        return base + start;
      };
      const blob = (word, offsets) => {
        const size = offsets[offsets.length - 1];
        const start = numeric(word, size, 1);
        return new Uint8Array(buffer, start, size);
      };
      this.nameOffsets = new Uint32Array(buffer, numeric(9, h[4] + 1, 4), h[4] + 1);
      this.names = blob(10, this.nameOffsets);
      this.nationalCategories = new Uint16Array(buffer, numeric(11, h[4], 2), h[4]);
      this.matchOffsets = new Uint32Array(buffer, numeric(12, h[4] + 1, 4), h[4] + 1);
      this.matchTowns = new Uint32Array(buffer, numeric(13, h[7], 4), h[7]);
      this.matchCategories = new Uint16Array(buffer, numeric(14, h[7], 2), h[7]);
      this.townOffsets = new Uint32Array(buffer, numeric(15, h[5] + 1, 4), h[5] + 1);
      this.towns = blob(16, this.townOffsets);
      this.categoryOffsets = new Uint32Array(buffer, numeric(17, h[6] + 1, 4), h[6] + 1);
      this.categories = blob(18, this.categoryOffsets);
      this.metadataOffsets = new Uint32Array(buffer, numeric(19, 4, 4), 4);
      this.metadata = blob(20, this.metadataOffsets);
      if (next !== bytes.length || h[21] !== next) fail2("end offset");
      checkStrings(this.names, this.nameOffsets, true);
      checkStrings(this.towns, this.townOffsets, false);
      checkStrings(this.categories, this.categoryOffsets, false);
      checkStrings(this.metadata, this.metadataOffsets, false);
      if (this.matchOffsets[0] !== 0 || this.matchOffsets[h[4]] !== h[7]) fail2("match offsets");
      for (let row = 0; row < h[4]; row++) {
        const category = this.nationalCategories[row];
        if (category !== NO_LOCAL_CATEGORY && category >= h[6]) fail2("national category code");
        const start = this.matchOffsets[row], end = this.matchOffsets[row + 1];
        if (end < start || end > h[7]) fail2("match range");
        for (let i2 = start; i2 < end; i2++) {
          if (this.matchTowns[i2] >= h[5] || this.matchCategories[i2] >= h[6]) fail2("town/category code");
          if (i2 > start && (this.matchTowns[i2] < this.matchTowns[i2 - 1] || this.matchTowns[i2] === this.matchTowns[i2 - 1] && this.matchCategories[i2] < this.matchCategories[i2 - 1])) fail2("town match ordering");
        }
      }
    }
    get version() {
      return 1;
    }
    get dataDate() {
      return textAt(this.metadata, this.metadataOffsets, 0);
    }
    get attribution() {
      return textAt(this.metadata, this.metadataOffsets, 1);
    }
    get source() {
      return textAt(this.metadata, this.metadataOffsets, 2);
    }
    rowFor(name) {
      const query = localUtf8(name);
      let low = 0, high = this.nationalCategories.length;
      while (low < high) {
        const middle = low + high >>> 1;
        if (compare3(this.names, this.nameOffsets[middle], this.nameOffsets[middle + 1], query) < 0) low = middle + 1;
        else high = middle;
      }
      return low < this.nationalCategories.length && compare3(this.names, this.nameOffsets[low], this.nameOffsets[low + 1], query) === 0 ? low : -1;
    }
    town(code) {
      return textAt(this.towns, this.townOffsets, code);
    }
    category(code) {
      return textAt(this.categories, this.categoryOffsets, code);
    }
  };

  // src/engine/sorting/local-places.ts
  var packedIndexes = /* @__PURE__ */ new WeakMap();
  var installed;
  function indexLocalPlaces(data) {
    if (data instanceof PackedLocalPlaces || "rows" in data) return data;
    let index = packedIndexes.get(data);
    if (!index) {
      index = new PackedLocalPlaces(data);
      packedIndexes.set(data, index);
    }
    return index;
  }
  function setLocalPlaces(data) {
    const next = data === null ? void 0 : indexLocalPlaces(data);
    installed = next;
  }
  function resolveLocalPlaces(option) {
    return option === true ? installed : option ? indexLocalPlaces(option) : void 0;
  }
  var localName = (text2) => shopWords(text2).join(" ");
  var ordinary = new Set(`adyen am an apotheke auf auszahlung baeckerei bahnhof beauty becker bei beim beleg berlin blumen cafe
  central daheim dank danke das dauerauftrag dem den der des deutschland die ein eine einkauf erde
  erstattung express familie fashion feuer filiale fischer freiheit freunde friseur fuer gehalt germany
  glueck gluecklich gutschrift hamburg heimat himmel hoffmann hotel im in international karte kartenzahlung
  klarna klein koch koeln kosmetik lastschrift leben leipzig liebe lieblingsplatz lieblingsstueck lohn luft
  markt meyer miete mit mitte mond mueller muenchen muller nexi oder ohne optik park parkplatz paypal
  pension post praxis privat raum rechnung restaurant richter royal rueckzahlung schaefer schmidt schneider
  schulz service services shopping sonne sparkasse stern stripe sumup supermarkt tankstelle terminal
  ueberweisung umbuchung und unterhalt verkauf vielen volksbank vom von wagner wasser weber wolf worldline
  zahlung zeit zentral zettle zuhause zum zur`.split(/\s+/u));
  var phrases2 = /* @__PURE__ */ new Set(["am bahnhof", "am markt", "am park", "vielen dank", "zum stern", "zur post", "zur sonne"]);
  function safeLocalName(name) {
    const words2 = name.split(" ");
    const letters = name.replace(/[^\p{L}]/gu, "").length;
    return name === localName(name) && letters >= 8 && name.length <= 100 && !phrases2.has(name) && !(words2.length === 1 && ordinary.has(name)) && words2.some((word) => word.length >= 3 && !ordinary.has(word)) && !/\b(?:iban|eref|mref|gmbh|inhaber|doktor|dr)\b/u.test(name);
  }
  function rowFor(data, name) {
    let low = 0, high = data.rows.length;
    while (low < high) {
      const middle = low + high >>> 1;
      if (data.rows[middle][0] < name) low = middle + 1;
      else high = middle;
    }
    return data.rows[low]?.[0] === name ? data.rows[low] : void 0;
  }
  function findLocalPlace(payment, input) {
    const data = indexLocalPlaces(input);
    if (data.version !== 1 || !(typeof payment.amount === "number" && Number.isFinite(payment.amount) && payment.amount < 0)) return null;
    const raw = payeeText(payment);
    const card = cardMerchant(raw);
    if (card && !/^deu\b/u.test(raw.slice(card.merchant.length).trim())) return null;
    const clean2 = (text2) => localName(text2.toLowerCase().replace(BOOKING_TYPE, "").replace(SHOP_PROCESSOR_PREFIX, "").split(/\b(?:eref|mref|cred|iban|bic|mandatsreferenz|glaeubiger-id|gläubiger-id)\s*[:+]/iu)[0]);
    const head = clean2(card?.merchant ?? raw);
    const details = clean2(payment.description ?? payment.bookingText ?? "");
    const explicitTown = card ? localName(card.town) : "";
    const found = [];
    const consider2 = (name, tail) => {
      if (!safeLocalName(name)) return;
      const packed = data instanceof PackedLocalPlaces ? data : void 0;
      const row = packed ? void 0 : rowFor(data, name);
      const index = packed ? packed.rowFor(name) : -1;
      if (packed ? index < 0 : !row) return;
      const located = (text2, town) => {
        const country = / (?:de|deu)$/u.test(text2);
        return townMatches(text2.replace(/ (?:de|deu)$/u, ""), town, country);
      };
      const location = (town) => !tail && townMatches(explicitTown, town, true) || located(tail, town) || !tail && details.startsWith(`${name} `) && located(details.slice(name.length + 1), town);
      const categories = /* @__PURE__ */ new Set();
      if (packed) {
        for (let i2 = packed.matchOffsets[index]; i2 < packed.matchOffsets[index + 1]; i2++) {
          if (location(packed.town(packed.matchTowns[i2]))) categories.add(packed.matchCategories[i2]);
        }
      } else {
        const json = data;
        for (let i2 = 0; i2 < row[2].length; i2 += 2) if (location(json.towns[row[2][i2]])) categories.add(row[2][i2 + 1]);
      }
      if (categories.size > 1) {
        found.push({ categoryId: "", name, town: true });
        return;
      }
      const national = packed ? packed.nationalCategories[index] : row[1];
      const category = categories.size ? [...categories][0] : tail ? -1 : national;
      const categoryId = category < 0 || category === NO_LOCAL_CATEGORY ? void 0 : packed ? packed.category(category) : data.categories[category];
      if (categoryId) found.push({ categoryId, name, town: categories.size === 1 });
    };
    consider2(head, "");
    const words2 = head.split(" ");
    for (let cut = 1; cut < words2.length; cut++) consider2(words2.slice(0, cut).join(" "), words2.slice(cut).join(" "));
    const specific = found.some((match) => match.town) ? found.filter((match) => match.town) : found;
    return specific.length && new Set(specific.map((match) => match.categoryId)).size === 1 && specific[0].categoryId ? specific[0] : null;
  }

  // src/engine/sorting/trade-republic.ts
  var requiredColumns = [...TRADE_REPUBLIC_MATCH, "asset_class", "symbol"];
  function tradeRepublicRow(raw) {
    if (!raw || typeof raw !== "object") return void 0;
    const cells = raw;
    if (!requiredColumns.every((column) => Object.hasOwn(cells, column) && typeof cells[column] === "string")) return void 0;
    if (!cells.category) return void 0;
    if (Object.hasOwn(cells, "mcc_code") && typeof cells.mcc_code !== "string") return void 0;
    return cells;
  }
  var salesAndPurchases = /* @__PURE__ */ new Set(["FINAL_MATURITY", "PRIVATE_MARKET_BUY", "PRIVATE_MARKET_SELL", "TILG"]);
  var fees = /* @__PURE__ */ new Set(["CARD_ORDERING_FEE", "FEE"]);
  var income = /* @__PURE__ */ new Set(["DISTRIBUTION", "DIVIDEND", "DIVIDEND_EQUIVALENT_PAYMENT", "INTEREST_PAYMENT"]);
  var cards = /* @__PURE__ */ new Set([
    "CARD_TRANSACTION",
    "CARD_TRANSACTION_INTERNATIONAL",
    "CARD_TRANSACTION_REFUND",
    "CARD_TRANSACTION_REFUND_REVERSAL"
  ]);
  var transfers = /* @__PURE__ */ new Set([
    "CUSTOMER_INBOUND",
    "CUSTOMER_INPAYMENT",
    "CUSTOMER_INPAYMENT_REVERSAL",
    "CUSTOMER_OUTBOUND_REQUEST",
    "GENERAL_INBOUND",
    "MANUAL_CASH_TRANSFER",
    "TRANSFER_DIRECT_DEBIT_INBOUND",
    "TRANSFER_IN",
    "TRANSFER_INBOUND",
    "TRANSFER_INSTANT_INBOUND",
    "TRANSFER_INSTANT_OUTBOUND",
    "TRANSFER_OUT",
    "TRANSFER_OUTBOUND",
    "VIBAN_TRANSFER_INBOUND",
    "VIBAN_TRANSFER_OUTBOUND"
  ]);
  function tradeRepublicCategory(row) {
    if (!row) return void 0;
    const { type } = row;
    if (row.category === "TRADING") return type === "BUY" || type === "SELL" ? "savings-investing" : null;
    if (row.category !== "CASH") return null;
    if (salesAndPurchases.has(type)) return "savings-investing";
    if (fees.has(type)) return "fees";
    if (income.has(type)) return "interest-dividends";
    if (cards.has(type) || transfers.has(type)) return void 0;
    return row.asset_class.trim() || row.symbol.trim() ? null : void 0;
  }
  var merchantCategories = /* @__PURE__ */ new Map([
    ["4112", "bus-train"],
    // Passenger rail
    ["4121", "taxi-sharing"],
    // Taxis and ride-hailing
    ["4131", "bus-train"],
    // Bus lines
    ["5045", "electronics"],
    // Computers, peripherals and software
    ["5411", "groceries"],
    // Supermarkets and grocery stores
    ["5541", "car-fuel"],
    // Service stations
    ["5542", "car-fuel"],
    // Automatic fuel dispensers
    ["5552", "car-fuel"],
    // EV charging
    ["5732", "electronics"],
    // Electronics stores
    ["5812", "eating-out"],
    // Restaurants
    ["5813", "going-out"],
    // Bars and nightclubs
    ["5912", "drugstore"],
    // Drugstores and pharmacies
    ["8011", "health"],
    // Doctors
    ["8021", "health"]
    // Dentists and orthodontists
  ]);
  function tradeRepublicCardCategory(row) {
    if (row?.category === "CASH" && cards.has(row.type) && Object.hasOwn(row, "mcc_code")) {
      return merchantCategories.get(row.mcc_code ?? "");
    }
  }

  // src/engine/sorting/sort.ts
  var defaultSpending = new Set(DEFAULT_CATEGORIES.filter((category) => category.kind === "spend").map((category) => category.id));
  var leavesTotals = new Set([...DEFAULT_CATEGORIES, ...BUILT_IN_CATEGORIES].filter((category) => category.kind === "transfer").map((category) => category.id));
  var offered = ({ categoryId }, categories) => categoryId !== null && categories.some((c) => c.id === categoryId) ? categoryId : null;
  var clearSalaryWords = /* @__PURE__ */ new Set([
    "arbeitsentgelt",
    "ausbildungsverguetung",
    "aushilfslohn",
    "entgeltabrechnung",
    "gehalt",
    "gehaltsabrechnung",
    "gehaltszahlung",
    "lohn",
    "lohnabrechnung",
    "lohnzahlung",
    "nettogehalt",
    "nettolohn",
    "verdienstabrechnung"
  ]);
  var clearEnglishSalaryWords = /* @__PURE__ */ new Set(["payroll", "salary", "wages"]);
  var reimbursementWord = /^(?:\p{L}*erstattung|auslagen|spesen|reisekosten|fahrtkosten|refund|reimbursement|expenses)/u;
  function hasClearSalaryWord(payment) {
    const english2 = inEnglishScope(payment);
    return [payment.description, payment.bookingText].some((text2) => {
      if (!text2) return false;
      const words2 = shopWords(withoutShopReferences(text2));
      return words2.some((word, i2) => clearSalaryWords.has(word) || english2 && (clearEnglishSalaryWords.has(word) || word === "net" && words2[i2 + 1] === "pay"));
    });
  }
  function mentionsReimbursement(payment) {
    return [payment.counterparty, payment.description, payment.bookingText].some((text2) => text2 && shopWords(withoutShopReferences(text2)).some((word) => reimbursementWord.test(word)));
  }
  function sortPayments(payments, options) {
    const localPlaces = resolveLocalPlaces(options.localPlaces);
    const allowed = new Set(options.categories.map((c) => c.id));
    const allStarterCategories = [...DEFAULT_CATEGORIES, ...BUILT_IN_CATEGORIES, ...options.categories];
    const transfers2 = ownTransfers(payments, options.phoneCoverage);
    const provenTowns = /* @__PURE__ */ new Set();
    for (const payment of payments) for (const text2 of [payment.counterparty, payment.description, payment.bookingText]) {
      const card = text2 ? cardMerchant(text2) : null;
      const words2 = card ? shopWords(card.town) : [];
      if (words2.length === 1) provenTowns.add(words2[0]);
    }
    const towns = [...provenTowns];
    const keys = options.learned ? payments.map(merchantKey) : [];
    const learned = options.learned ?? {};
    const learnedKeys = Object.keys(learned).sort();
    const distinct = [.../* @__PURE__ */ new Set([...keys, ...learnedKeys])];
    const shops = shopIdentities(distinct);
    const identities = new Map(distinct.map((key, index) => [key, shops[index]]));
    const countedShops = /* @__PURE__ */ new Map();
    for (const key of learnedKeys) {
      const identity = identities.get(key);
      if (!identity || !allowed.has(learned[key]) || leavesTotals.has(learned[key])) continue;
      if (!countedShops.has(identity)) countedShops.set(identity, learned[key]);
    }
    return payments.map((payment, index) => {
      const bankRow = tradeRepublicRow(payment.raw);
      const bankCategory = tradeRepublicCategory(bankRow);
      if (bankCategory && bankRow?.type !== "INTEREST_PAYMENT") {
        return allowed.has(bankCategory) ? { categoryId: bankCategory, source: "starter" } : { categoryId: null, source: null };
      }
      const transfer = bankCategory ? null : transfers2[index];
      if (transfer && transfer.rule !== "account-iban") return { categoryId: OWN_TRANSFERS, source: "structural" };
      if (!bankCategory && isPotTransfer(payment)) return { categoryId: OWN_TRANSFERS, source: "structural" };
      if (bankCategory === null && !transfer) return { categoryId: null, source: null };
      const key = keys[index];
      let decision;
      const starter = () => decision ?? (decision = starterDecision(payment, towns));
      const counted2 = key ? countedShops.get(identities.get(key)) : void 0;
      const remembered = key && Object.hasOwn(learned, key) ? learned[key] : counted2 && !(inEnglishScope(payment) && starter().notAShop) ? counted2 : null;
      const amount2 = payment.amount ?? 0;
      const outgoingSalary = remembered === "salary" && Number.isFinite(amount2) && amount2 < 0;
      if (remembered && allowed.has(remembered) && !outgoingSalary) {
        if (!bankCategory && Number.isFinite(amount2) && amount2 > 0 && defaultSpending.has(remembered) && hasClearSalaryWord(payment) && offered(starter(), allStarterCategories) === "salary" && !mentionsReimbursement(payment)) {
          return allowed.has("salary") ? { categoryId: "salary", source: "starter" } : { categoryId: null, source: null };
        }
        return { categoryId: remembered, source: "learned" };
      }
      if (transfer) return { categoryId: OWN_TRANSFERS, source: "structural" };
      const cardCategory = tradeRepublicCardCategory(bankRow);
      const starterCategories = localPlaces || cardCategory ? allStarterCategories : options.categories;
      const proposed = bankCategory ?? offered(starter(), starterCategories) ?? (starter().notAShop ? null : cardCategory ?? (localPlaces ? findLocalPlace(payment, localPlaces)?.categoryId : void 0));
      const categoryId = proposed && allowed.has(proposed) ? proposed : null;
      return { categoryId, source: categoryId ? "starter" : null };
    });
  }
  function learn(learned, payment, categoryId) {
    const key = merchantKey(payment);
    return key ? { ...learned, [key]: categoryId } : { ...learned };
  }

  // src/engine/receipts/count.ts
  var CASH_LOOKBACK_DAYS = 92;
  var COVERED_PLACE = "Covered by receipts";
  var cents3 = (n) => Math.round(n * 100);
  var day = (date2) => date2.slice(0, 10);
  var byDay = (a, b) => day(a.date) < day(b.date) ? -1 : day(a.date) > day(b.date) ? 1 : 0;
  function checked2(receipts) {
    for (const r of receipts) {
      if (!parseDay(r?.date)) throw new Error(`Receipt ${r?.id}: the date is not an ISO date (YYYY-MM-DD)`);
      if (typeof r.total !== "number" || !Number.isFinite(r.total)) throw new Error(`Receipt ${r.id}: the total is not a number`);
      if (r.method !== "card" && r.method !== "cash") throw new Error(`Receipt ${r.id}: the method is neither card nor cash`);
      if (r.direction != null && r.direction !== "out" && r.direction !== "in") throw new Error(`Receipt ${r.id}: the direction is neither out nor in`);
      if (r.direction === "in" && r.method !== "cash") throw new Error(`Receipt ${r.id}: money received is cash only`);
      if (r.kind != null && r.kind !== "receipt" && r.kind !== "manual") throw new Error(`Receipt ${r.id}: the kind is neither receipt nor manual`);
      if (r.paidFrom != null && typeof r.paidFrom !== "string") throw new Error(`Receipt ${r.id}: paidFrom is not an id`);
    }
    return receipts.filter((r) => r.total > 0);
  }
  var isCashWithdrawal = (p) => p.amount < 0 && findShop({ counterparty: p.counterparty, description: p.description, amount: p.amount })?.categoryId === "cash";
  function countReceipts(payments, receipts, paymentIds, live, home) {
    const rows = [];
    const row = (r, amount2) => ({
      id: r.id,
      externalId: "",
      date: day(r.date),
      amount: amount2,
      currency: home,
      balance: null,
      description: r.shop ?? "",
      counterparty: r.shop ?? "",
      category: r.category,
      receiptId: r.id
    });
    const received = [];
    const spent = [];
    for (const r of checked2(receipts)) {
      if (live && (day(r.date) > live.today || live.excludedPaymentIds.has(r.paymentId ?? ""))) continue;
      if (r.paymentId != null && paymentIds.has(r.paymentId)) continue;
      if (!isHome(r.currency, home)) continue;
      if (r.method === "card") rows.push({ ...row(r, -r.total), provisional: true });
      else if (r.direction === "in") {
        rows.push(row(r, r.total));
        received.push(r);
      } else {
        rows.push(row(r, -r.total));
        spent.push(r);
      }
    }
    const number = (date2) => dayNumber(parseDay(date2));
    const withdrawals = payments.filter(isCashWithdrawal);
    const source = (kind, id, date2, euros, place, category, payment) => ({ kind, id, date: day(date2), day: number(date2), place, category, amount: cents3(euros), left: cents3(euros), by: [], payment });
    const sources = [
      ...withdrawals.map((p) => source("withdrawal", p.id, p.date, -p.amount, p.counterparty || p.description, p.category, p)),
      ...received.map((r) => source("received", r.id, r.date, r.total, r.shop ?? "", r.category, null))
    ];
    const named = /* @__PURE__ */ new Map();
    for (const s of sources) if (!named.has(s.id)) named.set(s.id, s);
    const latestFirst = [...sources].sort((a, b) => b.day - a.day);
    const outs = [...spent].sort(byDay).map((r) => {
      let need = cents3(r.total);
      const on = number(r.date);
      const from2 = [];
      const take = (s) => {
        const amount2 = Math.min(s.left, need);
        s.left -= amount2;
        need -= amount2;
        s.by.push(r.id);
        from2.push(s.id);
      };
      const chosen = r.paidFrom != null ? named.get(r.paidFrom) : void 0;
      if (chosen && chosen.day <= on && chosen.left > 0) take(chosen);
      for (const s of latestFirst) {
        if (need === 0) break;
        if (s.left === 0 || s.day > on || on - s.day > CASH_LOOKBACK_DAYS) continue;
        take(s);
      }
      return {
        kind: r.kind === "manual" ? "manual" : "receipt",
        id: r.id,
        date: day(r.date),
        place: r.shop ?? "",
        category: r.category,
        amount: cents3(r.total),
        from: from2
      };
    });
    for (const s of sources) {
      if (s.payment === null || s.left === s.amount) continue;
      rows.push({
        id: `${s.id}:covered`,
        externalId: "",
        date: s.date,
        amount: (s.amount - s.left) / 100,
        currency: home,
        balance: null,
        description: COVERED_PLACE,
        counterparty: COVERED_PLACE,
        category: s.payment.category,
        tags: [...s.payment.tags ?? []],
        coveredBy: [...s.by]
      });
    }
    return { rows, withdrawals: new Set(withdrawals), sources, outs };
  }
  function withReceiptRows(payments, rows) {
    const extra = [...rows].sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : 0);
    const merged = [];
    let next = 0;
    for (const p of payments) {
      while (next < extra.length && extra[next].date < day(p.date)) merged.push(extra[next++]);
      merged.push(p);
    }
    return merged.concat(extra.slice(next));
  }
  function cashView(count, categoryName) {
    const ins = count.sources.map((s) => ({
      id: s.id,
      date: s.date,
      amount: s.amount / 100,
      kind: s.kind,
      place: s.place,
      category: categoryName(s.category),
      paidFrom: null,
      coveredBy: [...s.by],
      left: s.left / 100
    }));
    const outs = count.outs.map((o) => ({
      id: o.id,
      date: o.date,
      amount: -o.amount / 100,
      kind: o.kind,
      place: o.place,
      category: categoryName(o.category),
      paidFrom: [...o.from],
      coveredBy: null,
      left: null
    }));
    const movements = [...ins, ...outs].sort(byDay);
    const tally = /* @__PURE__ */ new Map();
    for (const m of movements) {
      const key = m.date.slice(0, 7);
      const month = tally.get(key) ?? { withdrawn: 0, received: 0, spent: 0, unaccounted: 0 };
      tally.set(key, month);
      const amount2 = cents3(Math.abs(m.amount));
      if (m.kind === "withdrawal") {
        month.withdrawn += amount2;
        month.unaccounted += cents3(m.left);
      } else if (m.kind === "received") month.received += amount2;
      else month.spent += amount2;
    }
    const months = {};
    for (const [key, m] of tally) {
      months[key] = { withdrawn: m.withdrawn / 100, received: m.received / 100, spent: m.spent / 100, unaccounted: m.unaccounted / 100 };
    }
    return { months, unaccounted: unaccountedCash(months), movements };
  }

  // src/engine/paybacks.ts
  var cents4 = (amount2) => Math.round(amount2 * 100);
  var validAmount = (amount2) => Number.isFinite(amount2) && amount2 > 0 && cents4(amount2) > 0 && Number.isSafeInteger(cents4(amount2)) && Math.abs(amount2 - cents4(amount2) / 100) <= 1e-9;
  var compare4 = (a, b) => a < b ? -1 : a > b ? 1 : 0;
  function countPaybacks(originals, stored, categories, home, subtract = true, live) {
    const marks = /* @__PURE__ */ new Map();
    const ignored = [];
    const payers = originals.filter((p) => p.paysBack?.length).sort((a, b) => compare4(a.date.slice(0, 10), b.date.slice(0, 10)) || compare4(a.id, b.id));
    const suspended = [];
    if (!payers.length && !live?.omittedPayers.length) return { marks, ignored, suspended };
    const byId = new Map(stored.map((p) => [p.id, p]));
    const originalIds = new Set(originals.map((p) => p.id));
    const transfers2 = new Set(categories.filter((c) => c.excludeFromTotals).map((c) => c.name));
    const isTransfer = (p) => p.category != null && transfers2.has(p.category);
    const received = /* @__PURE__ */ new Map();
    const handleInactive = (from2, link, inactive) => {
      if (!live) return false;
      const to = link.payment;
      if (!originalIds.has(to) && !live.absent.has(to)) ignored.push({ from: from2, to, reason: "target-missing" });
      else if (!validAmount(link.amount)) ignored.push({ from: from2, to, reason: "invalid-amount" });
      else if (inactive) suspended.push({ from: from2, to });
      else return false;
      return true;
    };
    for (const original of live?.omittedPayers ?? []) for (const link of original.paysBack ?? []) {
      handleInactive(original.id, link, true);
    }
    for (const original of payers) {
      const payer = byId.get(original.id);
      const payerReason = !payer ? "payer-not-counted" : payer.amount <= 0 ? "payer-not-money-in" : isTransfer(payer) ? "payer-transfer" : !isHome(payer.currency, home) ? "payer-not-euros" : null;
      const payerInactive = live?.absent.has(original.id) || payerReason === "payer-transfer" && live?.reclassified.has(original.id) || payerReason === "payer-not-euros" && live?.splitFx.has(original.id);
      if (!payer || payerReason) {
        for (const link of original.paysBack) {
          if (handleInactive(original.id, link, !!payerInactive)) continue;
          ignored.push({ from: original.id, to: link.payment, reason: payerReason ?? "payer-not-counted" });
        }
        continue;
      }
      let paid = 0;
      for (const link of original.paysBack) {
        const target = byId.get(link.payment);
        const targetInactive = live?.absent.has(link.payment) || target && target.amount < 0 && (isTransfer(target) && live?.reclassified.has(link.payment) || live?.splitFx.has(link.payment));
        if (handleInactive(original.id, link, !!targetInactive)) continue;
        const reason = !target ? originalIds.has(link.payment) ? "target-not-counted" : "target-missing" : target.amount >= 0 ? "target-not-money-out" : isTransfer(target) ? "target-transfer" : isCashWithdrawal(target) ? "target-withdrawal" : !isHome(target.currency, home) ? "target-not-euros" : !validAmount(link.amount) ? "invalid-amount" : null;
        if (!target || reason) {
          ignored.push({ from: original.id, to: link.payment, reason: reason ?? "target-missing" });
          continue;
        }
        const requested = cents4(link.amount);
        const got = received.get(target.id) ?? 0;
        const applied = Math.min(requested, cents4(payer.amount) - paid, -cents4(target.amount) - got);
        if (applied < requested) ignored.push({ from: original.id, to: link.payment, reason: "clamped", amount: (requested - applied) / 100 });
        if (applied <= 0) continue;
        paid += applied;
        received.set(target.id, got + applied);
        const payerMarks = marks.get(original.id) ?? {};
        if (subtract) payerMarks.counted = (cents4(payer.amount) - paid) / 100;
        (payerMarks.paysBack ?? (payerMarks.paysBack = [])).push({ payment: target.id, amount: applied / 100 });
        marks.set(original.id, payerMarks);
        const targetMarks = marks.get(target.id) ?? {};
        if (subtract) targetMarks.counted = (cents4(target.amount) + got + applied) / 100;
        targetMarks.paidBack = (got + applied) / 100;
        (targetMarks.paidBackBy ?? (targetMarks.paidBackBy = [])).push({ payment: original.id, amount: applied / 100 });
        marks.set(target.id, targetMarks);
      }
    }
    return { marks, ignored, suspended };
  }

  // src/engine/phone-payments.ts
  var protectedSources = /* @__PURE__ */ new Set(["manual", "single", "receipt"]);
  function phonePayments(originals, categories, today, ledger) {
    const admitted = originals.filter((p) => bookingDay(p) <= today);
    const context = new Map(ledger.transferContext.map((p) => [p.id, p]));
    for (const p of originals) {
      const evidence2 = context.get(p.id);
      context.set(p.id, {
        ...evidence2,
        id: p.id,
        account: p.accountId ?? evidence2?.account,
        amount: p.amount,
        currency: p.currency,
        date: p.date,
        raw: p.raw ?? evidence2?.raw,
        externalId: p.externalId,
        description: p.description,
        counterparty: p.counterparty
      });
    }
    const evidence = [...context.values()];
    const coverage = { today, importSpans: ledger.importSpans };
    const topUps = /* @__PURE__ */ new Set();
    paypalTopUps(evidence, coverage).forEach((topUp, i2) => {
      if (topUp) topUps.add(evidence[i2].id);
    });
    const own = categories.find((c) => c.id === OWN_TRANSFERS && c.excludeFromTotals)?.name;
    const transfers2 = new Set(categories.filter((c) => c.excludeFromTotals).map((c) => c.name));
    const supportedTransfers = /* @__PURE__ */ new Set();
    if (own !== void 0 && admitted.some((p) => p.category === own && p.categorySource === "structural" && p.amount < 0 && !topUps.has(p.id) && isPaypalBankLine(context.get(p.id)))) {
      ownTransfers(evidence, coverage).forEach((rule, i2) => {
        if (rule) supportedTransfers.add(evidence[i2].id);
      });
    }
    const categoryChangedPaymentIds = [];
    const effective = admitted.map((p) => {
      const row = context.get(p.id);
      if (p.amount >= 0 || !isPaypalBankLine(row) || protectedSources.has(p.categorySource ?? "")) return p;
      const bankRow = tradeRepublicRow(row.raw);
      if (bankRow?.type !== "INTEREST_PAYMENT" && tradeRepublicCategory(bankRow)) return p;
      if (p.category !== own && p.category != null && transfers2.has(p.category)) return p;
      let category = p.category;
      if (own !== void 0 && topUps.has(p.id)) category = own;
      else if (p.category === own && p.categorySource === "structural" && !supportedTransfers.has(p.id)) category = null;
      if (category === p.category) return p;
      categoryChangedPaymentIds.push(p.id);
      return { ...p, category };
    });
    const effectiveTopUps = new Set(effective.filter((p) => p.category === own && topUps.has(p.id)).map((p) => p.id));
    const fundingIds = new Set(evidence.filter((p) => p.source !== "bank" && isPaypalBankFunding({ description: p.description ?? "", raw: p.raw })).map((p) => p.id));
    const funding = effective.filter((p) => fundingIds.has(p.id));
    const folded = foldPhonePaypal(
      effective.filter((p) => !fundingIds.has(p.id)),
      evidence.filter((p) => !fundingIds.has(p.id)),
      (id) => context.get(id)?.account ?? ""
    );
    return { admitted, funding, ...folded, categoryChangedPaymentIds, effectiveTopUps };
  }

  // src/engine/reconciliation.ts
  function reconcileMonths(months, bookings, normalized, transactions, categories, funding, timing, home) {
    const transfersByMonth = {};
    const reconciliation = /* @__PURE__ */ new Map();
    for (const month of months) {
      transfersByMonth[month.key] = [];
      reconciliation.set(month.key, {
        bookedChangeCents: 0,
        resultCents: 0,
        savingsAndInvestingCents: 0,
        ownTransfersCents: 0,
        paybackAdjustmentCents: 0,
        receiptAndCashEntriesCents: 0,
        coveredCashCents: 0,
        paypalFoldingTimingCents: 0,
        savingsAndInvestingOutCents: 0,
        savingsAndInvestingInCents: 0,
        ownTransfersOutCents: 0,
        ownTransfersInCents: 0,
        notCountedGrossCents: 0
      });
    }
    const inMonth = (date2) => reconciliation.get(date2.slice(0, 7));
    for (const row of bookings) if (isHome(row.currency, home)) inMonth(row.date).bookedChangeCents += homeCents(row.amount);
    if (home === FOLD_CURRENCY) for (const { row, cents: cents7 } of timing) inMonth(row.date).paypalFoldingTimingCents += cents7;
    const transferCategory = new Map(categories.filter((c) => c.excludeFromTotals).map((c) => [
      c.name,
      c.id === "savings-investing" ? "savingsAndInvesting" : "ownTransfers"
    ]));
    const addTransfer = (row, kind, transferOnly) => {
      const cents7 = homeCents(row.amount);
      const month = inMonth(row.date);
      const out = Math.max(0, -cents7), incoming = Math.max(0, cents7);
      if (kind === "savingsAndInvesting") {
        month.savingsAndInvestingCents += cents7;
        month.savingsAndInvestingOutCents += out;
        month.savingsAndInvestingInCents += incoming;
      } else {
        month.ownTransfersCents += cents7;
        month.ownTransfersOutCents += out;
        month.ownTransfersInCents += incoming;
        month.notCountedGrossCents += out + incoming;
      }
      transfersByMonth[row.date.slice(0, 7)].push({
        paymentId: row.id,
        accountId: row.accountId,
        day: bookingDay(row),
        cents: cents7,
        kind,
        transferOnly
      });
    };
    const storedById = new Map(normalized.map((p) => [p.id, p]));
    for (const row of transactions) {
      if (row.uncountedCurrency !== void 0) continue;
      const month = inMonth(row.date);
      const transfer = transferCategory.get(row.categoryName);
      const { spending, incoming } = resultSides(row, transfer !== void 0);
      const contribution = spending || incoming ? homeCents(row.counted ?? row.amount) : 0;
      month.resultCents += contribution;
      if (row.receiptId !== void 0) month.receiptAndCashEntriesCents -= contribution;
      else if (row.coveredBy !== void 0) month.coveredCashCents -= contribution;
      else if (transfer) addTransfer(storedById.get(row.id), transfer, false);
      else if (row.counted !== void 0) month.paybackAdjustmentCents += homeCents(row.amount) - contribution;
    }
    for (const row of funding) if (isHome(row.currency, home)) addTransfer(row, "ownTransfers", true);
    for (const rows of Object.values(transfersByMonth)) rows.sort((a, b) => a.day.localeCompare(b.day));
    return { reconciliation, transfersByMonth };
  }

  // src/engine/source.ts
  var UNCATEGORISED = Object.freeze({ name: "Uncategorised", icon: "CircleHelp", color: "#767b80", kind: "spend" });
  var MONTH_ABBR = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
  var pad3 = (n) => String(n).padStart(2, "0");
  var byDate = (a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : 0;
  function checked3(transactions) {
    for (const p of transactions) {
      if (!parseDay(p.date)) throw new Error(`Payment ${p.id}: the date is not an ISO date (YYYY-MM-DD)`);
      if (typeof p.amount !== "number" || !Number.isFinite(p.amount)) throw new Error(`Payment ${p.id}: the amount is not a number`);
    }
    return [...transactions].sort(byDate);
  }
  var counted = (ordered) => foldPaypalConversions(ordered.filter((p) => !isPaypalBankFunding(p)));
  var foreignCurrency = (p, home) => isHome(p.currency, home) ? void 0 : currencyCode(p.currency);
  function validatePaybackLinks(input) {
    const home = homeCurrency(input.homeCurrency);
    const ordered = checked3(input.transactions);
    const ledger = input.phoneLedger;
    const stored = ledger ? phonePayments(ordered, input.categories, "9999-12-31", {
      ...ledger,
      excludedPaymentIds: [],
      importSpans: ledger.importSpans.map((span) => ({ ...span, isIncluded: true }))
    }).rows : counted(ordered).rows;
    return countPaybacks(ordered, stored, input.categories, home, false).ignored;
  }
  function buildDashboardSource(input) {
    const today = parseDay(input.today);
    if (!today) throw new Error("today is not an ISO date (YYYY-MM-DD)");
    const home = homeCurrency(input.homeCurrency);
    const ledger = input.phoneLedger;
    const excluded2 = new Set(ledger?.excludedPaymentIds);
    const originals = ledger ? input.transactions.filter((p) => !excluded2.has(p.id)) : input.transactions;
    const ordered = checked3(originals);
    const cutoff = input.today.slice(0, 10);
    const phone = ledger && phonePayments(ordered, input.categories, cutoff, ledger);
    const stored = phone ? phone.rows : counted(ordered).rows;
    const paybacks = countPaybacks(
      originals,
      stored,
      input.categories,
      home,
      input.subtractPaybacks !== false,
      phone && ledger ? {
        absent: /* @__PURE__ */ new Set([...excluded2, ...ordered.filter((p) => bookingDay(p) > cutoff).map((p) => p.id)]),
        reclassified: new Set(phone.categoryChangedPaymentIds),
        splitFx: new Set(phone.splitPurchaseIds),
        omittedPayers: ledger.transferContext.filter((p) => excluded2.has(p.id) && p.paysBack?.length)
      } : void 0
    );
    const storedPayments = new Set(stored);
    const fromReceipts = input.receipts ? countReceipts(
      stored.filter((p) => foreignCurrency(p, home) === void 0),
      input.receipts,
      new Set((phone?.admitted ?? originals).map((p) => p.id)),
      phone ? { today: cutoff, excludedPaymentIds: excluded2 } : void 0,
      home
    ) : null;
    const payments = fromReceipts?.rows.length ? withReceiptRows(stored, fromReceipts.rows) : stored;
    const known = new Set(input.categories.map((c) => c.name));
    const nameOf2 = (category) => category != null && known.has(category) ? category : null;
    const categoryOf = (p) => nameOf2(p.category);
    const net = /* @__PURE__ */ new Map();
    let hasUncategorised = false;
    for (const p of payments) {
      const category = categoryOf(p);
      if (category === null) hasUncategorised = true;
      if (foreignCurrency(p, home) !== void 0) continue;
      const name = category ?? UNCATEGORISED.name;
      const amount2 = (storedPayments.has(p) ? paybacks.marks.get(p.id)?.counted : void 0) ?? p.amount;
      net.set(name, (net.get(name) ?? 0) + Math.round(amount2 * 100));
    }
    const categories = input.categories.map((c) => ({
      name: c.name,
      icon: c.icon,
      color: c.color,
      kind: c.excludeFromTotals ? "transfer" : c.side ?? ((net.get(c.name) ?? 0) > 0 ? "income" : "spend"),
      ...c.otherSide && !c.excludeFromTotals ? { otherSide: true } : {}
    }));
    if (hasUncategorised && !known.has(UNCATEGORISED.name)) categories.push({ ...UNCATEGORISED });
    const transactions = payments.map((p) => ({
      id: p.id,
      date: p.date.slice(0, 10),
      amount: phone && isHome(p.currency, home) ? homeCents(p.amount) / 100 : p.amount,
      categoryName: categoryOf(p) ?? UNCATEGORISED.name,
      tags: [...p.tags ?? []],
      // extra ("Add") categories: shown there, never re-summed into totals
      place: p.counterparty || p.description,
      city: p.city ?? "",
      ...foreignCurrency(p, home) !== void 0 ? { uncountedCurrency: foreignCurrency(p, home) } : {},
      ...storedPayments.has(p) && phone?.effectiveTopUps.has(p.id) ? { paypalTopUp: true } : {},
      // Add receipt marks when receipt data is supplied.
      ...p.receiptId !== void 0 ? { receiptId: p.receiptId } : {},
      ...p.provisional ? { provisional: true } : {},
      ...p.coveredBy ? { coveredBy: [...p.coveredBy] } : {},
      ...fromReceipts?.withdrawals.has(p) ? { cashWithdrawal: true } : {},
      // Apply only to stored payments, even if a receipt happens to have the same id.
      ...storedPayments.has(p) ? paybacks.marks.get(p.id) : void 0
    }));
    const months = [];
    const spans = ledger?.importSpans.filter((span) => span.firstDay <= cutoff) ?? [];
    const countedMonths = new Set(phone ? transactions.flatMap((row) => row.uncountedCurrency === void 0 ? [row.date.slice(0, 7)] : []) : []);
    const barMonthKeys = [];
    const boundaryDays = phone ? [
      ...payments.map(bookingDay),
      ...phone.admitted.map(bookingDay),
      ...spans.flatMap((span) => [span.firstDay, span.lastDay > cutoff ? cutoff : span.lastDay])
    ].sort() : [];
    const firstDay = phone ? boundaryDays[0] : payments[0]?.date;
    const lastDay = phone ? boundaryDays.at(-1) : payments.at(-1)?.date;
    if (firstDay && lastDay) {
      const first = parseDay(firstDay);
      const last2 = parseDay(lastDay);
      let y = first.y, m = first.m - 1;
      while (y < last2.y || y === last2.y && m <= last2.m - 1) {
        const isCurrent = y === today.y && m === today.m - 1;
        const key = `${y}-${pad3(m + 1)}`;
        const covering = spans.filter((span) => span.firstDay.slice(0, 7) <= key && span.lastDay.slice(0, 7) >= key);
        const included = covering.some((span) => span.isIncluded);
        const leftOut = covering.length > 0 && !included;
        if (phone && (included || !leftOut && countedMonths.has(key))) barMonthKeys.push(key);
        months.push({
          key,
          label: `${MONTH_ABBR[m]} ${y}`,
          short: MONTH_ABBR[m],
          year: y,
          month: m,
          days: isCurrent ? today.d : daysInMonth(y, m + 1),
          partial: isCurrent,
          ...phone ? { coverage: leftOut ? "leftOut" : "normal" } : {}
        });
        m++;
        if (m > 11) {
          m = 0;
          y++;
        }
      }
    }
    let balances2;
    if (phone && ledger) {
      const timeline = accountsTimeline(phone.admitted, ledger, months, cutoff, home);
      const { reconciliation, transfersByMonth } = reconcileMonths(
        timeline.months,
        phone.admitted,
        stored,
        transactions,
        input.categories,
        phone.funding,
        phone.timing,
        home
      );
      balances2 = projectAccounts(phone.admitted, ledger, months, timeline, cutoff, reconciliation, transfersByMonth, home);
    } else {
      balances2 = accountBalanceSeries(input.transactions, months, input.homeCurrency == null ? void 0 : home);
    }
    return {
      categories,
      months,
      transactions,
      ...balances2,
      ...home !== DEFAULT_HOME_CURRENCY ? { homeCurrency: home } : {},
      ...home !== DEFAULT_HOME_CURRENCY && phone?.splitPurchaseIds.length ? { splitPaypalPurchaseIds: phone.splitPurchaseIds } : {},
      ...phone ? { barMonthKeys, categoryChangedPaymentIds: phone.categoryChangedPaymentIds, suspendedPaybacks: paybacks.suspended } : {},
      databaseCategoryNames: input.categories.map((c) => c.name),
      // The Cash page: a view, counted nowhere.
      ...fromReceipts ? { cash: cashView(fromReceipts, (category) => nameOf2(category) ?? UNCATEGORISED.name) } : {},
      ...paybacks.ignored.length ? { paybacksIgnored: paybacks.ignored } : {}
    };
  }

  // src/engine/readers/share.ts
  var import_header_words4 = __toESM(require_header_words(), 1);
  var MAX_CELL = 60;
  var MAX_COLUMNS = 80;
  var MAX_BYTES = 8e3;
  var MONTH = "(jan|januar|january|feb|februar|february|m\xE4r|m\xE4rz|maerz|mar|march|apr|april|mai|may|jun|juni|june|jul|juli|july|aug|august|sep|sept|september|okt|oktober|oct|october|nov|november|dez|dezember|dec|december)\\.?(?![a-z\xE4\xF6\xFC\xDF])";
  var DATE = new RegExp(`\\d{1,4}\\s*[./-]\\s*\\d{1,2}\\s*[./-]\\s*\\d{1,4}|\\d{1,2}[\\s./-]*${MONTH}|(^|[^a-z\xE4\xF6\xFC\xDF])${MONTH}[\\s./,-]*\\d`, "i");
  var CURRENCY2 = "(\u20AC|\\$|\xA3|\xA5|[Ee]uro?|EURO?|[A-Z]{3})(?![A-Za-z])";
  var AMOUNT2 = new RegExp(`\\d\\s*[.,]\\s*\\d|\\d\\s*${CURRENCY2}|(^|[^A-Za-z])${CURRENCY2}\\s*\\d`);
  var DIGIT_GROUPS = /\d[\d\s./-]*\d/g;
  var digitCount = (run) => run.replace(/\D/g, "").length;
  var LOOKS_PERSONAL = [
    ["email", (t) => t.includes("@")],
    // Two letters, two check digits, then letters and digits in groups, with 8 or more digits (every country's IBAN
    // has), so that "since 2023 at Postbank" is not one.
    ["iban", (t) => (t.match(/[a-z]{2}\s?\d{2}(\s?[a-z0-9]){10,}/gi) ?? []).some((run) => digitCount(run) >= 8)],
    ["date", (t) => DATE.test(t)],
    ["amount", (t) => AMOUNT2.test(t)],
    ["digits", (t) => /\d(\s?\d){4,}/.test(t) || (t.match(DIGIT_GROUPS) ?? []).some((run) => digitCount(run) >= 8)]
  ];
  function looksPersonal(text2) {
    for (const [reason, test] of LOOKS_PERSONAL) if (test(text2)) return reason;
    return text2.length > MAX_CELL ? "tooLong" : null;
  }
  function utf8Length(text2) {
    let bytes = 0;
    for (const ch of text2) {
      const code = ch.codePointAt(0);
      bytes += code < 128 ? 1 : code < 2048 ? 2 : code < 65536 ? 3 : 4;
    }
    return bytes;
  }
  var isColumn = (v) => Number.isInteger(v) && v >= 0 && v < MAX_COLUMNS;
  var isColumnList = (v) => Array.isArray(v) && v.length > 0 && v.length <= MAX_COLUMNS && v.every(isColumn);
  var isWordList = (v) => Array.isArray(v) && v.length <= MAX_COLUMNS && v.every((w) => typeof w === "string");
  var SINGLE = [
    "valueDate",
    "amount",
    "debit",
    "credit",
    "sign",
    "payer",
    "payee",
    "kind",
    "iban",
    "accountIban",
    "balance",
    "currency",
    "reference",
    "status"
  ];
  var LISTS = ["counterparty", "text", "fees", "addAmounts"];
  function shareableLayout(layout2) {
    const no = (reason) => ({ ok: false, reason });
    const input = layout2;
    if (!input || typeof input !== "object" || input.version !== 1) return no("invalid");
    const {
      separator,
      header,
      columnCount,
      dateFormat: dateFormat2,
      numberFormat,
      columns,
      skipStatus,
      keepStatus,
      invertSign,
      labelledText,
      currency,
      idNumberFormat,
      commaGrouping
    } = input;
    if (!SEPARATORS.includes(separator) || !DATE_FORMATS.includes(dateFormat2)) return no("invalid");
    if (numberFormat !== "de" && numberFormat !== "en") return no("invalid");
    if (idNumberFormat !== void 0 && idNumberFormat !== "de" && idNumberFormat !== "en") return no("invalid");
    if (!Array.isArray(header) || !header.every((h) => typeof h === "string")) return no("invalid");
    if (header.length > MAX_COLUMNS) return no("tooWide");
    if (header.length === 0 && columnCount === void 0) return no("invalid");
    if (columnCount !== void 0) {
      if (!Number.isInteger(columnCount) || columnCount < 1) return no("invalid");
      if (columnCount > MAX_COLUMNS) return no("tooWide");
    }
    if (!columns || typeof columns !== "object") return no("invalid");
    const given = columns;
    if (!isColumn(given.date)) return no("invalid");
    const copy2 = { date: given.date };
    for (const role of SINGLE) {
      if (given[role] === void 0) continue;
      if (!isColumn(given[role])) return no("invalid");
      copy2[role] = given[role];
    }
    for (const role of LISTS) {
      if (given[role] === void 0) continue;
      if (!isColumnList(given[role])) return no("invalid");
      copy2[role] = [...given[role]];
    }
    if (copy2.amount === void 0 && (copy2.debit === void 0 || copy2.credit === void 0)) return no("invalid");
    for (const list2 of [skipStatus, keepStatus]) if (list2 !== void 0 && !isWordList(list2)) return no("invalid");
    let labels;
    if (labelledText !== void 0) {
      const l = labelledText;
      if (!l || typeof l !== "object" || !isWordList(l.labels) || !isWordList(l.counterparty) || !isWordList(l.text)) return no("invalid");
      labels = { labels: [...l.labels], counterparty: [...l.counterparty], text: [...l.text] };
    }
    if (currency !== void 0 && (typeof currency !== "string" || !/^[A-Z]{3}$/.test(currency))) return no("invalid");
    if (invertSign !== void 0 && typeof invertSign !== "boolean") return no("invalid");
    const words2 = [
      ...header,
      ...skipStatus ?? [],
      ...keepStatus ?? [],
      ...labels ? [...labels.labels, ...labels.counterparty, ...labels.text] : []
    ];
    for (const word of words2) {
      const reason = looksPersonal(word);
      if (reason) return no(reason);
    }
    if (!(0, import_header_words4.hasHeaderWords)(header, copy2)) return no("unrecognisedHeader");
    const confirmedFormat = commaGrouping === "format" || commaGrouping === "decimal" ? commaGrouping : void 0;
    const shared = {
      version: 1,
      separator,
      header: [...header],
      ...columnCount !== void 0 ? { columnCount } : {},
      dateFormat: dateFormat2,
      numberFormat: confirmedFormat ? numberFormat : idNumberFormat ?? numberFormat,
      ...confirmedFormat ? { commaGrouping: confirmedFormat, ...idNumberFormat ? { idNumberFormat } : {} } : {},
      columns: copy2,
      ...skipStatus !== void 0 ? { skipStatus: [...skipStatus] } : {},
      ...keepStatus !== void 0 ? { keepStatus: [...keepStatus] } : {},
      ...invertSign === true ? { invertSign: true } : {},
      ...labels ? { labelledText: labels } : {}
    };
    if (utf8Length(JSON.stringify(shared)) > MAX_BYTES) return no("tooLarge");
    return { ok: true, layout: shared };
  }

  // src/engine/receipts/match.ts
  var WINDOW_DAYS = 7;
  var MORE_AT_MOST = 2e4;
  var LESS_UNDER = 0.02;
  var MAX_CANDIDATES = 5;
  var PROCESSORS = RECEIPT_SERVICE_WORDS;
  var BOOKING = /* @__PURE__ */ new Set([
    "girocard",
    "debitkarte",
    "debitk",
    "kreditkarte",
    "visa",
    "mastercard",
    "maestro",
    "vpay",
    "kontaktlos",
    "contactless",
    "karte",
    "card",
    "pos",
    "nfc",
    "kartenzahlung",
    "zahlung",
    "kaufumsatz",
    "terminal",
    "kfn",
    "uhr",
    "datum",
    "deu"
  ]);
  var FILLERS = /* @__PURE__ */ new Set([
    "markt",
    "filiale",
    "store",
    "shop",
    "gmbh",
    "ltd",
    "inc",
    "llc",
    "sa",
    "sl",
    "srl",
    "spa",
    "bv",
    "nv",
    "lda",
    "sas",
    "sarl",
    "und",
    "and",
    "the",
    "der",
    "die",
    "das",
    "le",
    "la",
    "il",
    "el",
    "de",
    "da",
    "di",
    "do",
    "van"
  ]);
  var chainLike2 = (found) => !!found && (found.source !== "rule" || found.direction === "both");
  var generic = (word) => {
    const found = findShop({ counterparty: word, amount: -1 });
    return !!found && !chainLike2(found);
  };
  var nameWords = (words2, drop) => words2.filter((w) => w.length >= 3 && !/^\d+$/.test(w) && !drop(w));
  function withoutProcessors(words2) {
    const kept = [];
    for (let i2 = 0; i2 < words2.length; ) {
      const name = PROCESSORS.find((p) => p.every((w, k) => words2[i2 + k] === w));
      if (name) i2 += name.length;
      else kept.push(words2[i2++]);
    }
    return kept;
  }
  var sameWord = (a, b) => a === b || Math.min(a.length, b.length) >= 4 && (a.startsWith(b) || b.startsWith(a));
  function receiptShop(shop) {
    if (!shop?.trim()) return null;
    const receipt = { counterparty: shop, amount: -1 };
    const found = findShop(receipt);
    const key = merchantKey(receipt);
    return { chain: chainLike2(found) ? found : null, key, words: nameWords(shopWords(key), (w) => FILLERS.has(w) || generic(w)) };
  }
  function sameShop(shop, payment) {
    if (!shop) return "unknown";
    const bank = { counterparty: payment.counterparty ?? null, description: payment.description ?? "", amount: payment.amount };
    const theirs = findShop(bank);
    if (shop.chain && chainLike2(theirs)) {
      const a = shop.chain.name.split(" "), b = theirs.name.split(" ");
      return a.every((w, i2) => b[i2] === void 0 || b[i2] === w) || b.every((w, i2) => a[i2] === void 0 || a[i2] === w) ? "similar" : "different";
    }
    if (shop.key && shop.key === merchantKey(bank)) return "similar";
    const bankWords = nameWords(withoutProcessors(shopWords(merchantKey(bank))), (w) => BOOKING.has(w));
    if (!bankWords.length || !shop.words.length) return "unknown";
    return shop.words.every((w) => bankWords.some((b) => sameWord(w, b))) ? "similar" : "different";
  }
  var cents5 = (n) => Math.round(n * 100);
  function matchReceipt(receipt, payments, taken = []) {
    const day2 = parseDay(receipt?.date);
    const total = receipt?.total;
    if (!day2 || typeof total !== "number" || !Number.isFinite(total) || total <= 0) return { exact: null, candidates: [] };
    const used = new Set(taken);
    const shopOfReceipt = receiptShop(receipt.shop);
    const exact = [], differs = [], other = [];
    for (const payment of payments ?? []) {
      const booked = parseDay(payment?.date);
      if (!booked || used.has(payment.id) || typeof payment.amount !== "number" || !(payment.amount < 0)) continue;
      const days = dayNumber(booked) - dayNumber(day2);
      if (days < 0 || days > WINDOW_DAYS) continue;
      const shop = sameShop(shopOfReceipt, payment);
      if (shop === "different") continue;
      if (!sameCurrency(payment.currency, receipt.currency)) {
        if (shop === "similar") other.push({ id: payment.id, why: "otherCurrency", days, difference: null, shop });
        continue;
      }
      const difference = cents5(-payment.amount) - cents5(total);
      if (difference === 0) exact.push({ id: payment.id, why: "severalSame", days, difference: 0, shop });
      else if (shop === "similar" && (difference > 0 ? difference <= MORE_AT_MOST : -difference < LESS_UNDER * cents5(total))) {
        differs.push({ id: payment.id, why: "amountDiffers", days, difference: difference / 100, shop });
      }
    }
    if (exact.length === 1) return { exact: exact[0].id, candidates: [] };
    const nearer = (a, b) => a.days - b.days;
    exact.sort((a, b) => (a.shop === b.shop ? 0 : a.shop === "similar" ? -1 : 1) || nearer(a, b));
    differs.sort((a, b) => Math.abs(a.difference) - Math.abs(b.difference) || nearer(a, b));
    other.sort(nearer);
    const candidates = [...exact, ...differs, ...other].slice(0, MAX_CANDIDATES).map(({ shop: _shop, ...candidate }) => candidate);
    return { exact: null, candidates };
  }

  // src/engine/fixed-costs.ts
  var CADENCES = {
    monthly: {
      months: 1,
      min: 26,
      max: 35,
      grace: 45
    },
    quarterly: {
      months: 3,
      min: 85,
      max: 98,
      grace: 120
    },
    halfYearly: {
      months: 6,
      min: 175,
      max: 190,
      grace: 220
    },
    yearly: {
      months: 12,
      min: 355,
      max: 375,
      grace: 400
    }
  };
  var markID = (mark) => [mark.key, mark.side, mark.cadence, mark.anchor].join("");
  var date = (day2) => {
    const time = /^\d{4}-\d{2}-\d{2}$/.test(day2) ? Date.parse(day2 + "T12:00:00Z") : NaN;
    return Number.isFinite(time) && new Date(time).toISOString().slice(0, 10) === day2 ? time : NaN;
  };
  function nextFixedDay(day2, cadence) {
    const d = new Date(date(day2));
    const month = d.getUTCMonth() + CADENCES[cadence].months;
    const start = new Date(Date.UTC(d.getUTCFullYear(), month, 1, 12));
    const last2 = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth() + 1, 0)).getUTCDate();
    start.setUTCDate(Math.min(d.getUTCDate(), last2));
    return start.toISOString().slice(0, 10);
  }
  var gap = (a, b) => (b - a) / 864e5;
  var distance = (a, b) => Math.min(Math.abs(a - b), 31 - Math.abs(a - b));
  function chronological(a, b) {
    if (a.date !== b.date)
      return a.date - b.date;
    if (a.row.id === b.row.id)
      return 0;
    return a.row.id < b.row.id ? -1 : 1;
  }
  function usualDay(dates) {
    const days = dates.map((d) => new Date(d).getUTCDate());
    return Array.from(
      {
        length: 31
      },
      (_, i2) => {
        const distances = days.map((d) => distance(d, i2 + 1));
        return {
          day: i2 + 1,
          total: distances.reduce((a, b) => a + b, 0),
          close: distances.filter((d) => d <= 5).length
        };
      }
    ).sort((a, b) => a.total - b.total || b.close - a.close || a.day - b.day)[0];
  }
  var steady = (dates) => usualDay(dates).close * 4 >= dates.length * 3;
  function cadenceFor(dates, short = false) {
    if (dates.length < 2)
      return;
    const gaps = dates.slice(1).map((d, i2) => gap(dates[i2], d));
    return Object.keys(CADENCES).find(
      (key) => {
        const c = CADENCES[key];
        const within = (n) => n >= c.min && n <= c.max;
        const twice = (n) => n >= c.min * 2 && n <= c.max * 2;
        if (!short && dates.length < (c.months < 6 ? 3 : 2))
          return false;
        const normalized = gaps.map((n) => twice(n) ? n / 2 : n).sort((a, b) => a - b);
        const middle = Math.floor(normalized.length / 2);
        const median2 = normalized.length % 2 ? normalized[middle] : (normalized[middle - 1] + normalized[middle]) / 2;
        return gaps.some(within) && within(median2) && gaps.every((n) => n >= median2 / 2) && gaps.filter((n) => within(n) || twice(n)).length * 4 >= gaps.length * 3 && (c.months >= 6 || steady(dates));
      }
    );
  }
  function period(time, usual) {
    const d = new Date(time);
    const nearest = [-1, 0, 1].map(
      (offset) => {
        const start = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + offset, 1));
        const last2 = new Date(Date.UTC(start.getUTCFullYear(), start.getUTCMonth() + 1, 0)).getUTCDate();
        start.setUTCDate(Math.min(usual, last2));
        return start;
      }
    ).sort((a, b) => Math.abs(a.getTime() - time) - Math.abs(b.getTime() - time))[0];
    return nearest.getUTCFullYear() * 12 + nearest.getUTCMonth();
  }
  function amountSeries(payments) {
    const result = [];
    for (const payment of payments) {
      const choices = result.map((s, i2) => ({
        i: i2,
        delta: Math.abs(s.at(-1).cents - payment.cents)
      })).filter((s) => s.delta <= Math.max(300, Math.round(payment.cents * 0.1))).sort((a, b) => a.delta - b.delta || a.i - b.i);
      if (choices.length)
        result[choices[0].i].push(payment);
      else
        result.push([payment]);
    }
    return result;
  }
  function mergePriceSteps(amounts) {
    const result = amounts.slice().sort((a, b) => chronological(a[0], b[0]));
    let changed = true;
    while (changed) {
      changed = false;
      for (let i2 = 0; i2 < result.length; i2++) {
        const previous = result[i2];
        const dates = previous.map((p) => p.date);
        const cadence = cadenceFor(dates, true);
        if (!cadence || !steady(dates))
          continue;
        const usual = usualDay(dates).day;
        const j = result.findIndex(
          (next, j2) => j2 !== i2 && previous.at(-1).date < next[0].date && cadenceFor(next.map((p) => p.date), true) === cadence && steady(next.map((p) => p.date)) && distance(usualDay(next.map((p) => p.date)).day, usual) <= 5 && period(next[0].date, usual) - period(previous.at(-1).date, usual) === CADENCES[cadence].months && cadenceFor([...dates, ...next.map((p) => p.date)]) === cadence
        );
        if (j < 0)
          continue;
        result[i2] = previous.concat(result[j]);
        result.splice(j, 1);
        changed = true;
        break;
      }
    }
    return result;
  }
  function standaloneSeries(payments) {
    return mergePriceSteps(amountSeries(payments.slice().sort(chronological))).map((anchors) => ({
      payments: anchors,
      anchors,
      cadence: cadenceFor(anchors.map((p) => p.date))
    }));
  }
  function splitCombined(payments) {
    const series = standaloneSeries(payments);
    const byPrice = series.slice().sort((a, b) => a.anchors.at(-1).cents - b.anchors.at(-1).cents);
    const bases = byPrice.filter((s) => s.cadence === "monthly" || s.cadence === "quarterly");
    const lenders = byPrice.filter((s) => s.cadence === "halfYearly" || s.cadence === "yearly");
    const lent = /* @__PURE__ */ new Set();
    const irregular = series.flatMap((s) => s.cadence ? [] : s.payments).sort(chronological);
    for (const base of bases) {
      const { anchors } = base;
      const months = CADENCES[base.cadence].months;
      const usual = usualDay(anchors.map((p) => p.date)).day;
      const slotFor = (p) => period(p.date, usual);
      const first = slotFor(anchors[0]);
      const last2 = slotFor(anchors.at(-1));
      const occupied = new Set(anchors.map(slotFor));
      const augmented = anchors.slice();
      const priceAt = (p) => anchors.filter((a) => a.date <= p.date).at(-1)?.cents ?? anchors[0].cents;
      const onDay = (p) => distance(new Date(p.date).getUTCDate(), usual) <= 5;
      const inStep = (near, slot) => near.every((a) => onDay(a) && (slot - slotFor(a)) % months === 0);
      const canFill = (p, slot) => !occupied.has(slot) && slot >= first - months && slot <= last2 + months && inStep(anchors.filter((a) => a.date <= p.date).slice(-2), slot) && inStep(anchors.filter((a) => a.date > p.date).slice(0, 2), slot) && onDay(p) && p.cents > priceAt(p);
      const fill2 = (p) => {
        occupied.add(slotFor(p));
        augmented.push({ ...p, cents: priceAt(p) });
      };
      for (const lender of lenders) {
        if (lent.has(lender))
          continue;
        const slots = lender.anchors.map(slotFor);
        if (new Set(slots).size !== slots.length || !lender.anchors.every((p, i2) => canFill(p, slots[i2])))
          continue;
        const extras = lender.anchors.map((p) => ({ ...p, cents: p.cents - priceAt(p) }));
        const runs = mergePriceSteps(amountSeries(extras));
        if (runs.length !== 1 || cadenceFor(extras.map((p) => p.date)) !== lender.cadence)
          continue;
        lender.anchors.forEach(fill2);
        lender.payments = extras;
        lent.add(lender);
      }
      for (const p of irregular)
        if (canFill(p, slotFor(p)))
          fill2(p);
      base.payments = augmented.sort(chronological);
    }
    return series;
  }
  function fixedCostEntries(dashboard, marks = []) {
    return entriesForSeries(dashboard, marks, splitCombined);
  }
  function entriesForSeries(dashboard, marks, findSeries) {
    const bank = dashboard.transactions.filter((t) => t.receiptId === void 0 && t.coveredBy === void 0 && t.uncountedCurrency === void 0);
    const reference2 = bank.map((p) => p.date).sort().at(-1);
    if (!reference2)
      return [];
    const categories = new Map([...dashboard.categories, ...dashboard.incomeBuckets].map((c) => [c.name, c]));
    const groups2 = /* @__PURE__ */ new Map();
    bank.filter(
      (row) => row.nameKey && !row.cashWithdrawal && (row.counted ?? row.amount) !== 0 && categories.get(row.categoryName)?.kind !== "transfer" && (row.categoriesIn.length || row.incomeBuckets.length) && Number.isFinite(date(row.date))
    ).forEach(
      (row) => {
        const key = row.nameKey + "" + (row.amount < 0 ? "expenses" : "income");
        const group = groups2.get(key) ?? [];
        group.push(
          {
            row,
            cents: Math.round(Math.abs(row.counted ?? row.amount) * 100),
            date: date(row.date)
          }
        );
        groups2.set(key, group);
      }
    );
    return [...groups2.keys()].sort().flatMap(
      (key) => {
        const series = findSeries(groups2.get(key));
        return series.flatMap(
          (s) => {
            const { cadence, payments, anchors } = s;
            if (!cadence)
              return [];
            const newest = payments.at(-1).row;
            const first = payments[0].row.date;
            if (CADENCES[cadence].months >= 6 && series.some(
              (other) => !other.cadence && other.payments.some((p) => p.row.date >= first && p.row.date <= newest.date)
            ))
              return [];
            const side = newest.amount < 0 ? "expenses" : "income";
            const names2 = side === "expenses" ? newest.categoriesIn : newest.incomeBuckets;
            const category = categories.get(names2.includes(newest.categoryName) ? newest.categoryName : names2[0]);
            if (!category)
              return [];
            const stored = marks.filter(
              (m) => m.side === side && m.cadence === cadence && anchors.some((p) => p.row.id === m.anchor)
            );
            const anchor = anchors.slice().sort(
              (a, b) => (a.row.ledgerSequence ?? Number.MAX_SAFE_INTEGER) - (b.row.ledgerSequence ?? Number.MAX_SAFE_INTEGER)
            )[0].row;
            const mark = stored[0] ?? {
              key: anchor.fixedCostKey ?? anchor.nameKey,
              side,
              cadence,
              anchor: anchor.id
            };
            const cents7 = payments.at(-1).cents;
            const monthlyCents = Math.round(cents7 / CADENCES[cadence].months);
            return [
              {
                id: markID(mark),
                mark,
                newest,
                category,
                name: newest.place,
                side,
                cadence,
                cents: cents7,
                monthlyCents,
                amount: cents7 / 100,
                monthlyEquivalent: monthlyCents / 100,
                count: payments.length,
                first,
                last: newest.date,
                nextDue: nextFixedDay(newest.date, cadence),
                running: gap(date(newest.date), date(reference2)) <= CADENCES[cadence].grace,
                notFixed: !!stored.length,
                exclusionIDs: stored.map(markID),
                ids: payments.slice().reverse().map((p) => p.row.id)
              }
            ];
          }
        );
      }
    );
  }
  function fixedCostList(entries, side) {
    const rows = entries.filter((e) => e.side === side);
    const ranked = (a, b) => b.monthlyCents - a.monthlyCents || a.name.localeCompare(b.name) || a.id.localeCompare(b.id);
    const running = rows.filter((e) => e.running && !e.notFixed).sort(ranked);
    const monthlyCents = running.reduce((n, e) => n + e.monthlyCents, 0);
    return {
      running,
      ended: rows.filter((e) => !e.running && !e.notFixed).sort((a, b) => b.last.localeCompare(a.last) || a.id.localeCompare(b.id)),
      takenOut: rows.filter((e) => e.notFixed).sort(ranked),
      monthlyCents,
      monthlyTotal: monthlyCents / 100,
      yearlyTotal: monthlyCents * 12 / 100
    };
  }
  function monthlyAverage(dashboard, side) {
    const barMonths = dashboard.overview.barMonthKeys && new Set(dashboard.overview.barMonthKeys);
    const leftOut = new Set(dashboard.months.filter((m) => m.coverage === "leftOut").map((m) => m.key));
    const rows = dashboard.transactions.filter((t) => !leftOut.has(t.month) && (barMonths?.has(t.month) ?? true));
    const dates = rows.filter((t) => t.uncountedCurrency === void 0).map((t) => t.date).sort();
    const hasExcluded = dates.length !== rows.length;
    if (hasExcluded && !dates.length)
      return null;
    const earliest = dates[0];
    const late = Number(earliest?.slice(8)) > 7;
    const from2 = hasExcluded ? earliest?.slice(0, 7) : void 0;
    const through = hasExcluded ? dates.at(-1)?.slice(0, 7) : void 0;
    const months = dashboard.months.filter((m) => m.coverage !== "leftOut" && (barMonths?.has(m.key) ?? true) && !m.partial && !(late && m.key === earliest?.slice(0, 7)) && (from2 === void 0 || m.key >= from2) && (through === void 0 || m.key <= through)).sort((a, b) => a.key.localeCompare(b.key));
    if (months.length < 2)
      return null;
    const cents7 = Math.round(
      months.reduce(
        (n, m) => n + Math.round((dashboard.byMonth[m.key]?.[side === "expenses" ? "expense" : "income"] ?? 0) * 100),
        0
      ) / months.length
    );
    return {
      cents: cents7,
      amount: cents7 / 100,
      count: months.length,
      first: months[0].key,
      last: months.at(-1).key,
      /** The counted months, oldest first: `count` of them, from `first` to `last`. A month in between can be missing. */
      months: months.map((m) => m.key)
    };
  }

  // src/engine/quick-sort.ts
  function quickSortGroups(transactions, descriptions = {}) {
    const groups2 = /* @__PURE__ */ new Map();
    for (const p of transactions) {
      if (p.categoryName !== "Uncategorised" || !p.nameKey || p.coveredBy || !(p.categoriesIn.length || p.incomeBuckets.length))
        continue;
      const key = p.nameKey + "" + (p.amount > 0 ? "income" : "spend");
      const group = groups2.get(key) ?? [];
      group.push(p);
      groups2.set(key, group);
    }
    return [...groups2].map(
      ([key, rows]) => {
        rows = rows.slice().sort((a, b) => a.date.localeCompare(b.date) || a.id.localeCompare(b.id));
        return {
          key,
          name: rows.at(-1).place,
          ids: rows.map((p) => p.id),
          count: rows.length,
          side: rows[0].amount > 0 ? "income" : "spend",
          total: rows.reduce((n, p) => n + Math.round(Math.abs(p.counted ?? p.amount) * 100), 0) / 100,
          first: rows[0].date,
          last: rows.at(-1).date,
          examples: [...new Set(rows.map((p) => descriptions[p.id] || p.bankName || p.place))].slice(0, 3)
        };
      }
    ).sort((a, b) => b.count - a.count || b.total - a.total || a.key.localeCompare(b.key));
  }

  // src/engine/ledger-dashboard.ts
  var emptyLedgerSettings = () => ({
    fixedCostMarks: [],
    names: {},
    links: {},
    paymentNames: {},
    ownNames: true,
    subtractPaybacks: true,
    revision: 0,
    cashEntries: [],
    learned: {}
  });
  function ledgerShopIdentities(payments, settings) {
    const keys = payments.map(merchantKey);
    const probes = payments.map((p) => merchantKey({
      counterparty: p.counterparty || p.description
    }));
    const universe = [...keys, ...probes, ...Object.keys(settings.names), ...Object.keys(settings.learned)];
    const resolved = shopIdentities(universe);
    return {
      keys,
      identities: new Map(universe.map((key, i2) => [key, resolved[i2]]))
    };
  }
  function buildLedgerDashboard(source, payments, settings = emptyLedgerSettings(), today = "") {
    const home = homeCurrency(source.homeCurrency);
    if (settings.homeCurrency != null && homeCurrency(settings.homeCurrency) !== home) {
      throw new Error("Ledger settings and dashboard source must use the same home currency.");
    }
    const splitPurchases = new Set(source.splitPaypalPurchaseIds);
    const dashboard = buildDashboard2(source);
    const { keys, identities: identityFor } = ledgerShopIdentities(payments, settings);
    const identities = keys.map((key) => identityFor.get(key));
    const rules = /* @__PURE__ */ new Map();
    for (const key of Object.keys(settings.names).sort()) {
      const identity = identityFor.get(key);
      if (!rules.has(identity))
        rules.set(identity, settings.names[key]);
    }
    const byId = new Map(payments.map((p, i2) => [p.id, {
      p,
      key: keys[i2],
      identity: identities[i2]
    }]));
    const bankNames = /* @__PURE__ */ new Map();
    for (const t of dashboard.transactions) {
      const info = byId.get(t.id);
      if (!info?.identity || t.receiptId || cardMerchant(t.place))
        continue;
      if (identityFor.get(merchantKey({
        counterparty: t.place
      })) === info.identity)
        bankNames.set(info.identity, t.place);
    }
    const reclassified = new Set(dashboard.categoryChangedPaymentIds);
    const transactions = dashboard.transactions.map(
      (t) => {
        const info = byId.get(t.id);
        if (!info)
          return {
            ...t,
            merchant: void 0,
            fixedCostKey: void 0,
            categorySource: void 0,
            isOwnName: false,
            nameKey: void 0,
            bankName: t.place,
            ownName: null,
            paymentOwnName: null,
            shopOwnName: null,
            ledgerSequence: void 0,
            paybackEligible: false
          };
        const paymentName = (Object.hasOwn(settings.paymentNames, t.id) ? settings.paymentNames[t.id] : void 0) ?? info.p.ownName;
        const shopName = Object.hasOwn(settings.names, info.key) ? settings.names[info.key] : rules.get(info.identity);
        const effective = paymentName === t.place ? void 0 : paymentName ?? shopName;
        const own = settings.ownNames ? effective : void 0;
        const place = t.receiptId ? t.place : own || bankNames.get(info.identity) || t.place;
        return {
          ...t,
          categorySource: info.p.categorySource,
          paybackEligible: !reclassified.has(t.id) && !splitPurchases.has(t.id) && isHome(info.p.currency, home) && !isCashWithdrawal(
            {
              ...info.p,
              description: info.p.description ?? "",
              externalId: t.id,
              category: t.categoryName,
              date: t.date,
              amount: t.amount,
              currency: info.p.currency ?? home
            }
          ) && !t.receiptId && !t.coveredBy && (t.categoriesIn.length > 0 || t.incomeBuckets.length > 0) && t.amount !== 0,
          place,
          bankName: t.place,
          merchant: info.identity,
          nameKey: own ? "own:" + own.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase().normalize("NFC") : info.identity ? "merchant:" + info.identity : "bank:" + t.place,
          isOwnName: !!own,
          ownName: effective ?? null,
          paymentOwnName: paymentName ?? null,
          shopOwnName: shopName ?? null,
          fixedCostKey: info.key ? "merchant:" + info.key : "bank:" + t.place,
          ledgerSequence: info.p.sequence
        };
      }
    );
    const named = {
      ...dashboard,
      transactions
    };
    const entries = fixedCostEntries(named, settings.fixedCostMarks);
    const groups2 = /* @__PURE__ */ new Map();
    for (const p of transactions) {
      if (!p.nameKey || p.coveredBy || !(p.categoriesIn.length || p.incomeBuckets.length))
        continue;
      const rows = groups2.get(p.nameKey) ?? [];
      rows.push(p);
      groups2.set(p.nameKey, rows);
    }
    const nameGroups = Object.fromEntries(
      [...groups2].map(
        ([key, rows]) => {
          const ordered = rows.slice().sort(
            (a, b) => b.date.localeCompare(a.date) || (a.ledgerSequence ?? 0) - (b.ledgerSequence ?? 0)
          );
          const amounts = (payments2) => {
            const cents7 = (total, payment) => total + Math.round(Math.abs(payment.counted ?? payment.amount) * 100);
            return {
              moneyOut: payments2.filter((payment) => payment.amount < 0).reduce(cents7, 0) / 100,
              moneyIn: payments2.filter((payment) => payment.amount > 0).reduce(cents7, 0) / 100
            };
          };
          const months = dashboard.months.map((month) => {
            const payments2 = rows.filter((payment) => payment.month === month.key);
            return [month.key, { ...amounts(payments2), count: payments2.length }];
          });
          const aliases2 = ordered.flatMap((payment) => [
            payment.place,
            payment.bankName,
            payment.ownName,
            payment.paymentOwnName,
            payment.shopOwnName
          ].filter((name) => !!name));
          return [
            key,
            {
              key,
              name: ordered[0].place,
              rows: ordered.map((p) => p.id),
              count: rows.length,
              ...amounts(rows),
              months: Object.fromEntries(months),
              names: [...new Set(aliases2)],
              newestDate: ordered[0].date
            }
          ];
        }
      )
    );
    const summed = /* @__PURE__ */ new Map();
    for (const row of transactions) {
      if (!row.nameKey || row.coveredBy)
        continue;
      for (const [side, names2] of [["spend", row.categoriesIn], ["income", row.incomeBuckets]])
        for (const category of names2) {
          const listKey = JSON.stringify([category, row.month, side]);
          const groups3 = summed.get(listKey) ?? /* @__PURE__ */ new Map();
          const rows = groups3.get(row.nameKey) ?? [];
          rows.push(row);
          groups3.set(row.nameKey, rows);
          summed.set(listKey, groups3);
        }
    }
    const summedLists = Object.fromEntries(
      [...summed].map(
        ([listKey, groups3]) => {
          const [category, month, side] = JSON.parse(listKey);
          const rows = [...groups3].map(
            ([key, rows2]) => ({
              key,
              name: rows2.at(-1).place,
              ids: rows2.map((p) => p.id),
              count: rows2.length,
              amount: rows2.reduce((n, p) => n + Math.round((p.counted ?? p.amount) * 100), 0) / 100,
              latest: rows2.at(-1).date,
              covered: false
            })
          );
          for (const row of transactions)
            if (row.coveredBy && row.month === month && (side === "spend" ? row.categoriesIn : row.incomeBuckets).includes(category)) {
              rows.push(
                {
                  key: "covered:" + row.id,
                  name: row.place,
                  ids: [],
                  count: 1,
                  amount: row.counted ?? row.amount,
                  latest: row.date,
                  covered: true
                }
              );
            }
          return [listKey, rows.sort((a, b) => b.latest.localeCompare(a.latest) || a.key.localeCompare(b.key))];
        }
      )
    );
    const barMonths = dashboard.overview.barMonthKeys && new Set(dashboard.overview.barMonthKeys);
    const defaultMonths = dashboard.months.filter((month) => month.coverage !== "leftOut" && (barMonths?.has(month.key) ?? true));
    const latest = defaultMonths.at(-1);
    const previous = defaultMonths.at(-2);
    const currentMonth = latest?.partial && Number(today.slice(8)) <= 7 && previous ? previous.key : latest?.key ?? null;
    return {
      ...named,
      today,
      currentMonth,
      nameGroups,
      summedLists,
      quickSort: quickSortGroups(transactions, Object.fromEntries(payments.map((p) => [p.id, p.description || ""]))),
      ownNames: settings.ownNames,
      // Only when switched off, so the default dashboard's JSON stays as it was.
      ...settings.subtractPaybacks === false ? { subtractPaybacks: false } : {},
      monthlyAverage: {
        expenses: monthlyAverage(named, "expenses"),
        income: monthlyAverage(named, "income")
      },
      fixedCosts: {
        expenses: fixedCostList(entries, "expenses"),
        income: fixedCostList(entries, "income")
      }
    };
  }

  // src/engine/payback-plan.ts
  var centAmount = (n) => typeof n === "number" && Number.isFinite(n) && Number.isSafeInteger(Math.round(n * 100)) && Math.abs(n * 100 - Math.round(n * 100)) < 1e-7;
  var cents6 = (n) => Math.round(n * 100);
  var remaining = (p) => Math.max(0, cents6(Math.abs(p.amount)) - [...p.paidBackBy ?? [], ...p.paysBack ?? []].reduce((n, link) => n + cents6(link.amount), 0));
  var compare5 = (a, b) => a.date.localeCompare(b.date) || (a.ledgerSequence ?? 0) - (b.ledgerSequence ?? 0) || a.id.localeCompare(b.id);
  function paybackChoices(dashboard, ids) {
    const wanted = new Set(ids);
    const selected = dashboard.transactions.filter((p) => wanted.has(p.id));
    if (!ids.length || wanted.size !== ids.length || selected.length !== ids.length || new Set(selected.map((p) => Math.sign(p.amount))).size !== 1)
      throw new Error("invalid-payment");
    const group = selected.filter((p) => p.paybackEligible && remaining(p) > 0).sort(compare5);
    if (!group.length)
      throw new Error("invalid-payment");
    const incoming = group[0].amount > 0;
    const total = group.reduce((n, p) => n + remaining(p), 0);
    const first = Date.parse(group[0].date);
    const last2 = Date.parse(group.at(-1).date);
    const candidates = dashboard.transactions.filter((p) => p.paybackEligible && remaining(p) > 0 && p.amount > 0 !== incoming).sort((a, b) => -compare5(a, b));
    const suggestions = candidates.flatMap(
      (candidate) => {
        const days = (Date.parse(candidate.date) - last2) / 864e5;
        const date2 = Date.parse(candidate.date);
        if (date2 < first - (incoming ? 120 : 30) * 864e5 || date2 > last2 + (incoming ? 30 : 120) * 864e5)
          return [];
        let fits;
        if (group.length === 1) {
          const expense = incoming ? candidate : group[0];
          const payer = incoming ? group[0] : candidate;
          const rest = remaining(expense);
          const original = cents6(Math.abs(expense.amount));
          fits = [
            ["whole", original],
            ["half", Math.round(original / 2)],
            ["third", Math.round(original / 3)],
            ["quarter", Math.round(original / 4)],
            ["rest", rest]
          ];
          const match2 = fits.find(([, n]) => n > 0 && n <= rest && Math.abs(remaining(payer) - n) <= 1);
          return [
            {
              id: candidate.id,
              fit: match2?.[0] ?? null,
              amount: Math.min(remaining(payer), rest, match2?.[1] ?? Infinity) / 100,
              distance: Math.abs(days)
            }
          ];
        }
        fits = incoming ? [["whole", total], ["half", total * 2]] : [
          ["whole", total],
          ["half", Math.round(total / 2)],
          ["third", Math.round(total / 3)],
          ["quarter", Math.round(total / 4)]
        ];
        const match = fits.find(([, n]) => n > 0 && Math.abs(remaining(candidate) - n) <= 1);
        return [
          {
            id: candidate.id,
            fit: match?.[0] ?? null,
            amount: Math.min(remaining(candidate), total) / 100,
            distance: Math.abs(days)
          }
        ];
      }
    ).sort(
      (a, b) => Number(!!b.fit) - Number(!!a.fit) || a.distance - b.distance || dashboard.transactions.find((p) => p.id === b.id).date.localeCompare(
        dashboard.transactions.find((p) => p.id === a.id).date
      ) || a.id.localeCompare(b.id)
    ).slice(0, 8);
    return {
      group,
      candidates,
      suggestions,
      rest: total / 100,
      skipped: selected.length - group.length
    };
  }
  function planPaybacks(dashboard, ids, others, typedAmount) {
    const choices = paybackChoices(dashboard, ids);
    const selected = new Set(others);
    if (selected.size !== others.length || !others.length)
      throw new Error("invalid-payment");
    const picked = choices.candidates.filter((p2) => selected.has(p2.id));
    if (picked.length !== others.length)
      throw new Error("invalid-payment");
    const expenses = (choices.group[0].amount < 0 ? choices.group : picked).slice().sort(compare5);
    const paymentsIn = (choices.group[0].amount > 0 ? choices.group : picked).slice().sort(compare5);
    if (typedAmount !== void 0 && (expenses.length !== 1 || paymentsIn.length !== 1 || !centAmount(typedAmount) || typedAmount <= 0 || cents6(typedAmount) > Math.min(remaining(expenses[0]), remaining(paymentsIn[0]))))
      throw new Error("invalid-amount");
    const open = expenses.map(remaining);
    const available = paymentsIn.map(remaining);
    const originalOpen = open.slice();
    const originalAvailable = available.slice();
    const links = [];
    let e = 0;
    let p = 0;
    while (e < expenses.length && p < paymentsIn.length) {
      if (!open[e]) {
        e++;
        continue;
      }
      if (!available[p]) {
        p++;
        continue;
      }
      const amount2 = typedAmount === void 0 ? Math.min(open[e], available[p]) : cents6(typedAmount);
      const from2 = paymentsIn[p];
      const to = expenses[e];
      const previous = from2.paysBack?.find((link) => link.payment === to.id)?.amount ?? 0;
      links.push(
        {
          from: from2.id,
          to: to.id,
          amount: amount2 / 100,
          totalAmount: (cents6(previous) + amount2) / 100
        }
      );
      open[e] -= amount2;
      available[p] -= amount2;
      if (typedAmount !== void 0)
        break;
    }
    return {
      links,
      expenses: expenses.map(
        (p2, i2) => ({
          id: p2.id,
          amount: (originalOpen[i2] - open[i2]) / 100,
          rest: open[i2] / 100
        })
      ),
      paymentsIn: paymentsIn.map(
        (p2, i2) => ({
          id: p2.id,
          amount: (originalAvailable[i2] - available[i2]) / 100,
          rest: available[i2] / 100
        })
      ),
      linked: links.reduce((n, l) => n + cents6(l.amount), 0) / 100,
      stillOpen: open.reduce((a, b) => a + b, 0) / 100,
      staysIncome: available.reduce((a, b) => a + b, 0) / 100
    };
  }
  function applyPlan(links, plan) {
    const result = JSON.parse(JSON.stringify(links));
    for (const link of plan.links) {
      if (!Object.hasOwn(result, link.from))
        Object.defineProperty(
          result,
          link.from,
          {
            value: [],
            enumerable: true,
            configurable: true,
            writable: true
          }
        );
      const rows = result[link.from];
      const i2 = rows.findIndex((l) => l.payment === link.to);
      if (i2 < 0)
        rows.push({
          payment: link.to,
          amount: link.totalAmount
        });
      else
        rows[i2].amount = link.totalAmount;
    }
    return result;
  }

  // src/engine/selection.ts
  function selectionSummary(transactions, ids, target) {
    const selected = new Set(ids);
    const rows = transactions.filter((p) => selected.has(p.id) && !p.coveredBy);
    if (rows.length !== selected.size || !rows.length || new Set(rows.map((p) => Math.sign(p.amount))).size !== 1)
      throw new Error("invalid-selection");
    const shops = new Set(rows.map((p) => p.merchant).filter(Boolean));
    const others = transactions.filter(
      (p) => !selected.has(p.id) && p.merchant && shops.has(p.merchant) && Math.sign(p.amount) === Math.sign(rows[0].amount) && !["manual", "structural", "receipt"].includes(p.categorySource || "") && (p.categoriesIn.length || p.incomeBuckets.length) && p.categoryName !== target
    );
    return {
      ids: rows.map((p) => p.id),
      count: rows.length,
      side: rows[0].amount > 0 ? "income" : "spend",
      total: rows.reduce((n, p) => n + Math.round(Math.abs(p.counted ?? p.amount) * 100), 0) / 100,
      shops: shops.size,
      otherCount: others.length,
      otherIDs: others.map((p) => p.id)
    };
  }

  // src/engine/index.ts
  var version = "0.2.0";
  function isoDates(file) {
    return {
      ...file,
      transactions: file.transactions.map(({ bookingDate, valueDate, ...txn }) => ({
        ...txn,
        bookingDate: bookingDate.toISOString(),
        ...valueDate === void 0 ? {} : { valueDate: valueDate?.toISOString() ?? null }
      }))
    };
  }
  function refusingOnlyWithCodes(read2, unreadable) {
    try {
      return read2();
    } catch (error) {
      if (error instanceof BankFileError) throw error;
      if (error instanceof ImportFileError) {
        const code = error.key === "camtDocument" || error.key === "camtType" ? "camt" : error.key === "invalidFile" ? "unknown" : "headerMismatch";
        throw new BankFileError(code, error.message);
      }
      throw new BankFileError(unreadable, unreadable === "camt" ? "This XML file is not a CAMT bank statement (camt.052, .053 or .054)." : "This file could not be read. Download the file again.");
    }
  }
  var parseVrBankCsv2 = (text2) => refusingOnlyWithCodes(() => finishedFile(isoDates(parseVrBankCsv(text2))), "unknown");
  var parseCamt2 = (text2) => refusingOnlyWithCodes(() => finishedFile(isoDates(parseCamt(text2))), "camt");
  var parsePaypalCsv3 = (text2) => refusingOnlyWithCodes(() => finishedFile(isoDates(parsePaypalCsv2(text2))), "unknown");
  var readBankFile2 = (...args) => finishedFile(readBankFile(...args));
  var readBankText2 = (...args) => finishedFile(readBankText(...args));
  var readCsv2 = (...args) => finishedFile(readCsv(...args));
  var guessCsvLayout2 = (...args) => finishedPreview(guessCsvLayout(...args));
  var readCamt2 = (...args) => finishedFile(readCamt(...args));
  var readMt9402 = (...args) => finishedFile(readMt940(...args));
  var readingsOfUnknownFile2 = (...args) => readingsOfUnknownFile(...args).map(finishedPreview);
  var readReceipt2 = (...args) => finishedReceipt(readReceipt(...args));
  return __toCommonJS(index_exports);
})();
globalThis.AresiumEngine = __AresiumEngine;
