<#
.SYNOPSIS
    Packages a built Quaydepoof.app into an IPA file for sideloading.

.DESCRIPTION
    This script validates the project structure and packages a built .app bundle
    into a distributable .ipa file using Compress-Archive.

.PARAMETER AppPath
    Path to the built Quaydepoof.app bundle (default: ./build/Build/Products/Release-iphoneos/Quaydepoof.app)

.PARAMETER OutputPath
    Output directory for the IPA (default: ./dist)

.PARAMETER IpaName
    Name of the output IPA file (default: Quaydepoof.ipa)

.EXAMPLE
    .\scripts\package_ipa.ps1

.EXAMPLE
    .\scripts\package_ipa.ps1 -AppPath "build/Build/Products/Release-iphoneos/Quaydepoof.app" -OutputPath "dist"
#>

param(
    [string]$AppPath = "build/Build/Products/Release-iphoneos/Quaydepoof.app",
    [string]$OutputPath = "dist",
    [string]$IpaName = "Quaydepoof.ipa"
)

# Colors for output
$Red = [ConsoleColor]::Red
$Green = [ConsoleColor]::Green
$Yellow = [ConsoleColor]::Yellow
$Blue = [ConsoleColor]::Cyan
$Gray = [ConsoleColor]::Gray

function Write-Log {
    param(
        [string]$Message,
        [ConsoleColor]$Color = [ConsoleColor]::White
    )
    $originalColor = $Host.UI.RawUI.ForegroundColor
    $Host.UI.RawUI.ForegroundColor = $Color
    Write-Host $Message
    $Host.UI.RawUI.ForegroundColor = $originalColor
}

function Write-Info { param([string]$Message) Write-Log "[INFO] $Message" $Blue }
function Write-Success { param([string]$Message) Write-Log "[SUCCESS] $Message" $Green }
function Write-Warning { param([string]$Message) Write-Log "[WARNING] $Message" $Yellow }
function Write-Error { param([string]$Message) Write-Log "[ERROR] $Message" $Red }

# Main
Write-Info "========================================"
Write-Info "  Quaydepoof IPA Packager (PowerShell)"
Write-Info "========================================"
Write-Info ""

try {
    # Validate project files
    Write-Info "Validating project structure..."

    $requiredFiles = @(
        "project.yml",
        "Quaydepoof/App/Info.plist",
        "Quaydepoof/App/QuaydepoofApp.swift",
        "Quaydepoof/Models/GeoModels.swift",
        "Quaydepoof/Core/GeodesicMath.swift",
        "Quaydepoof/Core/LocationProviderSink.swift",
        "Quaydepoof/Core/SimulationEngine.swift",
        "Quaydepoof/Core/StorageManager.swift",
        "Quaydepoof/Core/GPXCodec.swift",
        "Quaydepoof/API/LocalControlServer.swift",
        "Quaydepoof/UI/Components/HUDStatusPill.swift",
        "Quaydepoof/UI/MainMapView.swift",
        "Quaydepoof/UI/FloatingJoystickView.swift",
        "Quaydepoof/UI/RoutePlannerSheet.swift",
        "Quaydepoof/UI/FavoritesAndHistorySheet.swift",
        "Quaydepoof/UI/SettingsAndAPISheet.swift"
    )

    $missingFiles = @()
    foreach ($file in $requiredFiles) {
        if (-not (Test-Path $file)) {
            $missingFiles += $file
        }
    }

    if ($missingFiles.Count -gt 0) {
        Write-Warning "Missing project files:"
        $missingFiles | ForEach-Object { Write-Warning "  - $_" }
    } else {
        Write-Success "All project files present"
    }

    # Check for built app
    $fullAppPath = Resolve-Path $AppPath -ErrorAction SilentlyContinue
    if (-not $fullAppPath) {
        Write-Error "Built app not found at: $AppPath"
        Write-Info "Build the app first using Xcode or run ./scripts/build_ipa.sh on macOS"
        exit 1
    }

    Write-Success "Found built app: $fullAppPath"

    # Create output directory
    $fullOutputPath = Resolve-Path $OutputPath -ErrorAction SilentlyContinue
    if (-not $fullOutputPath) {
        New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null
        Write-Info "Created output directory: $OutputPath"
    }

    $payloadPath = Join-Path $OutputPath "Payload"
    if (Test-Path $payloadPath) {
        Remove-Item -Path $payloadPath -Recurse -Force
    }
    New-Item -ItemType Directory -Path $payloadPath | Out-Null

    # Copy app to Payload
    Write-Info "Copying app to Payload..."
    Copy-Item -Path $fullAppPath -Destination (Join-Path $payloadPath "Quaydepoof.app") -Recurse -Force

    # Create IPA
    $ipaFullPath = Join-Path $OutputPath $IpaName
    if (Test-Path $ipaFullPath) {
        Remove-Item -Path $ipaFullPath -Force
    }

    Write-Info "Creating IPA archive..."
    Compress-Archive -Path (Join-Path $payloadPath "*") -DestinationPath $ipaFullPath -Force

    # Verify
    if (Test-Path $ipaFullPath) {
        $size = (Get-Item $ipaFullPath).Length
        $sizeMB = [math]::Round($size / 1MB, 2)
        Write-Success "IPA created: $ipaFullPath ($sizeMB MB)"
    } else {
        Write-Error "IPA creation failed"
        exit 1
    }

    # Cleanup Payload
    Remove-Item -Path $payloadPath -Recurse -Force

    Write-Info ""
    Write-Info "========================================"
    Write-Success "Packaging complete!"
    Write-Info "========================================"
    Write-Info ""
    Write-Info "IPA location: $ipaFullPath"
    Write-Info ""
    Write-Info "To sideload on Windows:"
    Write-Info "  - Sideloadly: Connect iPhone, drag IPA to Sideloadly, click Start"
    Write-Info "  - AltStore: Use AltServer on Windows"
    Write-Info "  - Xcode (macOS only): Window -> Devices -> + -> Select IPA"
    Write-Info ""

} catch {
    Write-Error "Script failed: $($_.Exception.Message)"
    Write-Error $_.ScriptStackTrace
    exit 1
}