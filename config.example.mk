# Copy to config.mk for local settings only. Pin releases in config/versions.env.
# BOARD := zero3
# Archives are fetched by exact filename and SHA-256; a mirror cannot change versions.
# Retain build/downloads/arch/ (including .sig) or provide a matching mirror.
# Only make update-lock reads rolling indexes. Use make update-local-lock for board packages.
# ARCH_DIST_REPO_URL := https://de3.mirror.archlinuxarm.org
# ARCH_PIKVM_REPO_URL := https://files.pikvm.org/repos/arch/
# ROOT_PASSWD := change-me
# WEBUI_ADMIN_PASSWD := change-me
# IPMI_ADMIN_PASSWD := change-me
# IMAGE_XZ := 1
# TEST_GROW := 1
