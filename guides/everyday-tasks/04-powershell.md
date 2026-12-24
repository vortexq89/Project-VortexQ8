# PowerShell: everyday tasks

Short answers to the things people do most often in PowerShell on Windows: processes, services, files, text, objects, JSON, web requests and scripts. The examples work in Windows PowerShell 5.1 and in PowerShell 7.

## List processes in PowerShell

```powershell
Get-Process                                              # all processes
Get-Process -Name chrome                                 # by name
Get-Process | Sort-Object CPU -Descending | Select-Object -First 10 Name, Id, CPU
Get-Process | Sort-Object WorkingSet64 -Descending |
    Select-Object -First 10 Name, Id, @{ n = 'MemoryMB'; e = { [math]::Round($_.WorkingSet64 / 1MB) } }
Get-Process | Where-Object { $_.MainWindowTitle } | Select-Object Name, MainWindowTitle
Get-CimInstance Win32_Process | Select-Object ProcessId, Name, CommandLine   # with command lines
```

## Stop and start a process in PowerShell

```powershell
Stop-Process -Name notepad
Stop-Process -Id 1234 -Force
Start-Process notepad.exe
Start-Process -FilePath "setup.exe" -ArgumentList "/quiet" -Wait
Start-Process powershell -Verb RunAs          # start as administrator
```

## List, start and stop services in PowerShell

```powershell
Get-Service | Where-Object Status -eq 'Running'
Get-Service -Name Spooler
Restart-Service -Name Spooler
Stop-Service -Name Spooler
Set-Service -Name Spooler -StartupType Automatic
```

Changing a service needs a PowerShell window that was started as administrator.

## List and find files in PowerShell

```powershell
Get-ChildItem                                     # this folder (alias: dir, ls)
Get-ChildItem -Recurse -Filter *.log              # this folder and all below it
Get-ChildItem -Recurse -File | Sort-Object Length -Descending | Select-Object -First 10 FullName, Length
Get-ChildItem -Recurse -File | Where-Object { $_.LastWriteTime -gt (Get-Date).AddDays(-7) }
Get-ChildItem -Force                              # also hidden files
(Get-ChildItem -Recurse -File | Measure-Object Length -Sum).Sum / 1MB    # folder size in MB
```

## Loop over the files in a folder with PowerShell

`Get-ChildItem` lists the files, and `foreach` or `ForEach-Object` runs your code once for each of them. Inside the loop the file is an object with `Name`, `FullName`, `BaseName`, `Extension`, `Length` and `LastWriteTime`.

```powershell
# every file in one folder
foreach ($file in Get-ChildItem -Path C:\Data -File) {
    "$($file.Name) is $($file.Length) bytes"
}

# the same as a pipeline: $_ is the current file
Get-ChildItem -Path C:\Data -File | ForEach-Object { $_.FullName }

# only some files, and the subfolders too
Get-ChildItem -Path C:\Data -Filter *.log -File -Recurse | ForEach-Object {
    $lines = (Get-Content -LiteralPath $_.FullName | Measure-Object -Line).Lines
    "{0}: {1} lines" -f $_.Name, $lines
}

# change every file: rename all .txt files to .bak
Get-ChildItem -Path . -Filter *.txt -File | Rename-Item -NewName { $_.BaseName + '.bak' }

# loop over the folders instead of the files
Get-ChildItem -Path C:\Data -Directory | ForEach-Object { $_.Name }
```

`-File` leaves the folders out, `-Recurse` goes into subfolders, and `-Filter` is faster than a `Where-Object` after the listing. Use `-LiteralPath` when a name can hold square brackets, and add `-WhatIf` to a command that changes files to see first what it would do.

## Read and write a file in PowerShell

```powershell
$text  = Get-Content notes.txt -Raw               # the whole file as one string
$lines = Get-Content notes.txt                    # an array of lines
Get-Content app.log -Tail 20                      # the last 20 lines
Get-Content app.log -Wait                         # keep showing new lines

Set-Content out.txt "first line" -Encoding UTF8   # create or replace
Add-Content out.txt "added later"                 # append
Get-Process | Out-File processes.txt
```

## Read a file line by line in PowerShell

```powershell
foreach ($line in Get-Content notes.txt) {
    if ($line -match 'error') { Write-Output $line }
}

# for very large files, one line at a time without loading the file
foreach ($line in [System.IO.File]::ReadLines("C:\logs\big.log")) {
    $line
}
```

## Copy, move, rename and delete files in PowerShell

```powershell
Test-Path C:\temp\a.txt                           # True or False
New-Item -ItemType Directory -Path C:\temp\new -Force
Copy-Item a.txt b.txt
Copy-Item C:\src -Destination D:\backup -Recurse
Move-Item b.txt C:\temp\new\
Rename-Item a.txt notes.txt
Remove-Item C:\temp\new -Recurse -Force
Get-ChildItem *.txt | Rename-Item -NewName { $_.Name -replace '\.txt$', '.md' }
```

Add `-WhatIf` to see what a command would do without doing it.

## Search for text in files in PowerShell

`Select-String` is the PowerShell counterpart of grep.

```powershell
Select-String -Path *.log -Pattern "error"
Get-ChildItem -Recurse -Filter *.cs | Select-String "TODO"
Select-String -Path app.log -Pattern "timeout" -Context 1,2      # with lines around
Select-String -Path app.log -Pattern "error" -SimpleMatch -CaseSensitive
(Select-String -Path app.log -Pattern "error").Count
```

## Filter, sort and pick properties of objects in PowerShell

Commands pass objects, not text, along the pipeline.

```powershell
Get-Process | Where-Object { $_.CPU -gt 100 -and $_.Name -like 'c*' }
Get-Process | Sort-Object Name | Select-Object Name, Id -First 5
Get-ChildItem | Group-Object Extension | Sort-Object Count -Descending
Get-ChildItem -File | Measure-Object Length -Sum -Average -Maximum
Get-Process | ForEach-Object { $_.Name.ToUpper() }
Get-Process | Get-Member                           # show the properties and methods
```

Comparison operators: `-eq -ne -gt -ge -lt -le -like -notlike -match -contains -in`, joined with `-and`, `-or`, `-not`.

## Use variables, arrays and hashtables in PowerShell

```powershell
$name = "Ann"
$numbers = 5, 2, 9, 1
$numbers += 7
$numbers | Sort-Object                 # 1 2 5 7 9
$numbers | Sort-Object -Descending
$numbers | Where-Object { $_ -gt 2 }   # filter
[array]::Reverse($numbers)             # reverse the array itself
$numbers[0]; $numbers[-1]; $numbers.Count

$ages = @{ Ann = 31; Bob = 27 }
$ages["Cid"] = 40
$ages.Keys; $ages.ContainsKey("Ann")
foreach ($entry in $ages.GetEnumerator()) { "$($entry.Key) is $($entry.Value)" }

"Hello, $name. Total: $($numbers.Count)"      # values inside double quotes
```

## Use if, loops and functions in PowerShell

```powershell
if ($numbers.Count -gt 3) { "many" } elseif ($numbers.Count -eq 0) { "none" } else { "few" }

foreach ($n in 1..3) { "item $n" }
for ($i = 0; $i -lt 3; $i++) { $i }
while ($true) { break }

function Get-Square {
    param([Parameter(Mandatory)][int]$Number)
    $Number * $Number          # the value left on the pipeline is returned
}
Get-Square -Number 4           # 16
```

## Handle errors in PowerShell

```powershell
try {
    Get-Content missing.txt -ErrorAction Stop
}
catch [System.Management.Automation.ItemNotFoundException] {
    Write-Warning "File not found"
}
catch {
    Write-Error "Failed: $($_.Exception.Message)"
}
finally {
    "done"
}

$ErrorActionPreference = 'Stop'        # make every error in a script stop it
```

## Work with strings in PowerShell

```powershell
$s = "  one, two,three  "
$s.Trim()
$s.Trim() -split '\s*,\s*'             # one two three
"a", "b", "c" -join "-"                # a-b-c
$s -replace 'two', '2'                 # -replace takes a regular expression
$s.ToUpper(); $s.Contains("two"); $s.Trim().StartsWith("one")
"{0:N2} and {1:D3}" -f 3.14159, 7      # 3.14 and 007
"Total".PadRight(10, '.') + "5"
if ("order 1234" -match '(\d+)') { $Matches[1] }    # 1234
```

## Read and write JSON and CSV in PowerShell

```powershell
$data = Get-Content data.json -Raw | ConvertFrom-Json
$data.name
$data | ConvertTo-Json -Depth 10 | Set-Content data.json

$rows = Import-Csv people.csv                     # one object per row
$rows | Where-Object { [int]$_.age -gt 30 }
Get-Process | Select-Object Name, Id, CPU | Export-Csv processes.csv -NoTypeInformation
```

## Call a web API and download a file in PowerShell

```powershell
$repo = Invoke-RestMethod "https://api.github.com/repos/PowerShell/PowerShell"
$repo.stargazers_count

$body = @{ name = "Ann" } | ConvertTo-Json
Invoke-RestMethod -Uri "https://example.com/api/items" -Method Post -Body $body -ContentType "application/json"

Invoke-WebRequest "https://example.com/file.zip" -OutFile file.zip
```

## Check the network in PowerShell

```powershell
Test-Connection example.com -Count 2                 # ping
Test-NetConnection example.com -Port 443             # is a port open
Get-NetIPAddress -AddressFamily IPv4
Get-NetTCPConnection -State Listen | Select-Object LocalPort, OwningProcess
Resolve-DnsName example.com
```

## Get system information in PowerShell

```powershell
Get-ComputerInfo | Select-Object OsName, OsVersion, CsTotalPhysicalMemory
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, LastBootUpTime
Get-PSDrive -PSProvider FileSystem                   # drives and free space
Get-Volume
$PSVersionTable.PSVersion
$env:COMPUTERNAME; $env:USERNAME; $env:PATH -split ';'
```

## Read and set environment variables in PowerShell

```powershell
$env:MY_SETTING = "value"                                            # for this window only
[Environment]::SetEnvironmentVariable("MY_SETTING", "value", "User") # kept for the user
Get-ChildItem Env:
```

## Run a script and allow scripts in PowerShell

```powershell
.\script.ps1 -Name Ann                                     # run a script in this folder
Get-ExecutionPolicy
Set-ExecutionPolicy RemoteSigned -Scope CurrentUser        # allow your own local scripts
powershell -ExecutionPolicy Bypass -File .\script.ps1      # for one run only
```

A script reads its arguments with a `param()` block at the top: `param([string]$Name = "world")`.

## Find commands and get help in PowerShell

```powershell
Get-Command *service*                 # commands by name
Get-Command -Verb Get -Noun *Net*
Get-Help Get-Process -Examples
Get-Alias ls
Get-History
```

## Read the event log and schedule a task in PowerShell

```powershell
Get-WinEvent -LogName System -MaxEvents 20
Get-WinEvent -FilterHashtable @{ LogName = 'Application'; Level = 2; StartTime = (Get-Date).AddDays(-1) }

$action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-File C:\scripts\backup.ps1"
$trigger = New-ScheduledTaskTrigger -Daily -At 2am
Register-ScheduledTask -TaskName "Nightly backup" -Action $action -Trigger $trigger
```

## Pack and unpack a zip file in PowerShell

```powershell
Compress-Archive -Path C:\data\* -DestinationPath backup.zip
Expand-Archive -Path backup.zip -DestinationPath C:\restore
Get-FileHash backup.zip -Algorithm SHA256
```
