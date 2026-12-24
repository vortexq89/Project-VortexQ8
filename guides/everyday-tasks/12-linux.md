# Linux: everyday tasks

Short answers to the things people ask most often about a Linux computer: the health of its disks, heat and fans, free space, logs, services, ports, hardware and packages. The commands are for a terminal on Debian, Ubuntu, Fedora, Arch and their relatives.

## Check the health of an SSD or hard disk on Linux

A disk keeps its own health record, called SMART. `smartctl` from the package smartmontools reads it, and `nvme` from nvme-cli reads the same from an NVMe SSD.

```bash
sudo apt install smartmontools nvme-cli      # Debian and Ubuntu; use dnf or pacman elsewhere
lsblk -d -o NAME,MODEL,SIZE,ROTA,TRAN        # the disks: ROTA 0 is an SSD, TRAN says sata or nvme
sudo smartctl -H /dev/sda                    # the short verdict: PASSED or FAILED
sudo smartctl -a /dev/sda                    # everything: attributes, error log and self-tests
sudo smartctl -a /dev/nvme0                  # an NVMe SSD
sudo nvme smart-log /dev/nvme0               # the same from nvme-cli
sudo smartctl -t short /dev/sda              # start a self-test of about two minutes
sudo smartctl -l selftest /dev/sda           # read its result afterwards
sudo dmesg | grep -i -E 'i/o error|nvme|ata[0-9]' | tail    # read and write errors the kernel saw
```

What to look at:

- NVMe SSD: `critical_warning` should be 0, `media_errors` should be 0, `available_spare` should be above its threshold, and `percentage_used` shows the wear (100 means that the rated life is used up, not that the disk stops).
- SATA SSD: `Reallocated_Sector_Ct` and `Reported_Uncorrect` should be 0, and the wear value, named `Wear_Leveling_Count`, `Media_Wearout_Indicator` or `Percent_Lifetime_Remain` by its maker, should not be near its end.
- Hard disk: the raw values of `Reallocated_Sector_Ct`, `Current_Pending_Sector` and `Offline_Uncorrectable` should be 0. When they grow, copy your data and replace the disk.

A verdict of PASSED only means that no value crossed the maker's limit, so read the values too. The service `smartd` can watch the disks and warn you, and `systemctl status fstrim.timer` shows whether an SSD is trimmed every week.

## Find out why a laptop fan is loud on Linux

The fan follows the temperature, and the temperature mostly follows the processor. So first find what keeps the processor busy, then look at the temperatures and the power profile.

```bash
top -o %CPU                                      # the busiest processes first (q quits)
ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head    # the same as a list
sudo apt install lm-sensors                      # once, then: sudo sensors-detect --auto
sensors                                          # temperatures and fan speeds
cat /sys/class/thermal/thermal_zone*/temp        # temperatures in thousandths of a degree
powerprofilesctl get                             # performance, balanced or power-saver
powerprofilesctl set balanced
```

Usual causes and what helps:

- One process uses a whole core: a browser tab, a file indexer, a stuck update or a game. Close it or stop it with `kill PID`.
- The power profile is "performance". Set "balanced" or "power-saver".
- The second graphics card stays switched on. On a laptop with two, choose the on-demand mode of its driver, for example `sudo prime-select on-demand` on Ubuntu with NVIDIA.
- The firmware controls the fan badly. Update the BIOS, and on Intel laptops install `thermald`. `tlp` saves power too, but do not run it together with power-profiles-daemon.
- Dust in the cooler or old thermal paste. If the temperature is above 80 degrees while the processor is idle, clean the fan and the vents.

## Check free disk space and find large folders on Linux

```bash
df -h                                   # free space of every mounted file system
df -h /home                             # of the one that holds a folder
du -sh ~/Downloads                      # the size of one folder
sudo du -xh / --max-depth=1 2>/dev/null | sort -h | tail     # the largest folders at the top
du -ah ~ 2>/dev/null | sort -h | tail -n 20                  # the 20 largest files and folders at home
sudo find / -xdev -type f -size +500M 2>/dev/null            # every file above 500 MB
df -i                                   # free inodes: a disk can be full while space is left
journalctl --disk-usage                 # the size of the system log
sudo journalctl --vacuum-size=200M      # shrink it
sudo apt clean                          # empty the package cache on Debian and Ubuntu
```

`ncdu /` shows the same as a list that you can walk through with the arrow keys.

## Read the system log on Linux

On a system with systemd the log is the journal, and `journalctl` reads it.

```bash
journalctl -b                           # everything since this boot
journalctl -b -1 -e                     # the end of the boot before this one
journalctl -p err -b                    # only errors and worse
journalctl -u ssh.service --since "1 hour ago"
journalctl -f                           # follow new lines as they come
journalctl -k                           # kernel messages
sudo dmesg -T | tail -n 50              # kernel messages with readable times
journalctl _PID=1234                    # the lines of one process
journalctl --since "2026-01-05 10:00" --until "2026-01-05 11:00"
```

Older text logs are in `/var/log`, for example `/var/log/syslog` or `/var/log/messages`.

## Start, stop and check a service on Linux

```bash
systemctl status nginx                  # is it running, and its last log lines
sudo systemctl start nginx
sudo systemctl stop nginx
sudo systemctl restart nginx
sudo systemctl reload nginx             # read the configuration again without a stop
sudo systemctl enable --now nginx       # start it now and at every boot
sudo systemctl disable nginx
systemctl list-units --type=service --state=running
systemctl --failed                      # the services that did not start
systemctl is-active nginx
systemctl is-enabled nginx
```

After you change a unit file, run `sudo systemctl daemon-reload`. `journalctl -u nginx -e` shows why a service failed.

## Find which program uses a port on Linux

```bash
sudo ss -tulpn                          # every listening TCP and UDP port with its program
sudo ss -tlnp 'sport = :8080'           # who listens on port 8080
sudo lsof -i :8080                      # the same with lsof
sudo fuser 8080/tcp                     # only the process ids
ss -tn state established                # the open connections
```

Without `sudo` you see the ports, but the program names only of your own processes.

## Show the hardware of a Linux computer

```bash
lscpu                                   # the processor
free -h                                 # memory in use and free
lsblk -o NAME,SIZE,TYPE,MOUNTPOINT,MODEL    # disks and partitions
lspci | grep -i -E 'vga|3d|network'     # graphics and network cards
lsusb                                   # USB devices
sudo dmidecode -t system                # maker and model of the computer
sudo dmidecode -t memory                # the memory modules and free slots
uname -r                                # the kernel version
cat /etc/os-release                     # the distribution and its version
upower -i "$(upower -e | grep BAT)"     # the battery and its health
```

`inxi -Fxz` prints all of this in one report when the package inxi is installed.

## Install, update and remove packages on Linux

```bash
# Debian, Ubuntu, Mint
sudo apt update && sudo apt upgrade
sudo apt install htop
sudo apt remove htop
apt search htop
dpkg -L htop                            # the files of a package
dpkg -S /usr/bin/htop                   # the package of a file

# Fedora, RHEL
sudo dnf upgrade
sudo dnf install htop
sudo dnf remove htop
rpm -ql htop
rpm -qf /usr/bin/htop

# Arch, Manjaro
sudo pacman -Syu
sudo pacman -S htop
sudo pacman -Rs htop
pacman -Ql htop
pacman -Qo /usr/bin/htop

# openSUSE
sudo zypper refresh && sudo zypper update
sudo zypper install htop
```
