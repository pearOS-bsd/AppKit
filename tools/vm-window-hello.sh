#!/bin/sh
# window_hello on pearOS: our AppKit (private build in $OUT, see vm-window-probe.sh) draws a titled window into a window server of its own (private socket, headless), a screenshot is taken, everything is stopped.
# On the FreeBSD test VM, in a directory of your own; leaves nothing running and changes nothing outside $OUT.
P=${PEAR_REPOS:-$(cd "$(dirname "$0")/../.." && pwd)}; OUT=${OUT:-$P/out}; W=${SDK_WORK:-/root/oss}; I=$W/sdk/usr/include
RES=$(ls -d /usr/local/llvm*/lib/clang/*/include 2>/dev/null | tail -1); LD=$(ls /usr/local/llvm*/bin/ld64.lld | tail -1); R=$W/sdk/ravyn; ST=$W/sdk/stubs; S=$P/AppKit/decompiled/src
T="--target=x86_64-apple-macosx14.0 -DXNU_PLATFORM_MacOSX -nostdinc -isystem $RES -isystem $I"
cc $T -x objective-c -fobjc-runtime=macosx-14.0 -fobjc-arc -isystem $R -isystem $ST -I$S -I$P/AppKit/decompiled/test -Wno-everything -include $P/open/bsd-decls.h -c $P/AppKit/decompiled/test/window_hello.m -o $OUT/window_hello.o || exit 1
$LD -arch x86_64 -platform_version macos 12.0 14.0 -undefined dynamic_lookup -syslibroot $OUT/sysroot -F $OUT/fw -L $P/darwinator/tests/macho-toolchain -L $P/darwinator/tests/macho-toolchain/objc -lSystem -lobjc \
    -framework Foundation -framework CoreGraphics -o $OUT/window_hello $OUT/window_hello.o $OUT/AppKit 2>&1 | grep -v warning | head -5
cd $OUT; SOCK=$OUT/ws.sock; rm -f $SOCK
/usr/local/sbin/WindowServer -t -s $SOCK > ws.log 2>&1 & WS=$!; sleep 3
WS_SOCKET=$SOCK OPEN_DEBUG=1 ./window_hello > hello.out 2> hello.err & HP=$!; sleep 10
WS_SOCKET=$SOCK wswins > wswins.txt 2>&1; WS_SOCKET=$SOCK wsshot $OUT/shot.ppm > shot.log 2>&1
kill $HP $WS 2>/dev/null; sleep 1; kill -9 $HP $WS 2>/dev/null; rm -f $SOCK
head -5 hello.err | cut -c1-200; cat wswins.txt | head; ls -la shot.ppm
