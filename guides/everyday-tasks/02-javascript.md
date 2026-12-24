# JavaScript: everyday tasks

Short answers to the things people do most often in JavaScript: arrays, objects, strings, JSON, waiting for results, web requests, the page (DOM) and files in Node.js. The examples run in current browsers and in Node.js 18 or newer.

## Reverse, sort and filter an array in JavaScript

`reverse()` and `sort()` change the array itself. Copy it first with `[...array]`, or use `toReversed()` and `toSorted()` (Node.js 20+, current browsers).

```js
const numbers = [5, 2, 10, 1];

[...numbers].reverse();                 // [1, 10, 2, 5]
[...numbers].sort((a, b) => a - b);     // [1, 2, 5, 10]   numbers need a compare function
[...numbers].sort((a, b) => b - a);     // [10, 5, 2, 1]
numbers.filter(n => n > 2);             // [5, 10]

const people = [{ name: "Bob", age: 27 }, { name: "Ann", age: 31 }];
people.sort((a, b) => a.name.localeCompare(b.name));   // by text
people.sort((a, b) => a.age - b.age);                  // by number
```

Without a compare function `sort()` compares as text, so `[5, 2, 10, 1].sort()` gives `[1, 10, 2, 5]`.

## Map, find, sum and group an array in JavaScript

```js
const prices = [5, 12, 8];

prices.map(p => p * 2);                    // [10, 24, 16]
prices.find(p => p > 6);                   // 12   the first match, or undefined
prices.findIndex(p => p > 6);              // 1
prices.includes(8);                        // true
prices.some(p => p > 10);                  // true
prices.every(p => p > 10);                 // false
prices.reduce((sum, p) => sum + p, 0);     // 25

const words = ["apple", "avocado", "banana"];
const byLetter = {};
for (const w of words) (byLetter[w[0]] ??= []).push(w);
// { a: ['apple', 'avocado'], b: ['banana'] }
```

## Remove duplicates from an array in JavaScript

```js
const items = ["b", "a", "b", "c", "a"];
const unique = [...new Set(items)];        // ['b', 'a', 'c']
```

## Loop over an array or an object in JavaScript

```js
const names = ["Ann", "Bob"];
for (const name of names) console.log(name);
names.forEach((name, i) => console.log(i, name));

const ages = { Ann: 31, Bob: 27 };
for (const [name, age] of Object.entries(ages)) console.log(name, age);
Object.keys(ages);      // ['Ann', 'Bob']
Object.values(ages);    // [31, 27]
```

## Copy, merge and read parts of an object in JavaScript

```js
const user = { name: "Ann", address: { city: "Oslo" } };

const copy = { ...user, name: "Bob" };       // a shallow copy with one change
const deep = structuredClone(user);          // a deep copy
const { name, address: { city } } = user;    // destructuring: name = 'Ann', city = 'Oslo'
const zip = user.address?.zip ?? "unknown";  // no error when a part is missing
delete copy.name;
"name" in user;                              // true
```

## Split, join, replace and trim strings in JavaScript

```js
const s = "  one, two,three  ";

s.trim();                                   // 'one, two,three'
s.split(",").map(p => p.trim());            // ['one', 'two', 'three']
["a", "b", "c"].join("-");                  // 'a-b-c'
s.replace("two", "2");                      // the first match only
s.replaceAll(",", ";");
s.includes("two"), s.trim().startsWith("one");
s.toUpperCase(), s.toLowerCase();
[..."abc"].reverse().join("");              // 'cba'   reverse a string
`Total: ${(3.14159).toFixed(2)}`;           // 'Total: 3.14'
"7".padStart(3, "0");                       // '007'
```

## Convert between text and numbers in JavaScript

```js
Number("42");            // 42
Number("4x");            // NaN, test with Number.isNaN(value)
parseInt("42px", 10);    // 42
parseFloat("3.5");       // 3.5
String(42), (255).toString(16);          // '42', 'ff'
(1234567.891).toLocaleString("en-US");   // '1,234,567.891'
Math.round(3.14159 * 100) / 100;         // 3.14
```

## Read and write JSON in JavaScript

```js
const text = JSON.stringify({ name: "Ann", tags: ["a", "b"] }, null, 2);   // to text, indented
const data = JSON.parse(text);                                             // from text

try {
  JSON.parse("{not json}");
} catch (error) {
  console.log("bad JSON:", error.message);
}
```

## Wait for results with async and await in JavaScript

An `async` function returns a promise. `await` waits for a promise without blocking the page.

```js
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));

async function main() {
  await sleep(100);
  const [a, b] = await Promise.all([Promise.resolve(1), Promise.resolve(2)]);   // run together
  try {
    await Promise.reject(new Error("failed"));
  } catch (error) {
    console.log(error.message);      // 'failed'
  }
  return a + b;
}

main().then(result => console.log(result));   // 3
```

## Call a web API with fetch in JavaScript

```js
async function getRepo() {
  const response = await fetch("https://api.github.com/repos/nodejs/node");
  if (!response.ok) throw new Error(`HTTP ${response.status}`);
  return response.json();
}

async function createItem(item) {
  const response = await fetch("https://example.com/api/items", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(item),
  });
  return response.json();
}
```

`fetch` only rejects when the network fails. A 404 or 500 answer is a normal response, so check `response.ok`.

## Find and change elements on a page in JavaScript

```js
const button = document.querySelector("#save");          // the first match, or null
const items = document.querySelectorAll("ul.menu li");   // all matches

button.textContent = "Saved";
button.classList.add("done");
button.setAttribute("disabled", "");
button.style.display = "none";

const li = document.createElement("li");
li.textContent = "New item";
document.querySelector("ul.menu").append(li);
items[0]?.remove();
```

## React to a click or a form in JavaScript

```js
document.querySelector("#save").addEventListener("click", event => {
  console.log("clicked", event.target);
});

document.querySelector("form").addEventListener("submit", event => {
  event.preventDefault();                              // do not reload the page
  const data = Object.fromEntries(new FormData(event.target));
  console.log(data);
});

document.addEventListener("DOMContentLoaded", () => {
  // the page is ready
});
```

## Store data in the browser with localStorage in JavaScript

```js
localStorage.setItem("settings", JSON.stringify({ dark: true }));
const settings = JSON.parse(localStorage.getItem("settings") ?? "{}");
localStorage.removeItem("settings");
```

## Work with dates in JavaScript

```js
const now = new Date();
const day = new Date("2024-03-01T12:00:00Z");

now.toISOString();                                  // '2025-01-31T09:15:00.000Z'
day.toLocaleDateString("en-GB");                    // '01/03/2024'
Math.round((now - day) / 86_400_000);               // days between two dates
const tomorrow = new Date(now.getTime() + 86_400_000);
day.getFullYear(), day.getMonth() + 1, day.getDate();   // months count from 0
```

## Read and write a file in Node.js

```js
import { readFile, writeFile, appendFile } from "node:fs/promises";
import { createInterface } from "node:readline";
import { createReadStream } from "node:fs";

const text = await readFile("notes.txt", "utf8");
await writeFile("out.txt", "first line\n");
await appendFile("out.txt", "added later\n");

// line by line, for large files
for await (const line of createInterface({ input: createReadStream("notes.txt") })) {
  console.log(line);
}
```

Save this as a `.mjs` file, or set `"type": "module"` in `package.json`. In a CommonJS file use `const fs = require("node:fs")` and `fs.readFileSync("notes.txt", "utf8")`.

## Export and import between files in JavaScript

The file `math.js` exports names and one default:

```js
export function add(a, b) { return a + b; }
export const PI = 3.14159;
export default class Circle {}
```

The file `main.js` imports them:

```js
import Circle, { add, PI } from "./math.js";
```

In a page, load the file with `<script type="module" src="main.js"></script>`.

## Run code later or repeatedly in JavaScript

```js
const timer = setTimeout(() => console.log("once, after 1 s"), 1000);
const ticker = setInterval(() => console.log("every 2 s"), 2000);
clearTimeout(timer);
clearInterval(ticker);
```

## Debounce a function in JavaScript

Run a function only after calls have stopped for a while, for example while the user types.

```js
function debounce(fn, ms) {
  let timer;
  return (...args) => {
    clearTimeout(timer);
    timer = setTimeout(() => fn(...args), ms);
  };
}

const search = debounce(text => console.log("search for", text), 300);
```
