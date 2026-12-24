# Bash: everyday tasks

Short answers to the things people do most often in a Bash script or at the Linux and macOS command line: variables, tests, loops, files, text and running commands.

## Start a Bash script safely

```bash
#!/usr/bin/env bash
set -euo pipefail    # stop on an error, on an unset variable, and when a part of a pipe fails

name="${1:-world}"   # the first argument, or a default
echo "Hello, $name"
```

Make it runnable with `chmod +x script.sh` and start it with `./script.sh`.

## Use variables and arguments in Bash

No spaces around `=`. Put variables in double quotes so that spaces in a value do not split it.

```bash
file="my notes.txt"
count=3
echo "$file has ${#file} characters"
today=$(date +%F)             # the output of a command
echo "$0 got $# arguments: $*"
for arg in "$@"; do echo "$arg"; done
```

## Test a condition with if in Bash

```bash
file="notes.txt"
if [[ -f "$file" ]]; then echo "a file"
elif [[ -d "$file" ]]; then echo "a folder"
else echo "missing"
fi

n=5
if (( n > 3 )); then echo "big"; fi
[[ -z "${name:-}" ]] && echo "name is empty"
[[ "$file" == *.txt ]] && echo "a text file"
if grep -q "TODO" "$file" 2>/dev/null; then echo "has a TODO"; fi
```

Useful tests: `-e` exists, `-f` file, `-d` folder, `-s` not empty, `-x` runnable, `-z` empty text, `-n` text that is not empty, `==` and `!=` for text, `-eq -ne -lt -le -gt -ge` for numbers inside `[[ ]]`.

## Loop over files, numbers and lines in Bash

```bash
for f in *.txt; do
  [[ -e "$f" ]] || continue      # no match leaves the pattern itself
  echo "$f"
done

for i in {1..5}; do echo "$i"; done
for (( i = 0; i < 3; i++ )); do echo "$i"; done

n=3
while (( n > 0 )); do echo "$n"; n=$(( n - 1 )); done
```

## Read a file line by line in Bash

```bash
while IFS= read -r line; do
  echo "line: $line"
done < notes.txt
```

`IFS=` keeps leading spaces and `-r` keeps backslashes. To read the output of a command, use `done < <(command)`.

## Work with text in Bash variables

```bash
s="Hello World.txt"
echo "${s,,}"          # hello world.txt   lower case
echo "${s^^}"          # HELLO WORLD.TXT   upper case
echo "${s/World/Bash}" # Hello Bash.txt    replace the first match, // for all
echo "${s%.txt}"       # Hello World       cut an ending
echo "${s##* }"        # World.txt         cut up to the last space
echo "${s:0:5}"        # Hello             a part
path="/var/log/app.log"
basename "$path"; dirname "$path"
```

## Use arrays in Bash

```bash
items=("apple" "pear" "plum jam")
items+=("fig")
echo "${items[0]}"       # apple
echo "${#items[@]}"      # 4
for item in "${items[@]}"; do echo "$item"; done

declare -A age           # a map from text to value
age[Ann]=31
echo "${age[Ann]}"
for key in "${!age[@]}"; do echo "$key=${age[$key]}"; done
```

## Write a function in Bash

```bash
greet() {
  local name="$1"
  echo "Hello, $name"
  return 0
}

greet "Ann"
message=$(greet "Bob")     # catch what the function prints
```

## Find files by name, size or age in Bash

```bash
find . -name "*.log"                      # by name, in this folder and below
find . -iname "*.jpg" -size +5M           # larger than 5 MB
find . -type f -mtime -7                  # changed in the last 7 days
find . -type d -empty                     # empty folders
find . -name "*.tmp" -delete              # delete what was found
find . -name "*.txt" -exec wc -l {} +     # run a command on the results
```

## Search inside files with grep

```bash
grep "error" app.log                 # lines that contain the word
grep -i "error" app.log              # ignore upper and lower case
grep -rn "TODO" src/                 # in all files below a folder, with line numbers
grep -v "debug" app.log              # lines that do NOT match
grep -c "error" app.log              # count matching lines
grep -E "error|warn" app.log         # either word (extended pattern)
grep -l "main" *.c                   # only the names of the files
grep -A2 -B1 "panic" app.log         # with 2 lines after and 1 before
```

## Replace text in files with sed

```bash
sed 's/old/new/' file.txt            # print with the first match on each line replaced
sed 's/old/new/g' file.txt           # all matches
sed -i 's/old/new/g' file.txt        # change the file itself (macOS: sed -i '' ...)
sed -n '5,10p' file.txt              # print lines 5 to 10
sed '/^#/d' file.txt                 # delete lines that start with #
```

## Pick columns and sum numbers with awk, cut and sort

```bash
awk '{print $1, $3}' data.txt                 # columns 1 and 3, split on spaces
awk -F, '{print $2}' data.csv                 # column 2 of a CSV file
awk '{sum += $2} END {print sum}' data.txt    # sum of column 2
awk '$3 > 100' data.txt                       # lines whose column 3 is above 100
cut -d: -f1 /etc/passwd                       # field 1, split on :
sort data.txt | uniq -c | sort -rn | head     # the most common lines
wc -l data.txt                                # count lines
```

## Redirect output and chain commands in Bash

```bash
command > out.txt          # output to a file (replace)
command >> out.txt         # append
command 2> errors.txt      # only errors
command > all.txt 2>&1     # output and errors
command < input.txt        # input from a file
a | b                      # output of a becomes input of b
a && b                     # run b only if a worked
a || b                     # run b only if a failed
command &                  # run in the background
```

## Check whether a command worked in Bash

Every command ends with an exit code: 0 means success.

```bash
if cp a.txt b.txt; then echo "copied"; else echo "failed"; fi

cp a.txt b.txt
status=$?
(( status == 0 )) || echo "failed with $status"

command -v git >/dev/null || { echo "git is not installed"; exit 1; }
```

## Pack, unpack and download files

```bash
tar -czf backup.tar.gz folder/     # pack and compress
tar -xzf backup.tar.gz             # unpack
tar -tzf backup.tar.gz             # list the content
zip -r backup.zip folder/ ; unzip backup.zip
curl -L -o file.zip https://example.com/file.zip
curl -s https://api.github.com/repos/git/git | head
```

## See and stop processes, and check disk and memory

```bash
ps aux | grep nginx        # find a process
pgrep -a python            # process ids by name
kill 1234                  # ask process 1234 to stop, kill -9 forces it
top                        # live view, q quits
df -h                      # free disk space
du -sh * | sort -h         # the size of each folder here
free -h                    # memory (Linux)
```

## Change permissions and owners

```bash
chmod +x script.sh         # make runnable
chmod 644 file.txt         # owner reads and writes, others read
chmod -R 755 folder/       # folders that everyone may enter
chown user:group file.txt
ls -l                      # shows permissions as rwxr-xr-x
```

## Run a script on a schedule with cron

Edit your table with `crontab -e`. The five fields are minute, hour, day of month, month and day of week.

```bash
# every day at 02:30
30 2 * * * /home/me/backup.sh >> /home/me/backup.log 2>&1
# every 5 minutes
*/5 * * * * /home/me/check.sh
# Mondays at 08:00
0 8 * * 1 /home/me/report.sh
```
