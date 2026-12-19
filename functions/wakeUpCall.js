// Scope in-flight requests to the rider. A different rider can arrive at the same time.
exports.createWakeUpCall = ({ auth, calls, from, HttpsError }) => {
    const pending = new Set();
    return async (_data, context) => {
        const uid = context.auth?.uid;
        if (!uid) throw new HttpsError('unauthenticated', 'Sign in to request a wake-up call.');
        if (pending.has(uid)) throw new HttpsError('resource-exhausted', 'Call already in progress.');
        pending.add(uid);
        try {
            const { phoneNumber } = await auth.getUser(uid);
            if (!phoneNumber) throw new HttpsError('not-found', 'No verified phone number.');
            await calls.create({
                to: phoneNumber,
                from,
                twiml: '<Response><Say>This is Snoozelane. You are approaching your stop.</Say></Response>',
            });
            return { result: 'Call initiated' };
        } catch (error) {
            if (error instanceof HttpsError) throw error;
            console.error('Wake-up call failed', error.code);
            throw new HttpsError('internal', 'Unable to start wake-up call.');
        } finally {
            pending.delete(uid);
        }
    };
};
