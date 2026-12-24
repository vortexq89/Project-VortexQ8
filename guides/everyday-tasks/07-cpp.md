# C++: everyday tasks

Short answers to the things people do most often in modern C++: vectors, strings, maps, files, classes, smart pointers and errors. Every example is a complete program for C++17 or newer.

## Compile and run a C++ program

```bash
g++ -std=c++17 -Wall -Wextra -O2 main.cpp -o main     # clang++ takes the same options
./main
g++ -std=c++17 -g -fsanitize=address,undefined main.cpp -o main
cl /std:c++17 /EHsc /W4 main.cpp                      # Visual Studio developer prompt on Windows
```

## Reverse, sort and filter a vector in C++

```cpp
#include <algorithm>
#include <iostream>
#include <iterator>
#include <vector>

int main() {
    std::vector<int> numbers{5, 2, 9, 1};

    std::reverse(numbers.begin(), numbers.end());                    // 1 9 2 5
    std::sort(numbers.begin(), numbers.end());                       // 1 2 5 9
    std::sort(numbers.begin(), numbers.end(), std::greater<>());     // 9 5 2 1

    std::vector<int> big;                                            // a filtered copy
    std::copy_if(numbers.begin(), numbers.end(), std::back_inserter(big),
                 [](int n) { return n > 2; });

    numbers.erase(std::remove_if(numbers.begin(), numbers.end(),     // remove in place
                                 [](int n) { return n % 2 == 0; }),
                  numbers.end());

    for (int n : big) std::cout << n << ' ';                         // 9 5
    std::cout << '\n';
}
```

Sort objects by a field with a lambda: `std::sort(people.begin(), people.end(), [](const Person& a, const Person& b) { return a.age < b.age; });`.

## Read a file line by line in C++

```cpp
#include <fstream>
#include <iostream>
#include <string>

int main() {
    std::ifstream file("notes.txt");
    if (!file) {
        std::cerr << "cannot open notes.txt\n";
        return 1;
    }
    std::string line;
    while (std::getline(file, line)) {
        std::cout << line << '\n';
    }
}
```

## Write a file and read a whole file in C++

```cpp
#include <fstream>
#include <iostream>
#include <sstream>
#include <string>

int main() {
    std::ofstream out("out.txt");                  // std::ios::app appends
    out << "first line\n" << 42 << '\n';
    out.close();

    std::ifstream in("out.txt");
    std::stringstream buffer;
    buffer << in.rdbuf();
    std::string text = buffer.str();
    std::cout << text.size() << " characters\n";
}
```

## Work with strings in C++

```cpp
#include <algorithm>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

int main() {
    std::string s = "one,two,three";

    std::cout << s.size() << ' ' << s.substr(4, 3) << '\n';          // 13 two
    std::cout << (s.find("two") != std::string::npos) << '\n';       // 1
    s.replace(s.find("two"), 3, "2");                                // one,2,three

    std::vector<std::string> parts;                                  // split
    std::stringstream stream(s);
    for (std::string part; std::getline(stream, part, ',');) parts.push_back(part);

    std::string joined;                                              // join
    for (std::size_t i = 0; i < parts.size(); ++i)
        joined += (i ? "-" : "") + parts[i];

    std::string upper = joined;
    std::transform(upper.begin(), upper.end(), upper.begin(),
                   [](unsigned char c) { return static_cast<char>(std::toupper(c)); });
    std::reverse(joined.begin(), joined.end());                      // reverse a string

    std::cout << upper << ' ' << joined << '\n';
}
```

## Convert between text and numbers in C++

```cpp
#include <iostream>
#include <stdexcept>
#include <string>

int main() {
    int n = std::stoi("42");
    double d = std::stod("3.5");
    std::string text = std::to_string(n) + " and " + std::to_string(d);

    try {
        std::stoi("abc");
    } catch (const std::invalid_argument&) {
        std::cout << "not a number\n";
    }
    std::cout << text << '\n';
}
```

## Use a map and a set in C++

```cpp
#include <iostream>
#include <map>
#include <set>
#include <string>
#include <unordered_map>

int main() {
    std::map<std::string, int> ages{{"Ann", 31}, {"Bob", 27}};   // sorted by key
    ages["Cid"] = 40;
    ages.erase("Bob");

    if (auto it = ages.find("Ann"); it != ages.end())
        std::cout << it->first << " is " << it->second << '\n';

    for (const auto& [name, age] : ages)                         // structured bindings
        std::cout << name << ' ' << age << '\n';

    std::unordered_map<std::string, int> counts;                 // faster, no order
    for (const char* word : {"a", "b", "a"}) ++counts[word];
    std::cout << counts["a"] << '\n';                            // 2

    std::set<int> unique{3, 1, 3, 2};                            // 1 2 3
    std::cout << unique.size() << ' ' << unique.count(2) << '\n';
}
```

## Define a class in C++

```cpp
#include <iostream>
#include <string>
#include <utility>

class Account {
public:
    explicit Account(std::string owner, double balance = 0.0)
        : owner_(std::move(owner)), balance_(balance) {}

    void deposit(double amount) { balance_ += amount; }
    double balance() const { return balance_; }
    const std::string& owner() const { return owner_; }

private:
    std::string owner_;
    double balance_;
};

int main() {
    Account account("Ann", 10.0);
    account.deposit(5.5);
    std::cout << account.owner() << " has " << account.balance() << '\n';
}
```

## Manage memory with smart pointers in C++

Prefer values and containers. When an object must live on the heap, let a smart pointer own it, so that it is freed automatically.

```cpp
#include <iostream>
#include <memory>
#include <vector>

struct Node {
    int value;
    explicit Node(int v) : value(v) {}
};

int main() {
    auto one = std::make_unique<Node>(1);            // exactly one owner
    std::unique_ptr<Node> moved = std::move(one);    // ownership moves, one is now empty

    auto shared = std::make_shared<Node>(2);         // counted owners
    std::shared_ptr<Node> again = shared;
    std::cout << shared.use_count() << '\n';         // 2

    std::vector<std::unique_ptr<Node>> nodes;
    nodes.push_back(std::make_unique<Node>(3));
    std::cout << moved->value << ' ' << nodes[0]->value << '\n';
}
```

## Handle errors with exceptions in C++

```cpp
#include <iostream>
#include <stdexcept>
#include <vector>

double divide(double a, double b) {
    if (b == 0) throw std::invalid_argument("division by zero");
    return a / b;
}

int main() {
    try {
        std::vector<int> v{1, 2, 3};
        std::cout << divide(1, 2) << '\n';
        std::cout << v.at(10) << '\n';               // at() checks the index
    } catch (const std::out_of_range& e) {
        std::cerr << "out of range: " << e.what() << '\n';
    } catch (const std::exception& e) {
        std::cerr << "error: " << e.what() << '\n';
    }
}
```

## List files in a folder in C++

```cpp
#include <filesystem>
#include <iostream>

namespace fs = std::filesystem;

int main() {
    for (const auto& entry : fs::directory_iterator(".")) {
        std::cout << entry.path().filename().string();
        if (entry.is_regular_file()) std::cout << ' ' << entry.file_size();
        std::cout << '\n';
    }
    fs::create_directories("out/logs");
    std::cout << fs::exists("out/logs") << '\n';
    fs::remove_all("out");
}
```

Use `fs::recursive_directory_iterator` to walk the folders below as well.

## Sum, find and count with algorithms in C++

```cpp
#include <algorithm>
#include <iostream>
#include <numeric>
#include <vector>

int main() {
    std::vector<int> v{5, 2, 9, 1};

    int sum = std::accumulate(v.begin(), v.end(), 0);                     // 17
    auto largest = *std::max_element(v.begin(), v.end());                 // 9
    auto found = std::find(v.begin(), v.end(), 9) != v.end();             // true
    auto evens = std::count_if(v.begin(), v.end(), [](int n) { return n % 2 == 0; });
    bool all_positive = std::all_of(v.begin(), v.end(), [](int n) { return n > 0; });

    std::cout << sum << ' ' << largest << ' ' << found << ' ' << evens << ' ' << all_positive << '\n';
}
```

## Measure time and make random numbers in C++

```cpp
#include <chrono>
#include <iostream>
#include <random>

int main() {
    std::mt19937 generator(std::random_device{}());
    std::uniform_int_distribution<int> dice(1, 6);

    auto start = std::chrono::steady_clock::now();
    long long sum = 0;
    for (int i = 0; i < 1'000'000; ++i) sum += dice(generator);
    auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::steady_clock::now() - start).count();

    std::cout << "sum " << sum << " in " << ms << " ms\n";
}
```

## Run work on another thread in C++

```cpp
#include <future>
#include <iostream>
#include <mutex>
#include <thread>
#include <vector>

int main() {
    std::mutex mutex;
    int total = 0;

    std::vector<std::thread> threads;
    for (int t = 0; t < 4; ++t) {
        threads.emplace_back([&] {
            for (int i = 0; i < 1000; ++i) {
                std::lock_guard<std::mutex> lock(mutex);     // one thread at a time
                ++total;
            }
        });
    }
    for (auto& thread : threads) thread.join();

    std::future<int> answer = std::async(std::launch::async, [] { return 6 * 7; });
    std::cout << total << ' ' << answer.get() << '\n';       // 4000 42
}
```

Compile with `-pthread` on Linux.
