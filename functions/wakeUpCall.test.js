const test = require('node:test');
const assert = require('node:assert/strict');
const { createWakeUpCall } = require('./wakeUpCall');

class HttpsError extends Error {
    constructor(code, message) { super(message); this.code = code; }
}
const handler = create => createWakeUpCall({
    auth: { getUser: async uid => ({ phoneNumber: uid === 'missing' ? null : uid }) },
    calls: { create }, from: 'service', HttpsError,
});
const user = uid => ({ auth: { uid } });

test('rejects anonymous users and accounts without a phone', async () => {
    const call = handler(assert.fail);
    await assert.rejects(call({}, {}), { code: 'unauthenticated' });
    await assert.rejects(call({}, user('missing')), { code: 'not-found' });
});

test('isolates simultaneous riders and ignores client-supplied numbers', async () => {
    const requests = [];
    const call = handler(async request => requests.push(request));
    const first = call({ to: 'unknown' }, user('one'));
    const duplicate = assert.rejects(call({}, user('one')), { code: 'resource-exhausted' });
    await Promise.all([first, duplicate, call({}, user('two'))]);
    assert.deepEqual(requests.map(r => r.to), ['one', 'two']);
    assert.match(requests[0].twiml, /approaching your stop/);
});

test('a provider failure releases the rider for the next trip', async () => {
    let attempts = 0;
    const call = handler(async () => { if (!attempts++) throw new Error('offline'); });
    await assert.rejects(call({}, user('one')), { code: 'internal' });
    await call({}, user('one'));
    assert.equal(attempts, 2);
});
