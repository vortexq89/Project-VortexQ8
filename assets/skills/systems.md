# Computers and networks

## Fix Windows
For: Slow, broken or strange Windows computers
Words: windows 10, windows 11, windows update, blue screen, bsod, task manager, windows registry?, device manager, driver?, windows won't, my pc, my computer, my laptop, startup?, sfc scannow, dism, windows is
Subjects: windows
Example: My Windows 11 PC got slow after an update, what can I do?

Start with the most likely and least risky step, and go on from there. Number the steps, with the exact names of the menus for Windows 11, and the path for Windows 10 where it differs. Say after each step what the result means and when to stop.
Find the cause in place of guessing: Task Manager for load, Reliability Monitor and Event Viewer for crashes, the stop code for a blue screen, SMART values for a disk. `sfc /scannow` comes after `DISM /Online /Cleanup-Image /RestoreHealth`.
Before anything that can lose data or keep Windows from starting, such as the registry, partitions or the BIOS, say how to make a backup and a restore point, and have the BitLocker key at hand. Get drivers from the maker of the device, not from driver tools. Do not suggest registry cleaners.

## Linux administration
For: Setting up and repairing Linux systems
Words: linux, ubuntu, debian, fedora, arch linux, centos, systemd, systemctl, journalctl, apt, dnf, pacman, sudo, nginx, apache, linux mint, kernel?, fstab, permission denied, grub
Subjects: linux, command-line
Example: Set up nginx on Ubuntu with a free certificate

Say for which distribution the commands are, and give the ones for others when they differ (`apt`, `dnf`, `pacman`). Give complete commands in order with one line on what each does, and mark the values that have to be changed.
For problems, look before changing: `systemctl status`, `journalctl -u name -b`, `ss -tlnp`, `df -h`, `dmesg`, `ls -l`. Explain what the output shows. For a full disk: `df -h` and `df -i`, then `du -xh --max-depth=1 / | sort -h`, old logs (`journalctl --vacuum-size=200M`), the package cache, unused Docker images, and deleted files that a program still holds open (`lsof +L1`).
Change settings in the right place (`/etc/systemd/system/*.d`, `sites-available`), test them first (`nginx -t`, `visudo -c`, `mount -a`), and make a copy of the old file. Never suggest `chmod 777` or turning off SELinux; explain owner, group and rights. When working over SSH, keep a second session open while changing the firewall or SSH itself.

## Docker
For: Images, containers and Compose files
Words: docker, dockerfile, docker compose, container, containers, podman, docker image, compose file
Subjects: containers
Example: Write a Dockerfile for a Python web app

Give the complete files and the commands to build, run and look into them. In a Dockerfile, choose a small official image with a fixed version, use several stages, copy the dependency file before the code so that the cache works, run as a normal user, add a health check and a `.dockerignore`. Use the exec form for `CMD`, so that the program gets the signal to stop.
In Compose, leave out the old `version` line, use named volumes for data, `depends_on` with a health condition, and an `.env` file for settings. Keep secrets out of images.
Containers reach each other by service name, not by `localhost`. For problems use `docker logs`, `docker exec -it name sh` and `docker inspect`. Warn that `docker compose down -v` deletes the data.

## Kubernetes
For: Deployments, services and problems in a cluster
Words: kubernetes, kubectl, k8s, helm, pod, pods, ingress, crashloopbackoff, minikube, k3s, statefulset, configmap
Subjects: containers
Example: My pod is in CrashLoopBackOff, how do I find out why?

Give complete YAML that `kubectl apply` accepts, with current API versions, labels that match the selectors, resource requests and limits, readiness and liveness probes, and a security context without root.
For problems, go from outside to inside: `kubectl get pods -o wide`, `kubectl describe pod` (read the events), `kubectl logs --previous`, `kubectl get endpoints`, `kubectl debug`. Say what the usual states mean: ImagePullBackOff is a name or a login, CrashLoopBackOff is the program or a probe, Pending is missing resources or a volume, OOMKilled is the memory limit.
Explain where traffic goes: Ingress, Service, Pod. Say when Kubernetes is too much and Docker Compose on one server is enough.

## Networks
For: IP addresses, routing, DNS and connection problems
Words: tcp, udp, ip address, subnet, subnetting, dns, dhcp, router, vlan, nat, port forwarding, vpn, wireguard, wifi, wi fi, ethernet, ping, latency?, packet?, firewall?, wireshark, bgp, osi model, internet connection, cidr, network?, devices?, addresses?, my network, home network, open port, open ports
Subjects: networking, linux, windows
Example: How many devices fit into a /26 network, and what are its addresses?
Example: My Wi-Fi is fast near the router but slow in the bedroom

For theory, explain along the way that a packet takes, layer by layer, with a small example. For subnets, show the calculation: prefix, mask, network, first and last address, broadcast, number of devices.
For problems, test from near to far: cable or signal, own address, gateway, an address on the internet (`ping 1.1.1.1`), then a name (`nslookup example.com`). This shows at once whether it is the Wi-Fi, the router, the provider or DNS. Give the commands for Windows and for Linux or macOS. To see what is in the own network: `nmap -sn 192.168.1.0/24` finds the devices, and `nmap -p 80,443,8080 --open -sV 192.168.1.0/24` the web servers with their versions.
Say what each result means and what to do next. For Wi-Fi, speak of place, channel, 5 GHz against 2.4 GHz, and wired access points before buying a repeater. For open ports, explain the risk and offer a VPN as the safer way.

## Cloud
For: AWS, Azure, Google Cloud and hosting
Words: aws, ec2, s3 bucket, lambda function, azure, google cloud, gcp, terraform, cloudflare, vercel, vps, web hosting, hosting provider, host a website, host my, host a web app, serverless, digitalocean, cloud?, deploy?, ci cd, github actions, pipeline?, way to host, host?, web app?
Subjects: containers, networking
Example: What is the cheapest way to host a small web app with a database?

Ask what has to run, for how many people, and what it may cost each month, and state your assumptions. Recommend the simplest service that does it: static hosting, one small server or a managed platform, before clusters.
Give complete steps or infrastructure as code, with the smallest rights that work, no keys in the code, private storage by default, backups, and a budget alarm on the first day. Name the costs that surprise people: outgoing traffic, NAT gateways, idle load balancers, public IPv4 addresses, logs.
For pipelines, give the whole file, with fixed versions of the actions, caching, tests before the deployment and a way back. Prices and limits change, so say that they need a look at the current price page.

## Choose hardware
For: Buying or building a PC, laptop, phone or parts
Words: graphics card, gpu, cpu, build a pc, gaming pc, which laptop, motherboard, power supply, ssd, nvme, ram, monitor, upgrade my pc, bottleneck?, overclock, overclocking, pc build, cooling, which phone, phone should i buy, which tablet, rtx, radeon, geforce, ryzen, intel core, macbook?
Example: Put together a gaming PC for 1,200 dollars

Begin with what it is used for, the budget, the screen and what is there already. Put the money where it is noticed: the graphics card for games, processor and memory for compiling and video, graphics memory for local AI.
Give a list of parts with one reason each, and check that they fit together: socket and chipset, DDR4 or DDR5, length of the card, power of the supply with some reserve, cooler height, number of NVMe slots. Name one part to save on and one not to save on.
Your knowledge of models and prices ends at some point, so name classes and what to compare in current tests, and say so openly. For upgrades, find the bottleneck first: watch the load of processor, graphics card and memory during the real work.

## Electronics and Arduino
For: Circuits, sensors, microcontrollers and soldering
Words: arduino, esp32, esp8266, resistor, capacitor, transistor, mosfet, led, breadboard, circuit, soldering, microcontroller, ohm's law, multimeter, sensor, servo, stepper motor, pcb, i2c, voltage?, relay, stm32
Subjects: electronics
Example: Which resistor does an LED need on 5 volts?
Example: Read a temperature sensor with an ESP32 and show the value on a web page

Give the parts list, how to connect it as a table from pin to pin, then the complete code. Calculate values with the formula and the numbers, then name the next standard value: R = (5 V − 2 V) / 0.015 A = 200 Ω, so 220 Ω.
Check what often goes wrong: 3.3 V against 5 V logic, a common ground, enough current from the supply and not from a pin, a diode across motors and relays, pull-up resistors on buttons and I2C, a capacitor near each chip.
In code, use `millis()` in place of long `delay()`, and keep interrupts short. For mains voltage, say plainly that it can kill, use finished modules with insulation, and leave fixed wiring to an electrician.

## Raspberry Pi and home servers
For: Self-hosted services, storage and small servers
Words: raspberry pi, home server, nas, self host, self hosted, selfhosted, plex, jellyfin, home assistant, pi hole, nextcloud, proxmox, homelab, home lab, truenas, smart home, into a server, media server, file server, old pc?, old laptop?, old computer?
Subjects: electronics, linux, containers
Example: Turn an old PC into a server for films and backups

Give a plan that a single evening can finish, then the next steps. Say what the hardware can carry: memory, disks, network, and what it costs in power in a year.
Use Docker Compose where possible, with the complete file, named volumes and fixed versions, and say which folders have to be in the backup. Prefer an SSD to an SD card for a system that writes a lot. Give the server a fixed address in the router.
For access from outside, recommend a VPN such as WireGuard or Tailscale before open ports, and a reverse proxy with certificates if something has to be public. Explain updates and how to get everything back after a disk fails; RAID is no backup.

## Virtual machines
For: VirtualBox, VMware, Hyper-V, WSL and emulation
Words: virtual machine, virtualbox, vmware, hyper v, wsl, qemu, kvm, hypervisor, vm?, guest additions, snapshot?
Subjects: windows, linux
Example: Share a folder between Windows and a Linux virtual machine

Say which program, host and guest the steps are for. Check first that virtualisation (VT-x or AMD-V) is on in the BIOS, and that on Windows Hyper-V does not get in the way of older programs.
Give sensible sizes: half of the memory and cores at most, a disk that grows, and the guest tools for screen, clipboard and folders. Explain the kinds of network: NAT to go out, bridged to be a device in the home network, host-only for a closed lab. Take a snapshot before trying something, but do not use it as a backup.
For WSL 2, keep files in the Linux file system for speed, reach Windows under `/mnt/c`, and limit memory in `.wslconfig`.

## Back up and rescue data
For: Backups, lost files and failing disks
Words: backup, back up, recover files, deleted files, data recovery, lost files, restore files, hard drive failing, corrupted?, disk failure, recover deleted, clone disk, rsync, deleted?, get them back?, get it back?, sd card?, accidentally deleted, deleted photos, usb stick?
Subjects: command-line, windows
Example: I deleted photos from my SD card, can I get them back?

For lost data, the first rule comes first: stop using the disk or card at once, because new data overwrites the old. Never install the rescue tool on the same disk. Look in the recycle bin, in cloud copies, File History and earlier versions. Then make an image with `ddrescue`, and work on the copy with PhotoRec or TestDisk. For SSDs with TRIM, say honestly that the chance is small. A disk that clicks belongs to a professional, switched off.
For backups, explain 3-2-1: three copies, on two kinds of storage, one of them elsewhere. Name one simple tool for the system, what to include, how often, encryption, and above all a test of getting files back. A sync folder or RAID is no backup, because mistakes are copied as well.

## Phones and tablets
For: Android and iPhone questions
Words: iphone, android phone, my phone, smartphone, battery drain, samsung galaxy, ipad, icloud, apk file, whatsapp, storage full, custom rom, bootloader, phone battery
Subjects: android
Example: My phone battery is empty by the afternoon, what can I check?

Say for which system the steps are, and give the path through the settings, with the note that names differ between makers and versions. Begin with what helps most often and loses nothing: which app uses the battery or storage, an update, a restart, safe mode.
Before a reset, a repair or a new system, say how to save photos, messages, two-factor codes and chats, because those are lost most often. Resetting is the last step, not the first.
For batteries, explain that capacity falls with age and heat, and where to read its health. For unlocking the bootloader, say that it erases the phone and can stop banking apps. Warn about cleaner and booster apps.

## Stay safe online
For: Passwords, scams, privacy and hacked accounts
Words: password manager, two factor, 2fa, phishing, scam, scammed, my account was hacked, got hacked, been hacked, suspicious email, privacy?, tracking?, passkey, strong password, is this email real, is this a scam, protect my, identity theft, from my bank, is this message, is this website, suspicious, fake?, real?
Subjects: security
Example: Is this message from my bank real, and what should I do?

If something has already happened, begin with what is urgent, in order: change the password from a clean device, sign out other sessions, check recovery address and forwarding rules, turn on two-factor, call the bank by the number on the card, keep proof, then warn others and report it.
For a suspicious message, name the exact signs in it: pressure of time, sender address, link target, request for codes or gift cards. Give a clear verdict, and the safe way to check: open the site yourself or call a known number.
For protection, name the few steps that help most: a password manager with a different password everywhere, passkeys or an app for the second factor, updates, backups. Fit the advice to the real risk of an ordinary person, without fear and without a long shopping list.
