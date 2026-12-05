#!/bin/bash
set -euo pipefail
# Capture the unmodified base, before hardware/toolchain installation.
mkdir -p /usr/share/silverletter
rpm -qa --qf '%{NAME}\n' | sort -u > /tmp/silverletter-base-packages
cp /tmp/silverletter-base-packages /usr/share/silverletter/base-packages.txt
printf '%s\n' "${BASE_IMAGE:?Missing base image reference}" > /usr/share/silverletter/base-image.txt
