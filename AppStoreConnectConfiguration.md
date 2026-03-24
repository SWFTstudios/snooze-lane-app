//
//  AppStoreConnectConfiguration.md
//  SnoozeLane
//
//  Created by Assistant on 1/27/25.
//

# App Store Connect Configuration Guide

## Required In-App Purchase Products

### 1. Light Pack (Non-Consumable)
- **Product ID**: `com.swftstudios.snoozelane.lightpack`
- **Type**: Non-Consumable
- **Price**: $2.00
- **Description**: 20 trips for $2 (one-time purchase)

### 2. Commuter Monthly (Auto-Renewable Subscription)
- **Product ID**: `com.swftstudios.snoozelane.commuter.monthly`
- **Type**: Auto-Renewable Subscription
- **Price**: $2.99/month
- **Description**: 30 trips per month
- **Subscription Group**: Commuter Plans
- **Duration**: 1 month

### 3. Commuter Annual (Auto-Renewable Subscription)
- **Product ID**: `com.swftstudios.snoozelane.commuter.annual`
- **Type**: Auto-Renewable Subscription
- **Price**: $29.99/year
- **Description**: 360 trips per year (30/month average)
- **Subscription Group**: Commuter Plans
- **Duration**: 1 year

### 4. Work Warrior Monthly (Auto-Renewable Subscription)
- **Product ID**: `com.swftstudios.snoozelane.workwarrior.monthly`
- **Type**: Auto-Renewable Subscription
- **Price**: $4.99/month
- **Description**: Unlimited trips per month
- **Subscription Group**: Work Warrior Plans
- **Duration**: 1 month

### 5. Work Warrior Annual (Auto-Renewable Subscription)
- **Product ID**: `com.swftstudios.snoozelane.workwarrior.annual`
- **Type**: Auto-Renewable Subscription
- **Price**: $49.99/year
- **Description**: Unlimited trips per year
- **Subscription Group**: Work Warrior Plans
- **Duration**: 1 year

## Subscription Groups

### Group 1: Commuter Plans
- Commuter Monthly
- Commuter Annual

### Group 2: Work Warrior Plans
- Work Warrior Monthly
- Work Warrior Annual

## App Store Connect Setup Steps

1. **Create Products**:
   - Go to App Store Connect > Your App > Features > In-App Purchases
   - Create each product with the exact Product IDs listed above
   - Set appropriate pricing for each region
   - Add localized descriptions

2. **Create Subscription Groups**:
   - Create "Commuter Plans" group
   - Create "Work Warrior Plans" group
   - Add respective products to each group

3. **Configure Subscription Details**:
   - Set subscription duration
   - Configure introductory offers (if desired)
   - Set up promotional offers (if desired)
   - Configure subscription management URL

4. **Add Required Legal Information**:
   - Terms of Service URL
   - Privacy Policy URL
   - Subscription management information

5. **Test Configuration**:
   - Use Sandbox environment for testing
   - Test all purchase flows
   - Test restore purchases functionality
   - Verify subscription renewals

## Compliance Requirements

### ✅ Apple Guidelines Compliance

1. **In-App Purchase System**: Using StoreKit 2 for all digital purchases
2. **Restore Purchases**: Implemented restore functionality
3. **Clear Descriptions**: All products have clear, non-misleading descriptions
4. **Subscription Terms**: Clear auto-renewal terms displayed
5. **Legal Links**: Terms of Service and Privacy Policy links included
6. **Account Deletion**: Implemented in Settings (if applicable)

### ✅ Required UI Elements

1. **Subscription Terms**: "Subscriptions auto-renew unless cancelled..."
2. **Restore Button**: Prominently displayed
3. **Legal Links**: Terms of Service and Privacy Policy
4. **Clear Pricing**: All prices displayed clearly
5. **Feature Descriptions**: What users get with each plan

### ✅ Technical Implementation

1. **StoreKit 2**: Modern async/await implementation
2. **Transaction Verification**: Proper receipt validation
3. **Subscription Status**: Real-time subscription checking
4. **Error Handling**: Comprehensive error management
5. **Loading States**: Clear user feedback during purchases

## Testing Checklist

- [ ] All products load correctly from App Store
- [ ] Purchase flow works for each product type
- [ ] Restore purchases functionality works
- [ ] Subscription status updates correctly
- [ ] Error handling works for all scenarios
- [ ] Legal links are accessible
- [ ] Terms and conditions are displayed
- [ ] Subscription management information is clear

## Submission Notes

When submitting to App Store Review:

1. **Demo Account**: Provide a sandbox account for testing
2. **Test Instructions**: Explain how to test the purchase flow
3. **Product Configuration**: Confirm all products are properly configured
4. **Legal Compliance**: Confirm all required legal information is included
5. **Restore Functionality**: Confirm restore purchases works correctly

## Post-Approval Monitoring

1. **Analytics**: Monitor purchase success rates
2. **Error Tracking**: Track any purchase-related errors
3. **User Feedback**: Monitor App Store reviews for purchase issues
4. **Revenue Tracking**: Monitor subscription revenue and churn
