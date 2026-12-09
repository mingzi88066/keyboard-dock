#!/bin/bash
args=("$@")
out=()
seen=0
i=0
n=${#args[@]}
while [ $i -lt $n ]; do
  a="${args[$i]}"
  case "$a" in
    -mllvm) i=$((i+2)); continue ;;
    -iphoneos_version_min|-ios_version_min)
      ver="${args[$((i+1))]}"
      if [ $seen -eq 0 ]; then out+=("-platform_version" "ios" "$ver" "16.5"); seen=1; fi
      i=$((i+2)); continue ;;
    -platform_version) seen=1; out+=("$a"); i=$((i+1)); continue ;;
  esac
  out+=("$a"); i=$((i+1))
done
if [ $seen -eq 0 ]; then out+=("-platform_version" "ios" "14.0" "16.5"); fi
exec /usr/lib/llvm-18/bin/ld64.lld "${out[@]}"
