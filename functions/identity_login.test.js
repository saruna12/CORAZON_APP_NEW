const test = require('node:test');
const assert = require('node:assert/strict');
const {findProfileByIdentity, verifyPassword} = require('./identity_login');

function fakeFirestore(records) {
  return {
    collection(name) {
      assert.equal(name, 'users');
      return {
        where(field, operator, value) {
          assert.equal(operator, '==');
          return {
            limit(count) {
              assert.equal(count, 2);
              return {
                async get() {
                  return {
                    docs: records
                      .filter((record) => record[field] === value)
                      .slice(0, count)
                      .map((record) => ({
                        id: record.id,
                        data: () => record,
                      })),
                  };
                },
              };
            },
          };
        },
      };
    },
  };
}

test('resolves one profile across its compatible NIM/NIP fields', async () => {
  const profile = {id: 'uid-1', npm: '123', nip: '123', email: 'user@example.com'};
  const result = await findProfileByIdentity(fakeFirestore([profile]), '123');
  assert.equal(result.id, 'uid-1');
});

test('rejects ambiguous or missing identity matches', async () => {
  const records = [
    {id: 'student', npm: '123'},
    {id: 'staff', nip: '123'},
  ];
  assert.equal(
    await findProfileByIdentity(fakeFirestore(records), '123'),
    null,
  );
  assert.equal(await findProfileByIdentity(fakeFirestore([]), '456'), null);
});

test('verifies a password without returning identity tokens to the caller', async () => {
  let requestBody;
  const result = await verifyPassword({
    email: 'user@example.com',
    password: 'passphrase',
    apiKey: 'web-key',
    fetchImpl: async (url, options) => {
      assert.match(url, /accounts:signInWithPassword/);
      requestBody = JSON.parse(options.body);
      return {
        ok: true,
        async json() {
          return {localId: 'uid-1', idToken: 'not-returned'};
        },
      };
    },
  });

  assert.deepEqual(result, {status: 'verified', uid: 'uid-1'});
  assert.deepEqual(requestBody, {
    email: 'user@example.com',
    password: 'passphrase',
    returnSecureToken: true,
  });
  assert.equal(Object.hasOwn(result, 'idToken'), false);
});

test('classifies invalid passwords, rate limits, and network failures', async () => {
  const input = {
    email: 'user@example.com',
    password: 'wrong',
    apiKey: 'web-key',
  };
  const invalid = await verifyPassword({
    ...input,
    fetchImpl: async () => ({
      ok: false,
      async json() {
        return {error: {message: 'INVALID_LOGIN_CREDENTIALS'}};
      },
    }),
  });
  const limited = await verifyPassword({
    ...input,
    fetchImpl: async () => ({
      ok: false,
      async json() {
        return {error: {message: 'TOO_MANY_ATTEMPTS_TRY_LATER'}};
      },
    }),
  });
  const unavailable = await verifyPassword({
    ...input,
    fetchImpl: async () => {
      throw new Error('network error');
    },
  });

  assert.deepEqual(invalid, {status: 'invalid'});
  assert.deepEqual(limited, {status: 'rate-limited'});
  assert.deepEqual(unavailable, {status: 'unavailable'});
});
