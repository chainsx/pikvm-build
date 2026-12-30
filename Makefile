-include config.mk
include config/versions.env

export BOARD ?= zero3
BOARDS := $(notdir $(patsubst %/,%,$(dir $(wildcard boards/*/board.env))))
ifneq ($(filter $(BOARDS),$(BOARD)),$(BOARD))
$(error Unknown BOARD. Supported: $(BOARDS))
endif
ifneq ($(words $(BOARD)),1)
$(error Select exactly one BOARD)
endif
BOARD_DIR := boards/$(BOARD)
include $(BOARD_DIR)/board.env
PLATFORM ?= $(BOARD_PLATFORM)
export ARCH ?= $(BOARD_ARCH)
ifneq ($(PLATFORM)/$(ARCH),$(BOARD_PLATFORM)/$(BOARD_ARCH))
$(error Unsupported platform/architecture for $(BOARD))
endif
SUFFIX ?=
export PROJECT ?= pikvm-os.$(PLATFORM)-$(BOARD)$(SUFFIX)
export STAGES ?= __init__ os pikvm-repo pikvm board pistat watchdog rootdelay ro restore-mirrorlist __cleanup__
export NC ?=

export HOSTNAME ?= pikvm
export LOCALE ?= en_US
export TIMEZONE ?= UTC
export ARCH_DIST_REPO_URL ?= https://de3.mirror.archlinuxarm.org
export ARCH_PIKVM_REPO_URL ?= https://files.pikvm.org/repos/arch/
export ARCH_PIKVM_REPO_BOARD ?= rpi4
BUILD_OPTS ?=
export DOCKER ?= docker

ROOT_PASSWD ?= root
WEBUI_ADMIN_PASSWD ?= admin
IPMI_ADMIN_PASSWD ?= admin

export DISK ?= $(CURDIR)/$(BOARD_DIR)/disk.conf
export CARD ?= /dev/null
export IMAGE_XZ ?=
TEST_GROW ?= 0
TEST_BOOT ?= 0

UPLOAD_USER ?= root
UPLOAD_TARGET ?= files.pikvm.org:/var/www/files.pikvm.org/images

BUILD_DIR := ./.pi-builder
export FIRMWARE_IMAGE ?= pikvm-$(FAMILY)-builder:latest
export PKG_IMAGE ?= pikvm-$(FAMILY)-makepkg:latest
# Never let UPDATE_LOCK from a shell or config.mk relax a normal build.
override export UPDATE_LOCK := $(if $(filter update-lock,$(MAKECMDGOALS)),1,0)
override export LOCK_DIR := $(if $(filter 1,$(UPDATE_LOCK)),build/locks,config)
export ARCH_IMAGE = pikvm-$(ARCH)-arch:$(shell if test -s $(LOCK_DIR)/arch-packages.lock; then sha256sum $(LOCK_DIR)/arch-packages.lock | cut -d' ' -f1; else echo pending; fi)
REFRESH_ARCH ?= 1
ifneq ($(filter update-lock update-local-lock,$(MAKECMDGOALS)),)
ifneq ($(words $(MAKECMDGOALS)),1)
$(error Run lock updates separately)
endif
endif

SHELL := bash
.SHELLFLAGS := -Eeuo pipefail -c

.PHONY: all help versions check-repository check-locks check-archives fetch-tags update-local-lock fetch-arch arch-base firmware toolchain firmware-cache builder package-builder packages sync-builder os update-lock verify shell image install clean clean-all upload

all: help

help:
	@echo "BOARD=$(BOARD) FAMILY=$(FAMILY) (available: $(BOARDS))"
	@echo "Available commands:"
	@echo "    make check-repository # Check paths and content in the source worktree"
	@echo "    make versions       # Show local packages and their pinned release tags or BSP commits"
	@echo "    make fetch-tags     # Stage and verify vendored sources for the capture stack"
	@echo "    make firmware       # Build firmware for $(BOARD)"
	@echo "    make packages       # Build and verify local pacman packages"
	@echo "    make fetch-arch     # Download and check locked Arch and PiKVM archives"
	@echo "    make update-local-lock # Build and update only local package versions"
	@echo "    make update-lock    # Explicitly resolve and validate candidate locks"
	@echo "    make verify         # Check the last OS build and versions"
	@echo "    make os             # Build the PiKVM Arch root filesystem"
	@echo "    make image          # Build an image (TEST_BOOT=1 checks board boot files; TEST_GROW=1 tests storage growth)"
	@echo "    make shell          # Run the Arch-ARM build shell"
	@echo "    make install CARD=/dev/..."
	@echo "    make clean          # Remove generated image/rootfs state"
	@echo "    make clean-all      # Also remove the pi-builder checkout"

check-repository:
	scripts/check-repository.py

versions:
	@scripts/package-versions.sh

check-archives:
	scripts/arch-lock.py config/arch-packages.lock --check-manifests

check-locks: check-archives
	scripts/fetch-tags.sh --check
	echo "$(PI_BUILDER_SHA256)  vendor/build/pi-builder-$(PI_BUILDER_REF).tar.gz" | sha256sum -c -
	echo "$(LINUX_PROFILE_SHA256)  vendor/build/linux-profile-$(LINUX_PROFILE_REF).tar.gz" | sha256sum -c -
	scripts/fetch-tags.sh --list
	scripts/package-versions.sh --installed $(BOARD_DIR)/installed.lock

fetch-tags:
	scripts/fetch-tags.sh

firmware: toolchain
	scripts/fetch-tags.sh --driver-only
	scripts/firmware-cache.sh --force

firmware-cache: toolchain fetch-tags
	scripts/firmware-cache.sh

toolchain:
	$(DOCKER) build --build-arg DEBIAN_IMAGE=$(DEBIAN_IMAGE) \
		--build-arg DEBIAN_SNAPSHOT=$(DEBIAN_SNAPSHOT) --build-arg UPDATE_LOCK=$(UPDATE_LOCK) \
		--tag $(FIRMWARE_IMAGE) --file docker/kernel/Dockerfile .
	mkdir -p build
	$(DOCKER) run --rm --network=none $(FIRMWARE_IMAGE) -c 'dpkg-query -W' > build/toolchain.txt
	$(DOCKER) run --rm --network=none $(FIRMWARE_IMAGE) -c 'cat /debian-packages.lock' > build/debian-packages.txt
	scripts/check-lock.sh build/toolchain.txt $(LOCK_DIR)/toolchain.lock
	scripts/check-lock.sh build/debian-packages.txt $(LOCK_DIR)/debian-packages.lock

builder:
	scripts/prepare-builder.sh

ifeq ($(UPDATE_LOCK),1)
fetch-arch: builder
	mkdir -p $(LOCK_DIR)
	$(if $(call optbool,$(REFRESH_ARCH)),scripts/resolve-arch.sh,cp config/arch-packages.lock $(LOCK_DIR)/)
else ifeq ($(MAKECMDGOALS),update-local-lock)
# Only the local versions may differ before this update.
fetch-arch: check-archives
else
fetch-arch: check-locks
endif
	scripts/arch-lock.py --fetch $(LOCK_DIR)/arch-packages.lock

arch-base: builder fetch-arch
	scripts/arch-base.sh

package-builder: arch-base
	$(DOCKER) build --network=none $(if $(call optbool,$(NC)),--no-cache,) --tag $(PKG_IMAGE) \
		--file docker/packages/Dockerfile --build-arg ARCH_IMAGE=$(ARCH_IMAGE) docker/packages

packages: check-repository firmware-cache package-builder
	scripts/build-packages.sh
	scripts/package-versions.sh --check build/packages/packages.txt
	scripts/check-lock.sh build/packages/build-deps.txt $(LOCK_DIR)/build-deps.lock

sync-builder: packages
	echo "$(LINUX_PROFILE_SHA256)  vendor/build/linux-profile-$(LINUX_PROFILE_REF).tar.gz" | sha256sum -c -
	gzip -dc vendor/build/linux-profile-$(LINUX_PROFILE_REF).tar.gz > $(BUILD_DIR)/stages/arch/os/profile.tar
	cp -a build/packages $(BUILD_DIR)/stages/arch/board/

os: sync-builder
	$(MAKE) -C $(BUILD_DIR) os REBUILD=$$(sha256sum config/versions.env | cut -d' ' -f1) \
		BUILD_OPTS=' $(BUILD_OPTS) --network=none \
			--build-arg PLATFORM=$(PLATFORM) \
			--build-arg ARCH_PIKVM_REPO_BOARD=$(ARCH_PIKVM_REPO_BOARD) \
			--build-arg ROOT_PASSWD --build-arg WEBUI_ADMIN_PASSWD --build-arg IPMI_ADMIN_PASSWD \
		'
	scripts/manifest.sh

# Let Docker inherit passwords rather than interpolating them into shell commands.
os: export ROOT_PASSWD := $(ROOT_PASSWD)
os: export WEBUI_ADMIN_PASSWD := $(WEBUI_ADMIN_PASSWD)
os: export IPMI_ADMIN_PASSWD := $(IPMI_ADMIN_PASSWD)

update-local-lock: packages
	scripts/package-versions.sh --update

update-lock: os
	scripts/package-versions.sh --installed $(LOCK_DIR)/installed.lock
	scripts/arch-lock.py $(LOCK_DIR)/arch-packages.lock --check-manifests
	cp $(LOCK_DIR)/installed.lock $(BOARD_DIR)/
	cp $(LOCK_DIR)/{arch-packages,debian-packages,toolbox,build-deps,toolchain}.lock config/
	@echo 'Review the changes in config/*.lock before publishing.'

verify: check-repository check-locks
	cd build/artifacts && sha256sum -c firmware.sha256
	scripts/check-lock.sh build/toolchain.txt $(LOCK_DIR)/toolchain.lock
	scripts/check-lock.sh build/debian-packages.txt $(LOCK_DIR)/debian-packages.lock
	cd build/packages && sha256sum -c SHA256SUMS
	scripts/package-versions.sh --check build/packages/packages.txt
	scripts/check-lock.sh build/packages/build-deps.txt $(LOCK_DIR)/build-deps.lock
	scripts/manifest.sh

shell: builder
	$(MAKE) -C $(BUILD_DIR) shell

image: os
	$(eval _dir := images/$(PLATFORM)-$(BOARD)/$(ARCH))
	$(eval _dated := $(PLATFORM)-$(BOARD)-$(ARCH)$(SUFFIX)-$(shell date +%Y%m%d).img)
	$(eval _ext := $(if $(call optbool,$(IMAGE_XZ)),.xz,))
	$(eval _latest := $(PLATFORM)-$(BOARD)-$(ARCH)$(SUFFIX)-latest.img)
	mkdir -p "$(_dir)"
	# Always post-process the uncompressed image before optional compression.
	$(MAKE) -C $(BUILD_DIR) image PASS_ENSURE_TOOLBOX=1 IMAGE=$(shell pwd)/$(_dir)/$(_dated) IMAGE_XZ=
	# Install the combined SD loader at the board-defined sector.
	dd if=build/artifacts/$(BOOT_IMAGE) \
		of="$(_dir)/$(_dated)" bs=512 seek=$(BOOT_SECTOR) conv=notrunc status=none
	cmp -n "$$(stat -c %s build/artifacts/$(BOOT_IMAGE))" build/artifacts/$(BOOT_IMAGE) "$(_dir)/$(_dated)" 0 $$((512 * $(BOOT_SECTOR)))
	if [[ -n "$(call optbool,$(TEST_BOOT))" ]]; then \
		$(if $(call optbool,$(BOOT_SANDBOX)),git -C build/sources/u-boot-mainline archive "$$(cat build/artifacts/u-boot-ref)" |,) \
		$(DOCKER) run --rm -i --network=none --user "$$(id -u):$$(id -g)" -e HOME=/tmp \
			-v "$(CURDIR)/$(_dir)/$(_dated):/image:ro" -v "$(CURDIR)/$(BOARD_DIR)/tests/test-boot.sh:/test-boot.sh:ro" \
			$(FIRMWARE_IMAGE) /test-boot.sh; \
	fi
	if [[ -n "$(call optbool,$(TEST_GROW))" ]]; then \
		$(DOCKER) run --rm -i --network=none --privileged -v "$(CURDIR)/$(_dir)/$(_dated):/image:ro" \
			"$$(sed -n 's/^IMAGE=//p' $(BUILD_DIR)/.built.conf)" bash -es < platforms/$(SOC)/tests/test-grow-msd.sh; \
	fi
	rm -f "$(_dir)/$(_dated).sha1"
	if [[ -n "$(_ext)" ]]; then xz -T0 -f "$(_dir)/$(_dated)"; fi
	cd "$(_dir)" && sha1sum "$(_dated)$(_ext)" > "$(_dated)$(_ext).sha1" \
		&& sha256sum "$(_dated)$(_ext)" > "$(_dated)$(_ext).sha256"
	for suffix in '' .sha1 .sha256; do \
		ln -sf "$(_dated)$(_ext)$$suffix" "$(_dir)/$(_latest)$(_ext)$$suffix"; \
	done
	cp "$(_dir)/$(_dated)$(_ext).sha256" build/manifest/

install: os
	test -b "$(CARD)"
	$(MAKE) -C $(BUILD_DIR) install PASS_ENSURE_TOOLBOX=1 CARD=$(CARD)
	$(DOCKER) run --rm --device="$(CARD):/dev/card" -v "$(CURDIR)/build/artifacts:/fw:ro" \
		$(FIRMWARE_IMAGE) -ec 'cd /fw; sha256sum -c $(BOOT_IMAGE).sha256; \
		dd if=$(BOOT_IMAGE) of=/dev/card bs=512 seek=$(BOOT_SECTOR) conv=notrunc,fsync; \
		cmp -n "$$(stat -c %s $(BOOT_IMAGE))" $(BOOT_IMAGE) /dev/card 0 $$((512 * $(BOOT_SECTOR)))'

clean:
	if [[ -d "$(BUILD_DIR)" ]]; then $(MAKE) -C $(BUILD_DIR) clean; fi
	rm -rf build/{artifacts,manifest,packages}

clean-all: clean
	rm -rf .pi-builder build

upload:
	rsync -rl --progress images/ $(UPLOAD_USER)@$(UPLOAD_TARGET)

# ===== helpers =====
define optbool
$(filter $(shell echo $(1) | tr A-Z a-z),yes on 1)
endef
