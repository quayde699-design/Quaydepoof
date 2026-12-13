#!/bin/bash
# Quaydepoof IPA Build Script
# Runs xcodegen, builds the app, and packages it as an IPA

set -euo pipefail

# Configuration
PROJECT_NAME="Quaydepoof"
SCHEME="Quaydepoof"
CONFIGURATION="Release"
SDK="iphoneos"
OUTPUT_DIR="dist"
APP_NAME="${PROJECT_NAME}.app"
IPA_NAME="${PROJECT_NAME}.ipa"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check prerequisites
check_prerequisites() {
    log_info "Checking prerequisites..."

    if ! command -v xcodegen &> /dev/null; then
        log_error "xcodegen not found. Install with: brew install xcodegen"
        exit 1
    fi

    if ! command -v xcodebuild &> /dev/null; then
        log_error "xcodebuild not found. Install Xcode from the App Store."
        exit 1
    fi

    if ! command -v xcrun &> /dev/null; then
        log_error "xcrun not found. Install Xcode command line tools."
        exit 1
    fi

    log_success "All prerequisites found"
}

# Generate Xcode project
generate_project() {
    log_info "Generating Xcode project with xcodegen..."
    xcodegen generate
    log_success "Project generated: ${PROJECT_NAME}.xcodeproj"
}

# Build the app
build_app() {
    log_info "Building ${PROJECT_NAME} (${CONFIGURATION})..."

    xcodebuild \
        -project "${PROJECT_NAME}.xcodeproj" \
        -scheme "${SCHEME}" \
        -configuration "${CONFIGURATION}" \
        -sdk "${SDK}" \
        -derivedDataPath "build" \
        -quiet \
        build

    # Find the built app
    BUILT_APP=$(find "build" -name "${APP_NAME}" -type d | head -n 1)

    if [ -z "${BUILT_APP}" ]; then
        log_error "Built app not found in build directory"
        exit 1
    fi

    log_success "App built at: ${BUILT_APP}"
}

# Package IPA
package_ipa() {
    log_info "Packaging IPA..."

    # Clean and create output directory
    rm -rf "${OUTPUT_DIR}"
    mkdir -p "${OUTPUT_DIR}/Payload"

    # Copy app to Payload
    cp -R "${BUILT_APP}" "${OUTPUT_DIR}/Payload/"

    # Create IPA
    cd "${OUTPUT_DIR}"
    zip -r -q "${IPA_NAME}" "Payload"
    cd ..

    # Verify IPA
    if [ -f "${OUTPUT_DIR}/${IPA_NAME}" ]; then
        IPA_SIZE=$(du -h "${OUTPUT_DIR}/${IPA_NAME}" | cut -f1)
        log_success "IPA created: ${OUTPUT_DIR}/${IPA_NAME} (${IPA_SIZE})"
    else
        log_error "IPA creation failed"
        exit 1
    fi
}

# Verify IPA with codesign
verify_ipa() {
    log_info "Verifying IPA signature..."
    xcrun codesign -dv "${OUTPUT_DIR}/Payload/${APP_NAME}" 2>&1 | head -20
    log_success "Signature verification complete"
}

# Main
main() {
    echo "========================================"
    echo "  Quaydepoof IPA Build Script"
    echo "========================================"
    echo ""

    check_prerequisites
    generate_project
    build_app
    package_ipa
    verify_ipa

    echo ""
    echo "========================================"
    log_success "Build complete!"
    echo "========================================"
    echo ""
    echo "IPA location: ${OUTPUT_DIR}/${IPA_NAME}"
    echo ""
    echo "To sideload:"
    echo "  - SideStore: Open SideStore app, tap +, select IPA"
    echo "  - AltStore: AltServer -> Install AltStore -> My Apps -> + -> IPA"
    echo "  - Sideloadly: Connect iPhone, drag IPA to Sideloadly, click Start"
    echo "  - Xcode: Window -> Devices -> + -> Select IPA"
    echo ""
}

main "$@"