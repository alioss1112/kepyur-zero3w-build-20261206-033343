#!/bin/bash
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends ca-certificates git build-essential cmake ninja-build pkg-config libusb-1.0-0-dev binutils-mipsel-linux-gnu xxd python3 libsdl2-dev libsdl2-ttf-dev fonts-dejavu-core libgl1-mesa-dri libegl-mesa0
mkdir -p /usr/local/src /usr/local/libexec
cd /usr/local/src
git clone https://github.com/gilankpam/kepyur.git
cd kepyur
if [[ -n ${KEPYUR_REF:-} ]]; then git checkout "$KEPYUR_REF"; fi
git submodule update --init third_party/libusb third_party/wifi-sdr
git -C third_party/wifi-sdr submodule update --init external/devourer
install -m644 /tmp/vrx-kit/vrx.cpp native/tools/zero3_vrx.cpp
cat >> native/CMakeLists.txt <<'CMAKE'
find_package(PkgConfig REQUIRED)
pkg_check_modules(VRX_SDL REQUIRED IMPORTED_TARGET sdl2 SDL2_ttf)
add_executable(zero3_vrx tools/zero3_vrx.cpp)
target_link_libraries(zero3_vrx PRIVATE kepyur_radio Threads::Threads PkgConfig::VRX_SDL)
target_compile_options(zero3_vrx PRIVATE -O3 -mcpu=cortex-a55)
CMAKE
cmake -S native -B build/zero3 -G Ninja -DKEPYUR_RADIO=ON -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS=-mcpu=cortex-a55
cmake --build build/zero3 --target zero3_vrx wsdr_usbmode kp_live -j "${BUILD_JOBS:-2}"
install -m755 build/zero3/zero3_vrx /usr/local/bin/kepyur-vrx
install -m755 build/zero3/wsdr_usbmode build/zero3/kp_live /usr/local/bin/
git rev-parse HEAD > /etc/kepyur-source-revision
rm -rf build
install -m755 /tmp/vrx-kit/usb-prepare.py /usr/local/libexec/kepyur-usb-prepare
install -m644 /tmp/vrx-kit/kepyur-vrx.service /etc/systemd/system/
cat >/etc/default/kepyur-vrx <<'CONF'
# Set a frequency (MHz) to boot in fixed-channel mode; empty means automatic scan.
VRX_FREQUENCY=
# SDL_KMSDRM_DEVICE_INDEX=0
CONF
cat >/etc/modprobe.d/kepyur-vrx.conf <<'CONF'
# Reserve the USB RTL8812BU for libusb, not WLAN. Onboard WLAN may use a different driver.
blacklist rtw88_8822bu
blacklist 88x2bu
blacklist rtl88x2bu
blacklist 8822bu
blacklist rtl8822bu
CONF
systemctl enable kepyur-vrx.service
systemctl set-default multi-user.target
systemctl mask getty@tty1.service display-manager.service
# Disable Armbian first-login customization on this appliance; no visible login prompt.
rm -f /root/.not_logged_in_yet
if [[ -f /boot/armbianEnv.txt ]]; then
 sed -i '/^verbosity=/d;/^console=/d' /boot/armbianEnv.txt
 printf '\nverbosity=0\nconsole=serial\n' >> /boot/armbianEnv.txt
fi
# Keep upstream and frontend sources (GPL); retain build tools for reproducibility.
apt-get clean
