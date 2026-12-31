#!/bin/sh
# Copies the source to build/round/tree when it assembles and links, for test/round.sh to build and test
cd "$(dirname "$0")/.." || exit 2
mkdir -p build/round/good || exit 1
sh tools/linkall.sh > build/round/link.txt 2>&1; cat build/round/link.txt
grep -q 'Undefined\|^bad \|No such file\|duplicate' build/round/link.txt && { echo 'freeze: not frozen'; exit 1; }
mkdir -p build/round/tree
# The tests of the same moment, beside links to what they read: build/round/t is a project folder to them
mkdir -p build/round/t && rsync -ac --delete --exclude=__pycache__ test build/round/t/ || exit 1
for d in build tools docs src reference; do ln -sfn "../../../$d" build/round/t/$d; done
rsync -ac --delete --exclude=build src Makefile build/round/tree/ || exit 1
touch build/round/want-build || exit 1
echo "freeze: source of $(date +%H:%M:%S)"
