# C#: everyday tasks

Short answers to the things people do most often in C#: lists, LINQ, strings, dictionaries, files, JSON, async code and errors. The examples target .NET 6 or newer, where a file can hold statements without a `Main` method and common namespaces such as `System`, `System.IO`, `System.Linq` and `System.Collections.Generic` are imported automatically.

## Create, build and run a C# program

```bash
dotnet new console -o MyApp
cd MyApp
dotnet run
dotnet build -c Release
dotnet add package Newtonsoft.Json      # add a NuGet package
```

## Reverse, sort and filter a list in C#

LINQ methods return a new sequence and leave the list as it is. `Sort()` and `Reverse()` on a `List<T>` change the list itself.

```csharp
var numbers = new List<int> { 5, 2, 9, 1 };

var reversed = Enumerable.Reverse(numbers).ToList();        // 1 9 2 5
var sorted = numbers.OrderBy(n => n).ToList();              // 1 2 5 9
var descending = numbers.OrderByDescending(n => n).ToList();
var big = numbers.Where(n => n > 2).ToList();               // 5 9

numbers.Sort();                                             // in place
numbers.Reverse();                                          // in place
numbers.RemoveAll(n => n % 2 == 0);                         // delete matching items

Console.WriteLine(string.Join(", ", big));
```

Sort objects with `people.OrderBy(p => p.City).ThenByDescending(p => p.Age)`.

## Query a collection with LINQ in C#

```csharp
var people = new[]
{
    new { Name = "Ann", City = "Oslo", Age = 31 },
    new { Name = "Bob", City = "Paris", Age = 27 },
    new { Name = "Cid", City = "Oslo", Age = 40 },
};

var names = people.Select(p => p.Name).ToList();
var first = people.FirstOrDefault(p => p.Age > 30);         // null when nothing matches
bool anyYoung = people.Any(p => p.Age < 30);
int total = people.Sum(p => p.Age);
double average = people.Average(p => p.Age);
var oldest = people.MaxBy(p => p.Age);
var cities = people.Select(p => p.City).Distinct();

foreach (var group in people.GroupBy(p => p.City))
    Console.WriteLine($"{group.Key}: {group.Count()} people, oldest {group.Max(p => p.Age)}");
```

## Read a file line by line in C#

`File.ReadLines` reads lazily, one line at a time, so it also suits large files.

```csharp
foreach (string line in File.ReadLines("notes.txt"))
{
    Console.WriteLine(line);
}

string[] all = File.ReadAllLines("notes.txt");     // all lines at once
string text = File.ReadAllText("notes.txt");       // the whole file as one string

using var reader = new StreamReader("notes.txt");
while (reader.ReadLine() is { } next)
{
    Console.WriteLine(next);
}
```

## Write and append to a file in C#

```csharp
File.WriteAllText("out.txt", "first line\n");
File.AppendAllText("out.txt", "added later\n");
File.WriteAllLines("list.txt", new[] { "one", "two" });

using (var writer = new StreamWriter("log.txt", append: true))
{
    writer.WriteLine($"{DateTime.Now:u} started");
}
```

## List, create, copy and delete files in C#

```csharp
foreach (string path in Directory.EnumerateFiles(".", "*.txt", SearchOption.AllDirectories))
{
    var info = new FileInfo(path);
    Console.WriteLine($"{info.Name} {info.Length} bytes");
}

Directory.CreateDirectory("out/logs");
bool exists = File.Exists("out/a.txt");
File.Copy("notes.txt", "out/a.txt", overwrite: true);
File.Move("out/a.txt", "out/b.txt");
File.Delete("out/b.txt");
Directory.Delete("out", recursive: true);
string full = Path.Combine("out", "logs", "app.log");
string extension = Path.GetExtension(full);          // .log
```

## Work with strings in C#

```csharp
string s = "  one, two,three  ";

string trimmed = s.Trim();
string[] parts = s.Split(',', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries);
string joined = string.Join("-", parts);                 // one-two-three
string replaced = s.Replace("two", "2");
bool has = s.Contains("two", StringComparison.OrdinalIgnoreCase);
string upper = s.ToUpperInvariant();
string reversed = new string(trimmed.Reverse().ToArray());

string name = "tea"; double price = 3.14159;
string message = $"{name} costs {price:F2}";             // tea costs 3.14
string padded = 7.ToString("D3");                        // 007
bool empty = string.IsNullOrWhiteSpace(s);

var builder = new System.Text.StringBuilder();           // for many appends in a loop
for (int i = 0; i < 3; i++) builder.Append(i).Append(' ');
```

## Convert between text and numbers in C#

```csharp
int n = int.Parse("42");
double d = double.Parse("3.5", System.Globalization.CultureInfo.InvariantCulture);

if (int.TryParse("4x", out int value))
    Console.WriteLine(value);
else
    Console.WriteLine("not a number");

string text = n.ToString();
string hex = 255.ToString("x");                          // ff
int fromHex = Convert.ToInt32("ff", 16);                 // 255
```

## Use a dictionary in C#

```csharp
var ages = new Dictionary<string, int> { ["Ann"] = 31, ["Bob"] = 27 };

ages["Cid"] = 40;                                 // add or change
if (ages.TryGetValue("Ann", out int age)) Console.WriteLine(age);
bool known = ages.ContainsKey("Dan");
ages.Remove("Bob");

foreach (var (name, years) in ages)
    Console.WriteLine($"{name}: {years}");

var counts = new Dictionary<string, int>();       // count words
foreach (string word in "a b a".Split(' '))
    counts[word] = counts.GetValueOrDefault(word) + 1;
```

## Define a class and a record in C#

```csharp
var account = new Account("Ann") { Balance = 10 };
account.Deposit(5.5m);
Console.WriteLine(account);

var p1 = new Point(1, 2);
var p2 = p1 with { Y = 5 };                 // a copy with one change
Console.WriteLine(p1 == new Point(1, 2));   // True: records compare by value

public class Account
{
    public string Owner { get; }
    public decimal Balance { get; set; }

    public Account(string owner) => Owner = owner;

    public void Deposit(decimal amount)
    {
        if (amount <= 0) throw new ArgumentOutOfRangeException(nameof(amount));
        Balance += amount;
    }

    public override string ToString() => $"{Owner}: {Balance}";
}

public record Point(int X, int Y);
```

## Handle errors with try and catch in C#

```csharp
try
{
    string text = File.ReadAllText("missing.txt");
}
catch (FileNotFoundException e)
{
    Console.WriteLine($"not found: {e.FileName}");
}
catch (IOException e) when (e.Message.Contains("used by another process"))
{
    Console.WriteLine("the file is locked");
}
catch (Exception e)
{
    Console.WriteLine(e.Message);
    throw;                                  // pass the same error on, keeping its stack trace
}
finally
{
    Console.WriteLine("done");
}
```

## Read and write JSON in C#

```csharp
using System.Text.Json;

var person = new Person("Ann", 31, new[] { "admin", "dev" });

string json = JsonSerializer.Serialize(person, new JsonSerializerOptions { WriteIndented = true });
File.WriteAllText("person.json", json);

Person? back = JsonSerializer.Deserialize<Person>(File.ReadAllText("person.json"));
Console.WriteLine(back?.Name);

using JsonDocument document = JsonDocument.Parse(json);          // without a class
int age = document.RootElement.GetProperty("Age").GetInt32();

public record Person(string Name, int Age, string[] Tags);
```

## Run code asynchronously with async and await in C#

```csharp
async Task<int> CountAsync(string path)
{
    string text = await File.ReadAllTextAsync(path);
    await Task.Delay(100);
    return text.Length;
}

int length = await CountAsync("notes.txt");

Task<int> a = CountAsync("a.txt");                 // start both, then wait for both
Task<int> b = CountAsync("b.txt");
int[] results = await Task.WhenAll(a, b);

int heavy = await Task.Run(() => Enumerable.Range(1, 1_000_000).Sum(x => x % 7));
```

Avoid `.Result` and `.Wait()` on a task: they block the thread and can deadlock a desktop app.

## Call a web API with HttpClient in C#

Create one `HttpClient` and reuse it for the life of the program.

```csharp
using System.Net.Http.Json;

var http = new HttpClient { Timeout = TimeSpan.FromSeconds(10) };
http.DefaultRequestHeaders.UserAgent.ParseAdd("my-app/1.0");

string body = await http.GetStringAsync("https://api.github.com/repos/dotnet/runtime");

Repo? repo = await http.GetFromJsonAsync<Repo>("https://api.github.com/repos/dotnet/runtime");
Console.WriteLine(repo?.stargazers_count);

HttpResponseMessage response = await http.PostAsJsonAsync("https://example.com/api/items", new { name = "Ann" });
response.EnsureSuccessStatusCode();

public record Repo(string full_name, int stargazers_count);
```

## Work with dates and measure time in C#

```csharp
DateTime now = DateTime.Now;
DateTime utc = DateTime.UtcNow;
DateTime day = DateTime.Parse("2024-03-01");
string text = now.ToString("yyyy-MM-dd HH:mm");
TimeSpan between = now - day;
Console.WriteLine($"{between.Days} days");
DateTime tomorrow = now.AddDays(1);

var watch = System.Diagnostics.Stopwatch.StartNew();
long sum = 0;
for (int i = 0; i < 1_000_000; i++) sum += i;
Console.WriteLine($"{watch.ElapsedMilliseconds} ms");
```

## Read command line arguments and start a process in C#

```csharp
using System.Diagnostics;

foreach (string arg in args)                    // args exists in top-level programs
    Console.WriteLine(arg);

var info = new ProcessStartInfo("git", "--version")
{
    RedirectStandardOutput = true,
    UseShellExecute = false,
};
using Process process = Process.Start(info)!;
string output = process.StandardOutput.ReadToEnd();
process.WaitForExit();
Console.WriteLine($"{process.ExitCode}: {output.Trim()}");

foreach (Process p in Process.GetProcesses().OrderBy(p => p.ProcessName).Take(5))
    Console.WriteLine($"{p.Id} {p.ProcessName}");
```
