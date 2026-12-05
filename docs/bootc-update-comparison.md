# Record a bootc update on each Mac

Run these commands in Bash on each host after its image build is published.
`bootc update` follows the image tag already configured on that host; check
`sudo bootc status` first if unsure.

```bash
sudo -v
set -o pipefail
{ time sudo bootc update; } 2>&1 | tee "$HOME/bootc-update-$(date +%Y%m%d-%H%M%S).log"
```

Output appears in the terminal and a dated log in your home directory.
Authenticating first excludes password-entry time. Record:

- Reported download size.
- Any download/import timings printed by bootc.
- Final `real` time: total elapsed time, including staging.

Run once per host for the comparison. A second run reuses downloaded content;
background updates may also have downloaded content beforehand. Note this if
the transfer is zero bytes. Keep logs local rather than committing host data.

After a successful update, reboot when ready and verify the marker:

```sh
cat /usr/share/silverletter/update-probe.txt
```

Expected output: `silverletter-update-probe-v1`.

Compare the regular `silverletter:latest` host with the
`silverletter-macbook9:slim-testing-zstd` host. Their different Fedora versions,
hardware, caches and image layouts mean this measures the complete update
paths, rather than isolating compression alone.
