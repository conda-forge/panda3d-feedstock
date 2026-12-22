#!/bin/sh

set -e

test "$PANDA_PRC_DIR" = "$PREFIX/etc/panda3d" || exit 1

mkdir -p test/build
cmake -S test -B test/build -G "Ninja"
cmake --build test/build --target all

# Run the headless test. Panda3D only prints a message when a type is registered
# twice (i.e. when a library is loaded twice), so its output must be checked too.
status=0
./test/build/TestHeadless > test_headless.log 2>&1 || status=$?
# Up to hundreds of lines are printed on failure
head -n 50 test_headless.log
if [ "$status" -ne 0 ]; then
  tail -n 20 test_headless.log
  echo "ERROR: headless test failed with exit code $status"
  exit 1
fi
if grep -q -e "more than once" -e "Invalid TypeHandle" -e "Assertion failed" test_headless.log; then
  echo "ERROR: type registry or assertion errors, are libraries loaded more than once?"
  exit 1
fi

# Unversioned libraries must be symlinks to the versioned ones, not copies
nb_checked=0
for lib in "$PREFIX"/lib/libpanda*.[0-9]* "$PREFIX"/lib/libp3*.[0-9]*; do
  [ -e "$lib" ] || continue
  name=$(basename "$lib")
  case "$name" in
    *.dylib) link="${name%%.[0-9]*}.dylib" ;;  # libpanda.1.10.dylib -> libpanda.dylib
    *.so.*) link="${name%%.[0-9]*}" ;;         # libpanda.so.1.10 -> libpanda.so
    *) continue ;;
  esac
  if [ "$(readlink "$PREFIX/lib/$link")" != "$name" ]; then
    echo "ERROR: $link is not a symlink to $name"
    exit 1
  fi
  nb_checked=$((nb_checked + 1))
done
echo "$nb_checked library symlinks checked"
test "$nb_checked" -gt 0
