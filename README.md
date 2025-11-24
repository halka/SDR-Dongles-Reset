# SDR Dongles Reset 

Utilities for SDR Dongles (e.g., RTL-SDR/RTL2832). Helps recover hung sticks by issuing a USB reset, and can enumerate/reset them in bulk **For Feeders!**

## Note
The instructions below target Linux systems. `usbreset.c` relies on Linux's USBDEVFS, and `bus.sh` uses Linux tools like `lsusb`.

## Prerequisites
### Debian/Ubuntu/Raspberry Pi

```bash
sudo apt update && sudo apt install -y build-essential usbutils jq
```

## Compile `usbreset.c`

1) From the repo root, build the helper binary:

```bash
 gcc -O2 -Wall usbreset.c -o usbreset
```

2) Optional: install it into your PATH so `bus.sh` can find it if not in the repo folder:

```bash
 sudo install -m 0755 ./usbreset /usr/local/bin/usbreset
```

---

## Use `bus.sh` (SDR dongles)

`bus.sh` finds matching devices via `lsusb` and invokes `usbreset` for each. It emits a JSON array to stdout and logs informational messages to stderr.

Make it executable:

```bash
 chmod +x ./bus.sh
```

Basic usage:

```bash
sudo ./bus.sh [--dry-run|-n] [--device-name|-d 'pattern']
```

- `--dry-run` (`-n`): discover devices but do not reset; results are marked `"dry-run"`.
- `--device-name` (`-d`): grep pattern applied to `lsusb` lines. Default is `Realtek Semiconductor Corp. RTL`.
- `--help` (`-h`): show usage.

Examples:

- List matching Realtek devices without resetting (dry run):

```
 ./bus.sh --dry-run | jq . 2>/dev/null
```

- Reset matching Realtek devices (will invoke `sudo ./usbreset ...` internally):

```
 ./bus.sh 2>bus.log | jq .
```

- Reset devices matching a custom name, e.g., `RTL2838`:

```
 ./bus.sh -d 'RTL2838' 2>bus.log | jq .
```

Output format (one object per device):

```json
[
  {
    "result": "check machine",
    "serial": "unknown",
    "type": "RTL2838 DVB-T",
    "vendor": "0bda:2838",
    "path": "001/005"
  },
  {
    "result": "success",
    "serial": "150",
    "type": "RTL2838 DVB-T",
    "vendor": "0bda:2838",
    "path": "001/006"
  },
  {
    "result": "dry-run",
    "serial": "136",
    "type": "RTL2838 DVB-T",
    "vendor": "0bda:2838",
    "path": "001/007"
  },
  {
    "result": "usbreset not available",
    "serial": "1090",
    "type": "RTL2832U DVB-T",
    "vendor": "0bda:2832",
    "path": "001/020"
  }
]
```

## Check
- `bus.sh` tries `./usbreset` first; if not executable, it falls back to a `usbreset` found in `PATH`.
- It requires `lsusb` (`usbutils` package). If missing, the script exits with an error.
- Informational logs (device discovery, warnings) go to stderr; the JSON array is printed to stdout. Redirect stderr if you want pure JSON: `./bus.sh 2>/dev/null`.

## Troubleshooting

- `lsusb: command not found` → Install `usbutils` (see prerequisites).
- `usbreset not found or not executable` in `bus.sh` output → Build `usbreset` in the repo or install it in your PATH.
- `Error in ioctl` or permission errors -> Run with `sudo`, or consider `setcap` (may still require elevated privileges depending on your setup).
- Result `check machine` → The script did not detect the standard success strings; check `dmesg -T` and the `bus.sh` stderr log for hints.

## Safety

Resetting a USB device will momentarily disconnect it. Ongoing operations (e.g., SDR capture) will be interrupted. Run resets only when safe to do so.

## License
MIT License

Copyright (c) 2025 halka

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Author
[halka](https://halka.jp) from Goryokaku
