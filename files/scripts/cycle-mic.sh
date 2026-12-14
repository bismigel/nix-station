#!/bin/sh
# Cycle through the real audio *sources* (microphones).
#
# Manual counterpart to cycle-audio.sh, and the replacement for the old
# audio-follow-output daemon: nothing here runs automatically, so switching the
# output never moves the default source behind a running call, and a Mumble or
# Messenger conversation keeps the device it was started on.
#
# Monitors are skipped: every sink publishes one, and a `.monitor` source is
# silence, not a microphone.

current_source=$(pactl info 2>/dev/null | grep "Default Source:" | cut -d' ' -f3)
sources=$(pactl list short sources 2>/dev/null | awk '{print $2}' | grep -v '\.monitor$')
source_count=$(printf '%s\n' "$sources" | grep -c .)

if [ "$source_count" -eq 0 ]; then
    notify-send "Microphone" "No input device available"
    exit 0
fi

if [ "$source_count" -le 1 ]; then
    desc=$(printf '%s\n' "$sources" | sed -e 's/alsa_input\.//' -e 's/bluez_input\.//' | cut -c1-40)
    notify-send "Microphone" "Only one input available: $desc"
    exit 0
fi

index=1
next_source=""
for source in $sources; do
    if [ "$source" = "$current_source" ]; then
        next_index=$((index % source_count + 1))
        next_source=$(printf '%s\n' "$sources" | sed -n "${next_index}p")
        break
    fi
    index=$((index + 1))
done

# The remembered default is not in the list (a device that just vanished), so
# start from the top rather than doing nothing.
[ -n "$next_source" ] || next_source=$(printf '%s\n' "$sources" | sed -n 1p)

# Only the default moves. Streams already recording stay where they are, which is
# the point: a running call is not rewritten mid-sentence.
if pactl set-default-source "$next_source" 2>/dev/null; then
    desc=$(printf '%s\n' "$next_source" | sed -e 's/alsa_input\.//' -e 's/bluez_input\.//' | cut -c1-40)
    notify-send "Microphone" "Switched to: $desc"
else
    notify-send "Microphone" "Error: could not switch to $next_source"
fi
