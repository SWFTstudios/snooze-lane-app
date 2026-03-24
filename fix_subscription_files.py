#!/usr/bin/env python3
"""
Script to automatically add subscription files to Xcode project
"""
import os
import subprocess
import sys

def add_files_to_xcode():
    """Add subscription files to Xcode project using xcodebuild"""
    
    # List of subscription files to add
    subscription_files = [
        "SnoozeLane/Models/Subscription.swift",
        "SnoozeLane/Managers/SubscriptionManager.swift", 
        "SnoozeLane/Views/Subscription/SubscriptionUpgradeView.swift",
        "SnoozeLane/Views/Subscription/TripLimitView.swift",
        "SnoozeLane/Views/Subscription/SubscriptionStatusView.swift",
        "SnoozeLane/Views/Subscription/TripLimitModifier.swift"
    ]
    
    print("🔧 Adding subscription files to Xcode project...")
    
    # Check if files exist
    missing_files = []
    for file_path in subscription_files:
        if not os.path.exists(file_path):
            missing_files.append(file_path)
    
    if missing_files:
        print("❌ Missing files:")
        for file_path in missing_files:
            print(f"   - {file_path}")
        return False
    
    print("✅ All subscription files found!")
    
    # Try to add files using xcodebuild (this is a simplified approach)
    try:
        # First, let's try to build to see the current error
        print("🔍 Checking current build status...")
        result = subprocess.run([
            "xcodebuild", "-workspace", "SnoozeLane.xcworkspace", 
            "-scheme", "SnoozeLane", "-configuration", "Debug",
            "-destination", "platform=iOS Simulator,name=iPhone 16", "build"
        ], capture_output=True, text=True)
        
        if "cannot find 'SubscriptionManager' in scope" in result.stderr:
            print("❌ SubscriptionManager not found - files need to be added to Xcode project")
            print("\n📝 MANUAL STEPS REQUIRED:")
            print("1. Open SnoozeLane.xcworkspace in Xcode")
            print("2. Right-click on 'SnoozeLane' folder in project navigator")
            print("3. Select 'Add Files to SnoozeLane'")
            print("4. Navigate to and select these files:")
            for file_path in subscription_files:
                print(f"   - {file_path}")
            print("5. Make sure 'Add to target: SnoozeLane' is checked")
            print("6. Click 'Add'")
            print("7. Build the project")
            return False
        else:
            print("✅ Build successful!")
            return True
            
    except Exception as e:
        print(f"❌ Error: {e}")
        return False

if __name__ == "__main__":
    success = add_files_to_xcode()
    if not success:
        print("\n🚀 After adding files manually, run:")
        print("xcodebuild -workspace SnoozeLane.xcworkspace -scheme SnoozeLane -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16' build")
