const identityFields = ['npm', 'mpm', 'nip'];

async function findProfileByIdentity(db, identifier) {
  const profiles = new Map();
  for (const field of identityFields) {
    const snapshot = await db
      .collection('users')
      .where(field, '==', identifier)
      .limit(2)
      .get();

    for (const document of snapshot.docs) {
      profiles.set(document.id, document);
    }
    if (profiles.size > 1) return null;
  }

  return profiles.size === 1 ? profiles.values().next().value : null;
}

async function verifyPassword({email, password, apiKey, fetchImpl = fetch}) {
  let response;
  try {
    response = await fetchImpl(
      `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${encodeURIComponent(apiKey)}`,
      {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({
          email,
          password,
          returnSecureToken: true,
        }),
        signal: AbortSignal.timeout(10000),
      },
    );
  } catch {
    return {status: 'unavailable'};
  }

  let result;
  try {
    result = await response.json();
  } catch {
    return {status: 'unavailable'};
  }

  if (!response.ok) {
    const authError = result?.error?.message;
    return authError === 'TOO_MANY_ATTEMPTS_TRY_LATER'
      ? {status: 'rate-limited'}
      : {status: 'invalid'};
  }

  return typeof result.localId === 'string'
    ? {status: 'verified', uid: result.localId}
    : {status: 'unavailable'};
}

module.exports = {findProfileByIdentity, verifyPassword};
