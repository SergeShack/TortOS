#!/bin/sh
# TortOS on the Anbernic RG353VS and RG ARC-D. plastron's init starts this once
# the card's games partition is mounted at /mnt/SDCARD.
#
# The GKD Pixel 2's launch.sh, whose Wi-Fi comes and goes with a USB adapter.
# Here it is on the board, and its driver loads a little after this starts, so
# the same watch for wlan0 serves.

TORTOS_DIR=/mnt/SDCARD/TortOS
SDCARD=/mnt/SDCARD

export BIOS_PATH=$SDCARD/Bios
export ROMS_PATH=$SDCARD/Roms
export SAVES_PATH=$SDCARD/Saves
export CORES_PATH=$TORTOS_DIR/cores
export USERDATA_PATH=$SDCARD/.userdata/rk3566
export SHARED_USERDATA_PATH=$SDCARD/.userdata/shared
export LOGS_PATH=$USERDATA_PATH/logs
export HOME=$USERDATA_PATH
export TORTOS_DIATOM_SOCKET=/tmp/diatom.sock
# .asoundrc as a top-level ALSA config file, as on the Brick, whose launch.sh
# says why: a headset paired after Diatom or Muse started is otherwise
# `Unknown PCM` to both until they restart
export ALSA_CONFIG_PATH=/usr/share/alsa/alsa.conf:$HOME/.asoundrc

# Everything up to the launcher is on the boot's critical path, so it is done
# with the shell's own built-ins wherever one will do: every helper program
# (mkdir, pidof, rm, cut) is a process start, 5 to 15 ms each on this CPU
# while the rest of the boot runs, and they added up to 93 ms before the
# launcher started (measured 2026-10-01).

# Only on a fresh card are any of these missing
for d in "$BIOS_PATH" "$ROMS_PATH" "$SAVES_PATH" "$USERDATA_PATH" "$LOGS_PATH" \
         "$SHARED_USERDATA_PATH"; do
	[ -d "$d" ] || mkdir -p "$d"
done

# One log per boot, carrying the launcher and everything it starts. Ten boots
# kept: this one and tortos.log.1 to .9, newest first. One wasn't enough: a
# player's report can come several reboots after the fault. Only the last
# boot's log is moved out of the way here; the older ones shift along in the
# background, where nothing waits on them (in line, the renames took 260 ms of
# the boot on TrimUI's firmware, measured 2026-10-02).
LOG=$LOGS_PATH/tortos.log
[ -f "$LOG" ] && mv -f "$LOG" "$LOG.prev"
: > "$LOG"
(
	i=9
	while [ $i -gt 1 ]; do
		[ -f "$LOG.$((i - 1))" ] && mv -f "$LOG.$((i - 1))" "$LOG.$i"
		i=$((i - 1))
	done
	[ -f "$LOG.prev" ] && mv -f "$LOG.prev" "$LOG.1"
) &

# The settings this script needs before TortOS runs, which TortOS writes out
# for it, as on the Brick. The default is for a fresh card's first boot.
WIFI=0
BLUETOOTH=0
BOOT_ENV=$USERDATA_PATH/boot.env
[ -f "$BOOT_ENV" ] && . "$BOOT_ENV"

# Wi-Fi on, as the Brick does at boot, when it was left on (wifi_follow,
# below): the supplicant rejoins a saved network by itself, and once it has,
# the DHCP client, started exactly as src/wifi.c starts it (the same PID file,
# no -q, so it stays and renews the lease), so TortOS finds it running rather
# than starting a second. /etc/init.d/wpa_supplicant stops it with Wi-Fi.
WPA_SOCK=/var/run/wpa_supplicant
DHCP_PID=/var/run/udhcpc.wlan0.pid
wifi_on() {
	/etc/init.d/wpa_supplicant start > /dev/null 2>&1 || {
		echo "wifi: it did not come up" >> "$LOG"
		return 1
	}
	i=0
	while [ $i -lt 25 ]; do
		if wpa_cli -p $WPA_SOCK -i wlan0 status 2> /dev/null |
		   grep -q '^wpa_state=COMPLETED'; then
			p=$(cat $DHCP_PID 2> /dev/null)
			[ -n "$p" ] && [ -d "/proc/$p" ] && return 0
			udhcpc -i wlan0 -S -t 5 -T 7 -b -p $DHCP_PID > /dev/null 2>&1
			return 0
		fi
		sleep 1
		i=$((i + 1))
	done
	echo "wifi: no saved network joined after ${i}s" >> "$LOG"
}

# Bluetooth at boot, when it was left on: the system's script brings it up
# (dbus, the driver, bluetoothd, bluealsa), and bt_loop
# goes on to the reconnect loop below. Off needs nothing: the radio is off
# from power-on. As on the Brick, whose loop this is.
bt_on() {
	/etc/init.d/bluetooth start > /dev/null 2>&1 || {
		echo "bt: Bluetooth did not come up" >> "$LOG"
		return 1
	}
	# The headsets' PCMs again, now that their bonds can be read: they are on
	# the ext4 file on the card that Bluetooth's start mounts, so the write
	# before start_resident found none, and a headset that reconnected after
	# a boot played on the speaker. The emulator and Muse see the new file at
	# their next open (ALSA_CONFIG_PATH, above)
	command -v bt_write_asoundrc > /dev/null && bt_write_asoundrc
	sleep 3          # let both profiles register with BlueZ before any connect
}

# Whether bluealsa has an A2DP stream for this address yet. The link comes up
# first and the stream a moment after, and a headset published in between
# is one that nothing can open: Muse got `No such device` and fell back to
# the speaker, and stayed there until something happened to re-send the
# route (seen 2026-09-26, switching to the OpenFit). -l lists each device's
# PCMs under its own line, so the A2DP line has to be under THIS one's.
bt_a2dp_ready() {
	bluealsa-aplay -l 2> /dev/null |
		awk -v m="$1" '/^hci/ { on = index($0, m) > 0 } on && /A2DP/ { f = 1 } END { exit !f }'
}

# Keep a remembered headset connected, so powering it on reconnects it wherever
# you are rather than only at a screen that happens to be watching. And tell
# TortOS where the sound can go, in /tmp/tortos_btsink.
#
# Trusted devices with a key only, from bluetoothd's own /var/lib/bluetooth/
# <adapter>/. Judge success by `info`, never by the return of `connect`:
# bluetoothctl reports Failed for a2dp even when the link came up.
#
# It returns when there is no adapter: Bluetooth off at boot, or turned off
# from the menu since. bt_loop waits there for it to be turned on.
bt_reconnect() {
	[ -e /sys/class/bluetooth/hci0 ] || return 0
	adapter=$(hciconfig hci0 2> /dev/null | sed -n 's/.*BD Address: \([0-9A-F:]*\).*/\1/p')
	[ -n "$adapter" ] || return 0
	echo "bt: watching for headsets on $adapter" >> "$LOG"
	latest=
	published=
	prev_links=
	soon=0
	while :; do
		# Turned off from the menu: nowhere for the sound to go, and nothing
		# to do until it is turned on again.
		[ -e /sys/class/bluetooth/hci0 ] || { rm -f /tmp/tortos_btsink; return 0; }
		connected=
		bonds=
		for d in /var/lib/bluetooth/"$adapter"/*:*; do
			[ -d "$d" ] || continue
			grep -q '^Trusted=true' "$d/info" 2> /dev/null || continue
			# And a key, or it is not a bond: a memory-only pairing leaves
			# Trusted behind with no key after a restart, and dialing that
			# every pass connected it for four seconds at a time and published
			# a sink each time. See bond_name in src/bt.c.
			grep -q '^\[LinkKey\]' "$d/info" 2> /dev/null || continue
			# a headset: an Audio Sink. Gamepads reconnect by themselves, and have
			# no sound
			grep -qi '^Services=.*0000110b-' "$d/info" 2> /dev/null || continue
			bonds="$bonds $(basename "$d")"
		done
		# Whoever is already connected first, and nobody dialed while one is:
		# `connect` takes about five seconds to give up on a headset that is
		# off, and walking in address order made a live headset wait on a dead
		# one (measured 2026-09-25).
		#
		# And with two connected, the one connected LAST, as a phone does. The
		# order is kept here, pass to pass: a bond connected now and not last
		# pass, or on a different link handle (a reconnect), is the latest. Not
		# the handle's value itself, which is reused. A connect from the
		# Bluetooth screen asks for a pass at once, so the headset chosen there
		# takes the sound within a second.
		cons=$(hcitool con 2> /dev/null)
		links=
		for mac in $bonds; do
			bluetoothctl info "$mac" 2> /dev/null | grep -q 'Connected: yes' || continue
			h=$(echo "$cons" | sed -n "s/.*ACL $mac handle \([0-9]*\).*/\1/p" | head -1)
			links="$links $mac/$h"
			case " $prev_links " in *" $mac/$h "*) ;; *) latest=$mac ;; esac
		done
		prev_links=$links
		# The latest while it stays connected; when it goes, one that has not.
		case "$links " in
		*" $latest/"*) connected=$latest ;;
		*) set -- $links; connected=${1%%/*} ;;
		esac
		# Nothing connected: say so NOW, before dialing. Dialing a headset that
		# is off takes about five seconds each, and a song that had failed over
		# to the speaker stayed there when its headset came back meanwhile
		# (seen 2026-09-25).
		[ -n "$connected" ] || rm -f /tmp/tortos_btsink
		for mac in $bonds; do
			[ -z "$connected" ] || break
			bluetoothctl connect "$mac" > /dev/null 2>&1
			# Judge by info, NEVER by the return. Trusting the return published
			# "no sink" while a headset was connected, and every flip reopens
			# Diatom's audio device: nine route changes and 407236 dropped
			# audio frames in one game (2026-09-05).
			sleep 1
			bluetoothctl info "$mac" 2> /dev/null | grep -q 'Connected: yes' &&
				connected=$mac
		done
		# A file rather than TortOS asking, because asking means forking
		# bluetoothctl out of a large process. This loop already knows.
		if [ -n "$connected" ] && ! bt_a2dp_ready "$connected"; then
			# Connected, its stream not there yet: leave what is published
			# (during a switch that is the old headset, still playing) and look
			# again in a second rather than twenty. Fifteen times at most, for
			# a bond that never gets an audio stream at all.
			soon=$((soon + 1))
		elif [ -n "$connected" ]; then
			soon=0
			# The PCM's name from .asoundrc, not a bluealsa device string,
			# which SDL opens and then never drains (measured 2026-09-05). And
			# the link's ACL handle on a second line, new on every connection:
			# a headset that dropped and came back between two looks keeps its
			# name, and without the handle whoever had fallen back to the
			# speaker meanwhile was never sent back to it.
			link=$(hcitool con 2> /dev/null |
				sed -n "s/.*ACL $connected handle \([0-9]*\).*/\1/p" | head -1)
			sink=$(bt_pcm_name "$connected")
			[ "$sink/$link" = "$published" ] ||
				echo "bt: sound can go to $sink (Wi-Fi at $(wpa_cli -i wlan0 status 2> /dev/null | sed -n 's/^freq=//p') MHz)" >> "$LOG"
			published=$sink/$link
			printf '%s\n%s\n' "$sink" "$link" \
				> /tmp/tortos_btsink.tmp && mv /tmp/tortos_btsink.tmp /tmp/tortos_btsink
			# A headset that goes quiet without a word, put in its case, is
			# gone only when the link times out: 20 s, the controller's
			# default, measured on the RG353VS. 5 s instead, which is what
			# phones use, so the sound is back on the speaker in a few
			# seconds. Set by whichever end is central; when that is the
			# headset this fails and its own stays
			hcitool lst "$connected" 2> /dev/null | grep -q '(5000' ||
				hcitool lst "$connected" 8000 > /dev/null 2>&1
		else
			soon=0
			rm -f /tmp/tortos_btsink
		fi
		# Twenty seconds, or less when the Bluetooth screen asks: it touches
		# /tmp/tortos_btpass after a connect, a disconnect or a forget, so the
		# sink moves with the screen rather than up to a pass later. A file
		# and not a signal: TortOS has no pid for this loop, and a signal to
		# the wrong shell would be launch.sh itself.
		#
		# And at once when a link comes or goes: the links are looked at every
		# two seconds (hcitool's list, which dials nothing), so a headset
		# switched off is withdrawn, and one switched back on, which connects
		# by itself, is published on its new link, within about two seconds.
		# A headset turned off and on inside one pass was never seen to go,
		# so the song that had fallen back to the speaker was never sent back
		# to it (2026-10-22).
		cons=$(hcitool con 2> /dev/null)
		n=0
		wait=20
		[ $soon -gt 0 ] && [ $soon -le 15 ] && wait=1
		while [ $n -lt $wait ] && [ ! -e /tmp/tortos_btpass ]; do
			sleep 1
			n=$((n + 1))
			[ -e /sys/class/bluetooth/hci0 ] || break     # turned off
			[ $((n % 2)) -eq 0 ] &&
				[ "$(hcitool con 2> /dev/null)" != "$cons" ] && break
		done
		rm -f /tmp/tortos_btpass
	done
}

# Wait, asleep, until the menu turns Bluetooth on. A named pipe, and this
# blocks opening it until TortOS opens the other end (bt_loop_wake, bt.c),
# which it does once its switch has brought the stack up. Nothing is polled:
# a device with Bluetooth off pays for this with one sleeping shell.
bt_park() {
	[ -p /tmp/tortos_bton ] || { rm -f /tmp/tortos_bton; mkfifo /tmp/tortos_bton; }
	# Without the pipe the read below would fail at once, and bt_loop spin.
	[ -p /tmp/tortos_bton ] || return 1
	read _ < /tmp/tortos_bton
	return 0
}

# The one reconnect loop, for as long as the device is up, whether Bluetooth
# was on at boot or is turned on from the menu later. It was started only at
# boot and only when Bluetooth had been left on, so a headset paired after
# turning Bluetooth on from the menu said Connected and played nothing: no
# loop, no /tmp/tortos_btsink, the sound on the speaker until a restart
# (reported by SkyWalker541, seen on the Brick 2026-11-28).
bt_loop() {
	[ "$BLUETOOTH" = 1 ] && bt_on
	while :; do
		bt_reconnect
		bt_park || return
		sleep 3      # as bt_on waits: both profiles registered before a connect
	done
}

# The headsets' ALSA config, bt_pcm_name and bt_write_asoundrc, in a file of
# its own so TortOS runs the same code after a pair or a forget. Tested first:
# `.` on a missing file ends a non-interactive shell, and this one ending
# would leave no TortOS. Without it the boot goes on, with game sound on the
# speaker.
[ -f "$TORTOS_DIR/bt-alsa.sh" ] && . "$TORTOS_DIR/bt-alsa.sh"

# Running already? By the pid file and /proc, rather than pidof's walk of
# every process. A pid reused after a crash is caught by the name.
diatom_running() {
	local pid comm
	[ -f /tmp/diatom.pid ] && read pid < /tmp/diatom.pid || return 1
	[ -r "/proc/$pid/comm" ] && read comm < "/proc/$pid/comm" || return 1
	[ "$comm" = diatom ]
}

start_resident() {
	diatom_running && return
	[ -e "$TORTOS_DIATOM_SOCKET" ] && rm -f "$TORTOS_DIATOM_SOCKET"
	"$TORTOS_DIR/diatom" --socket "$TORTOS_DIATOM_SOCKET" \
		--cores "$CORES_PATH" \
		--save "$SAVES_PATH" --system "$BIOS_PATH" >> "$LOG" 2>&1 &
	echo $! > /tmp/diatom.pid
}

# Whole seconds since boot into NOW, for telling a crash loop from a normal
# exit. A variable rather than $(...), which would fork a subshell for it.
now_s() {
	local up rest
	read up rest < /proc/uptime
	NOW=${up%%.*}
}

# BEFORE start_resident: alsa-lib caches its config at the first PCM open, so
# a headset's PCM written afterwards is invisible to that process (the
# Brick's launch.sh). The bonds are on the card, so they can be read now
command -v bt_write_asoundrc > /dev/null && bt_write_asoundrc
start_resident
[ -e /tmp/tortos_poweroff ] && rm -f /tmp/tortos_poweroff

# Wi-Fi from when its driver has loaded and wlan0 is there, looked for every 2
# seconds with the shell's own test, if it was left on. From when the splash
# ends, so it stays out of TortOS's way to its first frame; a splash that never
# ends holds it 20 s at most.
wifi_follow() {
	i=0
	while [ $i -lt 200 ] && pidof splash > /dev/null; do
		sleep 0.1
		i=$((i + 1))
	done
	had=
	while : ; do
		if [ -d /sys/class/net/wlan0 ]; then
			if [ -z "$had" ]; then
				had=1
				WIFI=0
				[ -f "$BOOT_ENV" ] && . "$BOOT_ENV"
				[ "$WIFI" = 1 ] && wifi_on &
			fi
		elif [ -n "$had" ]; then
			had=
			/etc/init.d/wpa_supplicant stop > /dev/null 2>&1
		fi
		sleep 2
	done
}
wifi_follow &

# Bluetooth, once TortOS has drawn its first frame if it was left on, as
# Wi-Fi is; off, the loop only waits for the menu to turn it on
bt_after_splash() {
	i=0
	while [ $i -lt 200 ] && pidof splash > /dev/null; do
		sleep 0.1
		i=$((i + 1))
	done
	bt_loop
}
if [ "$BLUETOOTH" = 1 ]; then bt_after_splash & else bt_loop & fi

# A Mac or PC leaves its own files on the card. Swept after the launcher is up,
# as on the Brick, so it costs the boot nothing.
( sleep 8
  rm -rf /mnt/SDCARD/.Trashes /mnt/SDCARD/.Spotlight-V100 /mnt/SDCARD/.fseventsd \
         /mnt/SDCARD/.TemporaryItems
  find /mnt/SDCARD \( -name '._*' -o -name '.DS_Store' -o -name 'Thumbs.db' \
       -o -name 'desktop.ini' \) -type f -exec rm -f {} \;
) > /dev/null 2>&1 &

# The launcher, restarted if it exits on its own; five fast failures in a row
# and the device powers off rather than looping on a broken build.
cd "$TORTOS_DIR"
FAILS=0
while : ; do
	now_s; START=$NOW
	./tortos.elf >> "$LOG" 2>&1
	[ -f /tmp/tortos_poweroff ] && break
	now_s; END=$NOW
	if [ $((END - START)) -lt 5 ]; then
		FAILS=$((FAILS + 1))
		[ $FAILS -ge 5 ] && break
	else
		FAILS=0
	fi
	sleep 1
	# Bring the emulator back if it died, before the launcher restarts. Here
	# and not at the top of the loop: the first pass would ask the instant
	# after the start above, while the new process is still a copy of this
	# shell, and start a second Diatom. Measured 2026-10-01, two of them.
	start_resident
done
sync
poweroff
