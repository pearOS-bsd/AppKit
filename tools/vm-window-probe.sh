#!/bin/sh
# Builds decompiled/test/window_probe.m for pearOS against a private build of our AppKit (INSTALL_NAME=$OUT/AppKit sh open/build-appkit-bsd.sh $OUT) and runs it under darwinator
# with the real dyld and the real Foundation / CoreGraphics of the cache.  On the FreeBSD test VM, in a directory of your own:
#   sh AppKit/tools/vm-window-probe.sh        (from the tree P that holds AppKit/ and open/; OUT defaults to P/out)
P=${PEAR_REPOS:-$(cd "$(dirname "$0")/../.." && pwd)}; OUT=${OUT:-$P/out}; W=${SDK_WORK:-/root/oss}; I=$W/sdk/usr/include
RES=$(ls -d /usr/local/llvm*/lib/clang/*/include 2>/dev/null | tail -1); LD=$(ls /usr/local/llvm*/bin/ld64.lld | tail -1); R=$W/sdk/ravyn; ST=$W/sdk/stubs; S=$P/AppKit/decompiled/src
T="--target=x86_64-apple-macosx14.0 -DXNU_PLATFORM_MacOSX -nostdinc -isystem $RES -isystem $I"
cc $T -x objective-c -fobjc-runtime=macosx-14.0 -fobjc-arc -isystem $R -isystem $ST -I$S -I$P/AppKit/decompiled/test -Wno-everything -include $P/open/bsd-decls.h -c $P/AppKit/decompiled/test/window_probe.m -o $OUT/window_probe.o || exit 1
$LD -arch x86_64 -platform_version macos 12.0 14.0 -undefined dynamic_lookup -syslibroot $OUT/sysroot -F $OUT/fw -L $P/darwinator/tests/macho-toolchain -L $P/darwinator/tests/macho-toolchain/objc -lSystem -lobjc \
    -framework Foundation -framework CoreGraphics -o $OUT/window_probe $OUT/window_probe.o $OUT/AppKit 2>&1 | grep -v warning | head -5
cd $OUT && timeout 120 ./window_probe > window_probe.txt 2> window_probe.err; echo "exit $?"; wc -l window_probe.txt; head -12 window_probe.err | cut -c1-220
