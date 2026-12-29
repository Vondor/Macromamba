#!/bin/sh
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Creates and starts a headless emulator of one Android version on a CI runner
# with KVM, using Google's SDK tools, and waits until it has booted.
# Usage: tools/ci/start-emulator.sh API_LEVEL
set -eu
api=$1
image="system-images;android-$api;default;x86_64"
sdk=${ANDROID_HOME:?set ANDROID_HOME to the Android SDK}
PATH="$sdk/cmdline-tools/latest/bin:$sdk/platform-tools:$sdk/emulator:$PATH"
# avdmanager and the emulator do not agree on the default folder for devices.
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"

# GitHub's runners have KVM but the runner user may not open it.
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' |
    sudo tee /etc/udev/rules.d/99-kvm4all.rules >/dev/null
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm

yes | sdkmanager --licenses >/dev/null || true
sdkmanager --install "platform-tools" "emulator" "$image" >/dev/null
echo no | avdmanager create avd --force --name ci --package "$image" --device pixel_2

nohup emulator -avd ci -no-window -no-audio -no-boot-anim -no-snapshot \
    -gpu swiftshader_indirect >emulator.log 2>&1 &
pid=$!

for _ in $(seq 1 120); do
    if [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ]; then
        adb shell settings put global window_animation_scale 0
        adb shell settings put global transition_animation_scale 0
        adb shell settings put global animator_duration_scale 0
        echo "Android API $api booted"
        exit 0
    fi
    kill -0 "$pid" 2>/dev/null || break
    sleep 5
done
echo "the emulator stopped or did not boot within 10 minutes" >&2
tail -n 50 emulator.log >&2
exit 1
