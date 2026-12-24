# Java: everyday tasks

Short answers to the things people do most often in Java: lists, streams, strings, maps, files, classes, records and errors. Every example is a complete class for Java 17 or newer.

## Compile and run a Java program

```bash
javac Main.java && java Main        # compile, then run the class
java Main.java                      # Java 11+: run a single source file directly
jar cfe app.jar Main *.class        # pack into a runnable jar
java -jar app.jar
```

## Reverse, sort and filter a list in Java

```java
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;

public class Main {
    public static void main(String[] args) {
        List<Integer> numbers = new ArrayList<>(List.of(5, 2, 9, 1));

        Collections.reverse(numbers);                      // [1, 9, 2, 5] in place
        Collections.sort(numbers);                         // [1, 2, 5, 9] in place
        numbers.sort(Comparator.reverseOrder());           // [9, 5, 2, 1]

        List<Integer> big = numbers.stream()               // a filtered copy
                .filter(n -> n > 2)
                .toList();
        numbers.removeIf(n -> n % 2 == 0);                 // delete matching items in place

        System.out.println(big + " " + numbers);           // [9, 5] [9, 5, 1]
    }
}
```

Sort objects with `people.sort(Comparator.comparing(Person::city).thenComparing(Person::age, Comparator.reverseOrder()))`.

## Process a collection with streams in Java

```java
import java.util.List;
import java.util.Map;
import java.util.stream.Collectors;

public class Main {
    record Person(String name, String city, int age) {}

    public static void main(String[] args) {
        List<Person> people = List.of(
                new Person("Ann", "Oslo", 31),
                new Person("Bob", "Paris", 27),
                new Person("Cid", "Oslo", 40));

        List<String> names = people.stream().map(Person::name).toList();
        int total = people.stream().mapToInt(Person::age).sum();
        double average = people.stream().mapToInt(Person::age).average().orElse(0);
        boolean anyYoung = people.stream().anyMatch(p -> p.age() < 30);
        Person oldest = people.stream().max((a, b) -> Integer.compare(a.age(), b.age())).orElseThrow();
        Map<String, Long> perCity = people.stream()
                .collect(Collectors.groupingBy(Person::city, Collectors.counting()));
        String joined = people.stream().map(Person::name).collect(Collectors.joining(", "));

        System.out.println(names + " " + total + " " + average + " " + anyYoung);
        System.out.println(oldest.name() + " " + perCity + " " + joined);
    }
}
```

## Read a file line by line in Java

```java
import java.io.BufferedReader;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;

public class Main {
    public static void main(String[] args) throws IOException {
        Path path = Path.of("notes.txt");

        try (BufferedReader reader = Files.newBufferedReader(path, StandardCharsets.UTF_8)) {
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println(line);
            }
        }

        List<String> all = Files.readAllLines(path);       // all lines at once
        String text = Files.readString(path);              // the whole file as one string
        try (var lines = Files.lines(path)) {              // a lazy stream of lines
            System.out.println(lines.filter(l -> !l.isBlank()).count());
        }
        System.out.println(all.size() + " " + text.length());
    }
}
```

## Write files and list a folder in Java

```java
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardCopyOption;
import java.nio.file.StandardOpenOption;
import java.util.List;

public class Main {
    public static void main(String[] args) throws IOException {
        Path dir = Files.createDirectories(Path.of("out", "logs"));
        Path file = dir.resolve("app.log");

        Files.writeString(file, "first line\n");
        Files.writeString(file, "added later\n", StandardOpenOption.APPEND);
        Files.write(dir.resolve("list.txt"), List.of("one", "two"));

        Files.copy(file, dir.resolve("copy.log"), StandardCopyOption.REPLACE_EXISTING);
        System.out.println(Files.exists(file) + " " + Files.size(file));

        try (var entries = Files.list(dir)) {              // Files.walk(dir) also goes below
            entries.forEach(p -> System.out.println(p.getFileName()));
        }
        Files.delete(dir.resolve("copy.log"));
    }
}
```

## Work with strings in Java

Compare strings with `equals`, not with `==`, which compares object identity.

```java
import java.util.Arrays;
import java.util.List;

public class Main {
    public static void main(String[] args) {
        String s = "  one, two,three  ";

        String trimmed = s.strip();
        List<String> parts = Arrays.stream(s.split(",")).map(String::strip).toList();
        String joined = String.join("-", parts);                       // one-two-three
        String replaced = s.replace("two", "2");
        boolean has = s.contains("two");
        boolean same = "Two".equalsIgnoreCase("two");
        String reversed = new StringBuilder(trimmed).reverse().toString();
        String message = String.format("%s costs %.2f", "tea", 3.14159);
        String padded = String.format("%03d", 7);                      // 007

        StringBuilder builder = new StringBuilder();                   // for many appends in a loop
        for (int i = 0; i < 3; i++) builder.append(i).append(' ');

        System.out.println(joined + " | " + replaced.strip() + " | " + has + same);
        System.out.println(reversed + " | " + message + " | " + padded + " | " + builder);
    }
}
```

## Convert between text and numbers in Java

```java
public class Main {
    public static void main(String[] args) {
        int n = Integer.parseInt("42");
        double d = Double.parseDouble("3.5");
        String text = String.valueOf(n) + " " + Double.toString(d);
        String hex = Integer.toHexString(255);                  // ff
        int fromHex = Integer.parseInt("ff", 16);               // 255

        try {
            Integer.parseInt("4x");
        } catch (NumberFormatException e) {
            System.out.println("not a number");
        }
        System.out.println(text + " " + hex + " " + fromHex);
    }
}
```

## Use a map and a set in Java

```java
import java.util.HashMap;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;

public class Main {
    public static void main(String[] args) {
        Map<String, Integer> ages = new HashMap<>();
        ages.put("Ann", 31);
        ages.put("Bob", 27);
        ages.remove("Bob");
        int age = ages.getOrDefault("Dan", 0);
        boolean known = ages.containsKey("Ann");

        for (Map.Entry<String, Integer> entry : ages.entrySet())
            System.out.println(entry.getKey() + " " + entry.getValue());

        Map<String, Integer> counts = new TreeMap<>();          // TreeMap keeps keys sorted
        for (String word : "b a b".split(" "))
            counts.merge(word, 1, Integer::sum);

        Set<Integer> unique = new HashSet<>(Set.of(3, 1, 2));
        unique.add(3);
        System.out.println(age + " " + known + " " + counts + " " + unique.size());   // 0 true {a=1, b=2} 3
    }
}
```

## Define a class, an interface and a record in Java

```java
public class Main {
    interface Shape {
        double area();
    }

    record Circle(double radius) implements Shape {
        public double area() { return Math.PI * radius * radius; }
    }

    static class Account {
        private final String owner;
        private double balance;

        Account(String owner) { this.owner = owner; }

        void deposit(double amount) {
            if (amount <= 0) throw new IllegalArgumentException("amount must be positive");
            balance += amount;
        }

        @Override
        public String toString() { return owner + ": " + balance; }
    }

    public static void main(String[] args) {
        Account account = new Account("Ann");
        account.deposit(15.5);
        Shape shape = new Circle(1);
        System.out.println(account + " " + shape.area() + " " + new Circle(1).equals(shape));
    }
}
```

## Handle errors with try and catch in Java

```java
import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.NoSuchFileException;
import java.nio.file.Path;

public class Main {
    public static void main(String[] args) {
        try {
            String text = Files.readString(Path.of("missing.txt"));
            System.out.println(text.length());
        } catch (NoSuchFileException e) {
            System.out.println("not found: " + e.getFile());
        } catch (IOException | RuntimeException e) {
            System.out.println("failed: " + e.getMessage());
        } finally {
            System.out.println("done");
        }
    }
}
```

Resources opened in the brackets of `try ( ... )` are closed automatically.

## Call a web API in Java

```java
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;

public class Main {
    public static void main(String[] args) throws Exception {
        HttpClient client = HttpClient.newHttpClient();

        HttpRequest get = HttpRequest.newBuilder(URI.create("https://api.github.com/repos/openjdk/jdk"))
                .timeout(Duration.ofSeconds(10))
                .header("Accept", "application/json")
                .build();
        HttpResponse<String> response = client.send(get, HttpResponse.BodyHandlers.ofString());
        System.out.println(response.statusCode() + " " + response.body().length());

        HttpRequest post = HttpRequest.newBuilder(URI.create("https://example.com/api/items"))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString("{\"name\":\"Ann\"}"))
                .build();
        client.send(post, HttpResponse.BodyHandlers.ofString());
    }
}
```

Java has no JSON parser in its standard library. Jackson (`ObjectMapper`) and Gson are the usual choices.

## Work with dates and measure time in Java

```java
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;

public class Main {
    public static void main(String[] args) {
        LocalDate today = LocalDate.now();
        LocalDate day = LocalDate.parse("2024-03-01");
        long days = ChronoUnit.DAYS.between(day, today);
        String text = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm"));
        LocalDate tomorrow = today.plusDays(1);

        Instant start = Instant.now();
        long sum = 0;
        for (int i = 0; i < 1_000_000; i++) sum += i;
        long ms = Duration.between(start, Instant.now()).toMillis();

        System.out.println(days + " days, " + text + ", " + tomorrow + ", " + ms + " ms " + sum);
    }
}
```

## Run work on other threads in Java

```java
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

public class Main {
    public static void main(String[] args) throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(4);
        AtomicInteger counter = new AtomicInteger();

        List<Future<Integer>> results = pool.invokeAll(List.of(
                () -> counter.addAndGet(1),
                () -> counter.addAndGet(10)));
        for (Future<Integer> result : results) result.get();     // wait for each task
        pool.shutdown();

        CompletableFuture<Integer> answer = CompletableFuture.supplyAsync(() -> 6 * 7)
                .thenApply(n -> n + 0);
        System.out.println(counter.get() + " " + answer.get());  // 11 42
    }
}
```
