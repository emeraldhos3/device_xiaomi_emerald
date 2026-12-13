#!/vendor/bin/sh
i=0
while [ $i -lt 90 ]; do
    /vendor/bin/dmesg > /metadata/dmesg.txt 2>&1
    /system/bin/logcat -d -b all > /metadata/logcat.txt 2>&1
    /vendor/bin/getprop > /metadata/props.txt 2>&1
    sync
    sleep 2
    i=$((i + 1))
done
