#!/usr/bin/make -f
# pi-builder and the cross-build scratch tree are shared. Build serially.
.PHONY: all
all:
	@set -e; for board in $$(./print_targets.py); do \
		$(MAKE) image BOARD="$$board" IMAGE_XZ=1 TEST_BOOT=1 TEST_GROW=1; \
	done
