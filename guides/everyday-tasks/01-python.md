# Python: everyday tasks

Short answers to the things people do most often in Python 3: files, lists, dictionaries, strings, JSON, dates, errors, running programs and making web requests. Every example runs on Python 3.9 or newer with only the standard library.

## Read a file line by line in Python

Open the file in a `with` block and loop over it. The file is read one line at a time, so this also works for very large files, and it is closed when the block ends.

```python
with open("notes.txt", encoding="utf-8") as f:
    for line in f:
        line = line.rstrip("\n")   # the line still ends with its newline
        print(line)
```

To get all lines as a list in one go, use `lines = pathlib.Path("notes.txt").read_text(encoding="utf-8").splitlines()`.

## Read a whole file into a string in Python

```python
from pathlib import Path

text = Path("notes.txt").read_text(encoding="utf-8")
data = Path("photo.jpg").read_bytes()      # for a binary file
```

## Write and append to a file in Python

Mode `"w"` creates the file or empties it, mode `"a"` adds to its end.

```python
with open("out.txt", "w", encoding="utf-8") as f:
    f.write("first line\n")
    print("second line", file=f)

with open("out.txt", "a", encoding="utf-8") as f:
    f.write("added later\n")
```

## Reverse, sort and filter a list in Python

```python
numbers = [5, 2, 9, 1]

numbers[::-1]                   # [1, 9, 2, 5]   a reversed copy
list(reversed(numbers))         # the same
numbers.reverse()               # reverses the list itself

sorted(numbers)                 # [1, 2, 5, 9]   a sorted copy
sorted(numbers, reverse=True)   # [9, 5, 2, 1]
numbers.sort()                  # sorts the list itself

[n for n in numbers if n > 2]             # [5, 9]   filter
list(filter(lambda n: n > 2, numbers))    # the same with filter()
```

Sort by a field with `key`: `sorted(people, key=lambda p: p["age"])`, or by several fields with a tuple: `key=lambda p: (p["city"], -p["age"])`.

## Remove duplicates from a list in Python

```python
items = ["b", "a", "b", "c", "a"]

list(dict.fromkeys(items))   # ['b', 'a', 'c']   keeps the first of each, in order
sorted(set(items))           # ['a', 'b', 'c']   order is not kept by set, so sort
```

## Loop with an index, or over two lists at once, in Python

```python
names = ["Ann", "Bob"]
ages = [31, 27]

for i, name in enumerate(names, start=1):
    print(i, name)

for name, age in zip(names, ages):
    print(name, age)
```

## Use a dictionary in Python: get, set, loop, merge

```python
ages = {"Ann": 31, "Bob": 27}

ages["Cid"] = 40                 # add or change
ages.get("Dan", 0)               # 0, no error for a missing key
"Ann" in ages                    # True
del ages["Bob"]

for name, age in ages.items():
    print(name, age)

merged = {**ages, "Eve": 22}     # or: ages | {"Eve": 22} on Python 3.9+
by_age = sorted(ages.items(), key=lambda pair: pair[1], reverse=True)
```

## Count how often each item occurs in Python

```python
from collections import Counter

words = "the cat and the hat and the bat".split()
counts = Counter(words)
counts["the"]              # 3
counts.most_common(2)      # [('the', 3), ('and', 2)]
```

## Split, join, replace and trim strings in Python

```python
s = "  one, two,three  "

s.strip()                               # 'one, two,three'
[p.strip() for p in s.split(",")]       # ['one', 'two', 'three']
"-".join(["a", "b", "c"])               # 'a-b-c'
s.replace("two", "2")
s.upper(), s.lower(), s.title()
"two" in s                              # True
s.strip().startswith("one")             # True
"abc"[::-1]                             # 'cba'   reverse a string
```

## Format a string with values in Python (f-strings)

```python
name, price = "tea", 3.14159

f"{name} costs {price:.2f}"      # 'tea costs 3.14'
f"{1234567:,}"                   # '1,234,567'
f"{7:03d}"                       # '007'
f"{name!r:>10}"                  # "     'tea'"
f"{0.256:.1%}"                   # '25.6%'
```

## Convert between text and numbers in Python

```python
int("42"), float("3.5"), str(42)
int("ff", 16)            # 255
hex(255), bin(5)         # '0xff', '0b101'
round(3.14159, 2)        # 3.14

try:
    n = int("4x")
except ValueError:
    n = None             # the text is not a number
```

## Read and write JSON in Python

```python
import json

with open("data.json", encoding="utf-8") as f:
    data = json.load(f)                 # a dict or a list

data["seen"] = True

with open("data.json", "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, ensure_ascii=False)

text = json.dumps(data)                 # to a string
back = json.loads(text)                 # from a string
```

## Read and write a CSV file in Python

```python
import csv

with open("people.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):       # one dict per row, keys from the header
        print(row["name"], row["age"])

with open("out.csv", "w", newline="", encoding="utf-8") as f:
    writer = csv.writer(f)
    writer.writerow(["name", "age"])
    writer.writerows([["Ann", 31], ["Bob", 27]])
```

## List files in a folder in Python

```python
from pathlib import Path

for path in Path(".").iterdir():            # this folder only
    print(path.name, path.is_dir())

for path in Path(".").rglob("*.txt"):       # this folder and all below it
    print(path, path.stat().st_size)
```

## Check, create, copy, move and delete files in Python

```python
from pathlib import Path
import shutil

p = Path("out/report.txt")
p.exists(), p.is_file(), p.is_dir()
p.parent.mkdir(parents=True, exist_ok=True)   # create the folder if missing
p.write_text("hello", encoding="utf-8")

shutil.copy(p, "out/copy.txt")
shutil.move("out/copy.txt", "out/moved.txt")
Path("out/moved.txt").unlink()                # delete a file
shutil.rmtree("out")                          # delete a folder with all its content
```

## Handle errors with try and except in Python

Catch the most specific error you expect. `else` runs when nothing failed, `finally` always runs.

```python
try:
    with open("missing.txt") as f:
        text = f.read()
except FileNotFoundError:
    text = ""
except OSError as error:
    print("could not read:", error)
    raise                      # pass the same error on
else:
    print("read", len(text), "characters")
finally:
    print("done")
```

Raise your own with `raise ValueError("age must not be negative")`.

## Work with dates and times in Python

```python
from datetime import datetime, timedelta, timezone

now = datetime.now()
utc = datetime.now(timezone.utc)
now.strftime("%Y-%m-%d %H:%M")                    # to text
then = datetime.strptime("2024-03-01", "%Y-%m-%d")  # from text
(now - then).days                                 # days between two dates
tomorrow = now + timedelta(days=1)
then.isoformat()                                  # '2024-03-01T00:00:00'
```

## Run another program and read its output in Python

```python
import subprocess

result = subprocess.run(["git", "--version"], capture_output=True, text=True)
print(result.returncode, result.stdout.strip())

subprocess.run(["python", "--version"], check=True)   # raises if the program fails
```

Pass the command as a list. Avoid `shell=True` with text that a user typed.

## Read command line arguments in Python

```python
import argparse

parser = argparse.ArgumentParser(description="Copy a file.")
parser.add_argument("source")
parser.add_argument("-n", "--count", type=int, default=1)
parser.add_argument("-v", "--verbose", action="store_true")
args = parser.parse_args()
print(args.source, args.count, args.verbose)
```

For a quick script, `sys.argv[1:]` is the plain list of arguments.

## Download a page or call a web API in Python

With only the standard library:

```python
import json
import urllib.request

with urllib.request.urlopen("https://api.github.com/repos/python/cpython", timeout=10) as response:
    data = json.load(response)
print(data["stargazers_count"])
```

With the `requests` package (`pip install requests`), the same is `requests.get(url, timeout=10).json()`, and `requests.post(url, json={"key": "value"})` sends JSON.

## Define a function and a class in Python

```python
from dataclasses import dataclass

def area(width, height=1.0):
    """Area of a rectangle."""
    return width * height

@dataclass
class Point:
    x: float
    y: float = 0.0

    def distance_to(self, other):
        return ((self.x - other.x) ** 2 + (self.y - other.y) ** 2) ** 0.5

p = Point(3, 4)
print(p, p.distance_to(Point(0, 0)))     # Point(x=3, y=4) 5.0
```

## Create a virtual environment and install packages in Python

```bash
python -m venv .venv
source .venv/bin/activate        # Windows: .venv\Scripts\activate
python -m pip install requests
python -m pip freeze > requirements.txt
python -m pip install -r requirements.txt
```

## Find text with a regular expression in Python

```python
import re

text = "Order 1234 shipped on 2024-03-01, order 77 on 2024-04-15."

re.findall(r"\d{4}-\d{2}-\d{2}", text)        # ['2024-03-01', '2024-04-15']
m = re.search(r"[Oo]rder (\d+)", text)
m.group(1)                                    # '1234'
re.sub(r"\d{4}-\d{2}-\d{2}", "<date>", text)  # replace every match
```

## Measure how long code takes in Python

```python
import time

start = time.perf_counter()
total = sum(range(1_000_000))
print(f"{time.perf_counter() - start:.3f} s")
```
