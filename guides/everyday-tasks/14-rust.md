# Rust: everyday tasks

Short answers to the things people ask most often when they write Rust: what the borrow checker means by a moved value or a second borrow, files, vectors, hash maps, errors, strings, input, and structs with enums. Every program here compiles with a current stable Rust.

## Fix "borrow of moved value" in Rust (also use of moved value, E0382)

The borrow checker gives the error E0382, "borrow of moved value" or "use of moved value", when you use a variable after its value was handed to another owner. Every value in Rust has one owner. An assignment, a function call that takes the value, a `for` loop over the value and a `move` closure all hand the value over, and the old name is empty afterwards. This program does it:

```rust
fn main() {
    let names = vec![String::from("Ada"), String::from("Linus")];
    let other = names;
    println!("{}", names.len());
}
```

The compiler answers:

```text
error[E0382]: borrow of moved value: `names`
 --> moved.rs:4:20
  |
2 |     let names = vec![String::from("Ada"), String::from("Linus")];
  |         ----- move occurs because `names` has type `Vec<String>`, which does not implement the `Copy` trait
3 |     let other = names;
  |                 ----- value moved here
4 |     println!("{}", names.len());
  |                    ^^^^^ value borrowed here after move
  |
help: consider cloning the value if the performance cost is acceptable
```

Read it from the top: the first mark says why the value moves at all (its type is not `Copy`), the second says where it moved, and the third says where you used it afterwards. When the move happens in a call, the compiler adds a note that the parameter of the function takes ownership. The ways to fix it:

```rust
use std::rc::Rc;

fn total(numbers: &[i32]) -> i32 {      // borrows: the caller keeps the vector
    numbers.iter().sum()
}

fn main() {
    let names = vec![String::from("Ada"), String::from("Linus")];

    let view = &names;                  // 1. borrow instead of moving
    println!("{} {}", view.len(), names.len());

    let copy = names.clone();           // 2. clone when both sides need their own value
    println!("{} {}", copy.len(), names.len());

    for name in &names {                // 3. loop over a reference: "for name in names" would move
        println!("{name}");
    }
    println!("{}", names.len());

    let numbers = vec![1, 2, 3];
    println!("{} {:?}", total(&numbers), numbers);      // 4. pass a reference to a function

    let shared = Rc::new(names);        // 5. several owners of one value
    let second = Rc::clone(&shared);
    println!("{} {}", shared.len(), second.len());

    let a = 5;                          // numbers, bool and char are Copy: they are copied, not moved
    let b = a;
    println!("{a} {b}");
}
```

Borrow when the other side only needs to read, clone when both need their own value, and use `Rc` (or `Arc` between threads) when several parts must own the same value. You can also give the value back from the function that took it.

## Fix "cannot borrow as mutable" errors in Rust

Rust allows either any number of shared references (`&`) or exactly one mutable reference (`&mut`) to a value at a time. Three errors come from this rule:

- E0502, "cannot borrow `scores` as mutable because it is also borrowed as immutable": you change a value while a reference into it is still used later, for example `let first = &scores[0]; scores.push(4); println!("{first}");`. A push may move the elements, so the reference could point at freed memory.
- E0499, "cannot borrow `text` as mutable more than once at a time": two `&mut` to the same value are both still in use.
- E0596, "cannot borrow `list` as mutable, as it is not declared as mutable": the variable needs `let mut`.

A borrow ends at its last use, not at the end of the block. So the usual fixes are to finish with the first reference before you make the second, to copy the value out, or to use a method that does the whole change:

```rust
fn main() {
    let mut scores = vec![1, 2, 3];

    let first = scores[0];              // copy the value out instead of keeping a reference
    scores.push(4);
    println!("{first}");

    {
        let last = scores.last_mut().unwrap();     // a mutable borrow that ends with this block
        *last += 10;
    }
    println!("{:?}", scores);

    let mut text = String::from("a");
    let one = &mut text;
    one.push('b');                      // the first borrow is used for the last time here
    let two = &mut text;                // so a second one may start
    two.push('c');
    println!("{text}");

    for score in scores.iter_mut() {    // change every element
        *score *= 2;
    }
    scores.retain(|s| *s > 2);          // remove elements without a loop over indexes
    println!("{:?}", scores);
}
```

When a value really must be changed from several places, wrap it in `RefCell` (one thread) or `Mutex` (several threads), which check the same rule while the program runs.

## Read a file line by line in Rust

```rust
use std::fs::File;
use std::io::{self, BufRead, BufReader};

fn main() -> io::Result<()> {
    let file = File::open("notes.txt")?;
    for (number, line) in BufReader::new(file).lines().enumerate() {
        let line = line?;                        // each line is a Result
        println!("{}: {}", number + 1, line);
    }

    let whole = std::fs::read_to_string("notes.txt")?;     // a small file in one go
    println!("{} lines", whole.lines().count());

    std::fs::write("copy.txt", whole.to_uppercase())?;     // write a file
    Ok(())
}
```

`BufReader` reads the file in blocks, so this also works for files that do not fit in memory. `main` returns `io::Result<()>`, which lets `?` pass an error on.

## Reverse, sort and filter a vector in Rust

```rust
fn main() {
    let mut numbers = vec![5, 3, 8, 1, 9, 2];

    numbers.reverse();                                   // in place
    println!("{:?}", numbers);                           // [2, 9, 1, 8, 3, 5]

    numbers.sort();                                      // ascending, in place
    println!("{:?}", numbers);                           // [1, 2, 3, 5, 8, 9]
    numbers.sort_by(|a, b| b.cmp(a));                    // descending
    println!("{:?}", numbers);                           // [9, 8, 5, 3, 2, 1]

    let even: Vec<i32> = numbers.iter().copied().filter(|n| n % 2 == 0).collect();
    println!("{:?}", even);                              // [8, 2]

    let squares: Vec<i32> = numbers.iter().map(|n| n * n).collect();
    let total: i32 = numbers.iter().sum();
    let largest = numbers.iter().max();                  // Some(9)
    println!("{:?} {} {:?}", squares, total, largest);

    let mut words = vec!["pear", "fig", "banana"];
    words.sort_by_key(|w| w.len());                      // by a key
    println!("{:?} {}", words, words.contains(&"fig"));  // ["fig", "pear", "banana"] true

    let mut floats: Vec<f64> = vec![2.5, 0.1, 1.7];
    floats.sort_by(|a, b| a.total_cmp(b));               // f64 has no sort(): use total_cmp
    println!("{:?}", floats);
}
```

`iter()` borrows the elements, `into_iter()` takes them, and `collect()` builds the new vector.

## Use a HashMap in Rust

```rust
use std::collections::HashMap;

fn main() {
    let mut stock: HashMap<String, u32> = HashMap::new();
    stock.insert("apple".to_string(), 3);
    stock.insert("pear".to_string(), 7);

    if let Some(count) = stock.get("apple") {            // get returns an Option
        println!("apples: {count}");
    }
    println!("{}", stock.contains_key("fig"));           // false

    *stock.entry("fig".to_string()).or_insert(0) += 2;   // insert when missing, then change

    let mut counts: HashMap<char, usize> = HashMap::new();
    for letter in "banana".chars() {                     // count things
        *counts.entry(letter).or_default() += 1;
    }
    println!("{:?}", counts.get(&'a'));                  // Some(3)

    stock.remove("pear");
    let mut names: Vec<&String> = stock.keys().collect();
    names.sort();                                        // a HashMap has no order of its own
    for name in names {
        println!("{name}: {}", stock[name]);
    }
}
```

Use `BTreeMap` in place of `HashMap` when the keys should stay sorted.

## Handle errors with Result and the ? operator in Rust

A function that can fail returns `Result<T, E>`. The `?` operator returns the error to the caller at once and converts it to the error type of the function with `From`.

```rust
use std::fmt;
use std::fs;
use std::num::ParseIntError;

#[derive(Debug)]
enum ConfigError {
    Missing(std::io::Error),
    NotANumber(ParseIntError),
}

impl fmt::Display for ConfigError {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match self {
            ConfigError::Missing(e) => write!(f, "cannot read the file: {e}"),
            ConfigError::NotANumber(e) => write!(f, "not a number: {e}"),
        }
    }
}

impl From<std::io::Error> for ConfigError {
    fn from(e: std::io::Error) -> Self { ConfigError::Missing(e) }
}

impl From<ParseIntError> for ConfigError {
    fn from(e: ParseIntError) -> Self { ConfigError::NotANumber(e) }
}

fn read_port(path: &str) -> Result<u16, ConfigError> {
    let text = fs::read_to_string(path)?;        // ? returns the error to the caller
    let port = text.trim().parse::<u16>()?;      // and converts it with From
    Ok(port)
}

fn main() {
    match read_port("port.txt") {
        Ok(port) => println!("port {port}"),
        Err(error) => eprintln!("error: {error}"),
    }

    let number: i32 = "42".parse().unwrap_or(0);             // a default instead of an error
    let maybe: Option<i32> = "x".parse().ok();               // Result to Option
    println!("{number} {maybe:?}");
}
```

In a program, `Box<dyn std::error::Error>` as the error type accepts every error without an own enum. `unwrap()` and `expect("why")` stop the program on an error, which is fine in tests and examples only.

## Use String and &str in Rust

`String` owns its text and can grow. `&str` is a borrowed view of text that lives elsewhere, such as a literal or a part of a `String`. Take `&str` as a parameter and return `String`.

```rust
fn shout(text: &str) -> String {            // take &str, return an owned String
    text.to_uppercase()
}

fn main() {
    let literal: &str = "hello";            // a borrowed view of text
    let mut owned: String = String::from("hello");     // text that you own and can change
    owned.push_str(", world");
    owned.push('!');

    println!("{}", shout(literal));
    println!("{}", shout(&owned));          // &String turns into &str by itself

    let joined = format!("{literal} and {owned}");      // build a String
    let parts: Vec<&str> = joined.split(' ').collect();
    println!("{} {:?}", joined.len(), parts);           // len() counts bytes

    println!("{}", owned.contains("world"));
    println!("{}", owned.replace("world", "Rust"));
    println!("{}", "  padded ".trim());
    println!("{:?}", owned.find("wor"));                // Some(7)
    println!("{}", &owned[0..5]);                       // a slice by bytes: hello
    println!("{}", "héllo".chars().count());            // 5 characters, 6 bytes
    println!("{}", "a,b,c".split(',').collect::<Vec<_>>().join("-"));
    let number: f64 = "3.5".parse().unwrap();
    println!("{}", number.to_string() + " is text again");
}
```

Text is UTF-8, so `len()` counts bytes and a slice must cut between characters. Use `chars()` to work with characters.

## Read command-line arguments and input in Rust

```rust
use std::env;
use std::io::{self, BufRead, Write};

fn main() {
    let args: Vec<String> = env::args().collect();      // args[0] is the program itself
    match args.get(1) {
        Some(name) => println!("Hello, {name}"),
        None => println!("usage: {} NAME", args[0]),
    }

    print!("Your age: ");
    io::stdout().flush().unwrap();                      // show the prompt before waiting
    let mut line = String::new();
    io::stdin().read_line(&mut line).unwrap();
    match line.trim().parse::<u32>() {
        Ok(age) => println!("Next year you are {}", age + 1),
        Err(_) => println!("That is not a number"),
    }

    for line in io::stdin().lock().lines() {            // every further line until the input ends
        println!("got {}", line.unwrap());
    }

    if let Ok(home) = env::var("HOME") {                // an environment variable
        println!("{home}");
    }
}
```

## Define a struct and an enum and match on them in Rust

```rust
#[derive(Debug, Clone, PartialEq)]
struct Point {
    x: f64,
    y: f64,
}

impl Point {
    fn new(x: f64, y: f64) -> Self {
        Point { x, y }
    }

    fn distance(&self, other: &Point) -> f64 {
        ((self.x - other.x).powi(2) + (self.y - other.y).powi(2)).sqrt()
    }
}

#[derive(Debug)]
enum Shape {
    Circle { center: Point, radius: f64 },
    Line(Point, Point),
    Empty,
}

fn size(shape: &Shape) -> f64 {
    match shape {                                   // match must cover every variant
        Shape::Circle { radius, .. } => std::f64::consts::PI * radius * radius,
        Shape::Line(from, to) => from.distance(to),
        Shape::Empty => 0.0,
    }
}

fn main() {
    let shapes = vec![
        Shape::Circle { center: Point::new(0.0, 0.0), radius: 1.0 },
        Shape::Line(Point::new(0.0, 0.0), Point::new(3.0, 4.0)),
        Shape::Empty,
    ];
    for shape in &shapes {
        println!("{:?} has size {:.2}", shape, size(shape));
    }

    let maybe: Option<&Shape> = shapes.first();
    if let Some(Shape::Circle { center, .. }) = maybe {     // match one case only
        println!("the first is a circle at {:?}", center);
    }
}
```

`#[derive(...)]` writes the common traits for you: `Debug` for printing with `{:?}`, `Clone` for `.clone()`, and `PartialEq` for `==`.
