#!/bin/sh

gpu_path=/sys/bus/pci/devices/0000:03:00.0/gpu_busy_percent
divider=',{"full_text":"|"}'
ollama_status=
ollama_ticks=0

cpu_sample() {
    read -r label user nice system idle iowait irq softirq steal rest < /proc/stat
    idle_total=$((idle + iowait))
    total=$((user + nice + system + irq + softirq + steal + idle_total))
}

disk_sample() {
    disk_sectors=
    # Whole hardware-backed disks avoid counting partitions and stacked devices twice.
    for disk in /sys/block/*; do
        [ -e "$disk/device" ] && [ -r "$disk/stat" ] || continue
        if read -r reads read_merges read_sectors read_ms writes write_merges written_sectors rest < "$disk/stat" &&
            [ -n "$written_sectors" ]; then
            disk_sectors=$((${disk_sectors:-0} + written_sectors))
        fi
    done
    read -r disk_time rest < /proc/uptime
}

disk_write_block() {
    disk_measurement=$(LC_ALL=C awk -v sectors="$disk_sectors" -v now="$disk_time" \
        -v history="$disk_history" '
        BEGIN {
            if (sectors == "" || now == "") {
                print "N/A "
                exit
            }

            count = split(history, samples, " ")
            split(samples[count], latest, ":")
            if (!count || sectors < latest[2] + 0 || now <= latest[1] + 0) {
                printf "N/A %s:%s\n", now, sectors
                exit
            }
            samples[++count] = now ":" sectors

            cutoff = now - 60
            first = 1
            while (first < count) {
                split(samples[first + 1], following, ":")
                if (following[1] + 0 > cutoff) break
                first++
            }
            split(samples[first], oldest, ":")
            start = oldest[1] + 0
            written = sectors - oldest[2]
            if (start < cutoff) {
                # Estimate the counter at the window boundary from its neighboring samples.
                written -= (following[2] - oldest[2]) * (cutoff - start) / (following[1] - start)
                start = cutoff
            }

            # Linux block I/O counters use 512-byte sectors.
            printf "%.1fMB/s", written * 512 / (now - start) / 1000000
            for (i = first; i <= count; i++) printf " %s", samples[i]
        }
    ') || disk_measurement='N/A '
    disk_history=${disk_measurement#* }
    disk_rate=${disk_measurement%% *}
    # Keep space for the disk glyph at the edge of the block.
    printf '{"full_text":"%s W 󰋊 "}' "$disk_rate"
}

meter() {
    percent=$1
    filled=$(((percent * 4 + 50) / 100))
    bar=
    for segment in 1 2 3 4; do
        if [ "$segment" -le "$filled" ]; then
            bar=${bar}▰
        else
            bar=${bar}▱
        fi
    done
    if [ "$percent" -ge 85 ]; then
        color='#f38ba8'
    elif [ "$percent" -ge 60 ]; then
        color='#f9e2af'
    else
        color='#a6e3a1'
    fi
    printf '{"full_text":"%s %s %s%%","color":"%s","min_width":"%s ▰▰▰▰ 100%%","align":"left"}' \
        "$2" "$bar" "$percent" "$color" "$2"
}

ollama_blocks() {
    timeout 1s ollama ps 2>/dev/null | awk -F '([[:blank:]]{2,}|\t+)' '
        NR == 1 {
            for (i = 1; i <= NF; i++) {
                if ($i == "NAME") name = i
                if ($i == "PROCESSOR") processor = i
                if ($i == "CONTEXT") context = i
            }
            next
        }
        name && processor && context && $name != "" && $processor != "" && $context ~ /^[0-9]+$/ {
            proc = $processor
            if (proc ~ /^[0-9]+%\/[0-9]+% CPU\/GPU$/) {
                sub(/^[0-9]+%\//, "", proc)
                sub(/ CPU\/GPU$/, " GPU", proc)
            } else if (proc ~ /^[0-9]+% CPU$/) {
                proc = (100 - (proc + 0)) "% GPU"
            }
            label = $name " " proc " " sprintf("%.0f", $context / 1024) "K"
            gsub(/\\/, "\\\\\\\\", label)
            gsub(/"/, "\\\\\"", label)
            printf ",{\"full_text\":\"%s\"}", label
        }
    '
}

printf '{"version":1}\n[\n[]\n'
cpu_sample
disk_sample
disk_history=
if [ -n "$disk_time" ] && [ -n "$disk_sectors" ]; then
    disk_history="$disk_time:$disk_sectors"
fi
while sleep 1; do
    previous_total=$total
    previous_idle=$idle_total
    cpu_sample
    disk_sample

    elapsed=$((total - previous_total))
    [ "$elapsed" -gt 0 ] || continue
    busy=$((elapsed - idle_total + previous_idle))
    cpu=$((100 * busy / elapsed))

    if [ "$ollama_ticks" -eq 0 ]; then
        ollama_status=$(ollama_blocks)
    fi
    ollama_ticks=$(((ollama_ticks + 1) % 5))

    printf ',['
    disk_write_block
    printf '%s,' "$divider"
    meter "$cpu" CPU
    printf ','
    if [ -r "$gpu_path" ] && read -r gpu_busy < "$gpu_path"; then
        meter "$gpu_busy" GPU
    else
        printf '{"full_text":"GPU N/A","min_width":"GPU ▰▰▰▰ 100%%","align":"left"}'
    fi

    if [ -n "$ollama_status" ]; then
        printf '%s%s' "$divider" "$ollama_status"
    fi
    printf '%s,{"full_text":"%s"}]\n' "$divider" "$(date '+%F %T')"
done
