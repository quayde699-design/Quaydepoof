#!/bin/bash
# Quaydepoof IPA Build Script
# Runs xcodegen, builds the app via xcodebuild, and packages it as an IPA

set -euo pipefail

PROJECT_NAME="Quaydepoof"
SCHEME="Quaydepoof"
CONFIGURATION="Release"
SDK="iphoneos"
OUTPUT_DIR="dist"
APP_NAME="${PROJECT_NAME}.app"
IPA_NAME="${PROJECT_NAME}.ipa"

log_info() { echo -e "\033[0;34m[INFO]\033[0m $1"; }
log_success() { echo -e "\033[0;32m[SUCCESS]\033[0m $1"; }
log_error() { echo -e "\033[0;31m[ERROR]\033[0m $1"; }

check_prerequisites() {
    log_info "Checking prerequisites..."
    command -v xcodegen >/dev/null || { log_error "xcodegen not found"; exit 1; }
    command -v xcodebuild >/dev/null || { log_error "xcodebuild not found"; exit 1; }
    command -v xcrun >/dev/null || { log_error "xcrun not found"; exit 1; }
    log_success "Prerequisites OK"
}

generate_project() {
    log_info "Generating Xcode project..."
    xcodegen generate
    log_success "Project generated"
}

build_app() {
    log_info "Building ${PROJECT_NAME} (${CONFIGURATION})..."
    
    xcodebuild \
        -project "${PROJECT_NAME}.xcodeproj" \
        -scheme "${SCHEME}" \
        -configuration "${CONFIGURATION}" \
        -sdk "${SDK}" \
        -derivedDataPath "build" \
        -quiet \
        build \
        CODE_SIGN_IDENTITY="" \
        CODE_SIGNING_REQUIRED=NO \
        CODE_SIGNING_ALLOWED=NO

    BUILT_APP=$(find "build" -name "${APP_NAME}" -type d | head -n 1)
    if [ -z "${BUILT_APP}" ]; then
        log_error "Built app not found"
        exit 1
    fi
    log_success "App built at: ${BUILT_APP}"
}

package_ipa() {
    log_info "Packaging IPA..."
    rm -rf "${OUTPUT_DIR}"
    mkdir -p "${OUTPUT_DIR}/Payload"
    cp -R "${BUILT_APP}" "${OUTPUT_DIR}/Payload/"
    cd "${OUTPUT_DIR}"
    zip -r -q "${IPA_NAME}" "Payload"
    cd ..
    if [ -f "${OUTPUT_DIR}/${IPA_NAME}" ]; then
        IPA_SIZE=$(du -h "${OUTPUT_DIR}/${IPA_NAME}" | cut -f1)
        log_success "IPA created: ${OUTPUT_DIR}/${IPA_NAME} (${IPA_SIZE})"
    else
        log_error "IPA creation failed"
        exit 1
    fi
}

main() {
    echo "========================================"
    echo "  Quaydepoof IPA Build Script"
    echo "========================================"
    check_prerequisites
    generate_project
    build_app
    package_ipa
    echo "========================================"
    log_success "Build complete!"
    echo "IPA: ${OUTPUT_DIR}/${IPA_NAME}"
}

main "$@"
