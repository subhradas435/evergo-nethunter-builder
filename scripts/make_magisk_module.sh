#!/usr/bin/env bash
set -euo pipefail

WORKSPACE="${1:?workspace required}"
MOD_OUT="${2:?modules_out_dir required}"
DIST_DIR="${3:?dist_dir required}"

STAGE_DIR="${WORKSPACE}/magisk_work"
rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}/META-INF/com/google/android"
mkdir -p "${STAGE_DIR}/system/vendor/lib/modules"

curl -fSL --retry 3 \
  "https://raw.githubusercontent.com/topjohnwu/Magisk/master/scripts/module_installer.sh" \
  -o "${STAGE_DIR}/META-INF/com/google/android/update-binary"
printf "#MAGISK\n" > "${STAGE_DIR}/META-INF/com/google/android/updater-script"

cp "${WORKSPACE}/magisk_module/module.prop" "${STAGE_DIR}/"
cp "${WORKSPACE}/magisk_module/customize.sh" "${STAGE_DIR}/"
cp "${WORKSPACE}/magisk_module/service.sh" "${STAGE_DIR}/"
cp -f "${MOD_OUT}"/*.ko "${STAGE_DIR}/system/vendor/lib/modules/"

chmod 755 "${STAGE_DIR}/service.sh" "${STAGE_DIR}/customize.sh"

mkdir -p "${DIST_DIR}"
DATE_TAG="$(date +%Y%m%d-%H%M)"
ZIP_NAME="Evergo-RTL-AU-BU-Magisk-${DATE_TAG}.zip"

cd "${STAGE_DIR}"
zip -r9 "${DIST_DIR}/${ZIP_NAME}" .

echo "[+] Magisk module zip created: ${DIST_DIR}/${ZIP_NAME}"
