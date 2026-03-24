#!/bin/bash

# Script to ensure dSYM files are generated for Google Mobile Ads frameworks
# This script runs during the build process to handle dSYM generation

set -e

echo "🔍 Starting dSYM generation script..."

# Get the build configuration
CONFIGURATION="${CONFIGURATION}"
BUILD_DIR="${BUILT_PRODUCTS_DIR}"
FRAMEWORKS_DIR="${BUILD_DIR}/${FRAMEWORKS_FOLDER_PATH}"

echo "📁 Build Directory: ${BUILD_DIR}"
echo "📁 Frameworks Directory: ${FRAMEWORKS_DIR}"
echo "⚙️ Configuration: ${CONFIGURATION}"

# Only run for Release builds
if [ "${CONFIGURATION}" != "Release" ]; then
    echo "ℹ️ Skipping dSYM generation for ${CONFIGURATION} configuration"
    exit 0
fi

# Check if we're building for device (not simulator)
if [[ "${SDK_NAME}" == *"simulator"* ]]; then
    echo "ℹ️ Skipping dSYM generation for simulator build"
    exit 0
fi

echo "🚀 Generating dSYM files for frameworks..."

# Function to generate dSYM for a framework
generate_dsym_for_framework() {
    local framework_path="$1"
    local framework_name=$(basename "$framework_path" .framework)
    
    echo "📦 Processing framework: ${framework_name}"
    
    if [ -d "$framework_path" ]; then
        local binary_path="$framework_path/$framework_name"
        
        if [ -f "$binary_path" ]; then
            local dsym_path="${BUILD_DIR}/${framework_name}.framework.dSYM"
            
            echo "🔧 Generating dSYM for ${framework_name}..."
            
            # Generate dSYM using dsymutil
            if xcrun dsymutil "$binary_path" -o "$dsym_path"; then
                echo "✅ Successfully generated dSYM for ${framework_name}"
                
                # Verify the dSYM was created
                if [ -d "$dsym_path" ]; then
                    echo "🔍 dSYM created at: ${dsym_path}"
                    
                    # Copy dSYM to the archive if we're archiving
                    if [ -n "${ARCHIVE_PATH}" ]; then
                        local archive_dsym_dir="${ARCHIVE_PATH}/dSYMs"
                        if [ -d "$archive_dsym_dir" ]; then
                            echo "📋 Copying dSYM to archive..."
                            cp -R "$dsym_path" "$archive_dsym_dir/"
                            echo "✅ dSYM copied to archive"
                        fi
                    fi
                else
                    echo "❌ Failed to create dSYM for ${framework_name}"
                fi
            else
                echo "❌ Failed to generate dSYM for ${framework_name}"
            fi
        else
            echo "⚠️ Binary not found at: ${binary_path}"
        fi
    else
        echo "⚠️ Framework directory not found: ${framework_path}"
    fi
}

# Process Google Mobile Ads related frameworks
if [ -d "$FRAMEWORKS_DIR" ]; then
    echo "🔍 Scanning for Google Mobile Ads frameworks..."
    
    # Look for specific frameworks that commonly cause dSYM issues
    local frameworks_to_process=(
        "GoogleMobileAds.framework"
        "UserMessagingPlatform.framework"
        "GoogleAppMeasurement.framework"
    )
    
    for framework in "${frameworks_to_process[@]}"; do
        local framework_path="$FRAMEWORKS_DIR/$framework"
        if [ -d "$framework_path" ]; then
            generate_dsym_for_framework "$framework_path"
        fi
    done
    
    # Also process any other frameworks in the directory
    echo "🔍 Processing all other frameworks..."
    for framework_path in "$FRAMEWORKS_DIR"/*.framework; do
        if [ -d "$framework_path" ]; then
            local framework_name=$(basename "$framework_path" .framework)
            # Skip frameworks we already processed
            if [[ ! " ${frameworks_to_process[@]} " =~ " ${framework_name}.framework " ]]; then
                generate_dsym_for_framework "$framework_path"
            fi
        fi
    done
else
    echo "⚠️ Frameworks directory not found: ${FRAMEWORKS_DIR}"
fi

echo "🎉 dSYM generation script completed!"
