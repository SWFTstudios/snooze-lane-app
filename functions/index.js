const functions = require('firebase-functions');
const admin = require('firebase-admin');
const twilio = require('twilio');
const stripe = require('stripe')(functions.config().stripe.secret_key);

admin.initializeApp();

const accountSid = functions.config().twilio.sid;
const authToken = functions.config().twilio.token;
const twilioPhoneNumber = functions.config().twilio.phone_number;

const client = new twilio(accountSid, authToken);

let callInProgress = false;

exports.makeCallOnTrigger = functions.https.onCall(async (data, context) => {
    // Check if request is made by an authenticated user
    if (!context.auth) {
        console.error("Unauthenticated request");
        throw new functions.https.HttpsError("unauthenticated", "The function must be called while authenticated.");
    }

    // Debounce check to prevent multiple simultaneous calls
    if (callInProgress) {
        console.warn("Call already in progress");
        throw new functions.https.HttpsError("resource-exhausted", "Call already in progress.");
    }

    callInProgress = true;
    
    try {
        console.log("Entering try block, preparing to make call");

        // Retrieve the phone number of the authenticated user
        const userRecord = await admin.auth().getUser(context.auth.uid);
        const phoneNumber = userRecord.phoneNumber;

        // Ensure the user's phone number is available
        if (!phoneNumber) {
            console.error("No phone number available for the user:", context.auth.uid);
            throw new functions.https.HttpsError("not-found", "No phone number available for the user.");
        }

        // Placing a call with Twilio
        const call = await client.calls.create({
            url: "http://twimlets.com/message?Message%5B0%5D=This%20is%20Snooze%20Lane.%20You%20are%20arriving%20at%20your%20stop",
            to: phoneNumber,
            from: twilioPhoneNumber
        });

        console.log(`Call initiated with SID: ${call.sid} to ${phoneNumber}`);

        return { result: `Call initiated to ${phoneNumber}` };

    } catch (error) {
        console.error("Error during Twilio call:", error);
        
        // Check if the error is a known Firebase HttpsError, otherwise throw a generic internal error
        if (error instanceof functions.https.HttpsError) {
            throw error;
        } else {
            throw new functions.https.HttpsError("internal", "Failed to initiate call.", error.message);
        }

    } finally {
        console.log("Resetting callInProgress to false");
        callInProgress = false;

        // Optional: Timeout-based reset as a safety measure
        setTimeout(() => {
            if (callInProgress) {
                console.warn("Forcing reset of callInProgress due to timeout");
                callInProgress = false;
            }
        }, 5000);  // Adjust the timeout duration as needed
    }
});

// ===== STRIPE PAYMENT FUNCTIONS =====

// Create a Stripe checkout session
exports.createCheckoutSession = functions.https.onCall(async (data, context) => {
    // Check if request is made by an authenticated user
    if (!context.auth) {
        console.error("Unauthenticated request");
        throw new functions.https.HttpsError("unauthenticated", "The function must be called while authenticated.");
    }

    try {
        const { priceId, successUrl, cancelUrl } = data;
        
        if (!priceId || !successUrl || !cancelUrl) {
            throw new functions.https.HttpsError("invalid-argument", "Missing required parameters");
        }

        // Create Stripe checkout session (mobile_app for iOS redirect)
        const sessionParams = {
            payment_method_types: ['card'],
            line_items: [{ price: priceId, quantity: 1 }],
            mode: 'subscription',
            success_url: successUrl,
            cancel_url: cancelUrl,
            metadata: { userId: context.auth.uid },
            subscription_data: {
                metadata: { userId: context.auth.uid },
            },
        };
        if (context.auth.token.email) {
            sessionParams.customer_email = context.auth.token.email;
        }
        const session = await stripe.checkout.sessions.create(sessionParams);

        console.log(`Checkout session created: ${session.id} for user: ${context.auth.uid}`);
        return { sessionId: session.id, sessionUrl: session.url };

    } catch (error) {
        console.error("Error creating checkout session:", error);
        throw new functions.https.HttpsError("internal", "Failed to create checkout session", error.message);
    }
});

// Handle Stripe webhook events
exports.stripeWebhook = functions.https.onRequest(async (req, res) => {
    const sig = req.headers['stripe-signature'];
    let event;

    try {
        // Verify webhook signature with raw body
        const endpointSecret = functions.config().stripe.webhook_secret;
        const body = req.rawBody || req.body;
        event = stripe.webhooks.constructEvent(body, sig, endpointSecret);
    } catch (err) {
        console.error('Webhook signature verification failed:', err.message);
        return res.status(400).send(`Webhook Error: ${err.message}`);
    }

    console.log(`Received webhook event: ${event.type}`);

    try {
        switch (event.type) {
            case 'checkout.session.completed':
                await handleCheckoutSessionCompleted(event.data.object);
                break;
            case 'customer.subscription.updated':
                await handleSubscriptionUpdated(event.data.object);
                break;
            case 'customer.subscription.deleted':
                await handleSubscriptionDeleted(event.data.object);
                break;
            case 'invoice.payment_succeeded':
                await handleInvoicePaymentSucceeded(event.data.object);
                break;
            case 'invoice.payment_failed':
                await handleInvoicePaymentFailed(event.data.object);
                break;
            default:
                console.log(`Unhandled event type: ${event.type}`);
        }

        res.status(200).send({ received: true });
    } catch (error) {
        console.error('Error processing webhook:', error);
        res.status(500).send('Webhook processing failed');
    }
});

// Handle successful checkout session
async function handleCheckoutSessionCompleted(session) {
    const userId = session.metadata && session.metadata.userId;
    const customerId = session.customer;
    const subscriptionId = session.subscription;

    if (!userId) {
        console.error('No userId in session metadata');
        return;
    }

    try {
        const stripeSubscription = await stripe.subscriptions.retrieve(subscriptionId);
        const priceId = stripeSubscription.items.data[0].price.id;
        const interval = stripeSubscription.items.data[0].price.recurring && stripeSubscription.items.data[0].price.recurring.interval;
        const expiryDate = new Date(stripeSubscription.current_period_end * 1000);
        const subscriptionType = (interval === 'year') ? 'workWarriorAnnual' : 'workWarriorMonthly';

        const userRef = admin.firestore()
            .collection('Users')
            .doc(userId)
            .collection('Subscription')
            .doc('current');

        const existing = await userRef.get();
        const prev = existing.exists ? existing.data() : {};
        const startDate = (prev.startDate && typeof prev.startDate.toDate === 'function')
            ? prev.startDate.toDate() : new Date();

        await userRef.set({
            userId: userId,
            subscriptionType,
            startDate,
            expiryDate,
            freeTripsUsed: prev.freeTripsUsed != null ? prev.freeTripsUsed : 0,
            lastFreeTripDate: prev.lastFreeTripDate || null,
            totalTripsCompleted: prev.totalTripsCompleted != null ? prev.totalTripsCompleted : 0,
            lightPackTripsRemaining: prev.lightPackTripsRemaining != null ? prev.lightPackTripsRemaining : 0,
            lightPackPurchaseDate: prev.lightPackPurchaseDate || null,
            monthlyTripsUsed: prev.monthlyTripsUsed != null ? prev.monthlyTripsUsed : 0,
            monthlyTripsResetDate: prev.monthlyTripsResetDate || null,
            overageCharges: prev.overageCharges != null ? prev.overageCharges : 0,
            stripeCustomerId: customerId,
            stripeSubscriptionId: subscriptionId,
            stripePriceId: priceId,
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        });

        console.log(`Subscription created for user ${userId}: ${subscriptionId} (${subscriptionType})`);
        
        // Send notification to iOS app
        try {
            await admin.messaging().sendToTopic(`user_${userId}`, {
                notification: {
                    title: 'Welcome to Premium! 🎉',
                    body: 'Your SnoozeLane subscription is now active!'
                },
                data: {
                    type: 'subscription_created',
                    subscriptionId: subscriptionId
                }
            });
            console.log(`Notification sent for subscription creation: ${userId}`);
        } catch (notificationError) {
            console.error('Error sending subscription notification:', notificationError);
        }
    } catch (error) {
        console.error('Error handling checkout session completed:', error);
        throw error;
    }
}

// Handle subscription updates
async function handleSubscriptionUpdated(subscription) {
    const userId = subscription.metadata && subscription.metadata.userId;
    
    if (!userId) {
        console.error('No userId in subscription metadata');
        return;
    }

    try {
        const userRef = admin.firestore()
            .collection('Users')
            .doc(userId)
            .collection('Subscription')
            .doc('current');

        const updateData = {
            status: subscription.status,
            expiryDate: new Date(subscription.current_period_end * 1000),
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        };

        // If subscription is cancelled or past due, mark as not premium
        if (subscription.status === 'canceled' || subscription.status === 'past_due' || subscription.status === 'unpaid') {
            updateData.isPremium = false;
            updateData.subscriptionType = 'free';
        }

        await userRef.update(updateData);
        console.log(`Subscription updated for user ${userId}: ${subscription.status}`);
    } catch (error) {
        console.error('Error handling subscription update:', error);
        throw error;
    }
}

// Handle subscription deletion/cancellation
async function handleSubscriptionDeleted(subscription) {
    const userId = subscription.metadata && subscription.metadata.userId;
    
    if (!userId) {
        console.error('No userId in subscription metadata');
        return;
    }

    try {
        const userRef = admin.firestore()
            .collection('Users')
            .doc(userId)
            .collection('Subscription')
            .doc('current');

        await userRef.update({
            isPremium: false,
            subscriptionType: 'free',
            status: 'canceled',
            cancelledAt: admin.firestore.FieldValue.serverTimestamp(),
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        });

        console.log(`Subscription cancelled for user ${userId}`);
    } catch (error) {
        console.error('Error handling subscription deletion:', error);
        throw error;
    }
}

// Handle successful invoice payment
async function handleInvoicePaymentSucceeded(invoice) {
    const subscriptionId = invoice.subscription;
    
    if (!subscriptionId) {
        console.log('Invoice not associated with a subscription');
        return;
    }

    try {
        const stripeSubscription = await stripe.subscriptions.retrieve(subscriptionId);
        const userId = stripeSubscription.metadata && stripeSubscription.metadata.userId;
        
        if (!userId) {
            console.error('No userId in subscription metadata');
            return;
        }

        const userRef = admin.firestore()
            .collection('Users')
            .doc(userId)
            .collection('Subscription')
            .doc('current');

        await userRef.update({
            expiryDate: new Date(stripeSubscription.current_period_end * 1000),
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        });

        console.log(`Payment succeeded for user ${userId}`);
    } catch (error) {
        console.error('Error handling invoice payment succeeded:', error);
        throw error;
    }
}

// Handle failed invoice payment
async function handleInvoicePaymentFailed(invoice) {
    const subscriptionId = invoice.subscription;
    
    if (!subscriptionId) {
        console.log('Invoice not associated with a subscription');
        return;
    }

    try {
        const subscription = await stripe.subscriptions.retrieve(subscriptionId);
        const userId = subscription.metadata.userId;
        
        if (!userId) {
            console.error('No userId in subscription metadata');
            return;
        }

        const userRef = admin.firestore()
            .collection('Users')
            .doc(userId)
            .collection('Subscription')
            .doc('current');

        await userRef.update({
            status: subscription.status,
            lastPaymentFailedDate: admin.firestore.FieldValue.serverTimestamp(),
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        });

        console.log(`Payment failed for user ${userId}`);
    } catch (error) {
        console.error('Error handling invoice payment failed:', error);
        throw error;
    }
}

// ===== PREMIUM ACCESS CODE FUNCTIONS =====

// Generate a premium access code (admin only)
exports.generatePremiumAccessCode = functions.https.onCall(async (data, context) => {
    // Check if request is made by an authenticated user
    if (!context.auth) {
        console.error("Unauthenticated request");
        throw new functions.https.HttpsError("unauthenticated", "The function must be called while authenticated.");
    }

    // Check if user is admin (you can customize this logic)
    const userRecord = await admin.auth().getUser(context.auth.uid);
    const userPhoneNumber = userRecord.phoneNumber;
    
    // Define admin phone numbers (only this account has admin access)
    const adminPhoneNumbers = [
        '+12014914088'
    ];
    
    if (!adminPhoneNumbers.includes(userPhoneNumber)) {
        console.error("Unauthorized access attempt by non-admin user:", userPhoneNumber);
        throw new functions.https.HttpsError("permission-denied", "Only admins can generate access codes.");
    }

    try {
        const { duration, description } = data;
        
        // Generate a unique access code
        const accessCode = generateUniqueCode();
        
        // Calculate expiry date
        const now = new Date();
        const expiryDate = new Date(now.getTime() + (duration || 365) * 24 * 60 * 60 * 1000); // Default 1 year
        
        // Store the access code in Firestore
        const accessCodeRef = admin.firestore()
            .collection('PremiumAccessCodes')
            .doc(accessCode);
            
        await accessCodeRef.set({
            code: accessCode,
            isUsed: false,
            usedBy: null,
            usedAt: null,
            createdBy: context.auth.uid,
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
            expiresAt: expiryDate,
            description: description || 'Premium access code',
            subscriptionType: 'premium',
            subscriptionDuration: duration || 365 // days
        });

        console.log(`Premium access code generated: ${accessCode} by admin: ${userEmail}`);
        
        return { 
            accessCode: accessCode,
            expiresAt: expiryDate.toISOString(),
            duration: duration || 365
        };

    } catch (error) {
        console.error("Error generating premium access code:", error);
        throw new functions.https.HttpsError("internal", "Failed to generate access code", error.message);
    }
});

// Validate and redeem a premium access code
exports.validatePremiumAccessCode = functions.https.onCall(async (data, context) => {
    // Check if request is made by an authenticated user
    if (!context.auth) {
        console.error("Unauthenticated request");
        throw new functions.https.HttpsError("unauthenticated", "The function must be called while authenticated.");
    }

    try {
        const { accessCode } = data;
        
        if (!accessCode) {
            throw new functions.https.HttpsError("invalid-argument", "Access code is required");
        }

        // Check if the access code exists and is valid
        const accessCodeRef = admin.firestore()
            .collection('PremiumAccessCodes')
            .doc(accessCode);
            
        const accessCodeDoc = await accessCodeRef.get();
        
        if (!accessCodeDoc.exists) {
            throw new functions.https.HttpsError("not-found", "Invalid access code");
        }
        
        const codeData = accessCodeDoc.data();
        
        // Check if code is already used
        if (codeData.isUsed) {
            throw new functions.https.HttpsError("already-exists", "Access code has already been used");
        }
        
        // Check if code has expired
        const now = new Date();
        const expiryDate = codeData.expiresAt.toDate();
        
        if (now > expiryDate) {
            throw new functions.https.HttpsError("deadline-exceeded", "Access code has expired");
        }
        
        // Mark the code as used
        await accessCodeRef.update({
            isUsed: true,
            usedBy: context.auth.uid,
            usedAt: admin.firestore.FieldValue.serverTimestamp()
        });
        
        // Calculate subscription expiry
        const subscriptionExpiry = new Date(now.getTime() + codeData.subscriptionDuration * 24 * 60 * 60 * 1000);
        
        // Update user's subscription in Firestore
        const userRef = admin.firestore()
            .collection('Users')
            .doc(context.auth.uid)
            .collection('Subscription')
            .doc('current');

        await userRef.set({
            userId: context.auth.uid,
            isPremium: true,
            subscriptionType: 'premium',
            startDate: admin.firestore.FieldValue.serverTimestamp(),
            expiryDate: subscriptionExpiry,
            freeTripsUsed: 0,
            lastFreeTripDate: null,
            totalTripsCompleted: 0,
            accessCodeUsed: accessCode,
            status: 'active',
            createdAt: admin.firestore.FieldValue.serverTimestamp(),
            updatedAt: admin.firestore.FieldValue.serverTimestamp()
        });

        console.log(`Premium access code redeemed: ${accessCode} by user: ${context.auth.uid}`);
        
        // Send notification to iOS app
        try {
            await admin.messaging().sendToTopic(`user_${context.auth.uid}`, {
                notification: {
                    title: 'Premium Activated! 🎉',
                    body: 'Your premium access has been activated using the access code!'
                },
                data: {
                    type: 'access_code_redeemed',
                    accessCode: accessCode
                }
            });
            console.log(`Notification sent for access code redemption: ${context.auth.uid}`);
        } catch (notificationError) {
            console.error('Error sending access code notification:', notificationError);
        }
        
        return { 
            success: true,
            message: 'Premium access activated successfully!',
            expiresAt: subscriptionExpiry.toISOString(),
            duration: codeData.subscriptionDuration
        };

    } catch (error) {
        console.error("Error validating premium access code:", error);
        
        // Re-throw Firebase HttpsError as-is
        if (error instanceof functions.https.HttpsError) {
            throw error;
        } else {
            throw new functions.https.HttpsError("internal", "Failed to validate access code", error.message);
        }
    }
});

// Helper function to generate unique access codes
function generateUniqueCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    let result = '';
    
    // Generate 8-character code with prefix
    for (let i = 0; i < 8; i++) {
        result += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    
    // Add prefix to make it clear it's a premium code
    return 'SNOOZE-' + result;
}
