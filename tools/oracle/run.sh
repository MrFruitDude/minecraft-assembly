#!/bin/sh
# Builds the oracle and writes test/fixtures.
set -e
cd "$(dirname "$0")"
CARGO_TARGET_DIR=../../build/oracle cargo build
../../build/oracle/debug/oracle dump ../../test/fixtures
du -sh ../../build/oracle
