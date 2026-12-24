# HTML and CSS: everyday tasks

Short answers to the things people do most often when building a web page: the page skeleton, centering, layouts with flexbox and grid, responsive design, forms and common styling.

## Start an HTML page

```html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Page title</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <header><h1>Heading</h1></header>
  <main>
    <p>Text with a <a href="https://example.com">link</a> and an image:</p>
    <img src="photo.jpg" alt="What the photo shows" width="600" height="400">
  </main>
  <script src="main.js" defer></script>
</body>
</html>
```

## Center an element with CSS

Horizontally and vertically inside its parent, with flexbox or grid:

```css
.parent {
  display: flex;
  justify-content: center;   /* horizontal */
  align-items: center;       /* vertical */
  min-height: 100vh;         /* the parent needs a height to center in */
}

.parent-grid {
  display: grid;
  place-items: center;
  min-height: 100vh;
}
```

Other cases:

```css
.block {                     /* a block with a width, horizontally only */
  width: 600px;
  max-width: 100%;
  margin: 0 auto;
}

.text { text-align: center; }          /* text and inline elements */

.overlay {                   /* on top of the page, whatever its size */
  position: fixed;
  top: 50%;
  left: 50%;
  transform: translate(-50%, -50%);
}
```

## Lay out a row with flexbox in CSS

```css
.row {
  display: flex;
  gap: 16px;
  justify-content: space-between;   /* main axis: flex-start, center, space-between, space-around */
  align-items: center;              /* cross axis: stretch, flex-start, center, flex-end */
  flex-wrap: wrap;                  /* move items to the next line when there is no room */
}

.row > .grow { flex: 1; }           /* takes the free space */
.row > .fixed { flex: 0 0 200px; }  /* stays 200px wide */
.column { display: flex; flex-direction: column; }
```

## Build a grid of columns with CSS grid

```css
.grid {
  display: grid;
  grid-template-columns: repeat(3, 1fr);    /* three equal columns */
  gap: 16px;
}

.cards {                                    /* as many columns as fit, each at least 220px */
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
  gap: 16px;
}

.layout {                                   /* sidebar and content */
  display: grid;
  grid-template-columns: 240px 1fr;
  min-height: 100vh;
}

.wide { grid-column: span 2; }              /* an item across two columns */
```

## Make a page responsive with media queries in CSS

```css
.sidebar { display: none; }

@media (min-width: 768px) {                 /* from tablets up */
  .sidebar { display: block; }
  .layout { grid-template-columns: 240px 1fr; }
}

@media (prefers-color-scheme: dark) {
  body { background: #111; color: #eee; }
}

img, video { max-width: 100%; height: auto; }      /* media never wider than its box */
h1 { font-size: clamp(1.5rem, 4vw, 3rem); }        /* grows with the window, within limits */
```

## Select elements in CSS

```css
p { }                    /* by tag */
.note { }                /* by class */
#main { }                /* by id */
nav a { }                /* a link anywhere inside nav */
ul > li { }              /* direct children only */
h2 + p { }               /* the paragraph right after an h2 */
a:hover, a:focus { }     /* states */
li:first-child { }
li:nth-child(odd) { }
input[type="email"] { }  /* by attribute */
p::first-line { }        /* a part of an element */
.card:not(.active) { }
```

## Understand the box model in CSS

Every element is a box: content, then padding, then border, then margin. With `box-sizing: border-box` the width includes padding and border, which is easier to work with.

```css
*, *::before, *::after { box-sizing: border-box; }

.card {
  width: 300px;
  padding: 16px;                 /* space inside the border */
  border: 1px solid #ccc;
  margin: 24px auto;             /* space outside, auto centers horizontally */
  border-radius: 8px;
  box-shadow: 0 2px 8px rgba(0, 0, 0, 0.15);
}
```

## Position an element in CSS

```css
.parent { position: relative; }            /* the reference for absolute children */

.badge {
  position: absolute;                      /* taken out of the flow */
  top: 8px;
  right: 8px;
}

.header {
  position: sticky;                        /* scrolls until it reaches the top, then stays */
  top: 0;
  z-index: 10;
}

.chat-button {
  position: fixed;                         /* relative to the window */
  bottom: 16px;
  right: 16px;
}
```

## Style text and use custom properties in CSS

```css
:root {
  --accent: #2563eb;
  --space: 16px;
}

body {
  font-family: system-ui, -apple-system, "Segoe UI", Roboto, sans-serif;
  font-size: 1rem;
  line-height: 1.5;
  color: #222;
}

a { color: var(--accent); text-decoration: none; }
a:hover { text-decoration: underline; }

.truncate {                                /* one line that ends with "..." */
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}
```

## Hide an element in CSS

```css
.gone { display: none; }               /* takes no space, not read by screen readers */
.invisible { visibility: hidden; }     /* keeps its space */
.faded { opacity: 0; }                 /* keeps its space and still reacts to clicks */
```

## Animate a change in CSS

```css
.button {
  background: #2563eb;
  transition: background 0.2s ease, transform 0.2s ease;
}
.button:hover {
  background: #1d4ed8;
  transform: translateY(-2px);
}

@keyframes spin {
  to { transform: rotate(360deg); }
}
.spinner {
  width: 24px;
  height: 24px;
  border: 3px solid #ddd;
  border-top-color: #2563eb;
  border-radius: 50%;
  animation: spin 1s linear infinite;
}
```

## Build a form in HTML

```html
<form action="/signup" method="post">
  <label for="email">Email</label>
  <input id="email" name="email" type="email" required placeholder="you@example.com">

  <label for="password">Password</label>
  <input id="password" name="password" type="password" minlength="8" required>

  <label for="plan">Plan</label>
  <select id="plan" name="plan">
    <option value="free">Free</option>
    <option value="pro">Pro</option>
  </select>

  <label><input type="checkbox" name="news" value="yes"> Send me news</label>

  <textarea name="note" rows="3"></textarea>
  <button type="submit">Sign up</button>
</form>
```

Each `label` belongs to the input whose `id` equals its `for`. The browser checks `required`, `type="email"` and `minlength` before it sends the form.

## Build a table and lists in HTML

```html
<table>
  <thead>
    <tr><th>Name</th><th>Age</th></tr>
  </thead>
  <tbody>
    <tr><td>Ann</td><td>31</td></tr>
    <tr><td>Bob</td><td>27</td></tr>
  </tbody>
</table>

<ul>
  <li>A bullet</li>
</ul>
<ol>
  <li>A numbered step</li>
</ol>
```

```css
table { border-collapse: collapse; width: 100%; }
th, td { border: 1px solid #ccc; padding: 8px; text-align: left; }
tbody tr:nth-child(even) { background: #f6f6f6; }
```

## Make a navigation bar with HTML and CSS

```html
<nav class="nav">
  <a class="brand" href="/">Site</a>
  <ul>
    <li><a href="/docs">Docs</a></li>
    <li><a href="/about">About</a></li>
  </ul>
</nav>
```

```css
.nav {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding: 12px 24px;
}
.nav ul {
  display: flex;
  gap: 24px;
  list-style: none;
  margin: 0;
  padding: 0;
}
```

## Keep a footer at the bottom of the page with CSS

```css
body {
  min-height: 100vh;
  margin: 0;
  display: flex;
  flex-direction: column;
}
main { flex: 1; }            /* takes the free height, pushing the footer down */
```
