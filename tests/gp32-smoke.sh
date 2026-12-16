#!/usr/bin/env bash
# Run with bash tests/gp32-smoke.sh after building gp32-devbox:local from gp32-devbox/docker/Dockerfile.
set -euo pipefail

root=$(cd -- "$(dirname -- "$0")/.." && pwd)
if ! docker image inspect gp32-devbox:local >/dev/null; then
    echo 'Build the local gp32-devbox:local image before running this test.' >&2
    exit 1
fi
docker run --rm -i --pull=never --network=none --read-only --cap-drop=ALL \
    --security-opt=no-new-privileges --tmpfs /tmp:rw,exec,nosuid,nodev,size=128m \
    --mount "type=bind,source=$root,target=/repo,readonly" gp32-devbox:local bash -se <<'CONTAINER'
set -euo pipefail
emu=${GP32EMU_HOME:-/opt/gp32/gp32emu}/gp32_headless
if [[ ! -x $emu ]]; then
    printf 'Missing headless GP32 emulator: %s\n' "$emu" >&2
    exit 1
fi
mkdir /tmp/libmirko
cp -R /repo/Makefile /repo/include /repo/source /tmp/libmirko/
make -C /tmp/libmirko >/tmp/build.log 2>&1 || { cat /tmp/build.log; exit 1; }
cd /tmp
archive=/tmp/libmirko/lib/libmirkoSDK.a
test_sources=/repo/tests/gp32-smoke
cc -Wall -Wextra -I/repo/include "$test_sources/rtc.c" -o rtc-test
./rtc-test
echo 'PASS: RTC conversion, clear and repeated initialization (synthetic IRQs)'

printf '%s\n' 'void gp_startSoundmixer(int); void gp_stopSoundmixer(void);' \
    'int main(void) { gp_startSoundmixer(0); gp_stopSoundmixer(); return 0; }' |
    arm-none-eabi-gcc -mcpu=arm9tdmi -marm -specs=gp32.specs -x c - -x none "$archive" -lm -o mixer.elf
echo 'PASS: mixer links against the rebuilt SDK'

build() {
    arm-none-eabi-gcc -O2 -Wall -Wextra -mcpu=arm9tdmi -marm -specs=gp32.specs \
        -I/repo/include "$test_sources/$1.c" "$archive" -lm -o "$1.elf"
    arm-none-eabi-objcopy -O binary "$1.elf" "$1.bin"
    b2fxec -a libmirko -t "$1" "$1.bin" "$1.fxe"
}

run() {
    local probe=$1 len=$2 addr
    shift 2
    addr=$(arm-none-eabi-nm "$probe.elf" | awk '$3 == "report" {print $1}')
    test -n "$addr"
    timeout --kill-after=2s 20s "$emu" --fxe "$probe.fxe" \
        --dump-mem "0x$addr" "$len" "$probe.raw" "$@"
}

build input
printf '30f:RIGHT\n' >input.txt
run input 16 --frames 120 --input-script input.txt
python3 - <<'PY'
from pathlib import Path
from struct import unpack

report = unpack('<4I', Path('input.raw').read_bytes())
started, pressed, released, held_polls = report
assert (started, pressed, released) == (1, 1, 1) and held_polls > 1, report
print('PASS: Right sampled as pressed, held and then released')
PY

build pcm
# Bound the PCM probe to the interval in which the interpreter produces a capture.
run pcm 32 --cycles 4000000 --no-jit --dump-wav pcm.wav
python3 - <<'PY'
from pathlib import Path
from struct import unpack, iter_unpack
from wave import open as open_wave

report = unpack('<8I', Path('pcm.raw').read_bytes())
initial, rate, register_rate, stopped, active_bits, restarted, halfwords, sentinel = report
assert initial == stopped == active_bits == 0, report
assert rate == register_rate and 19000 < rate < 25000 and 9000 < restarted < 13000, report
assert halfwords == 4096 and sentinel == 0x4321, report
print(f'PASS: PCM rate, IIS/DMA stop and restart ({rate} / {restarted} Hz configured)')
with open_wave('pcm.wav') as wav:
    assert wav.getsampwidth() == 2
    samples = [v for (v,) in iter_unpack('<h', wav.readframes(wav.getnframes()))]
assert max(map(abs, samples), default=0) > 0, 'No PCM signal captured'
assert not any(samples[-128:]), 'PCM output did not return to silence'
print('PASS: non-silent PCM signal followed by silence')
PY
CONTAINER
